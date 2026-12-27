import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/elo_scale.dart';

int _grams(String kg) => (double.parse(kg.replaceAll(',', '.')) * 1000).round();

EloStep _step(String id, int grams) =>
    eloExercises[id]!.reached('M', 80000, grams)!;

void main() {
  test('36 ID каталога и 898 целей совпадают с таблицами М80 и Ж60', () {
    final doc = File('docs/ELO_RATING_V2.md').readAsStringSync();
    final ids = RegExp(
      r'\| \x60(\w+)\x60 \|',
    ).allMatches(doc).map((match) => match[1]!).toList();
    final rows = RegExp(
      r'\| \d+ \| ([\d,]+ · [\d,· ]+) \|',
    ).allMatches(doc).toList();
    expect(eloExercises, hasLength(36));
    expect(eloExercises.keys, unorderedEquals(ids));
    expect(rows, hasLength(72));
    expect(eloExercises.values.where((e) => e.cable), hasLength(12));
    var row = 0;
    for (final (group, mass, count) in [('M', 80000, 460), ('F', 60000, 438)]) {
      var total = 0;
      for (final id in ids) {
        expect(knownExercises.keys, contains(id));
        final exercise = eloExercises[id]!;
        expect(exercise.id, id);
        final expected = rows[row++][1]!.split(' · ').map(_grams);
        final steps = exercise.steps(group, mass);
        expect(steps.map((s) => s.grams), expected, reason: '$group $id');
        total += steps.length;
        int? previous;
        for (final step in steps) {
          expect(exercise.reached(group, mass, step.grams)?.grams, step.grams);
          expect(
            exercise.reached(group, mass, step.grams - 1)?.grams,
            previous,
          );
          previous = step.grams;
        }
      }
      expect(total, count);
    }
  });

  test('Вес штанги включает гриф, промежуточный вес не даёт новой ступени', () {
    final bench = eloExercises['bench']!;
    expect(bench.steps('M', 52000).map((s) => (s.grams, s.points)), [
      (35000, 40),
      (40000, 50),
      (45000, 60),
      (50000, 72),
      (55000, 85),
      (60000, 100),
      (70000, 130),
      (80000, 165),
      (90000, 200),
      (100000, 235),
      (115000, 280),
      (135000, 335),
      (155000, 400),
    ]);
    expect(bench.plates(45000), [10000, 2500]);
    expect(bench.plates(145000), [20000, 20000, 20000, 2500]);
    expect(bench.plates(42500), isNull);
    expect(bench.plates(10000), isNull);
    expect(eloExercises['atlas070']!.plates(10000), isEmpty);
    expect(eloExercises['dbpress']!.plates(20000), isNull);
    expect(_step('bench', 95000).points, 130);
    expect(_step('bench', 115000).grams, 110000);
    expect(_step('bench', 240000).points, 400);
    expect(_step('latWide', 60000).points, 130);
    expect(bench.reached('M', 78000, 100000)!.points, 165);
    expect(bench.steps('M', 80100).first.grams, 45000);
    expect(bench.steps('M', 0), isEmpty);
    expect(bench.steps('?', 80000), isEmpty);
  });

  test('Крайние массы сохраняют границы, достижимые веса и рост шагов', () {
    for (final exercise in eloExercises.values) {
      for (final group in ['M', 'F']) {
        for (final grams in [30000, 54293, 80100, 121000, 250000]) {
          final steps = exercise.steps(group, grams);
          expect(steps.length, inInclusiveRange(2, 13));
          expect(steps.first.points, exercise.accessory ? 28 : 40);
          expect(steps.last.points, exercise.maxPoints);
          var gap = 1;
          for (var i = 1; i < steps.length; i++) {
            final jump = steps[i].grams - steps[i - 1].grams;
            expect(jump, greaterThanOrEqualTo(gap));
            expect(steps[i].points, greaterThan(steps[i - 1].points));
            gap = jump;
          }
        }
      }
    }
    final pull = eloExercises['pull']!;
    expect(_step('pull', 0).points, 40);
    expect(pull.reached('F', 60000, 30000)!.points, 235);
    expect(pull.reached('F', 100000, 30000)!.points, 235);
    expect(pull.reached('F', 250000, 30000)!.points, 335);
  });

  test('Дополнительные упражнения дают 70% с округлением до целых', () {
    expect(
      eloExercises.values.where((e) => e.accessory).map((e) => e.id),
      unorderedEquals([
        'laterals',
        'french',
        'cross',
        'atlas054',
        'atlas098',
        'rope',
        'atlas102',
        'atlas070',
        'atlas072',
        'dbcurl',
        'hammer',
        'pullover',
        'face',
        'cablecurl',
      ]),
    );
    expect(eloExercises['laterals']!.steps('M', 52000).map((s) => s.points), [
      28,
      35,
      42,
      50,
      60,
      70,
      91,
      116,
      140,
      165,
      196,
      235,
      280,
    ]);
    expect(eloExercises['french']!.steps('F', 60000).map((s) => s.points), [
      28,
      60,
      140,
      280,
    ]);
  });
}
