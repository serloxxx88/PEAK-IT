import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../domain/journal.dart';

/// The editor overrides this scope for its preview only.
class GlassStyle extends InheritedWidget {
  const GlassStyle({super.key, required this.values, required super.child});
  final GlassPreferences values;

  static GlassPreferences of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassStyle>()?.values ??
      defaultGlass;

  @override
  bool updateShouldNotify(GlassStyle oldWidget) => oldWidget.values != values;
}

extension GlassAppearance on GlassPreferences {
  bool get filtersEnabled => blur > 0 && transparency > 0;

  Color surface(Color tint, {required bool frosted, required bool selected}) {
    if (brightness == defaultGlass.brightness &&
        transparency == defaultGlass.transparency) {
      return tint;
    }
    // The white selection lens must remain visible over an opaque rail.
    final t = transparency / defaultGlass.transparency;
    var fill = tint;
    if (t < 1 && !selected) {
      fill = Color.alphaBlend(
        tint,
        const Color(0xFF202126).withValues(alpha: 1 - t),
      );
    } else if (t > 1 && !selected) {
      // Keep modal text readable even if the user removes all dock tint.
      final fraction =
          (transparency - defaultGlass.transparency) /
          (100 - defaultGlass.transparency);
      fill = tint.withValues(
        alpha: tint.a * (1 - fraction * (frosted ? .4 : 1)),
      );
    }
    final light = (brightness - defaultGlass.brightness) / 50;
    if (selected) {
      return tint.withValues(alpha: tint.a * (1 + light * .6));
    }
    if (light == 0) return fill;
    final target = light > 0 ? Colors.white : Colors.black;
    // Keep pale text legible when the user chooses dense, bright glass.
    final gain = .43 - .26 * fill.a;
    return Color.lerp(
      fill,
      target.withValues(alpha: fill.a),
      light.abs() * (light > 0 ? gain : .86),
    )!;
  }
}

/// Static groups use local lighting. Only floating sheets request their own
/// blur. The dock clips one shared filter across all its moving surfaces.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    required this.child,
    this.radius = 14,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.onTap,
    this.raised = false,
    this.softRim = false,
    this.interactive = false,
    this.frosted = false,
    this.selection = false,
    super.key,
  });
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool raised, softRim, interactive, frosted, selection;
  final Color? tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    final style = GlassStyle.of(context);
    final corners = BorderRadius.circular(radius);
    final base =
        tint ?? (raised ? const Color(0x872D2D31) : const Color(0x75242428));
    final content = Padding(padding: padding, child: child);
    final panel = Material(
      color: contrast
          ? const Color(0xFF202024)
          : style.surface(base, frosted: frosted, selected: selection),
      animationDuration: Duration.zero,
      borderRadius: corners,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(
              borderRadius: corners,
              onTap: onTap,
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.white10,
              child: content,
            ),
    );
    final surface = CustomPaint(
      foregroundPainter: _GlassOptics(
        radius,
        raised,
        contrast,
        style.brightness,
        softRim: softRim,
      ),
      child: frosted && !contrast && style.filtersEnabled
          ? ClipRRect(
              borderRadius: corners,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: 10 * style.blur / defaultGlass.blur,
                  sigmaY: 10 * style.blur / defaultGlass.blur,
                  tileMode: TileMode.clamp,
                ),
                child: panel,
              ),
            )
          : panel,
    );
    if (contrast ||
        (!interactive && onTap == null) ||
        MediaQuery.disableAnimationsOf(context)) {
      return surface;
    }
    return _ContactLight(radius: radius, child: surface);
  }
}

