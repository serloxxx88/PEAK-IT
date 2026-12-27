import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/elo_scale.dart';
import 'package:peakit/domain/sport_scale.dart';

void main() {
  test('22 движения и все ориентиры калькулятора для М70 и Ж60', () {
    // Each row is the four targets per sex in ELO_STRENGTH_PILOT.
    const expected = <String, List<num>>{
      'bench': [40, 100, 135, 185, 20, 55, 75, 110],
      'incline': [30, 90, 115, 150, 20, 50, 70, 100],
      'dbpress': [12, 43, 58, 78, 7, 23, 35, 48],
      'dbincline': [11, 41, 53, 70, 5, 22, 32, 44],
      'dip': [0, 62.5, 92.5, 130, 0, 27.5, 50, 75],
      'shoulder': [9, 33, 45, 60, 5, 18, 25, 34],
      'barrow': [30, 95, 120, 165, 20, 50, 75, 100],
      'dbrow': [12, 47, 64, 87, 7, 25, 35, 48],
      'atlas033': [9, 41, 59, 80, 5, 25, 37, 50],
      'pull': [0, 42.5, 65, 92.5, 0, 15, 32.5, 50],
      'chin': [0, 45, 65, 87.5, 0, 15, 30, 45],
      'latWide': [27.5, 92.5, 115, 157.5, 15, 52.5, 70, 97.5],
      'atlas021': [27.5, 97.5, 122.5, 162.5, 15, 57.5, 77.5, 105],
      'atlas023': [27.5, 100, 127.5, 170, 15, 57.5, 77.5, 107.5],
      'rowV': [27.5, 92.5, 120, 162.5, 15, 52.5, 72.5, 100],
      'squat': [45, 150, 190, 245, 25, 95, 125, 150],
      'deadlift': [60, 180, 225, 280, 35, 115, 150, 180],
      'rdl': [40, 135, 175, 235, 25, 80, 110, 150],
      'atlas164': [11, 49, 67, 90, 7, 33, 48, 65],
      'dbLungeForward': [6, 36, 52, 72, 4, 23, 35, 49],
      'split': [6, 38, 53, 72, 4, 25, 37, 52],
      'atlas159': [25, 95, 130, 175, 20, 60, 85, 120],
    };
    expect(sportLifts.keys, unorderedEquals(expected.keys));
    expect(
      sportLifts.keys,
      unorderedEquals(
        eloExercises.keys.where((id) => !eloExercises[id]!.accessory),
      ),
    );
    expect(
      [
        for (var i = 0; i < 4; i++)
          sportLifts.values.where((e) => e.direction == i).length,
      ],
      [6, 9, 4, 3],
    );
    for (final lift in sportLifts.values) {
      final male = lift.marks('M', 70000);
      final female = lift.marks('F', 60000);
      expect(
        [...male.grams, ...female.grams],
        expected[lift.id]!.map((n) => n * 1000),
        reason: lift.id,
      );
      for (final curve in [male, female]) {
        expect(curve.grams.map(curve.value), [
          200,
          2000,
          3500,
          5000,
        ], reason: lift.id);
      }
    }
  });

  test('Таблица исследования для восьми профилей', () {
    for (final (group, kg, expected) in [
      ('M', 60, [90, 120, 170, 85, 110, 145, 135, 175, 220, 160, 205, 255]),
      ('M', 70, [100, 135, 185, 95, 120, 165, 150, 190, 245, 180, 225, 280]),
      ('M', 80, [110, 145, 200, 100, 130, 175, 160, 210, 265, 195, 245, 305]),
      ('M', 90, [120, 155, 220, 110, 140, 195, 175, 225, 290, 210, 265, 330]),
      ('M', 100, [130, 170, 235, 120, 150, 210, 185, 245, 310, 225, 285, 355]),
      ('M', 110, [135, 180, 250, 125, 160, 220, 200, 260, 330, 240, 300, 380]),
      ('F', 60, [55, 75, 110, 50, 75, 100, 95, 125, 150, 115, 150, 180]),
      ('F', 80, [65, 90, 135, 65, 90, 120, 115, 155, 185, 140, 180, 220]),
    ]) {
      final loads = [
        for (final id in ['bench', 'barrow', 'squat', 'deadlift'])
          ...sportLifts[id]!.marks(group, kg * 1000).grams.skip(1),
      ];
      expect(loads, expected.map((n) => n * 1000), reason: '$group$kg');
    }
  });

  test('Штанга вниз до 5 кг, цель вверх, до первой медали есть баллы', () {
    final bench = sportLifts['bench']!.marks('M', 80000);
    expect(bench.value(20000), 100);
    expect(bench.value(39999), 175);
    expect(bench.value(40000), 200);
    expect(bench.value(40001), 200);
    expect(bench.next(10000), 20000);
    expect(bench.next(40000), 45000);
    expect(bench.next(97500), 100000);
    expect(bench.value(220000), 5100);
    expect(sportLifts['dbpress']!.marks('M', 70000).next(22500), 23000);
    expect(sportLifts['latWide']!.marks('M', 70000).next(40000), 42500);
  });

  test('Свой вес при Ж110 и рост по общей массе на турнике', () {
    final pull = sportLifts['pull']!.marks('F', 110000);
    expect(pull.grams.take(2), [-20000, 2500]);
    expect(pull.value(0), 1800);
    expect(pull.value(2500), 2000);
    final peak = pull.grams.last;
    expect(pull.value(peak + (peak + 110000) / 10), 5100);
  });

  test('М90 · расчёт 97,5 / 85 / 135 / 165 без округления направлений', () {
    final scores = [
      for (final (id, g) in [
        ('bench', 97500),
        ('barrow', 85000),
        ('squat', 135000),
        ('deadlift', 165000),
      ])
        sportLifts[id]!.marks('M', 90000).value(g),
    ];
    expect(scores.take(3), [1400, 1400, 1400]);
    expect(scores.last, closeTo(1421.42857, .00001));
    expect(sportTotal(scores, 42)!.elo, 1400);
    expect(sportTotal([1400, 5000, 5000, 5000], 42)!.elo, 1555);
  });

  test('Итог требует четыре оценки, ограничен средним, вторым и слабейшим', () {
    expect(sportTotal([2000, null, 2000, 2000], 42), isNull);
    expect(sportTotal([2000, 2000, 2000], 42), isNull);
    final single = sportTotal([5000, 1800, 1800, 1800], 42)!;
    expect(single.elo, 1800);
    expect(single.limiter, contains('второй'));
    final weak = sportTotal([3500, 3500, 3500, 2000], 42)!;
    expect(weak.elo, 2222);
    expect(weak.limiter, contains(sportDirections[3]));
    expect(sportTotal([5000, 3500, 3150, 3150], 42)!.elo, 3500);
    expect(sportTotal([5000, 5000, 5000, 4999], 42)!.elo, 4999);
    expect(sportTotal([5200, 5100, 5100, 5200], 42)!.elo, 5100);
    expect(sportTotal([1850, 2000, 2000, 2000], 42)!.elo, 1962);
    expect(sportTotal([1850, 2150, 2000, 2000], 42)!.elo, 2000);
    expect(sportTotal([1999.9, 2000.1, 2000, 2000], 42)!.elo, 2000);
  });

  test('Коэффициент регулярности от 85% до 100% на 42 датах', () {
    for (final (coverage, expected) in [
      (0, 1700),
      (7, 1750),
      (12, 1785),
      (28, 1900),
      (41, 1992),
      (42, 2000),
      (43, 2000),
      (56, 2000),
    ]) {
      final total = sportTotal([2000, 2000, 2000, 2000], coverage)!;
      expect(total.elo, expected, reason: 'C=$coverage');
      expect(total.factor, sportFactor(coverage));
      expect(total.strength, 2000);
    }
  });
}
