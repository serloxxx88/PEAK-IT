import 'dart:math';

import 'elo_scale.dart';

const sportDirections = [
  'Жим',
  'Тяга верха',
  'Присед или выпад',
  'Тазобедренная тяга',
];

const _directionsV4 = [
  'Жим',
  'Тяга верха',
  'Квадрицепсы',
  'Задняя поверхность бедра и ягодицы',
];

List<String> sportDirectionsFor(int version) =>
    version == 4 ? _directionsV4 : sportDirections;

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

// For these five alternatives the third load is the actual 3,500 anchor.
// The final pair gives the 5,000 anchors for men and women, before scaling.
const _liftsV4 = <String, SportLift>{
  ...sportLifts,
  'legpress': ._(
    'legpress',
    2,
    (80, 262.08, 341.46),
    (40, 164.16, 223.56),
    peak: (477, 270),
    step: 5000,
  ),
  'hack': ._(
    'hack',
    2,
    (40, 174.72, 227.64),
    (20, 109.44, 149.04),
    peak: (318, 180),
    step: 5000,
  ),
  'bridge': ._(
    'bridge',
    3,
    (20, 149.345, 188.615),
    (10, 96.39, 125.46),
    peak: (259.25, 153),
    step: 5000,
  ),
  'legcurl': ._(
    'legcurl',
    3,
    (20, 70.28, 88.76),
    (10, 45.36, 59.04),
    peak: (122, 72),
    step: 2500,
  ),
  'atlas168': ._(
    'atlas168',
    3,
    (25, 87.85, 110.95),
    (12.5, 56.7, 73.8),
    peak: (152.5, 90),
    step: 2500,
  ),
};

Map<String, SportLift> sportLiftsFor(int version) =>
    version == 4 ? _liftsV4 : sportLifts;

class SportLift {
  final String id;
  final int direction;
  final bool bar;
  final (double, double, double) _male, _female;
  final (double, double)? _peak;
  final int? _step;

  const SportLift._(
    this.id,
    this.direction,
    this._male,
    this._female, {
    this.bar = false,
    this._peak,
    this._step,
  });

  int get step {
    if (_step != null) return _step;
    if (bar) return 5000;
    final exercise = eloExercises[id];
    return exercise != null && (exercise.body || exercise.cable) ? 2500 : 1000;
  }

