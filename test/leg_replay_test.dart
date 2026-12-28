import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/elo_details.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

import 'sport_replay_v4_test.dart' show journal, lift, monday, workout;

Move leg(
  String id,
  num kg, {
  String? variant,
  String equipment = '',
  bool control = false,
  int reps = 1,
  int? limit,
}) => Move(
  knownExercises[id]!,
  sets: [
    Entry(
      g: (kg * 1000).round(),
      reps: reps,
      control: control,
      loadVariant: variant ?? legVariants[id]!.first,
      equipment: equipment,
      stackMax: limit,
    ),
  ],
);

List<Move> top() => [lift('bench', 120), lift('barrow', 110)];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Назначение программы, завершение и восстановление результата из ZIP',
    () {
      final day = today() - 1;
      final weekday = date(day).weekday;
      final j = Journal()
        ..sportVersion = 4
        ..body.add(Measure(day, 0, 90000))
        ..periods.add(Period(day, day * millis, 90, 'M', [day]));
      final moves = [
        ...top(),
        leg('legpress', 310),
        leg('legcurl', 85, limit: 100000),
      ];
      final plan = Plan('Четыре направления', {
        weekday: [for (final m in moves) Move(m.ex, target: 1, goal: 1)],
      });
      j.activate(plan, day);
      final session = WorkoutSeed(
        day: day,
        minute: 720,
        source: plan.id,
        weekday: weekday,
      ).begin(j, plan, logged: true);
      j.draft = session;
      for (final (i, move) in session.moves.indexed) {
        move.sets.add(moves[i].sets.single);
      }
      j.finish(session, 120, session.start + 120000);
      final restored = restore(backup(j));
      expect(restored.passedForRating(restored.history.single), isTrue);
      final score = sportReplay(restored, day)!;
      expect(
        (score.elo, score.collected, score.days.season, score.days.personal),
        (1400, 4, 20, 20),
      );
      expect(score.best['legcurl']!.stackMax, 100000);
      expect(sportReplay(restored, day, version: 3)!.collected, 2);
      expect(sportReplay(restored, day, version: 4)!.elo, 1400);
    },
  );

  test('05–06 · любые две группы, повтор и все пять, три значения Q', () {
    final quads = [leg('legpress', 310), leg('hack', 210)];
    final hips = [leg('bridge', 180), leg('legcurl', 85), leg('atlas168', 105)];
    for (final (done, q, elo) in [
      (0, 0, 1400),
      (4, 8064, 2000),
      (5, 10080, 2100),
    ]) {
      for (final moves in [
        for (final a in quads)
          for (final b in hips) [a, b],
        [...quads, ...hips],
      ]) {
        final j = journal(kg: 90, previous: List.filled(26, done));
        j.history.add(workout(monday, [...top(), ...moves]));
        j.history.add(workout(monday, [...top(), ...moves], hour: 17));
        final score = sportReplay(j, monday)!;
        expect(
          (score.discipline!.q, score.elo, score.total!.strength),
          (q, elo, 2000),
        );
        expect(score.leaders.map((r) => r!.points), everyElement(2000));
        for (final m in moves) {
          expect(score.medals[m.ex.id], 2000);
        }
        expect(score.days.season, 15);
        expect(score.days.personal, 0);
        expect(sportReceipt(j, j.history.last)!.after.elo, elo);
      }
    }
  });

  test('07 · лидер по баллам, насыщение стека и контрольные итоги таблицы', () {
    for (final (done, elo) in [(0, 1379), (4, 1970), (5, 2069)]) {
      final j = journal(kg: 90, previous: List.filled(26, done));
      j.history.add(
        workout(monday, [
          ...top(),
          leg('legpress', 310),
          leg('atlas168', 100, limit: 100000),
        ]),
      );
      final score = sportReplay(j, monday)!;
      expect(score.elo, elo);
      expect(score.total!.strength, closeTo(1970.967741935484, 1e-8));
      expect(score.leaders.last!.stackMax, 100000);
      j.history.add(workout(monday, [leg('legcurl', 85)], hour: 17));
      final improved = sportReplay(j, monday)!;
      expect(improved.leaders.last!.id, 'legcurl');
      expect(improved.total!.strength, 2000);
      expect(improved.best['atlas168']!.grams, 100000);
      if (done == 4) expect(improved.elo, 2000);
    }
    final j = journal(kg: 90)
      ..history.add(
        workout(monday, [
          lift('bench', 97.5),
          lift('barrow', 85),
          leg('legpress', 240),
          leg('legcurl', 65),
        ]),
      );
    expect(
      sportReplay(j, monday)!.total!.strength,
      closeTo(1412.81818181818, 1e-8),
    );
  });

  test(
    '08–12 · нет пересчёта по повторам, типу body, передаче и числу ног',
    () {
      for (final (kg, reps, pts) in [
        (310, 1, 2000.0),
        (310, 8, 2000.0),
        (305, 12, 1959.090909090909),
      ]) {
        final j = journal(kg: 90)
          ..history.add(workout(monday, [leg('legpress', kg, reps: reps)]));
        expect(sportReplay(j, monday)!.leaders[2]!.points, closeTo(pts, 1e-8));
      }
      for (final (weight, variant, valid) in [
        (182.5, 'floorBar20', 180000),
        (17.5, 'floorExternal', 17500),
        (17.5, 'floorBar20', null),
        (0, 'floorExternal', null),
      ]) {
        final m = leg('bridge', weight, variant: variant);
        expect(sportLoad(m, m.sets.single).grams, valid);
        expect(m.sets.single.g, (weight * 1000).round());
      }
      for (final (load, variant, points) in [
        (10, 'floorExternal', 200),
        (20, 'floorBar20', 400),
      ]) {
        final j = journal(kg: 60, group: 'F')
          ..history.add(
            workout(monday, [leg('bridge', load, variant: variant)]),
          );
        expect(sportReplay(j, monday)!.leaders.last!.points, points);
      }
      final curl = leg('legcurl', 85);
      for (final cable in Cable.values) {
        expect(
          sportLoad(
            curl,
            Entry(
              g: 85000,
              reps: 5,
              cable: cable,
              loadVariant: 'proneBilateralStack',
            ),
          ).grams,
          85000,
        );
      }
      final press = leg('legpress', 310);
      for (final entry in [
        Entry(g: 310000, reps: 2),
        Entry(g: 310000, reps: 2, loadVariant: 'other'),
        Entry(g: 310000, reps: 2, loadVariant: 'future'),
        Entry(g: 310000, reps: 2, loadVariant: 'hackSledPlates'),
        Entry(g: 310000, reps: 2, loadVariant: 'press45Plates', warm: true),
        Entry(g: 310000, reps: 2, loadVariant: 'press45Plates', assisted: true),
        Entry(g: 310000, reps: 2, loadVariant: 'press45Plates', seconds: 10),
        Entry(g: 310000, reps: 0, loadVariant: 'press45Plates'),
      ]) {
        expect(sportLoad(press, entry).grams, isNull);
      }
      expect(
        sportLoad(
          Move(const Exercise('legpress', '45°', '', '', Format.body, '')),
          press.sets.single,
        ).grams,
        isNull,
      );
      final j = journal(kg: 90)
        ..breaks[monday] = monday
        ..history.add(workout(monday, [press]));
      expect(sportReplay(j, monday)!.best, isEmpty);
    },
  );

  test(
    '13 · контроль на том же оборудовании, вариант, два дня и запасной лидер',
    () {
      for (final (name, other, variant, expires) in [
        ('A', 'B', 'floorBar20', false),
        ('A', 'A', 'floorExternal', false),
        ('', '', 'floorBar20', false),
        ('A', 'A', 'floorBar20', true),
      ]) {
        final j = journal(kg: 90)
          ..history.add(
            workout(monday, [
              leg('bridge', 180, equipment: name, variant: 'floorBar20'),
            ]),
          );
        for (final day in [1, 2]) {
          j.history.add(
            workout(monday + day, [
              leg(
                'bridge',
                110,
                control: true,
                equipment: other,
                variant: variant,
              ),
            ]),
          );
        }
        j.history.add(workout(monday + 5, [leg('legcurl', 80)]));
        expect(sportReplay(j, monday + 30)!.leaders.last!.id, 'bridge');
        final after = sportReplay(restore(backup(j)), monday + 31)!;
        expect(after.leaders.last!.id, expires ? 'legcurl' : 'bridge');
        expect(after.medals['bridge'], 2000);
      }
    },
  );

  test('Известный предел связан с установкой, неизвестные не объединяются', () {
    for (final (name, other, limit) in [
      ('A', 'A', 100000),
      ('A', 'B', null),
      ('', '', null),
    ]) {
      final j = journal(kg: 90)
        ..history.add(workout(monday, [leg('atlas168', 95, equipment: name)]))
        ..history.add(
          workout(monday + 1, [
            leg('atlas168', 80, equipment: other, limit: 100000),
          ]),
        );
      expect(sportReplay(j, monday + 1)!.best['atlas168']!.stackMax, limit);
    }
  });

  test(
    '02,14,15 · сравнение до переключения, снятие подтверждения и повтор ZIP',
    () {
      final j = journal(kg: 90)..sportVersion = 3;
      final w = workout(monday, [
        ...top(),
        leg('hack', 210),
        leg('legpress', 310),
        leg('legcurl', 85),
      ]);
      j.history.add(w);
      final data = jsonEncode(j.history);
      expect(sportReplay(j, monday)!.collected, 2);
      expect(sportReplay(j, monday, version: 4)!.elo, 1400);
      expect(sportReceipt(j, w, version: 4)!.after.elo, 1400);
      expect(j.sportVersion, 3);
      j.switchRating(4, {});
      final accepted = sportReplay(j, monday)!;
      j.switchRating(3, accepted.awards);
      final reopened = restore(backup(j));
      expect(sportReplay(reopened, monday)!.collected, 2);
      reopened.switchRating(4, {});
      expect(jsonEncode(reopened.history), data);
      final copy = restore(backup(reopened));
      expect(sportReplay(copy, monday)!.changes, accepted.changes);
      final edited = copy.history.single.clone();
      edited.moves.last.sets[0] = Entry(g: 85000, reps: 1);
      copy.history[0] = edited;
      final stale = sportReplay(copy, monday)!;
      expect(
        (stale.elo, stale.collected, stale.days.season, stale.days.personal),
        (null, 3, 15, 0),
      );
      expect(
        stale.excluded.keys.single.reason,
        'Уточни вариант и способ записи веса',
      );
      expect(stale.medals.containsKey('legcurl'), isFalse);
      copy.history.clear();
      expect(sportReplay(copy, monday)!.days.season, 0);
    },
  );

  test(
    'ZIP и CSV · исходные фунты, номер плиты, неизвестная версия и запрет чужих вариантов',
    () {
      final lbs = Entry(
        g: grams('100', true)!,
        reps: 12,
        inputWeight: '100',
        inputLb: true,
        equipment: 'A',
        loadVariant: 'seatedBilateralStack',
        stackMax: 100000,
        eloV2: false,
        control: true,
      );
      final number = Entry(
        g: 0,
        reps: 5,
        inputWeight: '7',
        loadVariant: 'plateNumber',
      );
      final future = Entry(g: 120000, reps: 2, loadVariant: 'machineFuture');
      final j = journal(kg: 90)
        ..history.add(
          workout(monday, [
            Move(knownExercises['atlas168']!, sets: [lbs, number, future]),
          ]),
        );
      final copied = restore(backup(j));
      final m = copied.history.single.moves.single;
      expect(sportReplay(copied, monday)!.best['atlas168']!.grams, 45359);
      expect(m.sets.last.loadVariant, 'machineFuture');
      expect(setText(m.ex, m.sets[1]), 'Плита №7 × 5');
      final plates = [
        workout(monday, [
          Move(m.ex, sets: [number]),
        ]),
      ];
      final totals = Totals(plates);
      expect((totals.sets, totals.reps, totals.weighted), (1, 5, 0));
      expect(totals.density, isNull);
      expect(totals.heaviest, isNull);
      expect(records(plates).single.type, 'Повторы · Плита №7');
      expect(number.conditions, isEmpty);
      final csv = utf8.decode(
        ZipDecoder().decodeBytes(exportCsv(j)).findFile('sets.csv')!.content,
      );
      expect(csv, contains('"seatedBilateralStack";"100";"lb";"100000"'));
      expect(csv, contains('"45359"'));
      expect(csv, contains('"plateNumber";"7";"номер плиты"'));
      for (final invalid in [
        Entry(g: 100000, reps: 1, loadVariant: 'press45Plates'),
        Entry(g: 100000, reps: 1, inputWeight: '100', inputLb: true),
        Entry(g: 100000, reps: 1, stackMax: 50000),
        Entry(g: 100000, reps: 1, loadVariant: 'plateNumber', inputWeight: '7'),
      ]) {
        m.sets[0] = invalid;
        expect(() => validate(copied), throwsFormatException);
      }
      copied.history.single.moves[0] = Move(
        knownExercises['bridge']!,
        sets: [Entry(g: 20000, reps: 3, loadVariant: 'press45Plates')],
      );
      expect(() => validate(copied), throwsFormatException);
    },
  );

  test(
    'Перед подтверждением виден прогноз, дата не продлевается, отмена сохраняет историю',
    () async {
      final d = today() - 85;
      final session = workout(d, [
        ...top(),
        leg('legpress', 310),
        lift('legcurl', 85),
      ]);
      final j = Journal()
        ..sportVersion = 4
        ..body.add(Measure(d, 0, 90000))
        ..periods.add(Period(d, d * millis, 90, 'M', [d]))
        ..history.add(session);
      final original = store.data;
      addTearDown(() async {
        await store.change((_) {}, replace: original);
      });
      await store.change((_) {}, replace: j);
      final draft = session.clone();
      draft.moves.last.sets[0] = leg('legcurl', 85).sets.single;
      final preview = legEditPreview(draft)!;
      expect(preview, contains(stamp(d)));
      expect(preview, contains('85 кг'));
      expect(preview, contains('Задняя поверхность бедра и ягодицы'));
      expect(preview, contains('Собрано 0 из 4 → Собрано 0 из 4'));
      expect(diary.history.single.moves.last.sets.single.loadVariant, isNull);
      expect(sportReplay(j, d, history: [draft])!.elo, 1400);
      expect(sportReplay(j, today(), history: [draft])!.elo, isNull);
    },
  );
}
