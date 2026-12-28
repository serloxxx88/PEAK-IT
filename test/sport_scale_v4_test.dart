import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/progress.dart';
import 'package:peakit/domain/sport_scale.dart';

void main() {
  test('F01 · таблица ELO и целые слагаемые во всех точках', () {
    for (final (q, expected) in [
      (0, [980, 1400, 2450, 3500]),
      (2016, [1085, 1550, 2712, 3875]),
      (4032, [1190, 1700, 2975, 4250]),
      (6048, [1295, 1850, 3237, 4625]),
      (8064, [1400, 2000, 3500, 5000]),
      (9072, [1435, 2050, 3550, 5050]),
      (10080, [1470, 2100, 3600, 5100]),
    ]) {
      for (final (i, strength) in [1400.0, 2000.0, 3500.0, 5000.0].indexed) {
        final score = ratingV4(strength, q);
        expect(score.elo, expected[i], reason: 'S=$strength Q=$q');
        expect(score.base + score.unlocked + score.premium, score.elo);
        expect(score.premiumCap, min(strength / 20, 100));
      }
    }
    final example = ratingV4(2000, 9072);
    expect((example.base, example.unlocked, example.premium), (1400, 600, 50));
  });

  test('F01 · пороги полной дисциплины и дробная сила', () {
    for (final (s, target) in [
      (1334.0, 1400),
      (1572.0, 1650),
      (1905.0, 2000),
      (3400.0, 3500),
      (4900.0, 5000),
    ]) {
      expect(ratingV4(s - 1, 10080).elo, target - 1);
      expect(ratingV4(s, 10080).elo, target);
    }
    expect(ratingV4(1904.75, 10080).elo, 1999);
    expect(ratingV4(1904.8, 10080).elo, 2000);
    expect(level(ratingV4(1905, 10080).elo), 10);
  });

  test('F02 · порог 80% отделён от округления премии', () {
    for (final q in [8063, 8064, 8065]) {
      final result = ratingV4(2000, q);
      expect(result.elo, q < 8064 ? 1999 : 2000);
      expect(result.premiumRaw > 0, q > 8064);
      expect(result.premium, 0);
    }
  });

  test('F03 · монотонность, пределы и однократное округление', () {
    for (final s in [0.0, 1.99, 1400.0, 1904.8, 2000.0, 5000.0, 5111.9]) {
      final low = (s * .7 + 1e-8).floor();
      final high = (s + min(s / 20, 100) + 1e-8).floor();
      var previous = low;
      for (var q = 0; q <= 10080; q++) {
        final value = ratingV4(s, q);
        if (value.elo < previous ||
            value.elo > high ||
            value.base + value.unlocked + value.premium != value.elo) {
          fail('S=$s Q=$q: ${value.elo} за пределами [$previous, $high]');
        }
        previous = value.elo;
      }
    }
    for (final q in [0, 8063, 8064, 8065, 9072, 10080]) {
      var previous = 0;
      for (var s = 0.0; s <= 6000; s += .25) {
        final e = ratingV4(s, q).elo;
        if (e < previous) fail('S=$s Q=$q: $e меньше $previous');
        previous = e;
      }
    }
  });

  test('F04 · ошибки входа, отсутствие оценки и ноль', () {
    for (final s in [-1.0, double.nan, double.infinity]) {
      expect(() => ratingV4(s, 0), throwsArgumentError);
    }
    for (final q in [-1, 10081]) {
      expect(() => ratingV4(2000, q), throwsArgumentError);
    }
    expect(sportTotal([2000, null, null, null], 42, q: 10080), isNull);
    expect(sportTotal([0, 0, 0, 0], 42, q: 0)!.elo, 0);
  });

  test('Сила не меняется между версиями, примеры М90, М70 и Ж60', () {
    for (final (group, mass, loads, strength) in [
      ('M', 90, [97500, 85000, 135000, 165000], 1400),
      ('M', 70, [100000, 95000, 150000, 180000], 2000),
      ('F', 60, [55000, 50000, 95000, 115000], 2000),
    ]) {
      final points = [
        for (final (i, id) in ['bench', 'barrow', 'squat', 'deadlift'].indexed)
          sportLifts[id]!.marks(group, mass * 1000).value(loads[i]),
      ];
      final v3 = sportTotal(points, 0)!;
      expect(v3.strength, strength);
      expect(v3.v4, isNull);
      for (final (q, elo, rank)
          in (mass == 90
              ? [(0, 980, 5), (8064, 1400, 8), (10080, 1470, 8)]
              : [(9072, 2050, 10), (10080, 2100, 10)])) {
        final v4 = sportTotal(points, 0, q: q)!;
        expect((v4.strength, v4.elo, level(v4.elo)), (v3.strength, elo, rank));
        expect(v4.limiter, isNot(contains('регулярности')));
        expect(v4.v4!.elo, v4.elo);
      }
    }
    expect(sportTotal([1800, 1800, 1800, 5000], 42, q: 10080)!.elo, 1890);
    expect(sportTotal([5100, 5100, 5100, 5100], 42, q: 10080)!.elo, 5200);
  });
}
