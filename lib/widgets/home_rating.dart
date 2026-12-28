import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter_svg/flutter_svg.dart';
import '../ui.dart';

const sportPlaceholder = CircleAvatar(
  backgroundColor: AppColors.card,
  child: Icon(
    Icons.grid_view_rounded,
    color: orange,
    semanticLabel: 'Четыре направления',
  ),
);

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
    this.sport,
    this.panelKey,
    required this.onOpen,
    required this.onStats,
    super.key,
  });
  static const cornerRadius = 20.0;
  final GlobalKey? panelKey;
  final Score? score;
  final SportScore? sport;
  final VoidCallback onOpen, onStats;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, constraints) {
      final width = constraints.maxWidth;
      final narrow = width < 356;
      final wide = width >= 402;
      final margin = width <= 340 ? 10.0 : Space.page;
      final inset = narrow ? 14.0 : Space.page;
      final valueLeft = narrow
          ? 126.0
          : wide
          ? 170.0
          : 147.0;
      final current = sport;
      final elo = current == null ? score?.r : current.elo;
      final rank = elo == null ? null : level(elo);
      // Training and manual changes no longer indicate a change in sports ELO.
      final delta = current == null ? score?.log.lastOrNull?.delta ?? 0 : 0;
      final available =
          width - 2 * margin - valueLeft - Space.touch - (delta == 0 ? 0 : 22);
      final scaler = MediaQuery.textScalerOf(c);
      final amount = elo != null
          ? grouped(elo)
          : current == null
          ? 'Настроить рейтинг'
          : 'Собрано ${current.collected} из 4';
      final day = today();
      final until = current == null && score == null
          ? null
          : diary.breaks.entries
                .where((e) => e.key <= day && e.value >= day)
                .firstOrNull
                ?.value;
      final end = until == null ? null : date(until);
      final caption = end != null
          ? 'Пауза по ${end.day} ${const ["янв.", "февр.", "мар.", "апр.", "мая", "июн.", "июл.", "авг.", "сент.", "окт.", "нояб.", "дек."][end.month - 1]}'
          : current == null
          ? 'Вес и группа для расчёта'
          : 'Силовые направления';
      final hint = Text(
        caption,
        textAlign: current == null ? TextAlign.center : TextAlign.start,
        style: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          height: 16 / 14,
          color: muted,
        ),
      );

      TextSpan value(double size, double unitSize) => TextSpan(
        text: amount,
        style: TextStyle(
          fontFamily: 'Roboto',
          fontFeatures: digits,
          fontSize: elo == null ? 15 : size,
          fontWeight: FontWeight.w700,
          color: AppColors.text,
          height: 1.16,
          letterSpacing: elo == null ? 0 : -.6,
        ),
        children: elo == null
            ? null
            : [
                TextSpan(
                  text: ' ELO',
                  style: TextStyle(fontSize: unitSize, letterSpacing: .1),
                ),
              ],
      );
      bool fits(TextSpan text) {
        final painter = TextPainter(
          text: text,
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout();
        final fits = painter.width <= available;
        painter.dispose();
        return fits;
      }

      // Leave room for the entire stats target, even with a five-digit score.
      var text = narrow ? value(22, 15) : value(28, 18);
      var separate = !fits(text);
      if (separate && elo != null) {
        text = value(21, 14);
        separate = !fits(text);
      }
      final points = Row(
        mainAxisAlignment: separate
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          Flexible(child: Text.rich(text, textAlign: TextAlign.center)),
          if (delta != 0) ...[gap(4), _Momentum(delta)],
        ],
      );
      final discX = narrow
          ? 97.0
          : wide
          ? 129.0
          : 113.0;
      final anchors = RatingAnchors.of(c);
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: margin),
        child: box(
          Stack(
            key: panelKey,
            children: [
              Semantics(
                button: true,
                label: elo == null
                    ? '$amount. $caption${current == null
                          ? ". Мужская или женская группа"
                          : current.collected == 3
                          ? ". Осталось направление · ${current.directions[current.leaders.indexOf(null)]}"
                          : ""}'
                    : 'Рейтинг $amount ELO, уровень $rank. ${end != null ? caption : elo.caption}${delta == 0 ? '' : '. Последнее изменение в истории ${signed(delta)} ELO'}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpen,
                  child: ExcludeSemantics(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: SizedBox(
                            height: 68,
                            child: Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.centerLeft,
                              children: [
                                // Scale the artwork only. The card clips the left
                                // end of the shaft; all five plates remain visible.
                                Positioned(
                                  left: narrow
                                      ? -22
                                      : wide
                                      ? 0
                                      : -5,
                                  height: 49,
                                  child: FittedBox(
                                    child: Barbell(rank: rank ?? 0),
                                  ),
                                ),
                                Positioned(
                                  left: discX - 22,
                                  child: SizedBox.square(
                                    key: anchors?.disc,
                                    dimension: 44,
                                    child: rank != null
                                        ? levelIcon(rank, size: 44)
                                        : current == null
                                        ? const CircleAvatar(
                                            backgroundColor: AppColors.card,
                                            child: Icon(
                                              Icons.add,
                                              color: orange,
                                            ),
                                          )
                                        : sportPlaceholder,
                                  ),
                                ),
                                if (!separate)
                                  Positioned(
                                    left: valueLeft,
                                    right: Space.touch,
                                    child: points,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (separate)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              inset,
                              0,
                              inset,
                              Space.small,
                            ),
                            child: points,
                          ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(inset, 0, inset, 13),
                          child: elo != null && end != null
                              ? hint
                              : elo != null
                              ? _LevelScale(elo, gap: narrow ? 6 : 11)
                              : current == null
                              ? hint
                              : Row(
                                  children: [
                                    Expanded(flex: 2, child: hint),
                                    gap(),
                                    Expanded(
                                      child: divisions(
                                        4,
                                        current.collected,
                                        filled: (i) =>
                                            current.leaders[i] != null,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 11,
                child: SizedBox.square(
                  dimension: Space.touch,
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
          key: const ValueKey('rating-glass'),
          padding: 0,
          gradient: AppColors.softLight,
          radius: cornerRadius,
        ),
      );
    },
  );
}

class _LevelScale extends StatelessWidget {
  const _LevelScale(this.elo, {required this.gap});
  final int elo;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final upper = elo.upper;
    final style = TextStyle(
      fontFamily: 'Roboto',
      fontSize: 14,
      height: 16 / 14,
      color: muted,
      fontWeight: FontWeight.w500,
      fontFeatures: digits,
    );
    return Row(
      spacing: gap,
      children: [
        Text(grouped(elo.lower), style: style),
        Expanded(child: gauge(elo.fraction, height: 8)),
        Text(
          upper == null ? '∞' : grouped(upper),
          style: upper == null
              ? style.copyWith(fontSize: 18, height: 16 / 18)
              : style,
        ),
      ],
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
      // The registration video lands on the sleeve before the first
      // direction is recorded. Keep the same target as the first plate.
      if (count == 0 && anchor != null)
        Positioned(
          left: _first,
          top: 0,
          width: _plateWidth,
          height: 67,
          child: SizedBox(key: anchor),
        ),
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
