import 'dart:math';

import 'journal.dart';

enum _Gear { bar, ez, pair, single, body, cable }

// Equipment for recording and validating sets. Accessory movements have
// personal medal thresholds only, never points or a strength direction.
const eloExercises = <String, EloExercise>{
  'bench': ._('bench', .bar),
  'incline': ._('incline', .bar),
  'dbpress': ._('dbpress', .pair),
  'dbincline': ._('dbincline', .pair),
  'dip': ._('dip', .body),
  'shoulder': ._('shoulder', .pair),
  'laterals': ._('laterals', .pair, medals: ((4.8, 21), (2.4, 12))),
  'french': ._('french', .bar, medals: ((16, 45), (8, 25))),
  'cross': ._('cross', .cable, perSide: true, medals: ((5, 40), (2.5, 22.5))),
  'atlas054': ._(
    'atlas054',
    .cable,
    perSide: true,
    medals: ((2.5, 20), (1.5, 12.5)),
  ),
  'atlas098': ._('atlas098', .cable, medals: ((10, 55), (5, 30))),
  'rope': ._('rope', .cable, medals: ((7.5, 45), (2.5, 25))),
  'atlas102': ._('atlas102', .cable, medals: ((5, 42.5), (2.5, 22.5))),
  'barrow': ._('barrow', .bar),
  'dbrow': ._('dbrow', .single, perSide: true),
  'atlas033': ._('atlas033', .pair),
  'pull': ._('pull', .body),
  'chin': ._('chin', .body),
  'atlas070': ._('atlas070', .ez, medals: ((20, 57.5), (8, 30))),
  'atlas072': ._('atlas072', .pair, medals: ((8, 28), (3.2, 16))),
  'dbcurl': ._('dbcurl', .pair, medals: ((6.4, 25), (3.2, 14))),
  'hammer': ._('hammer', .pair, medals: ((8, 31), (4, 15.5))),
  'latWide': ._('latWide', .cable),
  'atlas021': ._('atlas021', .cable),
  'atlas023': ._('atlas023', .cable),
  'rowV': ._('rowV', .cable),
  'pullover': ._('pullover', .cable, medals: ((7.5, 52.5), (5, 30))),
  'face': ._('face', .cable, medals: ((7.5, 47.5), (5, 32.5))),
  'cablecurl': ._('cablecurl', .cable, medals: ((7.5, 50), (2.5, 25))),
  'squat': ._('squat', .bar),
  'deadlift': ._('deadlift', .bar),
  'rdl': ._('rdl', .bar),
  'atlas164': ._('atlas164', .pair),
  'dbLungeForward': ._('dbLungeForward', .pair, perSide: true),
  'split': ._('split', .pair, perSide: true),
  'atlas159': ._('atlas159', .bar, perSide: true),
};

class EloExercise {
  const EloExercise._(
    this.id,
    this._gear, {
    this.perSide = false,
    this._medals,
  });

  final String id;
  final _Gear _gear;
  final bool perSide;
  final ((double, double), (double, double))? _medals;

  bool get accessory => _medals != null;
  bool get pair => _gear == .pair;
  bool get cable => _gear == .cable;
  bool get body => _gear == .body;
  int? divisor(Entry set) => cable ? set.cable.divisor : (pair ? 2 : 1);

  int? medalFor(Move move, String group, int bodyGrams) {
    var best = 0;
    for (final set in move.work) {
      if (set.assisted ||
          set.reps < 1 ||
          set.seconds != 0 ||
          set.g <= 0 ||
          (perSide && !set.bothSides)) {
        continue;
      }
      final scale = divisor(set);
      if (scale != null) best = max(best, set.g ~/ scale);
    }
    if (best == 0) return null;
    return medalWeights(group, bodyGrams).where((g) => g <= best).lastOrNull;
  }

  /// Personal medal loads in grams per dumbbell, per handle or per bar.
  List<int> medalWeights(String group, int bodyGrams) {
    if (_medals == null || bodyGrams <= 0 || (group != 'M' && group != 'F')) {
      return const [];
    }
    final (start, anchor) = group == 'M' ? _medals.$1 : _medals.$2;
    final k = pow(
      bodyGrams / 1000 / (group == 'M' ? 80 : 60),
      2 / 3,
    ).toDouble();
    final ceiling = cable ? anchor : anchor * (200 / 112.5);
    final bar = switch (_gear) {
      .bar => 20,
      .ez => 10,
      _ => 0,
    };
    // Both bars are multiples of 5 kg. Round up once, after mass scaling.
    int tenths(double kg) => bar == 0
        ? (kg * 10 - 1e-8).ceil()
        : max(bar * 10, (kg / 5 - 1e-9).ceil() * 50);
    final lo = tenths(start * k);
    final hi = tenths(ceiling * k);
    if (hi <= lo) return const [];
    return [for (final weight in _weights(lo, hi, bar > 0)) weight * 100];
  }
}

String eloWeight(EloExercise rule, int grams, {String Function(int)? format}) {
  final weight = format?.call(grams) ?? '${mass(grams, false)} кг';
  if (rule.body) return grams == 0 ? 'Свой вес' : '+$weight';
  if (rule.pair) return 'по $weight';
  if (rule.cable) return '$weight на рукояти';
  return weight;
}

final _minFirstGap = log(1 + (exp(2) - 1) / 180) / 2;

// Endpoints and grids are in tenths of a kg. Interpolate the reference curve
// as a rational number so exact halfway cases always round up.
List<int> _weights(int lo, int hi, bool bar) {
  const profile = [0, 1, 2, 4, 6, 8, 10, 12, 14, 17, 21, 26, 32];
  final span = hi - lo;
  final count = bar ? min(12, span ~/ 100 + 1) : 12;
  for (final unit in bar ? const [50] : const [25, 10, 5, 1]) {
    if (!bar && span < 24 * unit) continue;
    final gaps = <int>[];
    var previous = lo;
    for (var i = 1; i < count; i++) {
      final index = 12 * i ~/ count, fraction = 12 * i % count;
      final position =
          profile[index] * (count - fraction) + profile[index + 1] * fraction;
      final numerator = lo * count * 32 + span * position;
      final denominator = count * 32 * unit;
      final next = (numerator + denominator ~/ 2) ~/ denominator * unit;
      if (next > previous) gaps.add(next - previous);
      previous = next;
    }
    if (previous < hi) gaps.add(hi - previous);
    gaps.sort();
    var value = lo;
    final weights = [lo, for (final gap in gaps) value += gap];
    if (bar) return weights;
    if (weights.length != 13 || gaps.first < span * _minFirstGap) continue;
    if (weights.skip(1).take(11).every((v) => v % unit == 0)) return weights;
  }
  return const [];
}
