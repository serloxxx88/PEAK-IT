import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../core/app_colors.dart';
import '../domain/journal.dart' show defaultGlass;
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
  static const _singleAt = 1 / 2.6;
  late final _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 135),
    reverseDuration: const Duration(milliseconds: 210),
  );
  late Listenable _motion;
  double? _drag;
  double? _settleFrom;
  final _glyphs = <(ui.Image, ui.FragmentShader)>[];

  @override
  void initState() {
    super.initState();
    _motion = Listenable.merge([widget.controller, _lift]);
    _loadSphere();
  }

  Future<void> _loadSphere() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/tab_sphere.frag',
      );
      for (final button in _buttons) {
        if (!mounted) return;
        final icon = await vg.loadPicture(
          SvgAssetLoader('design/assets/buttons/${button.$2}.svg'),
          null,
        );
        if (!mounted) {
          icon.picture.dispose();
          return;
        }
        // Centre each SVG in a transparent 48 dp texture at 4x resolution.
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)
          ..scale(4)
          ..translate(24, 24);
        final size = icon.size;
        // SvgPicture uses the supplied height and the intrinsic aspect ratio.
        canvas.scale(24 / size.height);
        canvas.translate(-size.width / 2, -size.height / 2);
        canvas.drawPicture(icon.picture);
        icon.picture.dispose();
        final picture = recorder.endRecording();
        final image = picture.toImageSync(192, 192);
        picture.dispose();
        final shader = program.fragmentShader();
        _glyphs.add((image, shader));
        shader.setImageSampler(0, image, filterQuality: FilterQuality.low);
      }
      setState(() {});
    } catch (error) {
      debugPrint('Tab sphere unavailable: $error');
    }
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
    for (final (image, shader) in _glyphs) {
      shader.dispose();
      image.dispose();
    }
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

  Widget _icon(int index, {bool selected = true, double height = 24}) {
    final clarity = GlassStyle.of(context).clarity;
    Widget glyph(Color color) => SvgPicture.asset(
      'design/assets/buttons/${_buttons[index].$2}.svg',
      height: height,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
    final icon = glyph(
      selected
          ? Colors.white
          : Color.lerp(AppColors.navigationIcon, GlassPanel.label, clarity)!,
    );
    if (clarity == 0) return icon;
    return Stack(
      children: [
        Transform.translate(
          offset: const Offset(0, 1),
          child: glyph(Colors.black.withValues(alpha: .74 * clarity)),
        ),
        icon,
      ],
    );
  }

  Widget _expandedTab(int index, bool selected, double lift, double caption) {
    final style = GlassStyle.of(context);
    final label = selected
        ? AppColors.text
        : Color.lerp(const Color(0xFFC6C7CF), GlassPanel.label, style.clarity)!;
    return Center(
      child: Transform.scale(
        scale: selected ? 1 + lift * .08 : 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _icon(index, selected: selected, height: 24 - 4 * caption),
            if (caption > 0)
              Flexible(
                child: Align(
                  heightFactor: caption,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(3, 2, 3, 0),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _buttons[index].$3,
                        style: TextStyle(
                          height: 16 / 13,
                          fontSize: 13,
                          shadows: style.textShadows,
                          color: label.withValues(alpha: caption),
                          fontWeight: selected
                              ? FontWeight.w500
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _turningIcons(double page, double blur) {
    if (_glyphs.length != _buttons.length || page == page.roundToDouble()) {
      return Center(child: _icon(page.round()));
    }
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        for (var i = page.floor(); i <= page.ceil(); i++)
          _project(i, i - page, blur),
      ],
    );
  }

  Widget _project(int i, double offset, double blur) {
    // Keep the arc length and blur timing independent of the sphere radius.
    final angle = offset * 29.6 / _TabSphere.radius;
    final sigma = blur * (1 - math.cos(offset * 1.48));
    return ImageFiltered(
      key: ValueKey(i),
      enabled: sigma > .01,
      imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: CustomPaint(painter: _TabSphere(_glyphs[i].$2, angle)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.fold;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final glass = GlassStyle.of(context);
    final blur = glass.blurEnabled && !MediaQuery.highContrastOf(context)
        ? 2.4 * glass.blur / defaultGlass.blur
        : 0.0;
    final radius = 32 - 7 * t;
    final compact = t > .8;
    final caption = (1 - 2.8 * t).clamp(0.0, 1.0);
    return GlassPanel(
      key: const ValueKey('navigation-glass'),
      soft: true,
      radius: radius,
      raised: true,
      tint: GlassPanel.rail,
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
                  // Once the other tabs have faded, keep one stationary hit
                  // target and turn both neighbouring glyphs inside it.
                  final single = t >= _singleAt;
                  final phase = ui.lerpDouble(
                    widget.currentIndex.toDouble(),
                    position,
                    const Interval(
                      _singleAt,
                      .8,
                      curve: Curves.easeInOut,
                    ).transform(t),
                  )!;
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
                              soft: true,
                              radius: radius - _inset,
                              raised: lift > .2,
                              selection: true,
                              tint: Color.lerp(
                                const Color(0x1AFFFFFF),
                                const Color(0x30FFFFFF),
                                lift,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      for (final (index, button) in _buttons.indexed)
                        if (!single || index == widget.currentIndex)
                          Positioned(
                            left:
                                ((single ? phase : index) - position * t) *
                                cell,
                            width: cell,
                            top: 0,
                            bottom: 0,
                            child: IgnorePointer(
                              ignoring: t > .2 && index != widget.currentIndex,
                              child: Opacity(
                                opacity: index == widget.currentIndex
                                    ? 1
                                    : (1 - t / _singleAt).clamp(0, 1),
                                child: Semantics(
                                  key: ValueKey(
                                    single
                                        ? 'compact-navigation-button'
                                        : '${button.$1}-navigation-button',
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
                                      child: single
                                          ? _turningIcons(
                                              reduced
                                                  ? index.toDouble()
                                                  : phase,
                                              blur,
                                            )
                                          : _expandedTab(
                                              index,
                                              index == preview,
                                              lift,
                                              caption,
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

class _TabSphere extends CustomPainter {
  const _TabSphere(this.shader, this.angle);
  static const radius = 40.0;
  final ui.FragmentShader shader;
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width / 2)
      ..setFloat(1, size.height / 2)
      ..setFloat(2, math.cos(angle))
      ..setFloat(3, math.sin(angle))
      ..setFloat(4, radius);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_TabSphere old) =>
      old.angle != angle || old.shader != shader;
}
