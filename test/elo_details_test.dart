import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/sport_rating.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

final d = today();
Journal journal() => Journal()
  ..heightCm = 179
  ..body.add(Measure(d, 0, 80000))
  ..periods.add(Period(d, 1, 80, 'M', [d]));

Session workout(
  int i,
  int kg, {
  String id = 'bench',
  int reps = 1,
  Cable cable = Cable.unknown,
  String equipment = '',
}) => Session(
  d,
  [
    Move(
      knownExercises[id]!,
      sets: [
        Entry(g: kg * 1000, reps: reps, cable: cable, equipment: equipment),
      ],
    ),
  ],
  start: 10000 * i,
  end: 10000 * i + 5000,
);

void main() {
  testWidgets('Два жима М52 в итогах и в списке упражнений', (t) async {
    final old = store.data;
    addTearDown(() {
      store.data = old;
      store.refresh();
    });
    final j = Journal()
      ..body.add(Measure(d, 0, 52000))
      ..periods.add(Period(d, 1, 60, 'M', [d]))
      ..history.addAll([workout(1, 40), workout(2, 45, id: 'dbpress')]);
    store.data = j;
    store.refresh();
    await t.pumpWidget(MaterialApp(home: Summary(j.history.last.id)));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Рейтинг').first,
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Рейтинг').first);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Собрано 1 из 4'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('0 ELO'), findsNothing);
    final score = store.sport!;
    expect(score.best.keys, containsAll(['bench', 'dbpress']));
    expect(score.collected, 1);
    expect(score.elo, isNull);
    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const RatingPage()));
    await t.pumpAndSettle();
    expect(find.text('Собрано 1 из 4'), findsOneWidget);
    await t.tap(find.text('Жим'));
    await t.pumpAndSettle();
    expect(find.textContaining('В зачёте ·'), findsOneWidget);
    for (final id in ['bench', 'dbpress']) {
      expect(find.text(score.name(id)), findsWidgets);
    }
    expect(t.takeException(), isNull);
  });

  test('Списание личных очков не влияет на зачёт силы', () {
    final j = journal()..history.add(workout(1, 40));
    j.current!.credits.add(EloCredit('m', d, -50, ''));
    final score = sportReplay(j, d)!;
    expect(score.days.personal, 0);
    expect(score.best['bench']!.grams, 40000);
    j.history.add(workout(2, 50));
    final next = sportReplay(j, d)!;
    expect(next.best['bench']!.grams, 50000);
    expect(next.elo, isNull);
  });
  test(
    'Турник без груза даёт первую точку для рекорда с теми же повторами',
    () {
      final j = journal()
        ..history.addAll([
          workout(1, 0, id: 'pull', reps: 5),
          workout(2, 5, id: 'pull', reps: 5),
        ]);
      final weights = records(j.history).where((p) => p.reps == 5);
      expect(weights.map((p) => p.value), [0, 5000]);
      expect(weights.last.previous, 0);
      expect(badges(j)[6], d);
    },
  );

  test('Смена передачи не улучшает рекорд тоннажа', () {
    final j = journal()
      ..history.addAll([
        workout(1, 30, id: 'latWide', cable: Cable.one),
        workout(2, 60, id: 'latWide', cable: Cable.two),
      ]);
    expect(records(j.history).where((p) => p.improved), isEmpty);
    expect(badges(j)[6], isNull);
    expect(Totals(j.history).volume, 90000);
  });

  test('Same-day rewards and calibration survive backup and reopening', () {
    final j = journal()
      ..history.addAll([workout(1, 40), workout(2, 45), workout(3, 45)]);
    j.current!.credits.add(EloCredit('m', d, 2059, 'проверка'));
    final copy = restore(backup(restore(backup(j))));
    expect(copy.heightCm, 179);
    final db = DiaryStore();
    final data = db.decode(
      jsonEncode(copy.meta()),
      copy.history.map(jsonEncode),
    );
    final result = sportReceipt(data, data.history[1])!;
    expect(result.before.best['bench']!.grams, 40000);
    expect(result.after.best['bench']!.grams, 45000);
    expect(result.after.elo, isNull);
    final repeated = sportReceipt(data, data.history.last)!;
    expect(
      repeated.before.best['bench']!.points,
      repeated.after.best['bench']!.points,
    );
    expect(repeated.after.days.season - repeated.before.days.season, 15);
    expect(repeated.after.days.training!.sets, 3);
    expect(repeated.after.days.personal, 2059);
    expect(data.history, hasLength(3));
    expect(data.current!.credits, hasLength(1));
    expect(
      sportReplay(data, d)!.days.log.where((c) => c.credit != null),
      hasLength(1),
    );
  });

  test(
    'Original schema 1 archive contributes to calibration without metadata',
    () {
      final j = journal()..history.add(workout(1, 100));
      final raw = jsonDecode(jsonEncode(j)) as Json;
      raw.remove('heightCm');
      raw.remove('sportVersion');
      final bytes = utf8.encode(jsonEncode(raw));
      final data = restore(
        pack({
          'manifest.json': utf8.encode(
            jsonEncode({
              'format': 1,
              'schema': 1,
              'rules': 1,
              'files': {'journal.json': sha256.convert(bytes).toString()},
            }),
          ),
          'journal.json': bytes,
        }),
      );
      expect(data.heightCm, isNull);
      final score = sportReplay(restore(backup(data)), d)!;
      expect(score.collected, 1);
      expect(score.best['bench']!.grams, 100000);
      expect(score.elo, isNull);
    },
  );

  test(
    'Record comparison uses equal repetitions and the same machine and outlet',
    () {
      final j = journal()
        ..history.addAll([
          workout(1, 15, id: 'latWide'),
          workout(2, 16, id: 'latWide', cable: Cable.two),
          workout(3, 17, id: 'latWide', cable: Cable.two, equipment: 'B'),
          workout(
            4,
            17,
            id: 'latWide',
            cable: Cable.two,
            equipment: 'B',
            reps: 5,
          ),
          workout(
            5,
            18,
            id: 'latWide',
            cable: Cable.two,
            equipment: 'B',
            reps: 5,
          ),
        ]);
      final data = restore(backup(j));
      final peaks = records(data.history);
      final weights = peaks.where((p) => p.reps != null);
      expect(weights.map((p) => p.previous), [null, null, null, null, 17000]);
      expect(peaks.where((p) => p.unit == 'раз').map((p) => p.improved), [
        false,
        false,
        false,
        true,
        false,
      ]);
      expect(sportReplay(data, d)!.elo, isNull);
    },
  );

  for (final width in [320.0, 402.0]) {
    testWidgets('Силовые ориентиры и личные рекорды до калибровки, $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final previous = store.data;
      addTearDown(() {
        store.data = previous;
        store.refresh();
      });
      final j = journal()
        ..history.addAll([
          workout(1, 40),
          workout(2, 45),
          workout(3, 60, id: 'latWide', cable: Cable.two),
        ]);
      store.data = j;
      store.refresh();
      for (final id in ['bench', 'latWide']) {
        await t.pumpWidget(
          MaterialApp(key: UniqueKey(), home: sportScalePage(store.sport!, id)),
        );
        await t.pumpAndSettle();
        expect(find.text('Силовые ориентиры'), findsOneWidget);
        expect(find.textContaining('Следующий шаг ·'), findsOneWidget);
        expect(find.textContaining('На сторону'), findsNothing);
        expect(find.text('0 ELO'), findsNothing);
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: Summary(j.history[1].id)),
      );
      await t.pumpAndSettle();
      Future<void> expand(Finder row) async {
        await t.scrollUntilVisible(
          row,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.tap(row);
        await t.pumpAndSettle();
      }

      await expand(find.text('Личные рекорды'));
      await expand(find.textContaining('Вес × 1 · 45 кг').first);
      await t.scrollUntilVisible(
        find.textContaining('Вес × 1 · +5 кг'),
        120,
        scrollable: find.byType(Scrollable).first,
      );

      expect(t.takeException(), isNull);
    });
  }
}
