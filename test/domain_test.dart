import 'dart:convert';
import 'package:peakit/domain/sport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/progress.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/calculators.dart';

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
      sets: [Entry(g: kg * 1000, reps: reps, control: control)],
    ),
  ],
  start: (origin + day) * millis,
  end: (origin + day) * millis + 2400000,
  plan: plan,
);
SportScore score(Journal data, int day) => sportReplay(data, origin + day)!;

void main() {
  test('Ручные операции меняют только личный баланс и переживают ZIP', () {
    final j = fresh()..history.add(session(0, 60, reps: 5));
    final entries = j.current!.credits;
    entries.add(EloCredit('a', origin, 2100, 'Проверка'));
    entries.add(EloCredit('b', origin + 1, -200, ''));
    final reduced = score(restore(backup(j)), 1);
    expect((reduced.elo, reduced.rank, reduced.collected), (null, null, 1));
    expect((reduced.days.personal, reduced.days.season), (1900, 0));
    expect(reduced.days.log.first.credit!.note, 'Проверка');
    entries.removeAt(0);
    expect(score(j, 1).days.personal, 0);
    entries.add(EloCredit('c', origin + 1, 50, ''));
    expect(score(j, 1).days.personal, 50);
    entries.add(EloCredit('d', origin + 1, -2101, ''));
    expect(score(restore(backup(j)), 1).days.personal, 0);
    entries.add(EloCredit('e', origin + 1, 0, ''));
    expect(() => validate(j), throwsFormatException);
  });

  test('Предел операций сохраняется в копии, ID не дублируются', () {
    final j = fresh();
    final gift = EloCredit('m', origin, 12000, '');
    j.current!.credits.add(gift);
    final copy = restore(backup(j));
    expect(score(copy, 0).days.personal, 12000);
    expect(creditsFit(copy.current!, 100000), isTrue);
    expect(creditsFit(copy.current!, 0x7fffffffffffffff), isFalse);
    copy.current!.credits.add(gift);
    expect(() => validate(copy), throwsFormatException);
    j.current!.credits.add(EloCredit('b', origin, 0x7fffffffffffffff, ''));
    expect(() => validate(j), throwsFormatException);
  });

  test(
    'Контроль, пауза и повторный расчёт действуют на фактическую нагрузку',
    () {
      final j = fresh()..history.add(session(0, 100));
      expect(estimate(60000, 5), 70000);
      j.history.addAll([
        session(3, 85, control: true),
        session(3, 85, control: true),
      ]);
      expect(score(j, 3).best['bench']!.grace, isNull);
      j.history.add(session(4, 85, control: true));
      expect(score(j, 4).best['bench']!.grace, isNotNull);
      expect(score(j, 32).best['bench']!.grams, 100000);
      expect(score(j, 33).best['bench']!.grams, 85000);
      j.history.removeRange(1, 4);
      j.breaks[origin + 1] = origin + 10;
      expect(score(j, 94).collected, 1);
      expect(score(j, 95).collected, 0);
      expect(score(j, 95).elo, isNull);
    },
  );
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
      expect(sportReplay(j, origin + 9, throughPeriod: 0)!.collected, 1);
      expect(score(j, 9).collected, 0);
      expect(score(j, 9).elo, isNull);
      expect(j.history, hasLength(1));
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
    expect(score(j, 0).days.personal, 20);
    expect(score(j, 7).days.personal, 0);
    j.breaks[origin + 1] = origin + 8;
    expect(score(j, 8).days.personal, 20);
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
    expect(sportDirections, hasLength(4));
    expect(sportLifts.keys.every(knownExercises.containsKey), isTrue);
  });
}
