import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/progress.dart';

final monday = civil(DateTime.utc(2027, 1, 4));
final leg = knownExercises['legpress']!;

Journal diary(Day day, [int balance = 0]) {
  final period = Period(day - 1, 1, 80, 'M', [day - 1]);
  if (balance > 0) {
    period.credits.add(EloCredit('opening', day - 1, balance, ''));
  }
  return Journal()
    ..body.add(Measure(day - 1, 0, 80000))
    ..periods.add(period);
}

Plan schedule(Journal j, Day start, Iterable<int> days) {
  final plan = Plan('А', {
    for (final offset in days)
      date(start + offset).weekday: [Move(leg, target: 1, goal: 5)],
  });
  j.activate(plan, start);
  return plan;
}

Session session(
  Day day, {
  int count = 3,
  Plan? plan,
  int order = 1,
  String? id,
  String exercise = 'legpress',
}) {
  final start = day * millis + order * 100000;
  return Session(
    day,
    [
      Move(
        knownExercises[exercise]!,
        sets: [for (var i = 0; i < count; i++) Entry(g: 40000, reps: 10)],
      ),
    ],
    id: id,
    plan: plan?.id,
    start: start,
    end: start + 60000,
    completedAt: start + 60000,
  );
}

// p = linked plan, m = missed plan, f = free, x = free instead of plan,
// t = two free sets, r = rest.
Journal weeks(String pattern, {int count = 1, int balance = 0}) {
  final j = diary(monday, balance);
  final plan = schedule(j, monday, [
    for (var i = 0; i < pattern.length; i++)
      if ('pmx'.contains(pattern[i])) i,
  ]);
  for (var i = 0; i < count * 7; i++) {
    final code = pattern[i % 7];
    if ('mr'.contains(code)) continue;
    j.history.add(
      session(
        monday + i,
        count: code == 't' ? 2 : 3,
        plan: code == 'p' ? plan : null,
      ),
    );
  }
  return j;
}

