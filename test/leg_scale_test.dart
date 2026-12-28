import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/elo_scale.dart';
import 'package:peakit/domain/sport_scale.dart';

const _goals = [200, 400, 600, 800, 1000, 1200, 1400, 1650, 2000, 3500, 5000];
const _ids = ['legpress', 'hack', 'bridge', 'legcurl', 'atlas168'];

void main() {
  final lifts = sportLiftsFor(4);

  test('01–02 · новые упражнения и названия только в 4.0', () {
    expect(eloExercises, hasLength(36));
    expect(sportLiftsFor(3), same(sportLifts));
    expect(sportLifts, hasLength(22));
    expect(
      lifts.keys.toSet().difference(sportLifts.keys.toSet()),
      _ids.toSet(),
    );
    expect(eloExercises.keys.where(_ids.contains), isEmpty);
    for (final lift in sportLifts.values) {
      expect(lifts[lift.id], same(lift));
    }
    expect(
      [
        for (var i = 0; i < 4; i++)
          lifts.values.where((e) => e.direction == i).length,
      ],
      [6, 9, 6, 6],
    );
    expect(sportDirectionsFor(3), same(sportDirections));
    expect(sportDirectionsFor(4), [
      'Жим',
      'Тяга верха',
      'Квадрицепсы',
      'Задняя поверхность бедра и ягодицы',
    ]);
    for (final i in [2, 3]) {
      final values = [3500.0, 3500.0, 3500.0, 3500.0]..[i] = 1000;
      final v3 = sportTotal(values, 42)!;
      final v4 = sportTotal(values, 0, q: 8064)!;
      expect(v3.strength, v4.strength);
      expect(v3.limiter, contains(sportDirections[i]));
      expect(v4.limiter, contains(sportDirectionsFor(4)[i]));
    }
  });

  test('03 · все промежуточные цели из таблиц М90 и Ж60', () {
    const rows = <(String, int), List<List<num>>>{
      ('M', 90000): [
        [90, 115, 140, 165, 190, 215, 240, 270, 310, 405, 520],
        [45, 65, 85, 100, 120, 140, 155, 180, 210, 270, 345],
        [25, 45, 60, 80, 95, 115, 130, 150, 180, 225, 285],
        [22.5, 30, 37.5, 45, 52.5, 57.5, 65, 75, 85, 105, 132.5],
        [27.5, 37.5, 45, 55, 62.5, 72.5, 80, 90, 105, 132.5, 165],
      ],
      ('F', 60000): [
        [40, 55, 70, 85, 100, 110, 125, 145, 165, 225, 270],
        [20, 30, 40, 50, 60, 70, 80, 95, 110, 150, 180],
        [10, 20, 30, 40, 50, 60, 70, 85, 100, 130, 155],
        [10, 15, 20, 22.5, 27.5, 32.5, 35, 42.5, 47.5, 60, 72.5],
        [12.5, 17.5, 22.5, 27.5, 32.5, 37.5, 42.5, 50, 57.5, 75, 90],
      ],
    };
    rows.forEach((profile, expected) {
      for (final (i, id) in _ids.indexed) {
        final marks = lifts[id]!.marks(profile.$1, profile.$2);
        expect(
          _goals.map(marks.target),
          expected[i].map((kg) => kg * 1000),
          reason: '$profile $id',
        );
        expect(marks.grams.map(marks.value), [200, 2000, 3500, 5000]);
      }
    });
  });

  test(
    '03–04 · шаги и достаточность целей от 30 до 200 кг с точностью массы до грамма',
    () {
      // Independently check rounding without pow(double): the lowest admissible
      // load t satisfies t³ × ref² >= base³ × mass². All units are grams.
      const exercises = [
        ('legpress', 80000, 40000, 180, 5000),
        ('hack', 40000, 20000, 120, 5000),
        ('bridge', 20000, 10000, 85, 5000),
        ('legcurl', 20000, 10000, 40, 2500),
        ('atlas168', 25000, 12500, 50, 2500),
      ];
      for (final sex in ['M', 'F']) {
        final male = sex == 'M';
        final squat = male ? [145600, 189700, 265000] : [91200, 124200, 150000];
        final deadlift = male
            ? [175700, 221900, 305000]
            : [113400, 147600, 180000];
        final refs = male
            ? [80000, 70000, 70000, 80000]
            : [60000, 60000, 60000, 60000];
        for (final (id, m, f, percent, step) in exercises) {
          final lift = lifts[id]!;
          expect(lift.step, step);
          final base = [
            male ? m : f,
            for (final n in (lift.direction == 2 ? squat : deadlift))
              n * percent ~/ 100,
          ];
          for (final mass in [
            for (var g = 30000; g <= 200000; g += 100) g,
            69999,
            70001,
            89875,
          ]) {
            final marks = lift.marks(sex, mass);
            var previous = 0;
            for (final (i, t) in marks.grams.indexed) {
              final required =
                  BigInt.from(base[i]).pow(3) * BigInt.from(mass).pow(2);
              bool enough(int g) =>
                  BigInt.from(g).pow(3) * BigInt.from(refs[i]).pow(2) >=
                  required;
              if (t % step != 0 ||
                  t <= previous ||
                  !enough(t) ||
                  (t - step > previous && enough(t - step))) {
                fail('$sex, $mass г, $id, ориентир $i: $t г');
              }
              previous = t;
            }
            for (final bar in [false, if (id == 'bridge') true]) {
              final min = bar ? 20000 : step;
              for (final p in _goals) {
                final g = marks.target(p, floorBar: bar);
                if (g % step != 0 ||
                    g < min ||
                    marks.value(g) < p - 1e-8 ||
                    (g > min && marks.value(g - step) >= p - 1e-8)) {
                  fail('$sex, $mass г, $id, гриф $bar, $p баллов: $g г');
                }
              }
            }
          }
        }
      }
      expect(lifts['bridge']!.marks('M', 70000).grams[1], 150000);
    },
  );

  test('07–10 · действительная нагрузка, шаг и минимум грифа', () {
    final bridge = lifts['bridge']!.marks('F', 60000);
    expect(bridge.value(10000), 200);
    expect(bridge.value(17500), 350);
    expect(bridge.value(20000), 400);
    expect(bridge.target(200), 10000);
    expect(bridge.target(200, floorBar: true), 20000);
    expect(bridge.next(10000), 15000);
    expect(bridge.next(10000, floorBar: true), 20000);
    final press = lifts['legpress']!.marks('M', 90000);
    expect(press.target(0), 5000);
    expect(() => press.target(-1), throwsArgumentError);
    expect(() => press.target(double.nan), throwsArgumentError);
    expect(press.value(305000), closeTo(1959.09090909, 1e-8));
    expect(press.value(307500), closeTo(1979.54545455, 1e-8));
    expect(press.next(307500), 310000);
    expect(lifts['legcurl']!.marks('M', 90000).value(100000), 3125);
    expect(
      lifts['atlas168']!.marks('M', 90000).value(100000),
      closeTo(1883.87096774, 1e-8),
    );
  });

  test('05, 07 · полные примеры М90 и дробные баллы до округления ELO', () {
    double points(String id, int g) => lifts[id]!.marks('M', 90000).value(g);
    List<int> results(List<double> values) => [
      for (final q in [0, 8064, 10080]) sportTotal(values, 0, q: q)!.elo,
    ];
    for (final front in [points('legpress', 310000), points('hack', 210000)]) {
      for (final back in [
        points('bridge', 180000),
        points('legcurl', 85000),
        points('atlas168', 105000),
      ]) {
        expect(results([2000, 2000, front, back]), [1400, 2000, 2100]);
      }
    }
    expect(results([2000, 2000, 2000, points('atlas168', 100000)]), [
      1379,
      1970,
      2069,
    ]);
    expect(
      results([
        points('bench', 97500),
        points('barrow', 85000),
        points('legpress', 240000),
        points('legcurl', 65000),
      ]),
      [988, 1412, 1483],
    );
  });

  test('16 · рост после последней отметки и ограничение слабейшим', () {
    for (final id in _ids) {
      final marks = lifts[id]!.marks('M', 90000);
      final peak = marks.grams.last;
      expect(marks.value(peak), 5000);
      expect(marks.value(peak * 11 ~/ 10), 5100);
      final target = marks.target(5100);
      expect(marks.value(target), greaterThanOrEqualTo(5100));
      expect(marks.value(target - lifts[id]!.step), lessThan(5100));
    }
    expect(sportTotal([5100, 5100, 5100, 5000], 0, q: 8064)!.strength, 5000);
  });
}
