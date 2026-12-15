import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'start_motion.dart';

class StartLayout {
  StartLayout(this.size, EdgeInsets insets, TextScaler scaler) {
    final extraTop = math.max(0.0, insets.top - 40);
    final extraBottom = math.max(0.0, insets.bottom - 28);
    final available = size.height - extraTop - extraBottom;
    unit = math.min(1.0, math.min(size.width / 402, available / 874));
    top = extraTop + (available - unit * 874) * .34;
    textScale = scaler.scale(16).clamp(16, 21) / 16;
    origin = Offset(
      size.width / 2,
      math.min(size.height - insets.bottom - 96, y(678)),
    );
    mountain = Rect.fromLTWH(
      origin.dx - 201 * unit,
      y(80),
      402 * unit,
      376 * unit,
    );
    final far = Offset(
      origin.dx,
      math.max(origin.dy, size.height - origin.dy),
    ).distance;
    cover = far * 1.123;
  }
  final Size size;
  late final double top, unit, cover, textScale;
  late final Offset origin;
  late final Rect mountain;
  double y(double value) => top + value * unit;
  double radius(double r) {
    final full = cover / 794;
    final width = (size.width / 402).clamp(.65, 1.3);
    if (r <= 51) return r;
    final middle = 51 + (r - 51) * width;
    return ui.lerpDouble(middle, r * full, ease(285, 714, r))!;
  }
}

double _sample(int i) {
  final v = math.sin(1232.7485 * i + 5.643) * 3152.381;
  return v - v.floor();
}

class StartPainter extends CustomPainter {
  StartPainter({
    required this.art,
    required this.layout,
    required this.time,
    required this.dawn,
    required this.login,
    required this.category,
    required this.reduced,
    this.successOnly = false,
  }) : super(repaint: Listenable.merge([time, dawn]));
  final StartArt art;
  final StartLayout layout;
  final ValueNotifier<double> time;
  final Animation<double> dawn;
  final String login, category;
  final bool reduced;
  final bool successOnly;
  final _text = <String, TextPainter>{};
  final _ink = Paint()..isAntiAlias = true;
  static const _tau = 2 * math.pi;
  static final _stars = [
    for (int i = 1; i <= 88; i++)
      (
        p: Offset(_sample(i) * 396 - 198, _sample(i + 555) * 486 - 621),
        size: .4 + _sample(i + 432) * .72,
        opacity: .18 + _sample(i * 4) * .38,
      ),
  ];
  static final _sparks = [
    for (int j = 1; j <= 62; j++)
      (
        angle: j * 2.39996323,
        radius: .33 + .67 * _sample(j + 1),
        length: .5 + _sample(j + 210),
        opacity: .12 + .43 * _sample(j * 4),
        width: .5 + .85 * _sample(j),
      ),
  ];

  @override
  bool shouldRepaint(StartPainter old) => true;