/// A grazing reflection, inner bevel and two narrow highlights. They are
/// painted directly into a rounded rect, without creating an offscreen layer.
class _GlassOptics extends CustomPainter {
  const _GlassOptics(
    this.radius,
    this.raised,
    this.contrast,
    this.brightness, {
    required this.softRim,
  });
  final int brightness;
  final double radius;
  final bool raised, contrast, softRim;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 8) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(radius),
    ).scaleRadii();
    final paint = Paint();
    if (contrast) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white60;
      canvas.drawRRect(shape.deflate(.6), paint);
      return;
    }
    paint.color = Colors.white.withValues(
      alpha: (.3 + .7 * brightness / 50).clamp(0, 1),
    );
    final width = (raised ? .8 : .6) * (brightness > 50 ? brightness / 50 : 1);
    if (softRim && size.shortestSide >= 16) {
      _paintSoftRim(canvas, shape, paint, width);
      return;
    }
    // The reflected band is narrow. Most of the surface transmits the
    // backdrop, especially around the active lens.
    if (raised) {
      const band = 3.0;
      final k = (band / size.height).clamp(0.0, .38);
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = band
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [
            Color(0x30FFFFFF),
            Color(0x00FFFFFF),
            Color(0x00000000),
            Color(0x38000000),
          ],
          stops: [0, k, 1 - k, 1],
        ).createShader(rect);
      canvas.drawRRect(shape.deflate(band / 2), paint);
    }
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: raised
            ? const [
                Color(0x81FFFFFF),
                Color(0x3AFFFFFF),
                Color(0x15FFFFFF),
                Color(0x3AFFFFFF),
                Color(0x74FFFFFF),
              ]
            : const [
                Color(0x47FFFFFF),
                Color(0x22FFFFFF),
                Color(0x0FFFFFFF),
                Color(0x22FFFFFF),
                Color(0x39FFFFFF),
              ],
        stops: const [0, .16, .51, .84, 1],
      ).createShader(rect);
    canvas.drawRRect(shape.deflate(width / 2), paint);
  }

  // Pixso «Мягкий объём стекла». Keep the falloff in logical pixels even
  // when the rows shrink. Only the rim is painted over the scrolling grid.
  void _paintSoftRim(Canvas canvas, RRect shape, Paint paint, double width) {
    final w = shape.width, h = shape.height;
    void band(
      double thickness,
      Offset end,
      List<Color> colors,
      List<double> stops,
    ) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..shader = ui.Gradient.linear(Offset.zero, end, colors, stops);
      canvas.drawRRect(shape.deflate(thickness / 2), paint);
    }

    band(
      8,
      Offset(0, h),
      const [
        Color(0x49FFFFFF),
        Color(0x26FFFFFF),
        Color(0x14FFFFFF),
        Color(0x07FFFFFF),
        Color(0x00FFFFFF),
        Color(0x00000000),
        Color(0x0C000000),
        Color(0x2B000000),
        Color(0x60000000),
      ],
      [
        0,
        1.35 / h,
        3 / h,
        5 / h,
        7.6 / h,
        1 - 8 / h,
        1 - 5 / h,
        1 - 2.45 / h,
        1,
      ],
    );
    band(
      5.35,
      Offset(w, 0),
      const [
        Color(0x24FFFFFF),
        Color(0x11FFFFFF),
        Color(0x06FFFFFF),
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
        Color(0x05FFFFFF),
        Color(0x0CFFFFFF),
        Color(0x1EFFFFFF),
      ],
      [0, 1.6 / w, 3.3 / w, 5.35 / w, 1 - 5.35 / w, 1 - 3 / w, 1 - 1.6 / w, 1],
    );
    // Pixso's diagonal blends equally along each axis (x/w + y/h) / 2.
    final diagonal = Offset(h, w) * (2 * w * h / (w * w + h * h));
    band(
      2.2,
      diagonal,
      const [
        Color(0x28FFFFFF),
        Color(0x0DFFFFFF),
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
        Color(0x0CFFFFFF),
        Color(0x1CFFFFFF),
      ],
      const [0, .11, .235, .8, .94, 1],
    );
    band(
      width,
      diagonal,
      const [
        Color(0x8CFFFFFF),
        Color(0x46FFFFFF),
        Color(0x19FFFFFF),
        Color(0x3DFFFFFF),
        Color(0x80FFFFFF),
      ],
      const [0, .16, .51, .84, 1],
    );
  }

  @override
  bool shouldRepaint(_GlassOptics old) =>
      old.radius != radius ||
      old.raised != raised ||
      old.softRim != softRim ||
      old.contrast != contrast ||
      old.brightness != brightness;
}

/// The response is shared by all controls in a group (including the 42 days).
/// Only this overlay animates. Dragging cancels the light before scrolling.
class _ContactLight extends StatefulWidget {
  const _ContactLight({required this.child, required this.radius});
  final Widget child;
  final double radius;
  @override
  State<_ContactLight> createState() => _ContactLightState();
}

class _ContactLightState extends State<_ContactLight>
    with SingleTickerProviderStateMixin {
  late final AnimationController light = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
    reverseDuration: const Duration(milliseconds: 230),
  );
  Timer? pending;
  int? pointer;
  Offset point = Offset.zero;
  void press(PointerDownEvent event) {
    if (pointer != null) return;
    pointer = event.pointer;
    point = event.localPosition;
    // Avoid a flash at the start of a drag.
    pending = Timer(const Duration(milliseconds: 75), () {
      pending = null;
      light.forward();
    });
  }

  void release(PointerEvent event) {
    if (pointer != event.pointer) return;
    pointer = null;
    pending?.cancel();
    pending = null;
    if (event is PointerUpEvent && light.value < .58) light.value = .58;
    light.reverse();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: press,
    onPointerUp: release,
    onPointerCancel: release,
    onPointerMove: (event) {
      if (event.pointer == pointer &&
          (event.localPosition - point).distanceSquared > 100) {
        pointer = null;
        pending?.cancel();
        pending = null;
        light.reverse();
      }
    },
    child: CustomPaint(
      foregroundPainter: _TouchReflection(light, widget.radius, () => point),
      child: widget.child,
    ),
  );
  @override
  void dispose() {
    pending?.cancel();
    light.dispose();
    super.dispose();
  }
}

class _TouchReflection extends CustomPainter {
  _TouchReflection(this.light, this.radius, this.position)
    : super(repaint: light);
  final Animation<double> light;
  final double radius;
  final Offset Function() position;
  @override
  void paint(Canvas canvas, Size size) {
    if (light.value == 0) return;
    final point = position();
    final strength = Curves.easeOut.transform(light.value);
    final paint = Paint()
      ..shader = ui.Gradient.radial(point, 90 - 34 * strength, [
        Colors.white.withValues(alpha: .21 * strength),
        const Color(0x00FFFFFF),
      ]);
    final edge = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ).scaleRadii();
    canvas.drawRRect(edge, paint);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRRect(edge.deflate(.8), paint);
  }

  @override
  bool shouldRepaint(_TouchReflection old) =>
      radius != old.radius || light != old.light;
}