  SportMarks marks(String group, int bodyGrams) {
    if (bodyGrams <= 0 || (group != 'M' && group != 'F')) {
      throw ArgumentError('Для оценки нужны группа и подтверждённая масса.');
    }
    final male = group == 'M';
    final (start, first, elite) = male ? _male : _female;
    final body = eloExercises[id]?.body ?? false;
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
        : max(bar ? 20.0 : tick, up(start * startScale));
    final amateur = max(scaled(first), initial + tick);
    final base = switch (id) {
      'bench' => male ? (130.2, 200) : (72.0, 110),
      'squat' => male ? (189.7, 265) : (124.2, 150),
      'deadlift' => male ? (221.9, 305) : (147.6, 180),
      _ when _peak != null => (elite, male ? _peak.$1 : _peak.$2),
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

  /// Credited load in grams, after applying the movement's equipment rules.
  double value(num load) {
    final [lo, a, b, peak] = grams;
    final v = _lift.bar ? load ~/ _lift.step * _lift.step : load;
    if (v < lo) return lo > 0 ? max(0.0, 200 * v / lo) : 0;
    if (v < a) return 200 + 1800 * (v - lo) / (a - lo);
    if (v < b) return 2000 + 1500 * (v - a) / (b - a);
    if (v < peak) return 3500 + 1500 * (v - b) / (peak - b);
    return 5000 + 1000 * (v - peak) / (peak + _bodyGrams);
  }

  int _minimum(bool floorBar) =>
      _lift.bar || (_lift.id == 'bridge' && floorBar) ? 20000 : 0;

  int next(num load, {bool floorBar = false}) {
    final step = _lift.step;
    return max(_minimum(floorBar), (load ~/ step + 1) * step);
  }

  /// Lightest standard load reaching [points], in grams. A bar on a floor
  /// bridge changes the available loads, never the underlying scoring curve.
  int target(num points, {bool floorBar = false}) {
    if (!points.isFinite || points < 0) throw ArgumentError.value(points);
    final [lo, a, b, peak] = grams;
    final raw = switch (points) {
      <= 200 => lo * points / 200,
      <= 2000 => lo + (points - 200) * (a - lo) / 1800,
      <= 3500 => a + (points - 2000) * (b - a) / 1500,
      <= 5000 => b + (points - 3500) * (peak - b) / 1500,
      _ => peak + (points - 5000) * (peak + _bodyGrams) / 1000,
    };
    final step = _lift.step;
    final minimum = max(_minimum(floorBar), _bodyGrams > 0 ? 0 : step);
    return max(minimum, (raw / step - 1e-8).ceil() * step);
  }
}

/// [coverage] counts distinct dates covered in the last 56 calendar days.
double sportFactor(int coverage) => 0.85 + 0.15 * coverage.clamp(0, 42) / 42;

class V4Rating {
  final int elo, base, unlocked, premium;
  final double premiumRaw, premiumCap;
  const V4Rating._(
    this.elo,
    this.base,
    this.unlocked,
    this.premium,
    this.premiumRaw,
    this.premiumCap,
  );
}

int _floor(double value) => (value + 1e-8).floor();

/// Use unrounded strength and the exact sum of 24 weekly scores.
V4Rating ratingV4(double strength, int q) {
  if (!strength.isFinite || strength < 0 || q < 0 || q > 10080) {
    throw ArgumentError('Некорректная сила или дисциплина');
  }
  final cap = min(strength / 20, 100.0);
  final opened = q >= 8064 ? strength : strength * (.70 + .30 * q / 8064);
  final bonus = cap * max(q - 8064, 0) / 2016;
  final elo = _floor(opened + bonus);
  // Only the displayed components are differences of cumulative floors.
  final base = _floor(.70 * strength);
  final whole = _floor(opened);
  return V4Rating._(elo, base, whole - base, elo - whole, bonus, cap);
}

class SportTotal {
  final double strength;
  final double? factor;
  final V4Rating? v4;
  final int elo;
  final String limiter;
  const SportTotal._(
    this.strength,
    this.factor,
    this.elo,
    this.limiter,
    this.v4,
  );
}

SportTotal? sportTotal(List<double?> values, int coverage, {int? q}) {
  if (values.length != sportDirections.length || values.contains(null)) {
    return null;
  }
  final (strength, limit) = _strength(
    values.cast<double>(),
    sportDirectionsFor(q == null ? 3 : 4),
  );
  if (q != null) {
    final result = ratingV4(strength, q);
    return SportTotal._(strength, null, result.elo, limit ?? _average, result);
  }
  final factor = sportFactor(coverage);
  final hint = factor < 1
      ? 'При полной регулярности с теми же весами будет ${_floor(strength)} ELO.'
      : _average;
  return SportTotal._(
    strength,
    factor,
    _floor(strength * factor),
    limit ?? hint,
    null,
  );
}

const _average = 'Силу определяет среднее четырёх оценок, до 5 000 за каждую.';

(double, String?) _strength(List<double> values, List<String> directions) {
  final ranked = values.toList()..sort();
  final weakest = ranked.first;
  final second = ranked[2];
  final mean = ranked.fold(0.0, (sum, p) => sum + min(p, 5000.0)) / 4;
  final strength =
      min(mean, min(second, weakest * 10 / 9)) + max(0.0, weakest - 5000);
  String names(double score) => [
    for (final (i, v) in values.indexed)
      if (v == score) '«${directions[i]}»',
  ].join(', ');
  String? limiter;
  if (weakest >= 5000 || (strength < mean && strength < second)) {
    limiter = 'Рост зависит от слабейших результатов — ${names(weakest)}.';
  } else if (strength < mean) {
    limiter = 'Рост ограничивает второй результат по силе — ${names(second)}.';
  }
  return (strength, limiter);
}
