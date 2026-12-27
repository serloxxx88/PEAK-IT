import 'dart:math';

enum _Gear { bar, ez, pair, single, body, cable }

const _push = 'Жимы', _pull = 'Тяги верха', _legs = 'Ноги и таз';

const accessoryDiscount = 30;
const _prices = [40, 50, 60, 72, 85, 100, 130, 165, 200, 235, 280, 335, 400];

// Original (start, ceiling) anchors in kg for M80 and F60 from ELO_LAB.
// The rounded endpoints in ELO_RATING_V2 are valid only at those masses.
const eloExercises = <String, EloExercise>{
  'bench': ._('bench', _push, .bar, (40, 112.5), (20, 52.5)),
  'incline': ._('incline', _push, .bar, (32, 110), (16, 50)),
  'dbpress': ._('dbpress', _push, .pair, (12.8, 52), (6.4, 24)),
  'dbincline': ._('dbincline', _push, .pair, (11.2, 50), (4.8, 25)),
  'dip': ._('dip', _push, .body, (80, 170), (60, 105)),
  'shoulder': ._('shoulder', _push, .pair, (9.6, 40), (4.8, 19)),
  'laterals': ._(
    'laterals',
    _push,
    .pair,
    (4.8, 21),
    (2.4, 12),
    accessory: true,
  ),
  'french': ._('french', _push, .bar, (16, 45), (8, 25), accessory: true),
  'cross': ._(
    'cross',
    _push,
    .cable,
    (5, 40),
    (2.5, 22.5),
    accessory: true,
    perSide: true,
  ),
  'atlas054': ._(
    'atlas054',
    _push,
    .cable,
    (2.5, 20),
    (1.5, 12.5),
    accessory: true,
    perSide: true,
  ),
  'atlas098': ._('atlas098', _push, .cable, (10, 55), (5, 30), accessory: true),
  'rope': ._('rope', _push, .cable, (7.5, 45), (2.5, 25), accessory: true),
  'atlas102': ._(
    'atlas102',
    _push,
    .cable,
    (5, 42.5),
    (2.5, 22.5),
    accessory: true,
  ),
  'barrow': ._('barrow', _pull, .bar, (32, 112.5), (16, 55)),
  'dbrow': ._('dbrow', _pull, .single, (12.8, 56), (6.4, 27), perSide: true),
  'atlas033': ._('atlas033', _pull, .pair, (9.6, 42), (4.8, 21)),
  'pull': ._('pull', _pull, .body, (80, 150), (60, 95)),
  'chin': ._('chin', _pull, .body, (80, 155), (60, 100)),
  'atlas070': ._('atlas070', _pull, .ez, (20, 57.5), (8, 30), accessory: true),
  'atlas072': ._('atlas072', _pull, .pair, (8, 28), (3.2, 16), accessory: true),
  'dbcurl': ._('dbcurl', _pull, .pair, (6.4, 25), (3.2, 14), accessory: true),
  'hammer': ._('hammer', _pull, .pair, (8, 31), (4, 15.5), accessory: true),
  'latWide': ._('latWide', _pull, .cable, (30, 130), (15, 75)),
  'atlas021': ._('atlas021', _pull, .cable, (30, 130), (15, 75)),
  'atlas023': ._('atlas023', _pull, .cable, (30, 130), (15, 75)),
  'rowV': ._('rowV', _pull, .cable, (30, 140), (15, 80)),
  'pullover': ._(
    'pullover',
    _pull,
    .cable,
    (7.5, 52.5),
    (5, 30),
    accessory: true,
  ),
  'face': ._('face', _pull, .cable, (7.5, 47.5), (5, 32.5), accessory: true),
  'cablecurl': ._(
    'cablecurl',
    _pull,
    .cable,
    (7.5, 50),
    (2.5, 25),
    accessory: true,
  ),
  'squat': ._('squat', _legs, .bar, (48, 140), (24, 85)),
  'deadlift': ._('deadlift', _legs, .bar, (64, 177.5), (32, 102.5)),
  'rdl': ._('rdl', _legs, .bar, (40, 160), (24, 85)),
  'atlas164': ._('atlas164', _legs, .pair, (11.2, 52), (6.4, 28)),
  'dbLungeForward': ._(
    'dbLungeForward',
    _legs,
    .pair,
    (6.4, 34),
    (3.2, 22),
    perSide: true,
  ),
  'split': ._('split', _legs, .pair, (6.4, 36), (3.2, 24), perSide: true),
  'atlas159': ._('atlas159', _legs, .bar, (24, 85), (12, 55), perSide: true),
};

class EloExercise {
  const EloExercise._(
    this.id,
    this.direction,
    this._gear,
    this._male,
    this._female, {
    this.accessory = false,
    this.perSide = false,
  });

  final String id, direction;
  final bool accessory, perSide;
  final _Gear _gear;
  final (double, double) _male, _female;

  int get maxPoints => _price(_prices.last);

  int _price(int price) =>
      accessory ? (price * (100 - accessoryDiscount) / 100).round() : price;

  bool get pair => _gear == .pair;
  bool get cable => _gear == .cable;
  bool get body => _gear == .body;
  int get _barKg => switch (_gear) {
    .bar => 20,
    .ez => 10,
    _ => 0,
  };

  /// Plate weights in grams on one side, or null if the load cannot be built.
  List<int>? plates(int grams) {
    if (_barKg == 0 || grams < _barKg * 1000 || grams % 5000 != 0) return null;
    var left = (grams - _barKg * 1000) ~/ 2;
    final result = <int>[];
    for (final plate in const [20000, 15000, 10000, 5000, 2500]) {
      while (left >= plate) {
        left -= plate;
        result.add(plate);
      }
    }
    return result;
  }

  /// Input and output loads use grams per dumbbell, per handle or added to body.
  EloStep? reached(String group, int bodyGrams, int grams) =>
      steps(group, bodyGrams).where((step) => step.grams <= grams).lastOrNull;

  List<EloStep> steps(String group, int bodyGrams) {
    if (bodyGrams <= 0 || (group != 'M' && group != 'F')) return const [];
    final (start, anchor) = group == 'M' ? _male : _female;
    final mass = bodyGrams / 1000;
    final k = pow(mass / (group == 'M' ? 80 : 60), 2 / 3).toDouble();
    final ceiling = switch (_gear) {
      .cable => anchor,
      .body => start + (anchor - start) * (200 / 142.5),
      _ => anchor * (200 / 112.5),
    };
    final bar = _barKg;
    // Both bars are multiples of 5 kg. Round up once, after mass scaling.
    int tenths(double kg) => bar == 0
        ? (kg * 10 - 1e-8).ceil()
        : max(bar * 10, (kg / 5 - 1e-9).ceil() * 50);
    final lo = body ? 0 : tenths(start * k);
    final hi = tenths(ceiling * k - (body ? mass : 0));
    if (hi <= lo) return const [];
    final marks = _weights(lo, hi, bar > 0);
    return [
      for (final (i, weight) in marks.indexed)
        EloStep._(weight * 100, _price(_stepPrice(i, marks.length))),
    ];
  }
}

class EloStep {
  const EloStep._(this.grams, this.points);
  final int grams, points;
}

// A short barbell scale skips positions on the same curve, keeping both ends.
int _stepPrice(int index, int length) {
  final position = index * (_prices.length - 1) / (length - 1);
  final left = _prices[position.floor()];
  final right = _prices[position.ceil()];
  return (left + (right - left) * (position - position.floor())).round();
}

// Preserve the original minimum spacing of the weight grid independently
// of the points now awarded at each step.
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