void main() {
  test('Архив с крупной ручной суммой сохраняет баланс при росте наград', () {
    const maxInt = 0x7fffffffffffffff;
    final j = weeks('prprprr', count: 260, balance: maxInt - 22000);
    final copy = restore(backup(j));
    final score = replay(copy, {}, monday + 260 * 7).single;
    expect(score.r, maxInt);
    expect(score.canAdd(1), isFalse);
    expect(score.nextGoal('bench'), isNull);
  });

  for (final (pattern, balances, week10) in [
    ('prrprrr', [41, 188, 665, 3065], 35),
    ('prprprr', [63, 305, 1025, 4625], 23),
    ('ppprrrr', [36, 144, 432, 1872], null),
    ('pprpprr', [56, 224, 672, 2912], 36),
    ('ppppprr', [52, 208, 624, 2704], 39),
    ('prrrrrp', [41, 125, 349, 1469], null),
    ('frfrfrr', [45, 180, 540, 2340], 45),
    ('prprmrr', [21, 84, 252, 1092], null),
    ('pppmrmr', [0, 0, 0, 0], null),
    ('pppmfmr', [11, 44, 132, 572], null),
  ]) {
    test('52 недели · $pattern', () {
      final j = weeks(pattern, count: 52);
      final score = replay(j, {}, monday + 364).single;
      final log = score.log;
      expect(score.s, 0);
      expect([
        for (final w in [1, 4, 12, 52])
          log.lastWhere((c) => c.day < monday + w * 7).r,
      ], balances);
      final top = log.where((c) => c.r >= 2000).firstOrNull;
      expect(top == null ? null : (top.day - monday) ~/ 7 + 1, week10);
      if (pattern == 'prprprr') {
        final plans = log.where((c) => c.training != null).toList();
        expect(
          [
            for (final i in [5, 10, 11]) plans[i - 1].delta,
          ],
          [24, 29, 30],
        );
        expect([plans[67].r, plans[68].r, score.rank], [1985, 2015, 10]);
      }
    });
  }

  for (final (pattern, deltas, total) in [
    ('mrmrrrr', [-20, -30], 50),
    ('mtmrrrr', [-20, -30], 50),
    ('mfmrrrr', [-20, 15, -20], 75),
    ('mpmrrrr', [-20, 20, -20], 80),
    ('mmmrrrr', [-20, -30, -30], 20),
    ('xmrrrrr', [15, -20, -30], 65),
    ('pxrrrrr', [20, 8, -20], 108),
  ]) {
    test('Очередность зачёта и штрафов · $pattern', () {
      final j = weeks(pattern, balance: 100);
      final score = replay(j, {}, monday + 6).single;
      expect(
        score.log.where((c) => c.training != null).map((c) => c.delta),
        deltas,
      );
      expect(score.r, total);
    });
  }

  test('До закрытия нет штрафа. При нуле нет долга, но есть пропуск', () {
    final j = weeks('mmfrrrr', balance: 4);
    expect(replay(j, {}, monday).single.r, 4);
    final s = replay(j, {}, monday + 2).single;
    expect(s.log.skip(2).map((c) => (c.nominal, c.delta, c.r)), [
      (-20, -4, 0),
      (-30, 0, 0),
      (15, 15, 15),
    ]);
    expect(s.streak, 0);
  });

  test('2 + 1, пятый план и повторное сохранение в тот же день', () {
    final j = weeks('rprprpr');
    final d = monday + 10;
    final plan = j.plans.single;
    j.history.add(session(monday + 8, plan: plan));
    final am = session(d, count: 2);
    am.moves.single.sets.add(Entry(g: 10000, reps: 1, warm: true));
    final pm = session(d, count: 1, order: 2);
    final done = session(d, count: 1, plan: plan, order: 3);
    j.draft = done.clone()..end = null;
    j.history.addAll([am, am.clone()]);
    expect(replay(j, {}, d).single.training!.reward, 0);
    j.history.add(pm);
    final before = replay(j, {}, d).single;
    expect(
      (before.training!.sets, before.training!.reward, before.streak),
      (3, 15, 4),
    );
    expect(previewTraining(j, {}, done, 1)!.delta, 9);
    j.history
      ..removeAt(5)
      ..add(done);
    final after = replay(j, {}, d).single;
    expect(
      (after.training!.reward, after.streak, after.r - before.r),
      (24, 5, 9),
    );
    expect(previewTraining(j, {}, done, 1)!.delta, 0);
    expect(replay(j, {}, d + 1).single.r, after.r);
    expect(
      [
        for (final w in [am, pm, done]) workoutElo(j, {}, w)!,
      ].map((e) => e.after.r - e.before.r),
      [0, 15, 9],
    );
  });

  test('Вчера и сегодня, любой порядок записей, план снимает штраф', () {
    for (final reverse in [true, false]) {
      final j = weeks('pxrrrrr');
      final d = monday + 1;
      final done = session(d, count: 1, plan: j.plans.single, order: 2);
      j.history.insert(reverse ? 1 : 2, done);
      final s = replay(j, {}, d + 1).single;
      expect((s.r, s.streak), (28, 0));
      expect(s.log.last.training!.passed, isTrue);
      expect(
        (s.log.last.training!.planBonus, s.log.last.training!.seriesBonus),
        (0, 0),
      );
    }
  });

  test('Вставка в прошлое 41 → 36, правка, перенос и удаление', () {
    final j = weeks('prprrrr');
    int balance() => replay(j, {}, monday + 4).single.r;
    expect(balance(), 41);
    final tuesday = session(monday + 1);
    final preview = previewTraining(j, {}, tuesday, 0)!;
    expect((preview.delta, preview.resetNext), (8, true));
    expect(balance(), 41);
    j.history.add(tuesday);
    expect(balance(), 36);
    j.history.add(session(monday + 1, count: 2, id: tuesday.id));
    expect(balance(), 41);
    j.history.add(session(monday + 4, id: tuesday.id));
    expect(balance(), 56);
    j.history.removeWhere((w) => w.id == tuesday.id);
    expect(balance(), 41);
  });

  test('Короткий план, 60%, ограничение по позициям и явная замена', () {
    final d = monday;
    final j = diary(d, 100);
    final plan = schedule(j, d, [0]);
    final w = session(d, count: 1, plan: plan);
    j.history.add(w);
    int total() => replay(j, {}, d + 1).single.r;
    plan.days[1] = [Move(leg)];
    expect(total(), 120);
    plan.days[1] = [Move(leg, target: 3)];
    expect(total(), 80);
    w.moves.single.sets.add(Entry(g: 10000, reps: 1, assisted: true));
    expect(total(), 120);
    plan.days[1]!.add(Move(knownExercises['bench']!, target: 2));
    final substitute = Move(
      leg,
      original: 'bench',
      sets: [Entry(g: 10000, reps: 1)],
    );
    w.moves.add(substitute);
    expect(total(), 120);
    w.moves.first.sets.clear();
    substitute.sets.addAll(session(d, count: 4).work);
    expect(j.slot(d)!.count(w), 2);
    expect(total(), 95);
  });

  test('Пропуск, повтор рекорда и истечение срока не создают долга', () {
    final d = monday;
    final j = diary(d);
    schedule(j, d, [1]);
    j.activate(null, d + 1);
    j.history.addAll([
      for (final day in [d, d + 2]) session(day, count: 1, exercise: 'bench'),
      session(d + 88),
    ]);
    final s = replay(j, {}, d + 2).single;
    expect((s.s, s.r), (40, 20));
    expect(s.nextGoal('bench')!.delta, 10);
    expect(replay(j, {}, d + 86).single.r, 20);
    final expired = replay(j, {}, d + 87).single;
    expect(
      (expired.r, expired.log.last.nominal, expired.log.last.delta),
      (0, -40, -20),
    );
    expect(replay(j, {}, d + 88).single.r, 15);
  });

  test('Сила → тренировка → штраф → ручные операции в порядке записи', () {
    final j = diary(monday);
    schedule(j, monday, [0]);
    j.history.add(session(monday, exercise: 'bench'));
    j.current!.credits.addAll([
      EloCredit('out', monday, -100, ''),
      EloCredit('in', monday, 6, ''),
    ]);
    final s = replay(j, {}, monday + 1).single;
    expect(s.log.skip(1).map((e) => e.r), [40, 55, 35, 0, 6]);
    expect((s.manual, s.streak), (-29, -1));
  });

  test(
    'Пауза прерывает соседство, сохраняет серию и допускает ручную операцию',
    () {
      final j = weeks('ppprrrr');
      j.breaks[monday + 1] = monday + 1;
      j.history[1] = session(monday + 1, exercise: 'bench');
      j.current!.credits.add(EloCredit('m', monday + 1, 6, ''));
      final s = replay(j, {}, monday + 3).single;
      expect((s.s, s.r, s.streak), (0, 47, 2));
      expect(s.log.skip(1).map((e) => e.delta), [20, 6, 21]);
      j.history.clear();
      final skipped = replay(j, {}, monday + 3).single;
      expect(skipped.streak, -2);
      expect(skipped.log.last.nominal, -30);
    },
  );

  test('Учитывается только новая дата перенесённого плана', () {
    final j = weeks('pmrrrrr');
    j.transfers[monday + 1] = monday + 2;
    j.history.add(session(monday + 2, count: 1, plan: j.plans.single));
    final s = replay(j, {}, monday + 3).single;
    expect((s.r, s.streak), (41, 2));
  });

  test('Достижения за 3 и 10 остаются отдельными от бонусной серии', () {
    final j = weeks('ppppppp', count: 2);
    final scores = replay(j, {}, monday + 13);
    final earned = badges(j, scores);
    expect((earned[4], earned[5]), (monday + 2, monday + 9));
    expect((scores.single.r, scores.single.streak), (20 + 13 * 8, 0));
  });

  test('Смена периода в течение дня не дублирует выплату или штраф', () {
    final d = monday;
    final j = diary(d);
    final plan = schedule(j, d, [0]);
    j.periods.add(Period(d, d * millis + 200000, 80, 'F', [d - 1]));
    List<int> balances() => replay(j, {}, d + 1).map((s) => s.r).toList();
    final later = session(d, count: 1, order: 2, plan: plan);
    j.history.add(session(d));
    final preview = previewTraining(j, {}, later, 0)!;
    expect((preview.delta, preview.day!.totalReward), (5, 20));
    j.history.add(later);
    expect(balances(), [15, 5]);
    j.history[0] = session(d, count: 2);
    expect(balances(), [0, 20]);
    j.history[0] = session(d, count: 1, plan: plan);
    j.history[1] = session(d, order: 2);
    expect(balances(), [20, 0]);
    j.history[0] = session(d, count: 2);
    j.history[1] = session(d, count: 1, order: 2);
    final split = replay(j, {}, d + 1);
    expect(split.first.log, hasLength(1));
    expect(split.last.log.skip(1).map((e) => e.delta), [15, -15]);
    expect(split.last.streak, -1);
  });

  test('31 декабря → 1 января и смена категории учитывают вчерашнюю дату', () {
    final d = civil(DateTime.utc(2027, 12, 31));
    final j = diary(d);
    j.periods.add(Period(d + 1, (d + 1) * millis, 80, 'F', [d - 1]));
    j.history.addAll([session(d), session(d + 1), session(d + 2)]);
    j.history.last.completedAt = (d + 4) * millis;
    expect(replay(j, {}, d + 2).map((s) => s.r), [15, 16]);
  });

  test('Переход сохраняет старую цену, силу, бонус и вчерашний зачёт', () {
    final d = trainingStart;
    final j = diary(d - 2);
    final plan = schedule(j, d - 2, [0, 2]);
    j.history.addAll([
      session(d - 2, plan: plan),
      session(d - 2, order: 2, count: 1, exercise: 'bench'),
      session(d, plan: plan),
    ]);
    expect(replay(j, {}, d - 1).single.r, 50);
    expect(replay(j, {}, d).single.r, 71);
    expect(previewTraining(j, {}, session(d - 1), 0)!.resetNext, isTrue);
    j.history.insert(2, session(d - 1));
    final s = replay(j, {}, d).single;
    expect((s.s, s.r, s.streak), (40, 58, 0));
    expect(s.log.last.delta, 8);
  });

  test(
    'До перехода свободная тренировка разрывает цепочку старых пропусков',
    () {
      final d = trainingStart;
      final j = diary(d - 2, 100);
      schedule(j, d - 2, [0, 2]);
      expect(replay(j, {}, d + 1).single.log.last.nominal, -30);
      j.history.add(session(d - 1));
      expect(replay(j, {}, d + 1).single.log.last.nominal, -20);
    },
  );
}
