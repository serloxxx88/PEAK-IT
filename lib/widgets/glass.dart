import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/app_colors.dart';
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
  bool get blurEnabled => blur > 0 && transparency > 0;

  // Fade both the stock tint and the shader's colour correction to zero.
  double get clarity =>
      ((transparency - defaultGlass.transparency) /
              (100 - defaultGlass.transparency))
          .clamp(0.0, 1.0);

  List<Shadow>? get textShadows => clarity == 0
      ? null
      : [
          Shadow(
            color: Colors.black.withValues(alpha: .9 * clarity),
            offset: const Offset(0, 1),
            blurRadius: 3,
          ),
        ];

  // The scrim belongs to the underlying route, outside the glass.
  Color barrier([Color base = Colors.black54]) =>
      Color.lerp(base, const Color(0xDB000000), clarity)!;

  Color surface(Color tint, {required bool selected}) {
    if (brightness == defaultGlass.brightness &&
        transparency == defaultGlass.transparency) {
      return tint;
    }
    final light = (brightness - defaultGlass.brightness) / 50;
    if (selected) {
      return tint.withValues(alpha: tint.a * (1 + light * .20) * (1 - clarity));
    }
    final t = transparency / defaultGlass.transparency;
    final fill = t < 1
        ? Color.alphaBlend(tint, AppColors.panel.withValues(alpha: 1 - t))
        : tint.withValues(alpha: tint.a * (1 - clarity));
    if (light == 0) return fill;
    final target = light > 0 ? Colors.white : Colors.black;
    // Keep pale text legible when the user chooses dense, bright glass.
    final gain = .13 - .04 * fill.a;
    return Color.lerp(
      fill,
      target.withValues(alpha: fill.a),
      light.abs() * (light > 0 ? gain : .86),
    )!;
  }
}

/// Floating controls share one material. The dock samples its background once,
/// while a sheet filters its own clipped bounds.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    required this.child,
    this.radius = 14,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.raised = false,
    this.interactive = false,
    this.frosted = false,
    this.selection = false,
    this.soft = false,
    super.key,
  });
  static const rail = Color(0xBF24262D);
  static const label = Color(0xFFE0E1E6);
  static final _sheet = AppColors.panel.withAlpha(0xD9);
  static const _control = Color(0xC528292F);
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool raised, interactive, frosted, selection, soft;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    final style = GlassStyle.of(context);
    final corners = BorderRadius.circular(radius);
    final base = tint ?? (frosted ? _sheet : _control);
    final opaque = contrast || style.transparency == 0;
    // Keep an opaque, independently visible selection in accessibility mode.
    final Color color;
    if (contrast) {
      color = selection ? const Color(0xFF51535D) : const Color(0xFF101115);
    } else if (selection && opaque) {
      color = const Color(0xFF484A53);
    } else {
      color = style.surface(base, selected: selection);
    }
    final content = Padding(padding: padding, child: child);
    final panel = Material(
      color: color,
      animationDuration: Duration.zero,
      borderRadius: corners,
      clipBehavior: Clip.antiAlias,
      child: soft && !selection && !contrast && style.clarity < 1
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: const Alignment(.16, .16),
                  colors: [
                    Colors.white.withValues(alpha: .055 * (1 - style.clarity)),
                    const Color(0x00FFFFFF),
                  ],
                ),
              ),
              child: content,
            )
          : content,
    );
    final surface = CustomPaint(
      foregroundPainter: _GlassOptics(
        radius: radius,
        contrast: contrast,
        selection: selection,
        soft: soft,
        brightness: style.brightness,
        raised: raised,
      ),
      child: frosted && !contrast && style.blurEnabled
          ? ClipRRect(
              borderRadius: corners,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: 18 * style.blur / defaultGlass.blur,
                  sigmaY: 18 * style.blur / defaultGlass.blur,
                  tileMode: TileMode.clamp,
                ),
                child: panel,
              ),
            )
          : panel,
    );
    if (!interactive || opaque || MediaQuery.disableAnimationsOf(context)) {
      return surface;
    }
    return _ContactLight(radius: radius, child: surface);
  }
}

/// One directional edge light. No extra blurred layers or full-screen saveLayer.
class _GlassOptics extends CustomPainter {
  const _GlassOptics({
    required this.radius,
    required this.raised,
    required this.selection,
    required this.soft,
    required this.contrast,
    required this.brightness,
  });
  final int brightness;
  final double radius;
  final bool raised, selection, contrast, soft;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 8) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(radius),
    ).scaleRadii();
    final paint = Paint()..style = PaintingStyle.stroke;
    if (contrast) {
      final width = selection ? 2.0 : 1.0;
      paint
        ..strokeWidth = width
        ..color = selection ? Colors.white : Colors.white60;
      canvas.drawRRect(shape.deflate(width / 2), paint);
      return;
    }

    // Keep the reflection on the perimeter so it never washes out the type.
    final gain = .38 + .62 * brightness / 50;
    if (soft) {
      // Only catch the top and bottom light, leaving both sides open.
      paint
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: (selection ? .125 : .195) * gain),
            const Color(0x00FFFFFF),
            const Color(0x00FFFFFF),
            Colors.white.withValues(alpha: selection ? 0 : .05 * gain),
          ],
          stops: const [0, .35, .65, 1],
        ).createShader(rect);
      canvas.drawRRect(shape.deflate(.5), paint);
      return;
    }
    final band = (raised ? 4.0 : 2.0).clamp(0.0, size.shortestSide / 3);
    final k = band / size.height;
    paint
      ..color = Colors.white.withValues(alpha: (.72 * gain).clamp(0, 1))
      ..strokeWidth = band
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Color(0x42FFFFFF),
          Color(0x00FFFFFF),
          Color(0x00000000),
          Color(0x46000000),
        ],
        stops: [0, k, 1 - k, 1],
      ).createShader(rect);
    canvas.drawRRect(shape.deflate(band / 2), paint);

    final width = selection ? .8 : 1.0;
    paint
      ..strokeWidth = width
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xBCFFFFFF),
          Color(0x36FFFFFF),
          Color(0x16FFFFFF),
          Color(0x30FFFFFF),
          Color(0x92FFFFFF),
        ],
        stops: [0, .22, .52, .78, 1],
      ).createShader(rect);
    canvas.drawRRect(shape.deflate(width / 2), paint);
  }

  @override
  bool shouldRepaint(_GlassOptics old) =>
      old.radius != radius ||
      old.raised != raised ||
      old.selection != selection ||
      old.soft != soft ||
      old.contrast != contrast ||
      old.brightness != brightness;
}

/// Only the contact light animates. Dragging cancels it before scrolling.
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
