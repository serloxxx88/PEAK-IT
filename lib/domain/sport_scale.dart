import 'dart:math';

import 'elo_scale.dart';

const sportDirections = [
  'Жим',
  'Тяга верха',
  'Присед или выпад',
  'Тазобедренная тяга',
];

// ELO_STRENGTH_PILOT, 27.12.2026. Each tuple holds the start, 2,000
// and reference elite loads in kg for one sex, before mass scaling.
const sportLifts = <String, SportLift>{
  'bench': ._('bench', 0, (40, 98.7, 140.7), (20, 51.6, 79.8), bar: true),
  'incline': ._('incline', 0, (32, 87.6, 119), (16, 46.158, 76), bar: true),
  'dbpress': ._('dbpress', 0, (12.8, 42.8, 62), (6.4, 22.789, 38)),
  'dbincline': ._('dbincline', 0, (11.2, 40.6, 56), (4.8, 21.947, 35)),
  'dip': ._('dip', 0, (80, 62.2, 101), (60, 25.421, 58)),
  'shoulder': ._('shoulder', 0, (9.6, 33, 48), (4.8, 17.105, 27)),
  'barrow': ._('barrow', 1, (32, 91.4, 127), (16, 49.737, 78), bar: true),
  'dbrow': ._('dbrow', 1, (12.8, 47, 69), (6.4, 24.368, 38)),
  'atlas033': ._('atlas033', 1, (9.6, 41, 64), (4.8, 24.211, 40)),
  'pull': ._('pull', 1, (80, 42.4, 71), (60, 14.895, 38)),
  'chin': ._('chin', 1, (80, 42.8, 70), (60, 14.632, 33)),
  'latWide': ._('latWide', 1, (30, 90.2, 123), (15, 51.895, 76)),
  'atlas021': ._('atlas021', 1, (30, 97.2, 130), (15, 57.316, 82)),
  'atlas023': ._('atlas023', 1, (30, 99, 135), (15, 56.737, 83)),
  'rowV': ._('rowV', 1, (30, 92.4, 128), (15, 52.158, 79)),
  'squat': ._('squat', 2, (48, 145.6, 203.7), (24, 91.2, 134.4), bar: true),
  'deadlift': ._(
    'deadlift',
    3,
    (64, 175.7, 236.6),
    (32, 113.4, 159),
    bar: true,
  ),
  'rdl': ._('rdl', 3, (40, 131, 184), (24, 76.684, 116), bar: true),
  'atlas164': ._('atlas164', 3, (11.2, 48.6, 72), (6.4, 32.053, 52)),
  'dbLungeForward': ._('dbLungeForward', 2, (6.4, 35.4, 57), (3.2, 22.211, 39)),
  'split': ._('split', 2, (6.4, 37.4, 57), (3.2, 24.211, 41)),
  'atlas159': ._('atlas159', 2, (24, 90.6, 138), (12, 57.421, 92), bar: true),
};

class SportLift {
  final String id;
  final int direction;
  final bool bar;
  final (double, double, double) _male, _female;

  const SportLift._(
    this.id,
    this.direction,
    this._male,
    this._female, {
    this.bar = false,
  });

  int get step {
    if (bar) return 5000;
    final exercise = eloExercises[id]!;
    return exercise.body || exercise.cable ? 2500 : 1000;
  }

