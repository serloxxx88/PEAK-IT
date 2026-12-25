import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter_svg/flutter_svg.dart';
import '../ui.dart';

/// The intro can measure both painted targets after the responsive layout.
class RatingAnchors extends InheritedWidget {
  const RatingAnchors({
    required this.plate,
    required this.disc,
    required super.child,
    super.key,
  });
  final GlobalKey plate, disc;
  static RatingAnchors? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RatingAnchors>();
  @override
  bool updateShouldNotify(RatingAnchors old) =>
      plate != old.plate || disc != old.disc;
}

class HomeRating extends StatelessWidget {
  const HomeRating({
    required this.score,
    required this.onOpen,
    required this.onStats,
    super.key,
  });
  final Score? score;
  final VoidCallback onOpen, onStats;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, boxSize) {
      final w = boxSize.maxWidth;
      final current = score;
      final amount = current == null
          ? 'Включить рейтинг'
          : '${grouped(current.r)} ELO';
      final caption = current?.caption ?? 'Укажите массу и группу';
      final delta = current?.log.lastOrNull?.delta ?? 0;
      final scaler = MediaQuery.textScalerOf(c);
      TextStyle style(double size, {bool bold = false}) => TextStyle(
        fontSize: size,
        fontFamily: 'Roboto',
        height: 1.24,
        color: bold ? AppColors.text : muted,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        fontFeatures: digits,
      );
      Size measure(
        String text,
        TextStyle font, [
        double max = double.infinity,
      ]) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: font),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout(maxWidth: max);
        final size = painter.size;
        painter.dispose();
        return size;
      }

      final m = w <= 340 ? 10.0 : 16.0;
      final right = m + 18;
      final normal = style(current == null ? 15 : 25, bold: true);
      final normalCap = style(14);
      final arrow = delta == 0 ? 0 : 22;
      final narrow =
          w < 378 ||
          measure(amount, normal).width + arrow > w - m - 244 ||
          measure(caption, normalCap).width > w - right - 188 ||
          scaler.scale(14) > 18;
      final font = narrow
          ? style(current == null ? 15 : 21, bold: true)
          : normal;
      final separate =
          narrow && measure(amount, font).width + arrow > w - m - 196;
      final start = separate
          ? m + 16
          : narrow
          ? 184.0
          : 188.0;
      final maxWidth = w - start - (narrow ? m + 9 : m + 56) - arrow;
      final valueSize = measure(amount, font, math.max(1, maxWidth));
      final axis = narrow ? 47.0 : 54.0;
      final valueY = separate
          ? 93.0
          : narrow
          ? axis - valueSize.height / 2
          : 15.0;
      final capStyle = narrow ? style(15) : normalCap;
      final capX = narrow ? m + 16 : 188.0;
      final capW = w - capX - (narrow ? m + 64 : right);
      final capY = narrow
          ? math.max(99.0, valueY + valueSize.height + 6)
          : math.max(49.0, valueY + valueSize.height);
      final capH = measure(caption, capStyle, math.max(1, capW)).height;
      final barY = math.max(narrow ? 126.0 : 80.0, capY + capH + 7);
      final h = barY + (narrow ? 22 : 28);
      final anchors = RatingAnchors.of(c);
      return SizedBox(
        height: h,
        child: Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                button: true,
                label: current == null
                    ? '$amount. $caption'
                    : 'Рейтинг $amount, уровень ${current.rank}. $caption${delta == 0 ? '' : '. Изменение ${signed(delta)} ELO'}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpen,
                  child: ExcludeSemantics(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          left: m,
                          right: m,
                          child: box(
                            const SizedBox.expand(),
                            key: const ValueKey('rating-glass'),
                            padding: 0,
                            colors: AppColors.elevated,
                            radius: 20,
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: axis - 33.5,
                          child: ClipRect(
                            clipper: _BarEntry(m),
                            child: Barbell(rank: current?.rank ?? 0),
                          ),
                        ),
                        Positioned(
                          left: 124,
                          top: axis - 25,
                          child: SizedBox.square(
                            key: anchors?.disc,
                            dimension: 50,
                            child: current == null
                                ? const CircleAvatar(
                                    backgroundColor: panel,
                                    child: Icon(Icons.add, color: orange),
                                  )
                                : levelIcon(current.rank, size: 50),
                          ),
                        ),
                        Positioned(
                          left: start,
                          top: valueY,
                          width: maxWidth + arrow,
                          child: Row(
                            children: [
                              Flexible(child: Text(amount, style: font)),
                              if (delta != 0) ...[gap(4), _Momentum(delta)],
                            ],
                          ),
                        ),
                        Positioned(
                          left: capX,
                          top: capY,
                          width: capW,
                          child: Text(caption, style: capStyle),
                        ),
                        Positioned(
                          left: capX,
                          top: barY,
                          right: narrow ? m + 16 : right,
                          child: gauge(current?.fraction ?? 0),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: narrow ? m + 10 : m + 8,
              top: narrow ? capY - 15 : 5,
              child: SizedBox.square(
                dimension: 48,
                child: IconButton(
                  tooltip: 'Статистика',
                  onPressed: onStats,
                  icon: SvgPicture.asset(
                    'design/assets/home/stats.svg',
                    width: 16,
                    height: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Clip only the entrance of the shaft. The rotated fifth plate can extend
/// below the unrotated 67 dp box, so the remaining edges stay unobstructed.
class _BarEntry extends CustomClipper<Rect> {
  const _BarEntry(this.x);
  final double x;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(x, -14, size.width + 14, size.height + 14);
  @override
  bool shouldReclip(_BarEntry old) => x != old.x;
}

class _Momentum extends StatelessWidget {
  const _Momentum(this.delta);
  final int delta;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 18,
    height: 22,
    child: Stack(
      children: [
        for (final dy in [0.0, 5.0])
          Positioned(
            top: dy,
            child: Icon(
              delta > 0 ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              color: delta > 0 ? green : red,
              size: 18,
            ),
          ),
      ],
    ),
  );
}

class Barbell extends StatefulWidget {
  final int rank;
  const Barbell({required this.rank, super.key});

  @override
  State<Barbell> createState() => _BarbellState();
}

class _BarbellState extends State<Barbell> {
  // The sleeve starts at the inner edge of the collar in bar.svg.
  static const _joint = Offset(40.8463, 33.582);
  static const _width = 103.0;
  static const _step = 1.75 * math.pi / 180;
  int? _hiddenCount;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Keep the old load while a full-screen route covers Home. Otherwise
    // changing ELO there would finish the animation before Home reappears.
    if (TickerMode.valuesOf(context).enabled) {
      _hiddenCount = null;
    } else {
      _hiddenCount ??= plateCount(widget.rank);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _hiddenCount ?? plateCount(widget.rank);
    final angle = math.max(0, count - 1) * _step;
    return RepaintBoundary(
      child: SizedBox(
        width: _width,
        height: 67,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: angle),
          duration: MediaQuery.maybeDisableAnimationsOf(context) == true
              ? Duration.zero
              : const Duration(milliseconds: 440),
          curve: Curves.easeInOutSine,
          child: _load(count, RatingAnchors.of(context)?.plate),
          builder: (_, tilt, load) {
            final bent = tilt > .001;
            return CustomPaint(
              painter: _BarbellShadow(count, tilt),
              child: CustomPaint(
                painter: bent ? _ShaftBend(_joint, tilt) : null,
                child: Transform.rotate(
                  angle: tilt,
                  alignment: Alignment.topLeft,
                  origin: _joint,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        right: 0,
                        top: 29,
                        child: ClipRect(
                          child: Align(
                            alignment: Alignment.centerRight,
                            widthFactor: bent
                                ? (_width - _joint.dx) / _width
                                : 1,
                            child: SvgPicture.asset(
                              'design/assets/home/bar.svg',
                              key: const ValueKey('bar-shaft'),
                              width: _width,
                              height: 9,
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(child: load!),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static const _first = 44.885;
  static const _plateWidth = 10.184;
  // The sleeve, plates and collar move together. Reuse this subtree throughout
  // the bend instead of rebuilding its SVGs for each tick.
  Widget _load(int count, GlobalKey? anchor) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (int i = 0; i < count; i++)
        Positioned(
          left: _first + _plateWidth * i,
          top: 0,
          width: _plateWidth,
          height: 67,
          child: KeyedSubtree(
            key: i == 0 ? anchor : null,
            child: SvgPicture.asset(
              'design/assets/home/plate-${i + 1}.svg',
              key: ValueKey('plate-${i + 1}'),
            ),
          ),
        ),
      Positioned(
        left: _first + _plateWidth * count - 2.4,
        top: 29,
        width: 9,
        height: 20,
        child: SvgPicture.asset(
          'design/assets/home/clip.svg',
          key: const ValueKey('bar-clip'),
        ),
      ),
    ],
  );
}

/// One soft path matching the SVG outlines replaces the duplicate widget
/// tree, color filter and whole-image blur formerly used for the shadow.
class _BarbellShadow extends CustomPainter {
  const _BarbellShadow(this.count, this.angle);
  final int count;
  final double angle;
  @override
  void paint(Canvas canvas, Size size) {
    const joint = _BarbellState._joint;
    const x = _BarbellState._first;
    const step = _BarbellState._plateWidth;
    final path = Path()..addRect(Rect.fromLTRB(0, 31, size.width, 36));
    for (int i = 0; i < count; i++) {
      path.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + step * i + .95, 0, 8.29, 67),
          const Radius.circular(2),
        ),
      );
    }
    path.addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + step * count, 29, 5, 20),
        const Radius.circular(2),
      ),
    );
    canvas.save();
    canvas.translate(joint.dx - 5, joint.dy + 5);
    canvas.rotate(angle);
    canvas.translate(-joint.dx, -joint.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x42000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4 / 3),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BarbellShadow old) =>
      old.count != count || old.angle != angle;
}

/// Only the grip flexes. Its arc starts horizontally and meets the rigid
/// sleeve at the sleeve's exact angle, so the collar stays seated.
class _ShaftBend extends CustomPainter {
  const _ShaftBend(this.joint, this.angle);
  final Offset joint;
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = joint.dx / math.sin(angle);
    final center = Offset(0, joint.dy + radius * math.cos(angle));
    // Project the vertical steel gradient from bar.svg onto the arc.
    const height = 8.546;
    final outer = radius + height / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.945
      ..shader = ui.Gradient.radial(
        center,
        outer,
        const [
          Color(0xff2b2b2b),
          Color(0xff292929),
          Color(0xff454545),
          Color(0xff727279),
          Color(0xff4b4d4e),
        ],
        [
          for (final stop in const [1.0, .834388, .584388, .427215, .105485])
            1 - stop * height / outer,
        ],
      );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      angle + .5 / radius,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_ShaftBend old) =>
      old.angle != angle || old.joint != joint;
}
