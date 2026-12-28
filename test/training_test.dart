import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/progress.dart';
import 'package:peakit/domain/sport.dart';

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
  if (days.isNotEmpty) j.activate(plan, start);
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
    final score = sportReplay(copy, monday + 260 * 7)!;
    expect(score.days.archives, hasLength(19));
    expect(score.days.personal, greaterThan(0));
    expect(
      score.days.log.every((e) => e.personal >= 0 && e.season >= 0),
      isTrue,
    );
    expect(score.elo, isNull);
  });

  for (final pattern in [
    'prrprrr',
    'prprprr',
    'ppprrrr',
    'pprpprr',
    'ppppprr',
    'prrrrrp',
    'frfrfrr',
    'prprmrr',
    'pppmrmr',
    'pppmfmr',
  ]) {
    test('52 недели · $pattern', () {
      final j = weeks(pattern, count: 52);
      final score = sportReplay(j, monday + 363)!;
      final copy = sportReplay(restore(backup(j)), monday + 363)!;
      expect(score.elo, isNull);
      final days = score.days;
      expect(days.archives, hasLength(4));
      expect(
        (copy.days.personal, copy.days.season, copy.days.streak),
        (days.personal, days.season, days.streak),
      );
      expect(
        days.log.fold<int>(0, (n, e) => n + e.personalDelta),
        days.personal,
      );
      expect(days.log.fold<int>(0, (n, e) => n + e.seasonDelta), days.season);
      if (pattern == 'prprprr') {
        final plans = days.log.where((c) => c.reward != null).toList();
        expect(
          [
            for (final i in [5, 10, 11]) plans[i - 1].personalDelta,
          ],
          [24, 29, 30],
        );
      }
    });
  }

  for (final (pattern, deltas, total) in [
    ('mrmrrrr', [-20, -30], 50),
    ('mtmrrrr', [-20, -30], 50),
    ('mfmrrrr', [-20, 15, -20], 60),
    ('mpmrrrr', [-20, 20, -20], 80),
    ('mmmrrrr', [-20, -30, -30], 20),
    ('xmrrrrr', [15, -20, -30], 50),
    ('pxrrrrr', [20, 8, -20], 100),
  ]) {
    test('Очередность зачёта и штрафов · $pattern', () {
      final j = weeks(pattern, balance: 100);
      final score = sportReplay(j, monday + 6)!.days;
      expect(
        score.log.where((c) => c.credit == null).map((c) => c.nominal),
        deltas,
      );
      expect(score.personal, total);
    });
  }

  test('До закрытия нет штрафа. При нуле нет долга, но есть пропуск', () {
    final j = weeks('mmfrrrr', balance: 4);
    expect(sportReplay(j, monday)!.days.personal, 4);
    final s = sportReplay(j, monday + 2)!.days;
    expect(s.log.skip(1).map((c) => (c.nominal, c.personalDelta, c.season)), [
      (-20, -4, 0),
      (-30, 0, 0),
      (15, 0, 15),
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
    expect(sportReplay(j, d)!.days.training!.reward, 0);
    j.history.add(pm);
    final before = sportReplay(j, d)!.days;
    expect(
      (before.training!.sets, before.training!.reward, before.streak),
      (3, 15, 4),
    );
    expect(previewTraining(j, done, 1, until: d)!.delta, 9);
    j.history
      ..removeAt(5)
      ..add(done);
    final after = sportReplay(j, d)!.days;
    expect(
      (after.training!.reward, after.streak, after.season - before.season),
      (24, 5, 9),
    );
    expect(previewTraining(j, done, 1, until: d)!.delta, 0);
    expect(sportReplay(j, d + 1)!.days.season, after.season);
    expect(
      [
        for (final w in [am, pm, done]) sportReceipt(j, w)!,
      ].map((e) => e.after.days.season - e.before.days.season),
      [0, 15, 9],
    );
  });

  test('Вчера и сегодня, любой порядок записей, план снимает штраф', () {
    for (final reverse in [true, false]) {
      final j = weeks('pxrrrrr');
      final d = monday + 1;
      final done = session(d, count: 1, plan: j.plans.single, order: 2);
      j.history.insert(reverse ? 1 : 2, done);
      final s = sportReplay(j, d + 1)!.days;
      expect((s.season, s.streak), (28, 0));
      expect(s.log.last.reward!.passed, isTrue);
      expect(
        (s.log.last.reward!.planBonus, s.log.last.reward!.seriesBonus),
        (0, 0),
      );
    }
  });

  test('Вставка в прошлое 41 → 36, правка, перенос и удаление', () {
    final j = weeks('prprrrr');
    int balance() => sportReplay(j, monday + 4)!.days.season;
    expect(balance(), 41);
    final tuesday = session(monday + 1);
    final preview = previewTraining(j, tuesday, 0, until: monday + 4)!;
    expect((preview.delta, preview.personalDelta), (-5, -13));
    expect(preview.changes.last.day, monday + 2);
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
    int total() => sportReplay(j, d + 1)!.days.personal;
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
    expect(total(), 80);
  });

  test('Пропуск снимается до ручного начисления и без долга', () {
    final j = weeks('mrrrrrr');
    j.current!.credits.add(EloCredit('m', monday, 6, ''));
    final s = sportReplay(j, monday + 1)!;
    expect(s.days.log.map((e) => e.personalDelta), [0, 6]);
    expect((s.days.season, s.days.personal, s.days.streak), (0, 6, -1));
    expect(s.elo, isNull);
  });

  test(
    'Пауза прерывает соседство, сохраняет серию и допускает ручную операцию',
    () {
      final j = weeks('ppprrrr');
      j.breaks[monday + 1] = monday + 1;
      j.history[1] = session(monday + 1, exercise: 'bench');
      j.current!.credits.add(EloCredit('m', monday + 1, 6, ''));
      final s = sportReplay(j, monday + 3)!.days;
      expect((s.season, s.personal, s.streak), (41, 47, 2));
      expect(s.log.map((e) => e.personalDelta), [20, 6, 21]);
      j.history.clear();
      final skipped = sportReplay(j, monday + 3)!.days;
      expect(skipped.streak, -2);
      expect(skipped.log.last.nominal, -30);
    },
  );

  test('Учитывается только новая дата перенесённого плана', () {
    final j = weeks('pmrrrrr');
    j.transfers[monday + 1] = monday + 2;
    j.history.add(session(monday + 2, count: 1, plan: j.plans.single));
    final s = sportReplay(j, monday + 3)!.days;
    expect((s.season, s.streak), (41, 2));
  });

  test('Достижения за 3 и 10 остаются отдельными от бонусной серии', () {
    final j = weeks('ppppppp', count: 2);
    final days = sportReplay(j, monday + 13)!.days;
    final earned = badges(j);
    expect((earned[4], earned[5]), (monday + 2, monday + 9));
    expect((days.season, days.streak), (20 + 13 * 8, 0));
  });

  test('Смена периода в течение дня не дублирует выплату или штраф', () {
    final d = monday;
    final j = diary(d);
    final plan = schedule(j, d, [0]);
    j.periods.add(Period(d, d * millis + 200000, 80, 'F', [d - 1]));
    List<int> balances() {
      final score = sportReplay(j, d + 1)!.days;
      return [score.archives.single.season, score.season];
    }

    final later = session(d, count: 1, order: 2, plan: plan);
    j.history.add(session(d));
    final preview = previewTraining(j, later, 0, until: d + 1)!;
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
    final split = sportReplay(j, d + 1)!.days;
    expect(
      split.log.where((e) => e.seasonDelta != 0).map((e) => e.seasonDelta),
      [15, -15],
    );
    expect(split.streak, -1);
  });

  test('31 декабря → 1 января и смена категории учитывают вчерашнюю дату', () {
    final d = civil(DateTime.utc(2027, 12, 31));
    final j = diary(d);
    j.periods.add(Period(d + 1, (d + 1) * millis, 80, 'F', [d - 1]));
    j.history.addAll([session(d), session(d + 1), session(d + 2)]);
    j.history.last.completedAt = (d + 4) * millis;
    final score = sportReplay(j, d + 2)!.days;
    expect([score.archives.single.season, score.season], [15, 16]);
  });
}
