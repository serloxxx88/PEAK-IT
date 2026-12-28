import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/athlete.dart';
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
      find.text('+85 ELO').last,
      170,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(find.text('50 → 135'), findsOneWidget);
    expect(
      find.textContaining('В зачёте · 0 → 85 очков (+85)'),
      findsOneWidget,
    );
    await t.pumpWidget(const MaterialApp(home: RatingPage()));
    await t.pumpAndSettle();
    final total = find.text('Жимы · 135 очков');
    await t.scrollUntilVisible(
      total,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(find.text('Зачтено упражнений · 2'), findsOneWidget);
    await t.tap(total);
    await t.pumpAndSettle();
    expect(find.textContaining('Основное · 50 очков'), findsOneWidget);
    expect(
      find.textContaining('85 очков · ступень по 20,5 кг'),
      findsOneWidget,
    );
    expect(store.score!.log.last.reason, contains('ступень по 20,5 кг'));
    expect(find.textContaining('на 30% меньше'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test(
    'Цель учитывает полное списание после исправления старого результата',
    () {
      final j = journal()..history.add(workout(1, 40));
      j.current!.credits.add(EloCredit('m', d, -50, ''));
      final s = replay(j, {}, d).single;
      expect(s.r, 0);
      final goal = s.nextGoal('bench')!;
      expect((goal.step.grams, goal.delta), (50000, 10));
      j.history.add(workout(2, 50));
      expect(replay(j, {}, d).single.r, goal.delta);
      expect(replay(j, {}, d + 1).single.nextGoal('bench')!.delta, 12);
    },
  );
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
      expect(badges(j, replay(j, {}, d))[6], d);
    },
  );

  test('Смена передачи не улучшает рекорд тоннажа', () {
    final j = journal()
      ..history.addAll([
        workout(1, 30, id: 'latWide', cable: Cable.one),
        workout(2, 60, id: 'latWide', cable: Cable.two),
      ]);
    expect(records(j.history).where((p) => p.improved), isEmpty);
    expect(badges(j, replay(j, {}, d))[6], isNull);
    expect(Totals(j.history).volume, 90000);
  });

  test('Same-day workout delta, uncapped ELO, backup and reopening', () {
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
    final result = workoutElo(data, {}, data.history[1])!;
    expect((result.before.r, result.after.r), (2099, 2109));
    expect((result.before.s, result.after.s), (40, 50));
    expect(result.after.nextGoal('bench')!.delta, 10);
    expect(result.after.manual, 2059);
    final repeated = workoutElo(data, {}, data.history.last)!;
    expect(repeated.before.s, repeated.after.s);
    expect(repeated.after.r - repeated.before.r, 15);
    expect(repeated.after.training!.sets, 3);
    expect(data.history, hasLength(3));
    expect(data.current!.credits, hasLength(1));
    expect(
      replay(data, {}, d).single.log.where((c) => c.credit != null),
      hasLength(1),
    );
  });

  test('Original schema 1 archive without ELO metadata remains unscored', () {
    final j = journal()..history.add(workout(1, 100));
    final raw = jsonDecode(jsonEncode(j)) as Json;
    raw.remove('heightCm');
    (raw['history'][0]['moves'][0]['sets'][0] as Json).remove('eloV2');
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
    expect(replay(data, {}, d).single.s, 0);
    data.history.add(workout(2, 40));
    expect(replay(restore(backup(data)), {}, d).single.s, 40);
  });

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
      expect(replay(data, {}, d).single.s, 0);
    },
  );

  for (final width in [320.0, 402.0]) {
    testWidgets('Цель только в итогах тренировки, $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final j = journal()
        ..history.addAll([
          workout(1, 40),
          workout(2, 45),
          workout(3, 60, id: 'latWide', cable: Cable.two),
        ]);
      store.data = j;
      store.refresh();
      Future<void> tap(Finder f) async {
        await t.scrollUntilVisible(
          f,
          210,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await t.pumpWidget(const MaterialApp(home: RatingPage()));
      await tap(find.text('Жимы · 50 очков'));
      await tap(find.text(knownExercises['bench']!.name));
      expect(find.text('Силовые ступени'), findsOneWidget);
      expect(find.textContaining('Цель ·'), findsNothing);
      final heading = find.text('Очки за упражнение');
      expect(heading, findsOneWidget);
      expect(find.textContaining('Жимы · Основное ·'), findsNothing);
      final exercise = find.text(knownExercises['bench']!.name);
      expect(
        t.getTopLeft(heading).dy - t.getBottomLeft(exercise).dy,
        closeTo(18, 1),
      );
      expect(find.textContaining('На сторону'), findsNothing);
      expect(find.textContaining('ступень 45 кг'), findsNothing);
      expect(t.takeException(), isNull);
      for (var i = 0; i < 2; i++) {
        await t.pageBack();
        await t.pumpAndSettle();
      }
      await tap(find.text('Тяги верха · 40 очков'));
      await tap(find.text(knownExercises['latWide']!.name));
      expect(heading, findsOneWidget);
      expect(find.textContaining('Тяги верха · Основное ·'), findsNothing);
      expect(find.textContaining('Цель ·'), findsNothing);
      expect(find.textContaining('На плитах'), findsNothing);
      expect(t.takeException(), isNull);
      for (final i in [1, 2]) {
        await t.pumpWidget(
          MaterialApp(key: UniqueKey(), home: Summary(j.history[i].id)),
        );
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
          find.text(i == 1 ? '+10 ELO' : '+55 ELO').last,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        if (i == 1) {
          expect(find.textContaining('В зачёте · 40 → 50'), findsOneWidget);
          expect(find.textContaining('На сторону · 15 кг'), findsOneWidget);
          expect(
            find.textContaining('Цель · 50 кг × 1 · +10 ELO'),
            findsOneWidget,
          );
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
        } else {
          expect(
            find.textContaining('Цель · 32,5 кг на рукояти × 1 · +10 ELO'),
            findsOneWidget,
          );
          expect(
            find.textContaining('На плитах · 65 кг (2:1)'),
            findsOneWidget,
          );
        }
        expect(t.takeException(), isNull);
      }
    });
  }
}
