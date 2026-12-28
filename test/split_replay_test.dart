import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/sport.dart';
import 'package:peakit/domain/training.dart';

import 'sport_replay_v4_test.dart' show journal, lift, monday, workout;
import 'sport_transition_v4_test.dart' show april, split;

Move _target(String id, [int count = 3]) =>
    Move(knownExercises[id]!, target: count, goal: 5);

void _plan(Journal j, Day start, Map<int, Move> week) {
  j.activate(
    Plan('Сплит', {
      for (final e in week.entries) e.key: [e.value],
    }),
    start,
  );
}

Session _done(Journal j, Day day, {int hour = 12}) {
  final slot = j.slot(day)!;
  final target = slot.moves.single;
  final w = workout(
    day,
    [lift(target.ex.id, 40, sets: target.target)],
    plan: slot.plan.id,
    hour: hour,
  );
  j.history.add(w);
  return w;
}

void main() {
  test('Четыре графика · начисления за одну и двенадцать недель', () {
    for (final (week, first, total, oldFirst, oldTotal) in [
      ({1: 'bench', 3: 'bench', 5: 'bench'}, 63, 1025, 63, 1025),
      ({1: 'bench', 2: 'squat', 4: 'bench', 5: 'squat'}, 86, 1385, 56, 672),
      (
        {
          1: 'bench',
          2: 'barrow',
          3: 'squat',
          4: 'bench',
          5: 'barrow',
          6: 'squat',
        },
        135,
        2105,
        60,
        720,
      ),
      ({1: 'bench', 2: 'bench', 4: 'bench', 5: 'bench'}, 56, 672, 56, 672),
    ]) {
      final j = journal();
      _plan(j, monday, {for (final e in week.entries) e.key: _target(e.value)});
      for (var w = 0; w < 12; w++) {
        for (final d in week.keys) {
          _done(j, monday + w * 7 + d - 1);
        }
      }
      for (final (weeks, v4, v3) in [
        (1, first, oldFirst),
        (12, total, oldTotal),
      ]) {
        final until = monday + weeks * 7 - 1;
        final days = sportReplay(j, until)!.days;
        expect(
          (days.seasonEarned, days.personalEarned),
          (v4, v4),
          reason: '$week · $weeks нед.',
        );
        expect(sportReplay(j, until, version: 3)!.days.seasonEarned, v3);
      }
    }
  });

  test('Вс → пн · разовый шаблон и план при исходной серии 0 или 5', () {
    for (final (initial, planned) in [
      (0, false),
      (5, false),
      (5, true),
      (0, true),
    ]) {
      final j = journal();
      final sunday = monday + 6;
      _plan(j, initial == 0 ? sunday : monday, {
        1: _target('squat'),
        if (initial == 5) ...{
          2: _target('bench'),
          3: _target('squat'),
          4: _target('bench'),
          5: _target('squat'),
        },
        if (planned) 7: _target('bench'),
      });
      for (var d = 0; d < initial; d++) {
        _done(j, monday + d);
      }
      if (planned) {
        _done(j, sunday);
      } else {
        final start = sunday * millis + 36000000;
        j.history.add(
          Session(
            sunday,
            [lift('bench', 40, sets: 3)],
            booking: sunday,
            setup: WorkoutSeed(
              day: sunday,
              source: templates.first.id,
              weekday: 1,
            ),
            start: start,
            end: start + 60000,
          ),
        );
      }
      _done(j, sunday + 1);
      final score = sportReplay(j, sunday + 1)!;
      final n = initial + (planned ? 1 : 0);
      final events = score.days.log.where((e) => e.day >= sunday);
      expect(events.map((e) => (e.seasonDelta, e.personalDelta)), [
        planned ? (20 + initial, 20 + initial) : (15, 0),
        (20 + n, 20 + n),
      ]);
      expect(score.days.streak, n + 1);
      expect(score.discipline!.weeks.last.done, n);
      expect(score.discipline!.current.done, 1);
    }
  });

  test('Короткий план сохраняет серию только для разных групп', () {
    for (final repeat in [false, true]) {
      final j = journal();
      _plan(j, monday, {
        1: _target('bench', 1),
        2: _target(repeat ? 'dbpress' : 'barrow', 2),
        3: _target('squat'),
      });
      for (var i = 0; i < 3; i++) {
        _done(j, monday + i);
      }
      final score = sportReplay(j, monday + 2)!;
      final points = [20, 8, repeat ? 20 : 21];
      expect(score.days.log.map((e) => e.seasonDelta), points);
      expect(score.days.log.map((e) => e.personalDelta), points);
      expect(score.days.log.map((e) => e.reward!.streak), [
        1,
        repeat ? 0 : 1,
        repeat ? 1 : 2,
      ]);
      expect(
        (score.discipline!.current.planned, score.discipline!.current.done),
        (1, 1),
      );
    }
  });

  test('Сравниваем рабочие подходы меньшего дня, включая точную половину', () {
    List<Move> moves(Map<String, int> counts) => [
      for (final e in counts.entries) lift(e.key, 40, sets: e.value),
    ];
    for (final (a, b, repeat) in [
      ({'bench': 3, 'rope': 3}, {'barrow': 3, 'curl': 3}, false),
      ({'bench': 4}, {'dbpress': 4}, true),
      ({'legpress': 4}, {'hack': 4}, true),
      ({'legcurl': 3}, {'atlas168': 3}, true),
      (
        {'bench': 6, 'barrow': 4, 'crunch': 2},
        {'squat': 10, 'crunch': 2},
        false,
      ),
      ({'bench': 4, 'barrow': 4}, {'bench': 4, 'bridge': 4}, true),
      ({'bench': 6, 'barrow': 4}, {'bench': 3}, true),
    ]) {
      final j = journal()
        ..history.addAll([
          workout(monday, moves(a)),
          workout(monday + 1, moves(b)),
        ]);
      final day = sportReplay(j, monday + 1)!.days.training!;
      expect(
        day.splitReason,
        repeat ? SplitReason.repeat : SplitReason.different,
        reason: '$a → $b',
      );
      expect((day.totalReward, day.personalRewardV4), (repeat ? 8 : 15, 0));
    }
  });

  test(
    'Неизвестный ID не определяется по имени. Сохраняем или сбрасываем серию по границам',
    () {
      const custom = Exercise(
        'custom',
        'Жим штанги лёжа',
        'Грудь',
        'Штанга',
        Format.weight,
        '',
      );
      for (final (known, unknown, planned, reason, points, streak) in [
        ('barrow', 1, false, SplitReason.different, 15, 1),
        ('barrow', 2, false, SplitReason.uncertain, 8, 1),
        ('barrow', 2, true, SplitReason.uncertain, 8, 1),
        ('bench', 1, false, SplitReason.repeat, 8, 0),
      ]) {
        final j = journal()..custom.add(custom);
        _plan(j, monday, {
          1: _target('bench'),
          if (planned) 2: _target(known, 1),
        });
        _done(j, monday);
        j.history.add(
          workout(monday + 1, [
            lift(known, 40, sets: 3 - unknown),
            Move(
              custom,
              sets: [
                for (var i = 0; i < unknown; i++) Entry(g: 40000, reps: 5),
              ],
            ),
          ], plan: j.slot(monday + 1)?.plan.id),
        );
        final days = sportReplay(j, monday + 1)!.days;
        expect(
          (days.training!.splitReason, days.season, days.personal, days.streak),
          (reason, 20 + points, planned ? 28 : 20, streak),
        );
      }
    },
  );

  test(
    'Вечерняя свободная сессия меняет +15 на +8. Удаление возвращает серию',
    () {
      final j = journal();
      _plan(j, monday, {1: _target('bench')});
      _done(j, monday);
      final d = monday + 1;
      final am = workout(d, [lift('barrow', 40, sets: 3)], hour: 9);
      final pm = workout(d, [lift('bench', 40, sets: 3)], hour: 18);
      j.history.addAll([am, pm]);
      expect(sportReceipt(j, am)!.after.days.training!.totalReward, 15);
      final receipt = sportReceipt(j, pm)!;
      final after = receipt.after.days;
      expect(after.seasonEarned - receipt.before.days.seasonEarned, -7);
      expect((after.season, after.personal, after.streak), (28, 20, 0));
      expect(after.log.where((e) => e.day == d).single.nominal, 8);
      j.history.remove(pm);
      final restored = sportReplay(j, d)!.days;
      expect(
        (restored.season, restored.personal, restored.streak),
        (35, 20, 1),
      );
    },
  );

  test(
    'Закрытие плана после свободной тренировки доплачивает только разницу',
    () {
      final j = journal();
      final d = monday + 1;
      _plan(j, monday, {2: _target('barrow')});
      j.history.addAll([
        workout(monday, [lift('bench', 40, sets: 3)]),
        workout(d, [lift('barrow', 40, sets: 3)], hour: 8),
      ]);
      final pm = _done(j, d, hour: 18);
      final (:before, :after) = sportReceipt(j, pm)!;
      expect(
        (
          after.days.seasonEarned - before.days.seasonEarned,
          after.days.personalEarned - before.days.personalEarned,
        ),
        (5, 20),
      );
      expect((after.days.training!.totalReward, after.days.streak), (20, 1));
      expect(after.days.log.where((e) => e.day == d), hasLength(1));
    },
  );

  test('Замена и перенос плана учитывают фактические группы и дату', () {
    final j = journal();
    _plan(j, monday, {1: _target('bench'), 2: _target('bench')});
    j.transfers[monday + 1] = monday + 2;
    _done(j, monday);
    j.history.add(workout(monday + 1, [lift('bench', 40, sets: 3)]));
    final moved = _done(j, monday + 2);
    moved.moves[0] = Move(
      knownExercises['squat']!,
      original: 'bench',
      sets: moved.moves[0].sets,
    );
    expect(j.passed(moved), isTrue);
    final s = sportReplay(j, monday + 2)!;
    expect(s.days.log.map((e) => e.seasonDelta), [20, 8, 20]);
    expect(s.days.log.map((e) => e.personalDelta), [20, 0, 20]);
    expect(
      (s.days.training!.splitReason, s.days.streak, s.discipline!.current.done),
      (SplitReason.different, 1, 2),
    );
  });

  test('Пропуски через отдых и свободное занятие ограничены остатком', () {
    final j = journal();
    _plan(j, monday, {
      1: _target('bench'),
      3: _target('bench'),
      5: _target('bench'),
    });
    j.history.add(workout(monday + 3, [lift('squat', 40, sets: 3)]));
    final days = sportReplay(j, monday + 5)!.days;
    expect(days.log.map((e) => e.nominal), [-20, -30, 15, -20]);
    expect(days.log.map((e) => e.seasonDelta), [0, 0, 15, -15]);
    expect((days.season, days.personal, days.streak), (0, 0, -1));
  });

  test(
    'Квартал и новая категория в полдень · утренний срез не видит вечер',
    () {
      final j = split();
      _plan(j, april - 1, {7: _target('bench')});
      _done(j, april - 1);
      final morning = workout(april, [lift('barrow', 40, sets: 3)], hour: 9);
      final evening = workout(april, [lift('bench', 40, sets: 3)], hour: 18);
      j.history.addAll([morning, evening]);
      final early = sportReplay(j, april, throughPeriod: 0)!.days;
      expect((early.season, early.personal, early.streak), (15, 10, 1));
      expect(sportReceipt(j, morning)!.after.days.season, 15);
      final (:before, :after) = sportReceipt(j, evening)!;
      expect(after.days.seasonEarned - before.days.seasonEarned, -7);
      expect(after.days.archives.map((a) => a.season), [20, 8]);
      expect(
        (after.days.season, after.days.personal, after.days.streak),
        (0, 10, 0),
      );
      expect(after.days.training!.totalReward, 8);
      expect(
        after.days.log.where((e) => e.day == april && e.reward != null),
        hasLength(1),
      );
    },
  );

  test('Исправление прошлой даты, дубли, два ZIP и переход 4 → 3 → 4', () {
    final j = journal();
    _plan(j, monday, {
      1: _target('bench'),
      2: _target('squat'),
      3: _target('bench'),
    });
    _done(j, monday);
    final second = _done(j, monday + 1);
    _done(j, monday + 2);
    final d = monday + 2;
    final edited = second.clone();
    edited.moves[0] = Move(
      knownExercises['bench']!,
      original: 'squat',
      sets: edited.moves[0].sets,
    );
    final changed = sportReplay(j, d, history: [...j.history, edited])!;
    expect(changed.days.log.map((e) => e.nominal), [20, 8, 8]);
    expect(changed.discipline!.current.done, 3);
    j.history[1] = edited;
    expect(sportReplay(j, d)!.days.streak, 0);
    j.history[1] = second;
    final copy = restore(backup(restore(backup(j))));
    final s = sportReplay(copy, d, history: [...copy.history, ...j.history])!;
    expect(s.days.log.map((e) => e.nominal), [20, 21, 22]);
    expect((s.days.season, s.days.personal, s.days.streak), (63, 63, 3));
    copy.switchRating(3, s.awards);
    final old = sportReplay(copy, d)!;
    expect(old.days.log.map((e) => e.nominal), [20, 8, 8]);
    expect(sportReplay(copy, d, version: 4)!.days.season, 63);
    expect(copy.sportVersion, 3);
    copy.switchRating(4, old.awards);
    expect(sportReplay(copy, d)!.days.season, 63);
    expect(copy.history, hasLength(3));
  });

  test('Вчерашняя нагрузка учитывается с первой даты нового правила', () {
    final d = splitStart;
    final j = Journal()
      ..sportVersion = 4
      ..body.add(Measure(d - 2, 0, 70000))
      ..periods.add(Period(d - 2, (d - 2) * millis, 70, 'M', [d - 2]))
      ..history.addAll([
        workout(d - 2, [lift('bench', 40, sets: 3)]),
        workout(d - 1, [lift('squat', 40, sets: 3)]),
        workout(d, [lift('bench', 40, sets: 3)]),
      ]);
    final days = sportReplay(j, d)!.days;
    expect(days.log.map((e) => e.nominal), [15, 8, 15]);
    expect(days.log.map((e) => e.reward!.splitReason), [
      null,
      null,
      SplitReason.different,
    ]);
    j.history.last.moves[0] = lift('squat', 40, sets: 3);
    expect(sportReplay(j, d)!.days.training!.splitReason, SplitReason.repeat);
  });

  test('До активации, черновик, разминка и пауза не меняют соседство', () {
    final j = journal();
    final d = monday + 1;
    final before = workout(monday, [lift('bench', 40, sets: 3)]);
    before.completedAt = monday * millis - 1;
    final draft = workout(monday, [lift('bench', 40, sets: 3)])..end = null;
    final warmup = Move(
      knownExercises['bench']!,
      sets: [for (var i = 0; i < 3; i++) Entry(g: 30000, reps: 5, warm: true)],
    );
    j.history.addAll([
      before,
      workout(monday, [lift('barrow', 40, sets: 3), warmup]),
      workout(d, [lift('bench', 40, sets: 3)]),
    ]);
    final result = sportReplay(j, d, history: [...j.history, draft])!.days;
    expect(result.training!.splitReason, SplitReason.different);
    expect(result.season, 30);
    j.breaks[monday] = monday;
    final paused = sportReplay(j, d)!.days;
    expect(
      (paused.training!.splitReason, paused.log.single.nominal),
      (null, 15),
    );
  });

  test('Два одинаковых плана, два свободных подхода, затем полный бонус', () {
    final j = journal();
    _plan(j, monday, {
      for (final day in [1, 2, 4]) day: _target('bench'),
    });
    _done(j, monday);
    _done(j, monday + 1);
    j.history.add(workout(monday + 2, [lift('barrow', 40, sets: 2)]));
    _done(j, monday + 3);
    final third = sportReplay(j, monday + 2)!.days.training!;
    expect(
      (third.qualified, third.totalReward, third.splitReason),
      (false, 0, null),
    );
    final s = sportReplay(j, monday + 3)!;
    expect(s.days.log.map((e) => e.nominal), [20, 8, 20]);
    expect(s.discipline!.current.done, 3);
  });

  test(
    'Пополнение короткого дня до трёх подходов восстанавливает полный бонус',
    () {
      final j = journal();
      final d = monday + 1;
      _plan(j, monday, {1: _target('bench'), 2: _target('barrow', 2)});
      _done(j, monday);
      final am = _done(j, d, hour: 9);
      final pm = workout(d, [lift('curl', 40)], hour: 18);
      j.history.add(pm);
      final early = sportReceipt(j, am)!.after.days;
      expect(
        (early.training!.splitReason, early.streak),
        (SplitReason.short, 1),
      );
      final (:before, :after) = sportReceipt(j, pm)!;
      expect(
        (
          after.days.seasonEarned - before.days.seasonEarned,
          after.days.personalEarned - before.days.personalEarned,
        ),
        (13, 13),
      );
      expect((after.days.training!.totalReward, after.days.streak), (21, 2));
      expect(after.discipline!.current.done, 1);
    },
  );
}
