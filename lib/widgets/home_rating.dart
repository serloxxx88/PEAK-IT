import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter_svg/flutter_svg.dart';
import '../ui.dart';

/// Layer positions follow the 402-unit grid from 02_home.svg.
class HomeRating extends StatelessWidget {
  const HomeRating({
    required this.score,
    required this.onOpen,
    required this.onStats,
    super.key,
  });
  static const double height = 96;
  final Score? score;
  final VoidCallback onOpen, onStats;

  @override
  Widget build(BuildContext context) {
    final current = score;
    final rank = current?.rank ?? 1;
    final value = current?.r ?? 0;
    final low = levels[rank - 1];
    final high = rank == levels.length ? maxElo : levels[rank];
    final delta = current?.log.lastOrNull?.delta ?? 0;
    final fraction = (value - low) / (high - low);
    final caption = current == null
        ? 'Укажите массу и группу'
        : rank == levels.length
        ? 'Высший уровень'
        : '+${high - value} до уровня ${rank + 1}';
    return AspectRatio(
      aspectRatio: 402 / height,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 402,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: current == null
                      ? 'Включить рейтинг'
                      : 'Рейтинг $value ELO, уровень $rank. $caption',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpen,
                    child: ExcludeSemantics(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 23,
                            right: 23,
                            top: 0,
                            bottom: 0,
                            child: const GlassPanel(
                              key: ValueKey('rating-glass'),
                              radius: 17,
                              raised: true,
                              tint: Color(0x852D2D31),
                              interactive: true,
                              child: SizedBox.expand(),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            top: 14.5,
                            child: Barbell(rank: current == null ? 0 : rank),
                          ),
                          Positioned(
                            left: 125.765,
                            top: 14.602,
                            child: current == null
                                ? const CircleAvatar(
                                    radius: 25,
                                    backgroundColor: panel,
                                    child: Icon(Icons.add, color: orange),
                                  )
                                : levelIcon(rank, size: 50.281),
                          ),
                          Positioned(
                            left: 187,
                            top: 22,
                            width: 132,
                            height: 35,
                            child: Row(
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      current == null
                                          ? 'Включить рейтинг'
                                          : '$value',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: current == null ? 15 : 20,
                                      ),
                                    ),
                                  ),
                                ),
                                if (delta != 0) ...[
                                  gap(5),
                                  Tooltip(
                                    message: '${signed(delta)} ELO',
                                    child: _Momentum(delta),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Positioned(
                            left: 125.765,
                            top: 68.925,
                            width: 231.887,
                            height: 5.057,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: orange.withValues(alpha: .5),
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: fraction.clamp(0, 1),
                                child: const DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: orange,
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(2),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 126,
                            top: 75,
                            width: 232,
                            height: 17,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: 232,
                                child: Row(
                                  children: [
                                    label('$low', size: 11),
                                    Expanded(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: label(
                                          caption,
                                          size: 11,
                                          align: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                    label('$high', size: 11),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 326,
                top: 16,
                child: IconButton(
                  tooltip: 'Статистика',
                  onPressed: onStats,
                  icon: SvgPicture.asset(
                    'design/assets/home/stats.svg',
                    width: 15,
                    height: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
          child: _load(count),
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
  Widget _load(int count) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (int i = 0; i < count; i++)
        Positioned(
          left: _first + _plateWidth * i,
          top: 0,
          width: _plateWidth,
          height: 67,
          child: SvgPicture.asset(
            'design/assets/home/plate-${i + 1}.svg',
            key: ValueKey('plate-${i + 1}'),
          ),
        ),
      Positioned(
        left: _first + _plateWidth * count - 2.4,
        top: 29,
        width: 9,
        height: 20,
        child: SvgPicture.asset('design/assets/home/clip.svg'),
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
