import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/elo_scale.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/sport.dart';

void main() {
  test('Упражнения с личными медалями не участвуют в силовой шкале', () {
    for (final rule in eloExercises.values) {
      expect(knownExercises, contains(rule.id));
      expect(sportLifts.containsKey(rule.id), !rule.accessory);
      for (final sex in ['M', 'F']) {
        for (final mass in [52000, 60000, 80000, 130000]) {
          final loads = rule.medalWeights(sex, mass);
          if (!rule.accessory) {
            expect(loads, isEmpty);
            continue;
          }
          expect(loads, isNotEmpty);
          expect(loads, orderedEquals(loads.toSet().toList()..sort()));
          final entry = Entry(
            g: loads.first * (rule.pair ? 2 : 1),
            reps: 1,
            bothSides: rule.perSide,
            cable: rule.cable
                ? Cable.values.firstWhere((e) => e.divisor == 1)
                : Cable.unknown,
          );
          final move = Move(knownExercises[rule.id]!, sets: [entry]);
          expect(rule.medalFor(move, sex, mass), loads.first);
          expect(sportLoad(move, entry).grams, isNull);
        }
      }
    }
  });
  test('Неизвестная передача и односторонний подход не дают медали', () {
    final rule = eloExercises['cross']!;
    final move = Move(
      knownExercises['cross']!,
      sets: [
        Entry(g: 90000, reps: 5, bothSides: true),
        Entry(
          g: 90000,
          reps: 5,
          cable: Cable.values.firstWhere((e) => e.divisor == 1),
        ),
      ],
    );
    expect(rule.medalFor(move, 'M', 80000), isNull);
  });
}