  @override
  void paint(Canvas canvas, Size size) {
    final o = layout.origin, m = art.motion;
    final t = time.value.abs(), returning = time.value < 0;
    final s = returning ? still : m.shake(t);
    final amp = s.strength;
    final r = layout.radius(m.radius.at(t));
    final power = (t / m.hold).clamp(0.0, 1.0),
        pull = ((t - m.collapse) / (m.point - m.collapse)).clamp(0.0, 1.0);
    final sky = ease(2200, 3250, t), on = ease(2840, m.hold, t);
    final bounds = Offset(-o.dx, -o.dy) & size;
    canvas.save();
    canvas.translate(o.dx, o.dy);

    Paint ink(
      int color, {
      double alpha = 1,
      double line = 0,
      ui.Shader? shader,
    }) {
      final base = Color(color);
      return _ink
        ..shader = shader
        ..color = base.withValues(alpha: base.a * alpha.clamp(0.0, 1.0))
        ..strokeCap = StrokeCap.butt
        ..strokeWidth = line
        ..style = line == 0 ? PaintingStyle.fill : PaintingStyle.stroke;
    }

    void circle(double radius, Paint p) {
      if (radius > 0) canvas.drawCircle(Offset.zero, radius, p);
    }

    void glow(
      double radius,
      List<Color> colors,
      List<double> stops, [
      double a = 1,
    ]) {
      if (a <= 0 || radius <= 0) return;
      circle(
        radius,
        ink(
          0xffffffff,
          alpha: a,
          shader: ui.Gradient.radial(Offset.zero, radius, colors, stops),
        ),
      );
    }

    ui.Shader vertical(
      double y,
      double h,
      List<Color> colors,
      List<double> stops,
    ) => ui.Gradient.linear(Offset(0, y), Offset(0, y + h), colors, stops);
    void image(
      ui.Image image,
      double w,
      double h,
      Offset center, [
      double alpha = 1,
    ]) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromCenter(center: center, width: w, height: h),
        ink(0xffffffff, alpha: alpha)..filterQuality = FilterQuality.medium,
      );
    }

    void text(
      String label,
      double y,
      double font,
      FontWeight weight,
      int color,
      double a,
    ) {
      if (a <= 0) return;
      final p = _text.putIfAbsent(
        label,
        () => TextPainter(
          textDirection: TextDirection.ltr,
          maxLines: 1,
          text: TextSpan(
            text: label,
            style: TextStyle(
              fontFamily: 'Roboto',
              fontSize: font * layout.textScale,
              fontWeight: weight,
              letterSpacing: font >= 27 ? -.75 : 0,
              color: Color(color),
            ),
          ),
        )..layout(),
      );
      canvas.save();
      canvas.translate(0, y);
      final fit = math.min(1.0, (size.width - 36) / p.width);
      canvas.scale(fit);
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: p.width,
        height: p.height,
      );
      if (a < 1) canvas.saveLayer(rect.inflate(3), ink(0xffffffff, alpha: a));
      p.paint(canvas, rect.topLeft);
      if (a < 1) canvas.restore();
      canvas.restore();
    }

    if (t < m.hold) {
      image(
        art.wordmark,
        221.42 * layout.unit,
        31.08 * layout.unit,
        Offset(0, layout.y(84.54) - o.dy),
      );
      text(
        'Аккаунт создан',
        layout.y(466) - o.dy,
        29,
        FontWeight.w700,
        0xffffffff,
        1 - ease(900, 1580, t),
      );
      text(
        login,
        layout.y(523) - o.dy,
        19,
        FontWeight.w700,
        0xffffffff,
        1 - ease(160, 830, t),
      );
      text(
        'Весовая категория $category',
        layout.y(561) - o.dy,
        15,
        FontWeight.w500,
        0xffbbbbc0,
        1 - ease(10, 175, t),
      );
      if (successOnly) {
        canvas.restore();
        return;
      }
      text(
        reduced ? 'Начать' : 'Удерживайте, чтобы начать',
        math.max(76.0, 95 * layout.unit),
        15,
        FontWeight.w500,
        0xffffaa71,
        1 - ease(0, 155, t),
      );
    }
    final reveal = ease(.8, 1, dawn.value);
    if (reveal <= 0) {
      canvas.restore();
      return;
    }
    if (t < m.point) {
      if (t > 0) {
        final halo = r + 44;
        glow(
          halo,
          const [Color(0x4bffd57f), Color(0x3dff6817), Color(0x00ff5000)],
          [0, r / halo, 1],
        );
        canvas.save();
        if (t < m.hold || t > m.collapse) {
          canvas.clipPath(
            Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)),
          );
        }
        canvas.drawRect(
          bounds,
          ink(
            0xffffffff,
            shader: ui.Gradient.radial(
              Offset.zero,
              r,
              const [
                Color(0xff3a160b),
                Color(0xff7a2c0f),
                Color(0xffaf3b10),
                Color(0xffda500f),
                Color(0xfffa701a),
                Color(0xffffa24f),
              ],
              const [0, .14, .44, .69, .9, 1],
            ),
          ),
        );
        if (sky > 0) {
          canvas.drawRect(
            bounds,
            ink(
              0xffffffff,
              alpha: sky * (1 - .5 * pull),
              shader: vertical(
                -r,
                2 * r,
                const [
                  Color(0xff100d10),
                  Color(0xfa1c1010),
                  Color(0xbf472011),
                  Color(0x00952d0b),
                  Color(0x00ed640d),
                ],
                const [0, .25, .48, .69, 1],
              ),
            ),
          );
        }
        glow(
          .92 * r,
          const [
            Color(0xdeffcc66),
            Color(0xa3ff8019),
            Color(0x47ff600e),
            Color(0x00ff5500),
          ],
          const [0, .17, .43, 1],
          .25 + .75 * sky,
        );
        if (on > 0) {
          canvas.drawRect(
            bounds,
            ink(
              0xffffffff,
              alpha: on * (1 - ease(3970, 4110, t)),
              shader: vertical(
                -o.dy,
                o.dy * 625 / 678,
                const [Color(0xb5030508), Color(0x81110609), Color(0x00381204)],
                const [0, .47, 1],
              ),
            ),
          );
        }
        glow(
          .92 * r,
          const [
            Color(0xfffff5b9),
            Color(0xcfffbe4c),
            Color(0x6bff7b20),
            Color(0x00ff6400),
          ],
          const [0, .22, .55, 1],
          ease(3990, 4150, t),
        );
        final stars = on * (1 - ease(4000, 4080, t));
        if (stars > 0) {
          for (final star in _stars) {
            canvas.drawCircle(
              Offset(star.p.dx * size.width / 402, star.p.dy * o.dy / 678),
              star.size,
              ink(0xffffb05b, alpha: stars * star.opacity),
            );
          }
        }
        for (var j = 0; j < 4; j++) {
          final f = ui.lerpDouble(
            const [.33, .52, .71, .87][j],
            const [.24, .46, .61, .785][j],
            on,
          )!;
          circle(
            math.max(54.0 + 5 * j, r * f),
            ink(0xffffc084, alpha: .19 - .065 * on + .05 * amp, line: .85),
          );
        }
        final spin = ease(170, 3600, t),
            sparkRadius = math.min(r * .905, 85 + spin * 102 + pull * 162);
        final opacity = ease(300, 2300, t) * (1 - ease(4240, 4280, t));
        if (opacity > 0) {
          for (final spark in _sparks) {
            final a = spark.angle + spin * .53 + pull * .45,
                rr = sparkRadius * spark.radius * (1 - pull * .22);
            final length = spark.length * (1 + 3 * on + pull * 22 + amp * 1.35);
            canvas.drawLine(
              Offset.fromDirection(a, rr),
              Offset.fromDirection(a + .012, rr + length),
              ink(
                0xffffdea1,
                alpha: opacity * (spark.opacity + .27 * amp),
                line: spark.width,
              ),
            );
          }
        }
        canvas.restore();
        circle(
          r - .55,
          ink(
            0xffffffff,
            line: 1.2,
            shader: vertical(
              -r,
              2 * r,
              const [Color(0xffffe0ae), Color(0xffff9a48), Color(0xffff742b)],
              const [0, .45, 1],
            ),
          ),
        );
      }
      if (!returning) {
        text(
          'Держите…',
          -103,
          19,
          FontWeight.w600,
          0xffffffff,
          ease(400, 645, t) * (1 - ease(1690, 1900, t)),
        );
        text(
          'Ещё немного…',
          -114,
          20,
          FontWeight.w600,
          0xffffffff,
          ease(1930, 2150, t) * (1 - ease(3060, 3190, t)),
        );
      }
      final distance = o.dy - layout.y(455);
      text(
        'Добро пожаловать в',
        -distance * 276 / 223,
        22,
        FontWeight.w500,
        0xfffff2e5,
        ease(3150, m.hold, t) * (1 - ease(3790, 3930, t)),
      );
      final brand = ease(3160, m.hold, t) * (1 - ease(4220, 4270, t));
      if (brand > 0) {
        canvas.save();
        canvas.translate(
          s.logo.dx,
          (m.brandY.at(t) - 678) * distance / 223 + s.logo.dy,
        );
        canvas.scale(m.brandScale.at(t) * layout.unit);
        canvas.save();
        canvas.scale(1, .64);
        glow(
          148,
          const [Color(0xc2271210), Color(0x9340180b), Color(0x0050160b)],
          const [0, .58, 1],
          ease(4000, 4090, t) * brand,
        );
        canvas.restore();
        image(art.wordmark, 221.42, 31.08, Offset.zero, brand);
        canvas.restore();
      }
      canvas.save();
      if (reveal < 1) {
        canvas.saveLayer(
          const Rect.fromLTRB(-130, -130, 130, 130),
          ink(0xffffffff, alpha: reveal),
        );
      }
      canvas.scale(m.buttonScale.at(t));
      final ring = 57 + 10 * power + 7 * amp;
      final pressed = ease(0, 85, t);
      // The still frame has a copper halo. It gives way to the moving
      // golden rings as the glass compresses on contact.
      if (pressed < 1) {
        glow(
          92,
          const [
            Color(0xff492411),
            Color(0xff36190c),
            Color(0xff20110c),
            Color(0xff160d0b),
            Color(0x0008090c),
          ],
          const [.56, .65, .77, .87, 1],
          1 - pressed,
        );
        for (final radius in const [54.0, 58.5, 63.0, 68.5]) {
          circle(radius, ink(0xffffb16e, alpha: .09 * (1 - pressed), line: 1));
        }
      }
      final brightness = (.2 + .68 * power + .12 * amp) * pressed;
      glow(
        ring * 1.63,
        const [
          Color(0x00ffcc63),
          Color(0x6bffce67),
          Color(0x89ffb741),
          Color(0x29ff9021),
          Color(0x00ff7200),
        ],
        const [0, .41, .55, .79, 1],
        brightness,
      );
      for (var i = 0; i < 3; i++) {
        circle(
          ring * const [1.0, 1.14, 1.33][i],
          ink(
            const [0xa1ffe0a6, 0x5effe0a6, 0x2affe0a6][i],
            alpha: brightness,
            line: i == 0 ? 1.45 : 1,
          ),
        );
      }
      if (t > 3170) {
        for (var i = 0; i < 36; i++) {
          final a = i * 2.39996323 + t * .00017,
              z = 71 + _sample(i * 7) * 18 + amp * 6;
          canvas.drawLine(
            Offset.fromDirection(a, 67),
            Offset.fromDirection(a, z),
            ink(
              0x99ffedd1,
              alpha: ease(3170, 3880, t),
              line: i % 3 == 0 ? 1.2 : .66,
            ),
          );
        }
      }
      canvas.translate(s.button.dx, s.button.dy);
      canvas.scale(1 + amp * .014);
      circle(
        49,
        ink(
          0xffffffff,
          shader: vertical(
            -49,
            98,
            const [
              Color(0xffffcc7f),
              Color(0xfff8853f),
              Color(0xffad450f),
              Color(0xffed772c),
            ],
            const [0, .36, .7, 1],
          ),
        ),
      );
      circle(
        47.5,
        ink(
          0xffffffff,
          shader: vertical(
            -47.5,
            95,
            const [
              Color(0xff58301d),
              Color(0xff321b12),
              Color(0xff181112),
              Color(0xff2b170f),
            ],
            const [0, .28, .78, 1],
          ),
        ),
      );
      glow(
        46,
        const [Color(0x00ff601a), Color(0x08ff5f0e), Color(0x38ff7c27)],
        const [0, .75, 1],
      );
      circle(46, ink(0x54ffa45a, line: .8));
      if (power > 0) {
        canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: 50.7),
          -math.pi / 2,
          _tau * power,
          false,
          ink(0xffffe4b2, line: 2.6)..strokeCap = StrokeCap.round,
        );
      }
      if (pressed < 1) {
        circle(50.7, ink(0xffff873c, alpha: 1 - pressed, line: 2.6));
      }
      image(art.peak, 38, 32, const Offset(0, -1));
      if (reveal < 1) canvas.restore();
      canvas.restore();
    }
    final flash = ease(4238, m.point, t) * (1 - ease(4300, m.end, t));
    if (flash > 0) {
      glow(
        44,
        const [
          Color(0xfffff9dc),
          Color(0xf7ffe794),
          Color(0xa6ffb33d),
          Color(0x47ff751d),
          Color(0x00ff600e),
        ],
        const [0, .1, .21, .44, 1],
        flash,
      );
      canvas.drawRect(
        const Rect.fromLTRB(-63, -.55, 63, .55),
        ink(
          0xffffffff,
          alpha: flash,
          shader: ui.Gradient.linear(
            const Offset(-63, 0),
            const Offset(63, 0),
            const [
              Color(0x00ff7733),
              Color(0xccffcc77),
              Color(0xfffffef1),
              Color(0xccffcc77),
              Color(0x00ff7733),
            ],
            const [0, .42, .5, .58, 1],
          ),
        ),
      );
      circle(4, ink(0xfffffcde, alpha: flash));
    }
    canvas.restore();
  }
}
