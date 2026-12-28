import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/screens/workout.dart' show workoutName;

final d = today();
Journal journal() => Journal()
  ..name = 'Мой дневник'
  ..body.add(Measure(d, 0, 52000))
  ..periods.add(
    Period(d, 1, 60, 'M', [d], credits: [EloCredit('m', d, 750, 'Перенос')]),
  );

Session session(int count) => Session(
  d,
  [
    for (final id in ['bench', 'barrow', 'squat', 'deadlift'].take(count))
      Move(knownExercises[id]!, sets: [Entry(g: 100000, reps: 3)]),
  ],
  id: 'done',
  start: 10000,
  end: 70000,
);

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(local, null));

  for (final tag in [null, 2, 3, 4]) {
    for (final count in [0, 1, 2, 3, 4]) {
      test(
        'Холодный запуск, сохранение и новый запуск · версия $tag · $count из 4',
        () async {
          final j = journal()..priorAwards = {7: d};
          final raw = j.meta()..remove('sportVersion');
          if (tag != null) raw['sportVersion'] = tag;
          var meta = jsonEncode(raw);
          final completed = jsonDecode(jsonEncode(session(count)));
          for (final move in completed['moves']) {
            final set = move['sets'][0];
            if (tag != null) {
              set['strength'] = false;
              set['eloV2'] = tag == 2;
            }
          }
          final draft = Session(d, [
            Move(knownExercises['bench']!),
          ], id: 'draft');
          final rows = [
            if (count > 0) jsonEncode(completed),
            jsonEncode(draft),
          ];
          var saves = 0;
          messenger.setMockMethodCallHandler(local, (call) async {
            switch (call.method) {
              case 'currentProfile':
                return {'id': 'guest', 'login': null};
              case 'open':
                return {'meta': meta, 'sessions': rows};
              case 'save':
                saves++;
                expect(call.arguments['replace'], false);
                expect(call.arguments['removed'], isEmpty);
                expect(call.arguments['changed'], isEmpty);
                meta = call.arguments['meta'];
                return true;
              default:
                fail(call.method);
            }
          });
          Future<DiaryStore> open() async {
            final db = DiaryStore();
            await db.open();
            db.pulse?.cancel();
            expect(db.error, isNull);
            expect(db.data.name, j.name);
            expect(db.data.history, hasLength(count > 0 ? 1 : 0));
            expect(db.data.draft?.id, draft.id);
            expect(db.data.current!.credits.single.note, 'Перенос');
            expect(db.earned[7], d);
            expect(db.sport!.collected, count);
            expect(db.sport!.elo, count < 4 ? isNull : isPositive);
            expect(db.sport!.rank, count < 4 ? isNull : isPositive);
            expect(db.sport!.days.personal, 750);
            expect(db.data.meta()['sportVersion'], 4);
            return db;
          }

          final db = await open();
          expect(saves, 0);
          final copy = restore(backup(db.data));
          expect(sportReplay(copy, d)!.elo, db.sport!.elo);
          expect(copy.draft!.id, draft.id);
          expect(await db.change((j) => j.sound = false), isTrue);
          expect(saves, 1);
          expect(jsonDecode(meta)['sportVersion'], 4);
          final reopened = await open();
          expect(reopened.sport!.changes, db.sport!.changes);
          expect(reopened.data.sound, isFalse);
        },
      );
    }
  }

  test(
    'Сбой записи и сохранение копии без правок не отзывают прежнюю награду',
    () async {
      final db = DiaryStore();
      final data = journal()
        ..history.add(session(1))
        ..priorAwards = {9: d};
      expect(await db.change((_) {}, replace: data), isTrue);
      expect(db.sport!.elo, isNull);
      expect(db.earned[9], d);
      expect(await db.change((j) => j.body.clear()), isFalse);
      expect(await db.change((j) => j.sound = false), isTrue);
      expect(db.earned[9], d);
      final copy = db.data.history.single.clone();
      expect(db.lostForWorkout(copy), isEmpty);
      expect(await db.change((j) => j.history[0] = copy), isTrue);
      expect(db.earned[9], d);
      expect(db.lostForWorkout(copy, deleting: true), contains(9));
      expect(await db.change((j) => j.history.clear()), isTrue);
      expect(db.earned[9], isNull);
    },
  );

  test('Без согласия на рейтинг период не создаётся', () {
    final j = Journal();
    final db = DiaryStore();
    db.data = db.decode(jsonEncode(j.meta()..remove('sportVersion')), [
      jsonEncode(session(4)),
    ]);
    db.refresh();
    expect(db.sport, isNull);
    expect(db.data.periods, isEmpty);
    expect(db.data.history, hasLength(1));
  });

  test(
    'Старая бронь освобождает уникальный слот до записи нового плана',
    () async {
      final plan = Plan('Штанга', {
        date(d).weekday: [Move(knownExercises['bench']!)],
      });
      final j = journal()..activate(plan, d);
      final old = session(1).toJson()
        ..['booking'] = d
        ..['plan'] = plan.id;
      final meta = j.meta()..remove('sportVersion');
      final writes = <List>[];
      messenger.setMockMethodCallHandler(local, (call) async {
        switch (call.method) {
          case 'currentProfile':
            return {'id': 'guest', 'login': null};
          case 'open':
            return {
              'meta': jsonEncode(meta),
              'sessions': [jsonEncode(old)],
            };
          case 'save':
            writes.add(call.arguments['changed']);
            return true;
          default:
            fail(call.method);
        }
      });
      final db = DiaryStore();
      await db.open();
      db.pulse?.cancel();
      expect(db.error, isNull);
      expect(db.data.linked(d), isNull);
      expect(db.data.history.single.source, plan.id);
      expect(
        await db.change(
          (j) => j.draft = Session(
            d,
            [Move(knownExercises['bench']!)],
            id: 'draft',
            plan: plan.id,
          ),
        ),
        isTrue,
      );
      expect(writes.single.map((row) => row['planned']), [false, true]);
      final saved = jsonDecode(writes.single.first['payload']);
      expect(saved['plan'], isNull);
      expect(Session.read(saved).source, plan.id);
      final previous = store.data;
      addTearDown(() => store.data = previous);
      store.data = db.data;
      expect(workoutName(Session.read(saved)), plan.name);
      final broken = journal()
        ..history.add(Session.read({...saved as Json, 'source': 'missing'}));
      expect(() => validate(broken), throwsFormatException);
      expect(await db.change((j) => j.sound = false), isTrue);
      expect(writes.last, isEmpty);
    },
  );
}
