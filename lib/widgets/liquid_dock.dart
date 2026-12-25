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
  static double extent(BuildContext c) =>
      height + (MediaQuery.textScalerOf(c).scale(17) - 17).clamp(0, 40) * 2.5;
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
  late final motion = Listenable.merge([fold, search, widget.controller]);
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
    _DockClip clip,
    double ratio,
    double bottom,
    Size viewport,
  ) {
    final program = _program;
    if (program == null) return blur;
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
      final sigma = 6.7 * percent / defaultGlass.blur;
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
        final filtered =
            !MediaQuery.highContrastOf(context) &&
            GlassStyle.of(context).filtersEnabled;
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
            final controller = widget.controller;
            final page =
                controller.hasClients &&
                    controller.position.hasContentDimensions
                ? controller.page ?? widget.currentIndex.toDouble()
                : widget.currentIndex.toDouble();
            final home = widget.preview
                ? 0.0
                : (1 - (page - 1).abs()).clamp(0.0, 1.0);
            final diameter = ui.lerpDouble(64, 50, t)!;
            final tabWidth = ui.lerpDouble(w - diameter - gap, diameter, t)!;
            final tabs = Rect.fromLTWH(0, h - diameter, tabWidth, diameter);
            final workout = Rect.lerp(
              Rect.fromLTWH(0, 4 * (1 - home), w, h - 74 - 4 * (1 - home)),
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
              Rect.fromLTWH(0, h - 60, w, 60),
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
                        filter: _backdrop(
                          clip,
                          ratio,
                          bottom,
                          view.physicalSize,
                        ),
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
                                home: home,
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
                          tint: const Color(0x4053575D),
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
                                    onClose: widget.onSearch,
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
  const _SearchField({
    required this.controller,
    required this.onClose,
    required this.autofocus,
  });
  final bool autofocus;
  final TextEditingController controller;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      gap(16),
      const Icon(Icons.search_rounded, color: Colors.white70),
      gap(8),
      Expanded(
        child: TextField(
          key: const ValueKey('quick-search-input'),
          autofocus: autofocus,
          controller: controller,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            isCollapsed: true,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            hintText: 'Поиск',
            hintStyle: TextStyle(color: Colors.white70),
          ),
        ),
      ),
      ValueListenableBuilder(
        valueListenable: controller,
        builder: (_, value, _) => value.text.isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                onPressed: controller.clear,
                tooltip: 'Очистить',
                icon: const Icon(Icons.cancel, size: 18),
              ),
      ),
      gap(4),
    ],
  );
}

class _WorkoutStrip extends StatelessWidget {
  const _WorkoutStrip({
    required this.compact,
    required this.home,
    required this.preview,
  });
  final double home;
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
    final name = preview
        ? "Начать тренировку"
        : draft != null
        ? draft.logged
              ? 'Продолжить запись'
              : 'Продолжить тренировку'
        : booking != null
        ? 'Начать тренировку'
        : planned
        ? 'Начать по плану'
        : 'Начать тренировку';
    final paused = draft?.paused != null;
    final ink = Color.lerp(Colors.white, AppColors.ink, home)!;
    final active = draft != null && !draft.logged;
    final large = MediaQuery.textScalerOf(context).scale(17) > 22 && !compact;
    final roomy =
        !large && MediaQuery.sizeOf(context).width >= 375 && draft == null;
    final text = Text(
      compact && draft != null ? 'Продолжить' : name,
      textAlign: large ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        fontSize: compact ? 15 : 16 + home,
        fontWeight: FontWeight.w700,
      ),
    );
    return GlassPanel(
      key: const ValueKey('workout-accessory'),
      radius: 48,
      raised: true,
      interactive: true,
      tint: const Color(0x4053575D),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              for (final color in AppColors.amber)
                color.withValues(alpha: home),
            ],
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () =>
                    start(context, day, planned: planned, initial: booking),
                style: FilledButton.styleFrom(
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 48),
                  padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 16),
                  backgroundColor: Colors.transparent,
                  foregroundColor: ink,
                  splashFactory: NoSplash.splashFactory,
                ),
                child: Row(
                  children: [
                    if (!compact) ...[
                      if (roomy) SizedBox(width: 54 * home),
                      Icon(
                        Icons.fitness_center_rounded,
                        color: Color.lerp(orange, AppColors.ink, home),
                        size: 21,
                      ),
                      gap(10),
                    ],
                    Expanded(
                      child: Semantics(
                        label: name,
                        excludeSemantics: true,
                        child: LayoutBuilder(
                          builder: (_, constraints) => FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: roomy
                                ? Alignment.centerLeft
                                : Alignment.center,
                            child: large
                                ? SizedBox(
                                    width: constraints.maxWidth,
                                    child: text,
                                  )
                                : text,
                          ),
                        ),
                      ),
                    ),
                    if (!active) const Icon(Icons.play_arrow_rounded, size: 25),
                  ],
                ),
              ),
            ),
            if (active)
              IconButton(
                tooltip: paused ? 'Возобновить занятие' : 'Пауза занятия',
                icon: Icon(
                  paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  color: ink,
                ),
                onPressed: () => store.change(
                  (journal) => journal.draft?.togglePause(nowMs()),
                ),
              ),
          ],
        ),
      ),
    );
  });
}
