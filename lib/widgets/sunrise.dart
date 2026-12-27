import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/app_colors.dart';

const nightColor = AppColors.background;
const sunriseDuration = Duration(milliseconds: 2600);

// Shared positions on the painter's linear clock, including the reflection's
// midpoint. Only the motor's attack and decay are measured in milliseconds.
const _haloStart = .22, _glintPeak = .44, _sunHigh = .58, _liftEnd = .94;
const _waterStart = .47, _waterEnd = .99;
const _beats = [
  (at: _haloStart, attack: 20, decay: 40, strength: 30),
  (at: .32, attack: 24, decay: 52, strength: 44),
  (at: _glintPeak, attack: 30, decay: 66, strength: 60),
  (at: _sunHigh, attack: 36, decay: 85, strength: 78),
  (at: (_waterStart + _waterEnd) / 2, attack: 44, decay: 112, strength: 92),
  (at: _liftEnd, attack: 56, decay: 156, strength: 100),
];

// Schedule the first attack a few frames ahead. A late frame or a temporary
// focus loss must never shift the remaining beats past their visual cues.
const sunriseCueMs = 500;
List<Map<String, int>> sunrisePulses(int elapsedMs) {
  final pulses = <Map<String, int>>[];
  for (final beat in _beats) {
    final peak = (beat.at * sunriseDuration.inMilliseconds).round() - elapsedMs;
    if (peak < beat.attack) continue;
    pulses.add({
      'start': peak - beat.attack,
      'peak': peak,
      'end': peak + beat.decay,
      'strength': beat.strength,
    });
  }
  return pulses;
}

double _round(double x) => (x * 100).round() / 100;
double _ramp(double a, double b, double x) {
  final u = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return u * u * (3 - 2 * u);
}

Color _mix(int a, int b, double t) =>
    Color.lerp(Color(0xFF000000 | a), Color(0xFF000000 | b), t)!;

Path _shape(List<double> xy) => Path()
  ..addPolygon([
    for (int i = 0; i < xy.length; i += 2) Offset(xy[i], xy[i + 1]),
  ], true);

Paint _vertical(Rect bounds, List<Color> colors, List<double> stops) => Paint()
  ..shader = ui.Gradient.linear(
    bounds.topCenter,
    bounds.bottomCenter,
    colors,
    stops,
  );

class _Facet {
  _Facet(this.path, this.night, this.day, this.delay)
    : bounds = path.getBounds();
  final Path path;
  final Rect bounds;
  final int night, day;
  final double? delay;

  void draw(Canvas canvas, double light, double lit) {
    final offset = delay;
    if (offset == null) {
      canvas.drawPath(path, Paint()..color = _mix(night, day, lit));
      return;
    }
    const stops = [0.0, .18, .38, .58, .79, 1.0];
    final colors = stops.map((s) {
      final y = bounds.top + bounds.height * s + offset;
      return _mix(night, day, _ramp(y - 22, y + 17, light));
    }).toList();
    canvas.drawPath(path, _vertical(bounds, colors, stops));
  }
}

// The same seed and draw order as the Pixso motion source. Only the small
// highlights in the reflection move. No per-frame SVG parsing or randomness.
class _Details {
  final stars = [Path(), Path(), Path()];
  final lake = Path();
  final bands = Path();
  final waves = <({double x, double y, double w})>[];

  _Details() {
    var seed = 48;
    double random() {
      seed = seed * 16807 % 2147483647;
      return seed / 2147483647;
    }

    for (int i = 0; i < 80; i++) {
      final r = const [.42, .65, .95][i % 3];
      stars[i % 3]
        ..moveTo(_round(random() * 402), _round(22 + random() * 172))
        ..relativeLineTo(r, r)
        ..relativeLineTo(-r, r)
        ..relativeLineTo(-r, -r)
        ..close();
    }
    for (int j = 0; j < 7; j++) {
      final v = -32 + 5.5 * j;
      final r = _round(math.sqrt(77 * 77 - v * v) - .55);
      bands.addRect(Rect.fromLTWH(208 - r, v, r * 2, .5 + .18 * j));
    }
    for (int i = 0; i < 33; i++) {
      lake
        ..moveTo(_round(random() * 402), _round(257 + random() * 75))
        ..relativeLineTo(22, -1)
        ..relativeLineTo(28, 1)
        ..close();
    }
    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 9; j++) {
        final w = _round(5 + random() * 30);
        waves.add((
          w: w,
          x: 208 + (random() - .5) * (39 + i * 28) - w / 2,
          y: 299 + j * 5 + i * 1.6,
        ));
      }
    }
  }
}