  SportMarks marks(String group, int bodyGrams) {
    if (bodyGrams <= 0 || (group != 'M' && group != 'F')) {
      throw ArgumentError('Для оценки нужны группа и подтверждённая масса.');
    }
    final male = group == 'M';
    final (start, first, elite) = male ? _male : _female;
    final body = eloExercises[id]!.body;
    final mass = bodyGrams / 1000;
    final ref = male ? 70 : 60;
    final scale = pow(mass / ref, 2 / 3);
    final startScale = pow(mass / (male ? 80 : 60), 2 / 3);
    final tick = step / 1000;
    double up(num kg) => (kg / tick - 1e-8).ceil() * tick;
    double scaled(double kg) =>
        up(body ? (ref + kg) * scale - mass : kg * scale);
    // Negative internal bodyweight anchors keep interpolation continuous
    // when an unweighted rep is already close to the next mark.
    final initial = body
        ? min(0.0, scaled(0))
        : max(bar ? 20.0 : 0.0, up(start * startScale));
    final amateur = max(scaled(first), initial + tick);
    final base = switch (id) {
      'bench' => male ? (130.2, 200) : (72.0, 110),
      'squat' => male ? (189.7, 265) : (124.2, 150),
      'deadlift' => male ? (221.9, 305) : (147.6, 180),
      _ => null,
    };
    final pro = max(
      scaled(base?.$1 ?? first + .75 * (elite - first)),
      amateur + tick,
    );
    // The pilot rounds the reference load before the 125% multiplier
    // for bodyweight movements, and the scaled load for other substitutes.
    final peak = base != null
        ? up(base.$2 * startScale)
        : body
        ? scaled(up(elite) * 1.25)
        : up(scaled(elite) * 1.25);
    return SportMarks._(
      this,
      body ? bodyGrams : 0,
      List.unmodifiable([
        for (final kg in [initial, amateur, pro, max(peak, pro + tick)])
          (kg * 1000).round(),
      ]),
    );
  }
}

class SportMarks {
  final SportLift _lift;
  final int _bodyGrams;

  /// Reference loads at 200, 2,000, 3,500 and 5,000. Display bodyweight
  /// anchors below zero as zero without changing the scoring curve.
  final List<int> grams;
  const SportMarks._(this._lift, this._bodyGrams, this.grams);

  /// Grams per dumbbell, at the handle or added to body mass.
  double value(num load) {
    final [lo, a, b, peak] = grams;
    final v = _lift.bar ? load ~/ _lift.step * _lift.step : load;
    if (v < lo) return lo > 0 ? max(0.0, 200 * v / lo) : 0;
    if (v < a) return 200 + 1800 * (v - lo) / (a - lo);
    if (v < b) return 2000 + 1500 * (v - a) / (b - a);
    if (v < peak) return 3500 + 1500 * (v - b) / (peak - b);
    return 5000 + 1000 * (v - peak) / (peak + _bodyGrams);
  }

  int next(num load) {
    final step = _lift.step;
    return max(_lift.bar ? 20000 : 0, (load ~/ step + 1) * step);
  }
}

/// [coverage] counts distinct dates covered in the last 56 calendar days.
double sportFactor(int coverage) => 0.85 + 0.15 * coverage.clamp(0, 42) / 42;

class SportTotal {
  final double strength, factor;
  final int elo;
  final String limiter;
  const SportTotal._(this.strength, this.factor, this.elo, this.limiter);
}

SportTotal? sportTotal(List<double?> values, int coverage) {
  if (values.length != sportDirections.length || values.contains(null)) {
    return null;
  }
  final ranked = values.cast<double>().toList()..sort();
  final weakest = ranked.first;
  final second = ranked[2];
  final mean = ranked.fold(0.0, (sum, p) => sum + min(p, 5000.0)) / 4;
  final strength =
      min(mean, min(second, weakest * 10 / 9)) + max(0.0, weakest - 5000);
  final factor = sportFactor(coverage);
  final elo = (strength * factor + 1e-8).floor();
  String names(double score) => [
    for (final (i, v) in values.indexed)
      if (v == score) '«${sportDirections[i]}»',
  ].join(', ');
  final String limiter;
  if (weakest >= 5000 || (strength < mean && strength < second)) {
    limiter = 'Рост зависит от слабейших результатов — ${names(weakest)}.';
  } else if (strength < mean) {
    limiter = 'Рост ограничивает второй результат по силе — ${names(second)}.';
  } else if (factor < 1) {
    limiter =
        'При полной регулярности с теми же весами будет ${(strength + 1e-8).floor()} ELO.';
  } else {
    limiter = 'Силу определяет среднее четырёх оценок, до 5 000 за каждую.';
  }
  return SportTotal._(strength, factor, elo, limiter);
}
