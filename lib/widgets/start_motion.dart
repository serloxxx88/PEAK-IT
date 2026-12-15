import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';

/// Assets shared by the success scene and its painter. Load before committing
/// registration so a missing resource can be retried on the form.
class StartArt {
  StartArt(this.motion, this.peak, this.wordmark);
  final StartMotion motion;
  final ui.Image peak, wordmark;
  static StartArt? _cached;
  static Future<StartArt> load() async {
    if (_cached case final art?) return art;
    Future<ui.Image> image(String name) async {
      final data = await rootBundle.load('design/assets/auth/$name.png');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    }

    final motion = StartMotion(
      jsonDecode(await rootBundle.loadString('design/assets/auth/motion.json')),
    );
    final images = await Future.wait([image('peak'), image('wordmark')]);
    return _cached = StartArt(motion, images[0], images[1]);
  }
}

double smooth(double t) => t * t * (3 - 2 * t);
double ease(num a, num b, num t) => smooth(((t - a) / (b - a)).clamp(0.0, 1.0));

/// Monotone cubic interpolation, with zero tangent at extrema and endpoints.
class MotionCurve {
  MotionCurve(List nodes)
    : x = [for (final p in nodes) (p[0] as num).toDouble()],
      y = [for (final p in nodes) (p[1] as num).toDouble()] {
    double slope(int i) => (y[i + 1] - y[i]) / (x[i + 1] - x[i]);
    for (var i = 1; i < x.length - 1; i++) {
      final a = slope(i - 1), b = slope(i);
      d.add(a * b > 0 ? 2 * a * b / (a + b) : 0);
    }
    d.add(0);
  }
  final List<double> x, y;
  final d = <double>[0];
  double at(double t) {
    if (t <= x.first) return y.first;
    if (t >= x.last) return y.last;
    var i = 0;
    while (x[i + 1] < t) {
      i++;
    }
    final h = x[i + 1] - x[i], u = (t - x[i]) / h;
    return y[i] +
        (y[i + 1] - y[i]) * smooth(u) +
        h * u * (1 - u) * ((1 - u) * d[i] - u * d[i + 1]);
  }
}

class Impact {
  Impact(Map e, int i)
    : start = e['start'],
      peak = e['peak'],
      end = e['end'],
      strength = e['strength'],
      click = e['kind'] == 'CLICK',
      button = (e['buttonDp'] as num).toDouble(),
      logo = (e['logoDp'] as num).toDouble(),
      direction = ui.Offset.fromDirection(const [-.32, 2.77, .57, 3.56][i % 4]);
  final int start, peak, end, strength;
  final bool click;
  final double button, logo;
  final ui.Offset direction;

  // Keep the original motion and lighting. Only the motor reaches full
  // strength at confirmation, stays there through the crest and clicks at 100%.
  int get motorStrength => strength == 0 ? 0 : math.min(100, strength + 20);
  int get motorEnd => motorStrength == 100 ? math.max(end, peak + 30) : end;
}

typedef Shake = ({ui.Offset button, ui.Offset logo, double strength});
const still = (button: ui.Offset.zero, logo: ui.Offset.zero, strength: 0.0);

class StartMotion {
  StartMotion(Map data)
    : hold = data['hold'],
      logoPulse = data['logoPulse'],
      collapse = data['collapse'],
      point = data['point'],
      end = data['end'],
      radius = MotionCurve(data['radius']),
      buttonScale = MotionCurve(data['buttonScale']),
      brandScale = MotionCurve(data['brandScale']),
      brandY = MotionCurve(data['brandY']),
      events = [
        for (final (i, e) in (data['events'] as List).indexed) Impact(e, i),
      ];
  final int hold, logoPulse, collapse, point, end;
  final MotionCurve radius, buttonScale, brandScale, brandY;
  final List<Impact> events;
  Shake shake(double ms) {
    for (var i = events.length - 1; i >= 0; i--) {
      final e = events[i], delta = ms - e.peak;
      if (delta < -8) continue;
      final decay = delta < 0 ? smooth((delta + 8) / 8) : math.exp(-delta / 42);
      final v =
          e.direction *
          (decay * math.cos(2 * math.pi * math.max(0, delta) / 69));
      return (
        button: v * e.button,
        logo: ms < logoPulse ? ui.Offset.zero : v * e.logo,
        strength: decay * e.strength / 100,
      );
    }
    return still;
  }

  /// Partition by peak, including the 3300 ms attack in the confirmed part only.
  Map<String, Object> section(int session, int phase, int elapsed) {
    final boundaries = [0, hold, collapse, end];
    final from = boundaries[phase], to = boundaries[phase + 1];
    return {
      'session': session,
      'phase': phase,
      'elapsed': elapsed,
      'duration': to - from,
      'events': [
        for (final e in events)
          if (e.peak >= from &&
              e.peak < to &&
              (e.peak - from >= elapsed ||
                  (e.peak == from && e.end - from > elapsed)) &&
              e.strength > 0)
            {
              'start': math.max(0, e.start - from),
              'peak': e.peak - from,
              'end': e.motorEnd - from,
              'strength': e.motorStrength,
              'click': e.click,
            },
      ],
    };
  }
}
