import 'dart:ui' as ui;
import '../ui.dart';
import '../screens/workout.dart';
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
  (_DockClip, double, double, Size)? _geometry;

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
    double bottom,
    Size viewport,
  ) {
    final old = _geometry;
    if (old != null &&
        !clip.shouldReclip(old.$1) &&
        old.$2 == ratio &&
        old.$3 == bottom &&
        old.$4 == viewport) {
      return _filter!;
    }
    final bounds = clip.open == 1
        ? clip.search
        : clip.tabs.expandToInclude(clip.workout).expandToInclude(clip.search);
    final previous = _shader;
    final shader = program.fragmentShader();
    int index = 2; // The engine supplies the first two floats (texture size).
    for (final value in [bounds.width, bounds.height, bottom, 1.0]) {
      shader.setFloat(index++, value * ratio);
    }
    shader.setFloat(index++, viewport.width);
    shader.setFloat(index++, viewport.height);
    for (final rect in [clip.tabs, clip.workout, clip.search]) {
      final r = clip.open == 1 ? clip.search : rect;
      for (final value in [
        r.center.dx - bounds.left,
        r.center.dy - bounds.top,
        r.width / 2,
        r.height / 2,
      ]) {
        shader.setFloat(index++, value * ratio);
      }
    }
    _geometry = (clip, ratio, bottom, viewport);
    _shader = shader;
    _filter = ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(shader),
      inner: blur,
    );
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    return _filter!;
  }

  late ui.ImageFilter blur;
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
      blur = ui.ImageFilter.blur(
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
        final filtered =
            !MediaQuery.highContrastOf(context) && style.filtersEnabled;
        final program = MediaQuery.disableAnimationsOf(context)
            ? null
            : _program;
        final extra =
            ((style.transparency - defaultGlass.transparency) /
                    (100 - defaultGlass.transparency))
                .clamp(0.0, 1.0);
        final view = View.of(context);
        final ratio = MediaQuery.devicePixelRatioOf(context);
        // Scaffold already resizes the body when the keyboard opens.
        final bottom =
            MediaQuery.paddingOf(context).bottom +
            8 +
            view.viewInsets.bottom / ratio;
        final w = bounds.maxWidth;
        final h = LiquidDock.extent(context);
        const gap = 8.0;
        return AnimatedBuilder(
          animation: motion,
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
            final diameter = ui.lerpDouble(64, 50, t)!;
            final tabWidth = ui.lerpDouble(w - diameter - gap, diameter, t)!;
            final tabs = Rect.fromLTWH(0, h - diameter, tabWidth, diameter);
            final workout = Rect.lerp(
              Rect.fromLTWH(0, 0, w, h - 74),
              Rect.fromLTWH(50 + gap, h - 50, w - 100 - gap * 2, 50),
              move,
            )!;
            final circle = Rect.fromLTWH(
              w - diameter,
              h - diameter,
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
                        filter: program == null
                            ? blur
                            : _backdrop(
                                program,
                                clip,
                                ratio,
                                bottom,
                                view.physicalSize,
                              ),
                        // Without the shader's luminance compression, even
                        // maximum transparency must protect the tab captions.
                        child: program == null
                            ? ColoredBox(
                                color: Colors.black.withValues(
                                  alpha: .44 + .30 * extra,
                                ),
                              )
                            : const SizedBox.expand(),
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
                                        icon: const Icon(
                                          Icons.search_rounded,
                                          color: Colors.white,
                                          size: 28,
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
    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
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
      hintStyle: const TextStyle(color: GlassPanel.label),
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
    final day = today();
    final planned =
        draft == null &&
        diary.slot(day) != null &&
        diary.linked(day) == null &&
        !diary.stopped(day);
    final booking = diary.bookings[day];
    final name = draft != null
        ? draft.logged
              ? 'Продолжить запись'
              : 'Продолжить тренировку'
        : !preview && booking == null && planned
        ? 'Начать по плану'
        : 'Начать тренировку';
    final paused = draft?.paused != null;
    return WorkoutButton(
      label: name,
      overGlass:
          GlassStyle.of(context).filtersEnabled &&
          !MediaQuery.highContrastOf(context),
      onPressed: () => start(context, day, planned: planned, initial: booking),
      compact: compact,
      paused: paused,
      onPause: draft != null && !draft.logged
          ? () => store.change((journal) => journal.draft?.togglePause(nowMs()))
          : null,
    );
  });
}