/// Direct Canvas port of the six keyframes and continuous ramps in mountain.mjs.
/// The animation value is linear elapsed time. All curves belong to the scene.
class SunrisePainter extends CustomPainter {
  SunrisePainter(this.time) : super(repaint: time);
  final Animation<double> time;
  static const _frame = Rect.fromLTWH(0, 0, 402, 376);
  static final _details = _Details();

  // Coordinates from the original 402 × 376 artwork.
  // dart format off
  static final _distant = _shape([0, 208, 35, 185, 60, 196, 88, 174, 108, 191, 131, 186, 140, 196, 197, 207, 285, 187, 306, 164, 322, 178, 336, 170, 369, 204, 402, 185, 402, 342, 0, 342]);
  static final _sides = _shape([0, 165, 25, 187, 39, 184, 89, 219, 147, 207, 281, 219, 341, 202, 379, 172, 402, 153, 402, 333, 0, 333]);
  static final _mountain = _shape([0, 226, 46, 206, 57, 195, 80, 216, 94, 207, 104, 212, 144, 172, 153, 174, 174, 151, 182, 154, 208, 117, 223, 134, 231, 150, 243, 154, 261, 181, 272, 174, 285, 185, 290, 185, 333, 226, 369, 199, 402, 220, 402, 369, 0, 369]);
  static final _facets = [
    _Facet(_shape([208, 117, 182, 154, 174, 151, 153, 174, 144, 172, 104, 212, 147, 187, 138, 203, 174, 174, 164, 199, 186, 175, 178, 197, 198, 165, 195, 180, 206, 148]), 0x35465D, 0xFF8432, 0),
    _Facet(_shape([208, 117, 182, 154, 174, 151, 153, 174, 144, 172, 104, 212, 143, 178, 154, 182, 174, 156, 184, 161, 192, 147]), 0x4B5D75, 0xFFE2A0, -6),
    _Facet(_shape([208, 117, 223, 134, 231, 150, 243, 154, 261, 181, 238, 160, 230, 158, 222, 143, 221, 150]), 0x28374D, 0xF36B22, 9),
    _Facet(_shape([208, 117, 207, 149, 198, 177, 210, 157, 215, 174, 220, 157]), 0x202E45, 0x54312C, 16),
    _Facet(_shape([221, 151, 223, 178, 238, 200, 232, 181, 251, 202, 235, 171]), 0x19243A, 0x39292A, 19),
    _Facet(_shape([174, 174, 146, 213, 133, 219, 94, 266, 147, 220]), 0x253348, 0x663422, 4),
    _Facet(_shape([194, 181, 176, 204, 160, 212, 131, 251, 180, 207]), 0x2B394F, 0x984223, 0),
    _Facet(_shape([272, 174, 246, 209, 265, 193, 259, 206, 272, 188, 284, 191]), 0x2B3B50, 0xEF652B, 9),
    _Facet(_shape([272, 174, 285, 185, 290, 185, 333, 226, 292, 192, 285, 192]), 0x202F44, 0x99341B, 8),
    _Facet(_shape([57, 195, 42, 214, 55, 206, 50, 219, 63, 207]), 0x25374F, 0xDD642B, 2),
    _Facet(_shape([0, 216, 39, 230, 63, 223, 80, 227, 103, 246, 139, 254, 204, 297, 0, 360]), 0x121924, 0x141419, null),
    _Facet(_shape([402, 193, 374, 208, 360, 207, 320, 234, 304, 230, 270, 253, 241, 253, 169, 295, 402, 367]), 0x101621, 0x101014, null),
    _Facet(_shape([0, 244, 45, 262, 66, 259, 138, 278, 179, 300, 202, 297, 240, 274, 258, 280, 342, 253, 353, 256, 402, 230, 402, 376, 0, 376]), 0x090C12, 0x09090C, null),
  ];
  // dart format on

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 402, size.height / 376);
    canvas.save();
    canvas.translate(
      (size.width - 402 * scale) / 2,
      (size.height - 376 * scale) / 2,
    );
    canvas.scale(scale);
    canvas.clipRect(_frame);
    final t = time.value.clamp(0.0, 1.0);
    double ramp(double a, double b) => _ramp(a, b, t);
    final lift = ramp(.015, _liftEnd),
        warm = ramp(0, .84),
        high = ramp(.12, _sunHigh);
    final sky = ramp(0, .66), lit = ramp(.21, .89), day = ramp(.02, .98);
    final glint = ramp(.16, _glintPeak) * (1 - ramp(.46, .79));
    final sun = Offset(208, _round(274 - 114 * lift));
    final light = _round(102 + 186 * ramp(.115, .96));
    final ink = Paint();
    canvas.drawRect(
      _frame,
      _vertical(
        _frame,
        [nightColor, _mix(0x162035, 0x4A1A0B, sky), nightColor],
        const [0, .46, 1],
      ),
    );
    for (int i = 0; i < 3; i++) {
      canvas.drawPath(
        _details.stars[i],
        ink
          ..color = _mix(0xD3E5FF, 0xFCD2B1, day).withValues(
            alpha: _round(
              .73 - i * .095 - .23 * day + .1 * math.sin(t * 7 + i),
            ),
          ),
      );
    }
    final aura = Offset(208, _round(176 - 10 * lift));
    canvas.drawCircle(
      aura,
      217,
      Paint()
        ..shader = ui.Gradient.radial(
          aura,
          217,
          [
            _mix(0x3B5272, 0xFF9C47, sky).withValues(alpha: .9),
            _mix(0x2C4067, 0xDA5313, sky).withValues(alpha: .58),
            _mix(0x223352, 0x943408, sky).withValues(alpha: 0),
          ],
          const [0, .46, 1],
        ),
    );
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65
      ..color = const Color(
        0xFFFFA869,
      ).withValues(alpha: _round(.25 * ramp(_haloStart, .72)));
    for (final radius in const [109.0, 141.0, 174.0]) {
      canvas.drawCircle(sun, radius, halo);
    }
    canvas.drawCircle(
      sun,
      77,
      _vertical(
        Rect.fromCircle(center: sun, radius: 77),
        [
          _mix(0xFF8A33, 0xFFE8A2, high),
          _mix(0xFC5616, 0xFF952E, high),
          const Color(0xFFEF4C06),
        ],
        const [0, .44, 1],
      ),
    );
    canvas.save();
    canvas.translate(0, sun.dy);
    canvas.drawPath(_details.bands, ink..color = const Color(0x5CA8370C));
    canvas.restore();

    canvas.drawPath(
      _distant,
      ink..color = _mix(0x1C2940, 0x9B4423, ramp(.18, .67)),
    );
    canvas.drawPath(
      _sides,
      ink..color = _mix(0x172033, 0x452729, ramp(.22, .77)),
    );
    canvas.drawPath(
      _mountain,
      _vertical(
        _mountain.getBounds(),
        [
          _mix(0x192338, 0x603129, high),
          _mix(0x141E2F, 0x322629, warm),
          _mix(0x101521, 0x1B191F, lit),
          nightColor,
        ],
        const [0, .32, .71, 1],
      ),
    );
    for (final face in _facets) {
      face.draw(canvas, light, lit);
    }
    const summit = Offset(196, 135);
    canvas.drawCircle(
      summit,
      79,
      Paint()
        ..color = Colors.white.withValues(alpha: _round(.42 * glint + .1 * lit))
        ..shader = ui.Gradient.radial(
          summit,
          79,
          const [
            Color(0xD6FFF5B2),
            Color(0x99FFB637),
            Color(0x30FF6D05),
            Color(0x00FF5900),
          ],
          const [0, .16, .51, 1],
        ),
    );

    canvas.drawPath(
      _details.lake,
      ink..color = _mix(0x202B40, 0x372722, lit).withValues(alpha: .78),
    );
    for (int i = 0; i < 3; i++) {
      final waves = Path();
      for (int j = 0; j < 9; j++) {
        final wave = _details.waves[i * 9 + j];
        waves
          ..moveTo(_round(wave.x + 2.6 * math.sin(7 * t + j)), wave.y)
          ..relativeLineTo(wave.w, 0)
          ..relativeLineTo(-_round(.85 * wave.w), 1)
          ..close();
      }
      canvas.drawPath(
        waves,
        ink
          ..color = _mix(0x374766, 0xFF8638, lit).withValues(
            alpha: _round(.13 + (.48 - i * .16) * ramp(_waterStart, _waterEnd)),
          ),
      );
    }
    canvas.drawRect(
      _frame,
      _vertical(
        _frame,
        const [
          nightColor,
          nightColor,
          Color(0x0008090C),
          Color(0x0008090C),
          Color(0x9408090C),
          nightColor,
          nightColor,
        ],
        const [0, .06, .19, .67, .88, .98, 1],
      ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(SunrisePainter oldDelegate) => oldDelegate.time != time;
}
