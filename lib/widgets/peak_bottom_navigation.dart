import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'glass.dart';

class PeakBottomNavigation extends StatefulWidget {
  const PeakBottomNavigation({
    required this.currentIndex,
    required this.onSelected,
    required this.controller,
    required this.fold,
    super.key,
  });
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final PageController controller;
  final double fold;
  @override
  State<PeakBottomNavigation> createState() => _PeakBottomNavigationState();
}

class _PeakBottomNavigationState extends State<PeakBottomNavigation>
    with SingleTickerProviderStateMixin {
  static const _buttons = [
    ('statistics', 'statistic', 'Статистика'),
    ('home', 'main', 'Главная'),
    ('profile', 'prof', 'Профиль'),
  ];
  static const _inset = 4.0;
  late final _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 135),
    reverseDuration: const Duration(milliseconds: 210),
  );
  late Listenable _motion;
  double? _drag;
  double? _settleFrom;

  @override
  void initState() {
    super.initState();
    _motion = Listenable.merge([widget.controller, _lift]);
  }

  @override
  void didUpdateWidget(PeakBottomNavigation old) {
    super.didUpdateWidget(old);
    if (widget.controller != old.controller) {
      _motion = Listenable.merge([widget.controller, _lift]);
    }
  }

  @override
  void dispose() {
    _lift.dispose();
    super.dispose();
  }

  void _move(double x, double cell) {
    _drag = (x / cell - .5).clamp(0, 2);
    _settleFrom = null;
    if (!_lift.isForwardOrCompleted) _lift.forward();
    setState(() {});
  }

  void _drop(bool commit) {
    final drag = _drag;
    if (drag == null) return;
    _settleFrom = drag;
    setState(() => _drag = null);
    _lift.reverse();
    if (commit) widget.onSelected(drag.round());
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.fold;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final radius = 32 - 7 * t;
    final compact = t > .8;
    final caption = (1 - 2.8 * t).clamp(0.0, 1.0);
    return GlassPanel(
      key: const ValueKey('navigation-glass'),
      radius: radius,
      raised: true,
      tint: const Color(0x4053575D),
      interactive: true,
      padding: const EdgeInsets.all(_inset),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          // Tabs disappear towards the active glyph, which stays at full size.
          final cell = w / (3 - 2 * t);
          final controlRadius = BorderRadius.circular(radius - _inset);
          return Listener(
            onPointerCancel: (_) => _drop(false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: compact
                  ? null
                  : (e) => _move(e.localPosition.dx, cell),
              onHorizontalDragUpdate: compact
                  ? null
                  : (e) => _move(e.localPosition.dx, cell),
              onHorizontalDragEnd: compact ? null : (_) => _drop(true),
              onHorizontalDragCancel: compact ? null : () => _drop(false),
              child: AnimatedBuilder(
                animation: _motion,
                builder: (_, _) {
                  final controller = widget.controller;
                  final page =
                      controller.hasClients &&
                          controller.position.hasContentDimensions
                      ? controller.page ?? widget.currentIndex.toDouble()
                      : widget.currentIndex.toDouble();
                  final lift = reduced
                      ? 0.0
                      : Curves.easeOut.transform(_lift.value);
                  final position =
                      (_drag ?? ui.lerpDouble(page, _settleFrom ?? page, lift)!)
                          .clamp(0.0, 2.0);
                  final preview = _drag?.round() ?? widget.currentIndex;
                  final stretch = reduced
                      ? 0.0
                      : cell *
                            (.072 * math.sin(position * math.pi).abs() +
                                .05 * lift) *
                            (1 - t);
                  final center = (position * (1 - t) + .5) * cell;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      if (!compact)
                        Positioned(
                          left: center - cell / 2 - stretch,
                          width: cell + 2 * stretch,
                          top: 0,
                          bottom: 0,
                          child: Opacity(
                            opacity: (1 - t * 1.25).clamp(0, 1),
                            child: GlassPanel(
                              key: const ValueKey('selection-lens'),
                              radius: radius - _inset,
                              raised: lift > .2,
                              selection: true,
                              tint: Color.lerp(
                                const Color(0x23FFFFFF),
                                const Color(0x54FFFFFF),
                                lift,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: RadialGradient(
                                    center: Alignment(
                                      (1 - position) * .84,
                                      -1.15,
                                    ),
                                    radius: 1.55,
                                    colors: const [
                                      Color(0x20FFFFFF),
                                      Color(0x00FFFFFF),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      for (final (index, button) in _buttons.indexed)
                        if (!compact || index == widget.currentIndex)
                          Positioned(
                            left: (index - position * t) * cell,
                            width: cell,
                            top: 0,
                            bottom: 0,
                            child: IgnorePointer(
                              ignoring: t > .2 && index != widget.currentIndex,
                              child: Opacity(
                                opacity: index == widget.currentIndex
                                    ? 1
                                    : (1 - 2.6 * t).clamp(0, 1),
                                child: Semantics(
                                  key: ValueKey(
                                    '${button.$1}-navigation-button',
                                  ),
                                  button: true,
                                  selected: index == widget.currentIndex,
                                  label: compact
                                      ? 'Развернуть вкладки'
                                      : button.$3,
                                  child: InkWell(
                                    onTapDown: (_) {
                                      if (!compact &&
                                          !reduced &&
                                          index == widget.currentIndex) {
                                        _settleFrom = null;
                                        _lift.forward();
                                      }
                                    },
                                    onTapCancel: () {
                                      if (_drag == null) _lift.reverse();
                                    },
                                    onTap: () {
                                      _lift.reverse();
                                      widget.onSelected(index);
                                    },
                                    borderRadius: controlRadius,
                                    splashFactory: NoSplash.splashFactory,
                                    highlightColor: Colors.transparent,
                                    child: ExcludeSemantics(
                                      child: Center(
                                        child: Transform.scale(
                                          scale: index == preview
                                              ? 1 + lift * .08
                                              : 1,
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 3,
                                                  ),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  SvgPicture.asset(
                                                    'design/assets/buttons/${button.$2}.svg',
                                                    width: 25,
                                                    height: 24,
                                                    colorFilter:
                                                        ColorFilter.mode(
                                                          index == preview
                                                              ? Colors.white
                                                              : const Color(
                                                                  0xFFC1C1C5,
                                                                ),
                                                          BlendMode.srcIn,
                                                        ),
                                                  ),
                                                  if (caption > 0)
                                                    Align(
                                                      heightFactor: caption,
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                              top: 3,
                                                            ),
                                                        child: Text(
                                                          button.$3,
                                                          style: TextStyle(
                                                            height: 1.1,
                                                            fontSize: 13,
                                                            color:
                                                                (index ==
                                                                            preview
                                                                        ? Colors
                                                                              .white
                                                                        : const Color(
                                                                            0xFFC1C1C5,
                                                                          ))
                                                                    .withValues(
                                                                      alpha:
                                                                          caption,
                                                                    ),
                                                            fontWeight:
                                                                FontWeight.w600,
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
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
