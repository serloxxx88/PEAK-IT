import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/progress.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/calculators.dart';

final group = {
  for (final id in lifts.keys)
    id: [50000, 65000, 80000, 100000, 120000, 140000],
};
final rules = {'M80': group, 'M90': group};
final origin = civil(DateTime(2026, 1, 5));
Period get period => Period(origin, 1, 80, 'M', [origin]);
Journal fresh() => Journal()
  ..body.add(Measure(origin, 0, 80000))
  ..periods.add(period);
Session session(
  int day,
  int kg, {
  int reps = 1,
  bool control = false,
  String? plan,
}) => Session(
  origin + day,
  [
    Move(
      catalog.first,
      sets: [
        Entry(g: kg * 1000, reps: reps, control: control, legacyStrength: true),
      ],
    ),
  ],
  start: (origin + day) * millis,
  end: (origin + day) * millis + 2400000,
  plan: plan,
);
Score score(Journal data, int day) => replay(data, rules, origin + day).last;

void main() {
  test('ELO deductions use the displayed balance and survive a backup', () {
    final j = fresh()..history.add(session(0, 60, reps: 5));
    final entries = j.current!.credits;
    entries.add(EloCredit('a', origin, 2100, ''));
    entries.add(EloCredit('b', origin + 1, -200, ''));
    final reduced = score(restore(backup(j)), 1);
    expect((reduced.r, reduced.rank, reduced.log.last.delta), (2000, 10, -200));
    entries.removeAt(0);
    expect(score(j, 1).r, 0);
    entries.add(EloCredit('c', origin + 1, 50, ''));
    expect(score(j, 1).r, 50);
    entries.add(EloCredit('d', origin + 1, -2101, ''));
    expect(score(restore(backup(j)), 1).r, 0);
    entries.add(EloCredit('e', origin + 1, 0, ''));
    expect(() => validate(j), throwsFormatException);
  });

  test('Уровень 10 с 2000, рост продолжается и после восстановления', () {
    final j = fresh();
    final entries = j.current!.credits;
    for (final (amount, rank) in [(1999, 9), (2000, 10), (12000, 10)]) {
      entries
        ..clear()
        ..add(EloCredit('a', origin, amount, ''));
      final result = score(restore(backup(j)), 0);
      expect((result.r, result.rank), (amount, rank));
      expect(result.upper, rank == 10 ? null : 2000);
      if (rank == 10) expect(result.fraction, 1);
      expect(result.canAdd(100000), isTrue);
      expect(result.canAdd(0x7fffffffffffffff), isFalse);
    }
    entries.add(EloCredit('b', origin, 0x7fffffffffffffff, ''));
    expect(() => validate(j), throwsFormatException);
  });

  test(
    'Manual ELO survives replay, backup and editing and belongs to one period',
    () {
      final j = Journal.read(jsonDecode(jsonEncode(fresh())));
      expect(j.current!.credits, isEmpty);
      final credit = EloCredit('test', origin, 1200, 'Проверка');
      j.current!.credits.add(credit);
      j.history.add(session(0, 60, reps: 5));
      final restored = restore(backup(j));
      final result = score(restored, 0);
      expect(
        (result.r, result.rank, result.s, result.d, result.manual),
        (1300, 7, 100, 0, 1200),
      );
      expect(result.log.last.reason, contains('Проверка'));
      restored.history.clear();
      restored.breaks[origin] = origin + 1;
      expect(score(restored, 0).r, 1200);
      expect(score(restored, 0).log.where((e) => e.credit != null).length, 1);
      restored.current!.credits.add(credit);
      expect(() => validate(restored), throwsFormatException);
      restored.current!.credits.removeLast();
      restored.periods.add(Period(origin + 2, 2, 80, 'M', [origin]));
      expect(replay(restored, rules, origin + 2).map((s) => s.r), [1200, 0]);
      expect(rating(1800, 300, 100), 2200);
    },
  );
  test(
    'RT01–RT08, RT19–22 · earning, exact expiry, recovery, replay, delete',
    () {
      final j = fresh();
      expect(score(j, 0).rank, 1);
      expect(score(j, 0).r, 0);
      j.history.add(session(0, 60, reps: 5));
      expect(estimate(60000, 5), 70000);
      expect(score(j, 0).s, 100);
      j.history.add(session(1, 60, reps: 5));
      expect(score(j, 1).s, 100);
      j.history.add(session(2, 100));
      expect(score(j, 2).s, 290);
      j.history.addAll([
        session(3, 85, control: true),
        session(3, 85, control: true),
      ]);
      expect(score(j, 3).thresholds[3].grace, isNull);
      j.history.add(session(4, 85, control: true));
      expect(score(j, 4).thresholds[3].grace, isNotNull);
      expect(score(j, 32).s, 290);
      j.history.add(session(32, 100));
      expect(score(j, 33).s, 290);
      expect(score(j, 33).thresholds[3].grace, isNull);
      j.history.removeLast();
      expect(score(j, 33).s, 180);
      expect(score(j, 33).log.last.delta, -110);
      final snapshot = score(
        j,
        33,
      ).log.map((c) => (c.day, c.reason, c.delta, c.r)).toList();
      expect(
        score(j, 33).log.map((c) => (c.day, c.reason, c.delta, c.r)),
        orderedEquals(snapshot),
      );
      j.history.add(session(34, 100));
      expect(score(j, 34).log.last.delta, 110);
      j.history.clear();
      expect(score(j, 34).r, 0);
      j.history.add(session(0, 100));
      j.breaks[origin + 1] = origin + 10;
      expect(score(j, 94).s, 290);
      expect(score(j, 95).s, 0);
      expect(score(j, 300).log.where((e) => e.delta < 0).length, 4);
    },
  );
  test('RT09–RT16 · streaks, caps, levels', () {
    final s = Score(period, group);
    for (int i = 0; i < 3; i++) {
      s.attend(i, true, '$i');
    }
    expect(s.d, 33);
    s.attend(3, false, '3');
    s.attend(4, false, '4');
    expect(s.d, 11);
    s.attend(5, true, '5');
    expect(s.d, 21);
    expect(s.streak, 1);
    s.attend(6, true, '6');
    s.attend(7, true, '7');
    expect(s.weekPlus, 60);
    expect(discipline(295, 20), 300);
    expect(discipline(-290, -30), -300);
    expect(level(rating(0, 300)), 2);
    expect(level(rating(1800, 150)), 9);
    expect(level(rating(1800, 200)), 10);
    expect(rating(100, -150), 0);
  });
  test(
    'RT17–18 · confirmation evidence, initial rating reset and preserved history',
    () {
      final j = fresh()..history.add(session(0, 100));
      j.body.add(Measure(origin + 1, 0, 80100));
      expect(j.evidence(origin + 1), isEmpty);
      for (final d in [2, 3, 9]) {
        j.body.add(Measure(origin + d, 0, 80500));
      }
      final evidence = j.evidence(origin + 9);
      expect(evidence.length, 3);
      j.periods.add(
        Period(
          origin + 9,
          (origin + 9) * millis,
          90,
          'M',
          evidence.map((m) => m.day).toList(),
        ),
      );
      final scores = replay(j, rules, origin + 9);
      expect(scores.first.r, 290);
      expect(scores.last.r, 0);
      expect(badges(j, scores).containsKey(7), true);
    },
  );
  test('Plans, capped substitutions, pause and Monday rollover', () {
    final j = fresh();
    final plan = Plan('A', {
      for (int i = 1; i <= 7; i++)
        i: [
          Move(catalog.first, target: 1, goal: 5),
          Move(catalog.last, target: 2, goal: 30),
        ],
    });
    j.activate(plan, origin);
    final w = session(0, 60, plan: plan.id);
    w.moves.first.sets.add(Entry(g: 60000, reps: 1));
    expect(j.passed(w), false);
    w.moves.add(
      Move(
        catalog[1],
        original: catalog.last.id,
        sets: [Entry(g: 30000, reps: 2)],
      ),
    );
    expect(j.passed(w), true);
    j.history.add(w);
    expect(score(j, 0).d, 10);
    expect(score(j, 7).d, -50);
    expect(score(j, 8).d, -72);
    j.breaks[origin + 1] = origin + 8;
    expect(score(j, 8).d, 10);
  });
  test('Profile uses the heaviest completed lift across all workouts', () {
    final first = session(0, 100, reps: 5);
    final later = session(1, 95, reps: 10);
    later.moves.first.sets.addAll([
      Entry(g: 140000, reps: 1, warm: true),
      Entry(g: 125000, reps: 1, assisted: true),
    ]);
    final draft = session(2, 150)..end = null;
    final history = [first, later, draft];
    expect(heaviestLift(history)?.grams, 100000);
    final other = Move(catalog[1], sets: [Entry(g: 100000, reps: 2)]);
    later.moves.add(other);
    expect(heaviestLift(history)?.exercise, catalog[1]);
    other.sets.clear();
    expect(heaviestLift(history)?.exercise, catalog.first);
    history.remove(first);
    expect(heaviestLift(history)?.grams, 95000);
    later.moves.first.sets.removeAt(0);
    later.moves.add(
      Move(
        legacyExercises.firstWhere((e) => e.kind == Format.assist),
        sets: [Entry(g: 120000, reps: 8)],
      ),
    );
    expect(heaviestLift(history), isNull);
  });

  test('Record labels follow the unit without merging distinct loads', () {
    final w = session(0, 45, reps: 8);
    w.moves.first.sets.addAll([
      Entry(g: 45001, reps: 7),
      Entry(g: 45000, reps: 9),
    ]);
    final j = Journal()..lb = true;
    final reps = records([w], weight: j.weight).where((p) => p.unit == 'раз');
    expect(reps.map((p) => p.type), [
      'Повторы с 99,208 фунт.',
      'Повторы с 99,21 фунт.',
      'Повторы с 99,208 фунт.',
    ]);
    expect(reps.map((p) => p.improved), [false, false, true]);
    final sameLabel = records([w], weight: (_) => '99 фунт.');
    expect(sameLabel.where((p) => p.unit == 'раз').map((p) => p.value), [
      8,
      7,
      9,
    ]);
  });

  test('Statistics example, mixed loads, records, recalculation', () {
    final w = session(1, 60, reps: 10);
    w.moves.first.sets.addAll([
      Entry(g: 70000, reps: 8),
      Entry(g: 20000, reps: 10, warm: true),
    ]);
    final totals = Totals([w]);
    expect(
      [totals.sets, totals.reps, totals.volume, totals.density],
      [2, 18, 1160000, 29],
    );
    expect(Totals([w], filter: 'squat').workouts, 0);
    w.moves.add(
      Move(
        catalog.firstWhere((e) => e.kind == Format.time),
        sets: [Entry(seconds: 50)],
      ),
    );
    expect(Totals([w]).volume, 1160000);
    expect(Totals([]).density, isNull);
    expect(records([w]).where((p) => p.type == 'Вес').last.value, 70000);
    w.moves.first.sets.removeAt(1);
    expect(records([w]).where((p) => p.type == 'Вес').last.value, 60000);
  });
  test('Backup, malformed files, CSV formula escaping, duplicate session', () {
    final j = fresh()
      ..history.add(session(0, 60))
      ..draft = session(1, 90);
    j.draft!.end = null;
    j.activate(templates.first.version(), origin);
    final bytes = backup(j);
    expect(jsonEncode(restore(bytes)), jsonEncode(j));
    bytes[bytes.length ~/ 2] ^= 1;
    expect(() => restore(bytes), throwsA(anything));
    expect(
      () => restore(
        pack({
          '../other': [1],
        }),
      ),
      throwsA(anything),
    );
    expect(csvRow([' =1+1', 'a"b']), contains("' =1+1"));
    expect(exportCsv(j), isNotEmpty);
    final w = j.draft!;
    j.finish(w, 300, nowMs());
    expect(() => j.finish(w, 300, nowMs()), throwsFormatException);
    expect(j.history.length, 2);
  });
  test('Content, units, invalid input and calculators', () {
    expect(catalog.length, 189);
    expect(templates.length, 4);
    expect(grams('0,5', false), 500);
    expect(grams('1', true), 454);
    expect(grams('-1', false), isNull);
    expect(grams('NaN', true), isNull);
    expect(estimate(1000, 11), isNull);
    expect(plates(100, 20), {25.0: 1, 15.0: 1});
    final data =
        jsonDecode(
              File('assets/rating_rules_v1.json').readAsStringSync(),
            )['groups']
            as Json;
    expect(data.length, 18);
    for (final g in data.values) {
      expect(g['n'], greaterThanOrEqualTo(100));
      for (final lift in lifts.keys) {
        final values = List<int>.from(g[lift]);
        expect(values.length, 6);
        expect(values.toSet().length, 6);
        expect(values, orderedEquals(values.toList()..sort()));
      }
    }
  });
}
