import 'dart:ui' as ui;
import 'package:flutter/rendering.dart'
    show ImageFilterConfig, ImageFilterContext;
import '../ui.dart';
import '../screens/workout_day_sheet.dart';
import '../domain/workout_markers.dart';
import 'peak_bottom_navigation.dart';

/// One sampler for three moving surfaces. Labels and icons are composited
/// afterwards at the device pixel ratio, outside the filtered layer.
class LiquidDock extends StatefulWidget {
  const LiquidDock({
    super.key,
    required this.currentIndex,
    required this.controller,
    required this.onSelected,
    required this.compact,
    required this.onSearch,
    required this.searching,
    required this.query,
    this.preview = false,
  });
  static const height = 130.0;
  static double extent(BuildContext c) => WorkoutButton.height(c) + 74;
  final bool preview;
  final int currentIndex;
  final PageController controller;
  final ValueChanged<int> onSelected;
  final bool compact, searching;
  final TextEditingController query;
  final VoidCallback onSearch;
  @override
  State<LiquidDock> createState() => _LiquidDockState();
}

class _LiquidDockState extends State<LiquidDock> with TickerProviderStateMixin {
  late final fold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  late final search = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );
  late final motion = Listenable.merge([fold, search]);
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  ui.ImageFilter? _filter;
  (_DockClip, double, Offset, double)? _geometry;

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) _loadGlass();
  }

  Future<void> _loadGlass() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      );
      if (mounted) setState(() => _program = program);
    } catch (error) {
      debugPrint('Glass optics unavailable: $error');
    }
  }

  ui.ImageFilter _backdrop(
    ui.FragmentProgram program,
    _DockClip clip,
    double ratio,
    Offset origin,
    double clarity,
  ) {
    final old = _geometry;
    if (old != null &&
        !clip.shouldReclip(old.$1) &&
        old.$2 == ratio &&
        old.$3 == origin &&
        old.$4 == clarity) {
      return _filter!;
    }
    final previous = _shader;
    final shader = program.fragmentShader();
    int index = 2; // The engine supplies the first two floats (texture size).
    shader.setFloat(index++, ratio);
    for (final rect in [clip.tabs, clip.workout, clip.search]) {
      final r = clip.open == 1 ? clip.search : rect;
      for (final value in [
        r.center.dx + origin.dx,
        r.center.dy + origin.dy,
        r.width / 2,
        r.height / 2,
      ]) {
        shader.setFloat(index++, value * ratio);
      }
    }
    shader.setFloat(index, clarity);
    _geometry = (clip, ratio, origin, clarity);
    _shader = shader;
    final lens = ui.ImageFilter.shader(shader);
    final diffusion = blur;
    _filter = diffusion == null
        ? lens
        : ui.ImageFilter.compose(outer: lens, inner: diffusion);
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    return _filter!;
  }

  ui.ImageFilter? blur;
  int? _blurPercent;

  @override
  void didUpdateWidget(LiquidDock old) {
    super.didUpdateWidget(old);
    if (widget.compact != old.compact || widget.searching != old.searching) {
      _sync();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final percent = GlassStyle.of(context).blur;
    if (_blurPercent != percent) {
      _blurPercent = percent;
      final sigma = 12.0 * percent / defaultGlass.blur;
      blur = percent == 0
          ? null
          : ui.ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.clamp,
            );
      _geometry = null;
    }
    _sync();
  }

  void _sync() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    void drive(AnimationController a, bool forward) {
      if (reduced) {
        a.value = forward ? 1 : 0;
      } else if (forward) {
        a.forward();
      } else {
        a.reverse();
      }
    }

    drive(fold, widget.compact);
    drive(search, widget.searching);
  }

  @override
  void dispose() {
    _shader?.dispose();
    fold.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: LiquidDock.extent(context),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final style = GlassStyle.of(context);
        final program = _program;
        final filtered =
            !MediaQuery.highContrastOf(context) &&
            style.transparency > 0 &&
            (program != null || blur != null);
        final ratio = MediaQuery.devicePixelRatioOf(context);
        final scroll = widget.preview
            ? Scrollable.maybeOf(context)?.position
            : null;
        final w = bounds.maxWidth;
        final h = LiquidDock.extent(context);
        const gap = 8.0;
        return AnimatedBuilder(
          animation: scroll ?? motion,
          builder: (context, _) {
            // The tab group contracts first. The accessory then settles between
            // the two round controls without changing the scrollable's height.
            final t = const Interval(
              0,
              .82,
              curve: Cubic(.30, 0, .08, 1),
            ).transform(fold.value);
            final move = const Cubic(.32, .08, .28, 1).transform(fold.value);
            final q = Curves.easeInOutCubic.transform(search.value);
            // Align the expanded row with the cards while keeping the workout
            // action and the compact circles at the action inset.
            final inset = (Space.page - Space.action) * (1 - t);
            final diameter = ui.lerpDouble(60, 50, t)!;
            final top = h - diameter - inset;
            final tabWidth = ui.lerpDouble(
              w - 2 * inset - diameter - gap,
              diameter,
              t,
            )!;
            final tabs = Rect.fromLTWH(inset, top, tabWidth, diameter);
            final workout = Rect.lerp(
              Rect.fromLTWH(0, 0, w, h - 74),
              Rect.fromLTWH(50 + gap, h - 50, w - 100 - gap * 2, 50),
              move,
            )!;
            final circle = Rect.fromLTWH(
              w - diameter - inset,
              top,
              diameter,
              diameter,
            );
            final field = Rect.lerp(
              circle,
              Rect.fromLTWH(0, h - 64, w, 64),
              q,
            )!;
            final clip = _DockClip(tabs, workout, field, q);
            final reveal = const Interval(
              .5,
              1,
              curve: Curves.easeOut,
            ).transform(q);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (filtered)
                  IgnorePointer(
                    child: ClipPath(
                      clipper: clip,
                      child: BackdropFilter(
                        key: const ValueKey('dock-backdrop'),
                        filter: program == null ? blur : null,
                        filterConfig: program == null
                            ? null
                            : _LensFilter(() {
                                final box =
                                    context.findRenderObject()! as RenderBox;
                                return _backdrop(
                                  program,
                                  clip,
                                  ratio,
                                  box.localToGlobal(Offset.zero),
                                  style.clarity,
                                );
                              }),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                RepaintBoundary(
                  key: const ValueKey('navigation-boundary'),
                  child: Stack(
                    children: [
                      if (q < 1) ...[
                        Positioned.fromRect(
                          rect: workout,
                          child: IgnorePointer(
                            ignoring: widget.searching,
                            child: Opacity(
                              opacity: 1 - q,
                              child: _WorkoutStrip(
                                compact: workout.width < 235,
                                preview: widget.preview,
                              ),
                            ),
                          ),
                        ),
                        Positioned.fromRect(
                          rect: tabs,
                          child: IgnorePointer(
                            ignoring: widget.searching,
                            child: Opacity(
                              opacity: 1 - q,
                              child: PeakBottomNavigation(
                                controller: widget.controller,
                                currentIndex: widget.currentIndex,
                                onSelected: widget.onSelected,
                                fold: t,
                              ),
                            ),
                          ),
                        ),
                      ],
                      Positioned.fromRect(
                        rect: field,
                        child: GlassPanel(
                          key: const ValueKey('dock-search'),
                          soft: true,
                          raised: true,
                          radius: field.height / 2,
                          tint: GlassPanel.rail,
                          interactive: true,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (reveal < 1)
                                Align(
                                  alignment: Alignment(-q, 0),
                                  child: Opacity(
                                    opacity: 1 - reveal,
                                    child: SizedBox(
                                      width: diameter,
                                      height: diameter,
                                      child: IconButton(
                                        tooltip: 'Поиск',
                                        onPressed: widget.onSearch,
                                        icon: Icon(
                                          Icons.search_rounded,
                                          shadows: style.textShadows,
                                          color: Colors.white,
                                          size: 24,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (reveal > 0)
                                Opacity(
                                  opacity: reveal,
                                  child: _SearchField(
                                    controller: widget.query,
                                    autofocus: widget.searching,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

// The preview scrolls. Its final position in the backdrop texture is only
// available after layout, when Flutter resolves the filter for painting.
class _LensFilter implements ImageFilterConfig {
  const _LensFilter(this.create);
  final ui.ImageFilter Function() create;
  @override
  ui.ImageFilter resolve(ImageFilterContext context) => create();
  @override
  ui.ImageFilter? get filter => null;
  @override
  String get debugShortDescription => 'Dock lens';
}

class _DockClip extends CustomClipper<Path> {
  const _DockClip(this.tabs, this.workout, this.search, this.open);
  final Rect tabs, workout, search;
  final double open;
  @override
  Path getClip(Size size) {
    final path = Path();
    for (final r in [if (open < 1) tabs, if (open < 1) workout, search]) {
      path.addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)));
    }
    return path;
  }

  @override
  bool shouldReclip(_DockClip old) =>
      old.tabs != tabs ||
      old.workout != workout ||
      old.search != search ||
      (old.open == 1) != (open == 1);
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.autofocus});
  final bool autofocus;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextField(
    key: const ValueKey('quick-search-input'),
    style: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w500,
      shadows: GlassStyle.of(context).textShadows,
    ),
    autofocus: autofocus,
    controller: controller,
    textAlignVertical: TextAlignVertical.center,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      prefixIconConstraints: const BoxConstraints.tightFor(
        width: 54,
        height: 64,
      ),
      prefixIcon: const Icon(Icons.search_rounded, color: GlassPanel.label),
      suffixIcon: ValueListenableBuilder(
        valueListenable: controller,
        builder: (_, value, _) => value.text.isEmpty
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(right: Space.inset),
                child: IconButton(
                  onPressed: controller.clear,
                  tooltip: 'Очистить',
                  icon: const Icon(Icons.cancel, size: 26),
                ),
              ),
      ),
      suffixIconConstraints: const BoxConstraints(),
      isDense: true,
      contentPadding: EdgeInsets.zero,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      hintText: 'Поиск',
      hintStyle: TextStyle(
        color: GlassPanel.label,
        shadows: GlassStyle.of(context).textShadows,
      ),
    ),
  );
}

class _WorkoutStrip extends StatelessWidget {
  const _WorkoutStrip({required this.compact, required this.preview});
  final bool preview;
  final bool compact;
  @override
  Widget build(BuildContext context) => live(() {
    final draft = preview ? null : diary.draft;
    final day = WorkoutDay(diary, today(), today: today());
    final name = preview ? 'Начать тренировку' : day.startLabel;
    final paused = draft?.paused != null;
    return WorkoutButton(
      label: name,
      overGlass:
          GlassStyle.of(context).transparency > 0 &&
          !MediaQuery.highContrastOf(context),
      onPressed: () => openWorkoutChoice(context, day),
      compact: compact,
      paused: paused,
      onPause: draft != null && !draft.logged
          ? () => store.change((journal) => journal.draft?.togglePause(nowMs()))
          : null,
    );
  });
}
