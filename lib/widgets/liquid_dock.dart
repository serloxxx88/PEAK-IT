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
  });
  static const height = 118.0;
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
    height: LiquidDock.height,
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
            9 +
            view.viewInsets.bottom / ratio;
        final w = bounds.maxWidth;
        const h = LiquidDock.height;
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
            final diameter = ui.lerpDouble(62, 50, t)!;
            final tabWidth = ui.lerpDouble(w - diameter - gap, diameter, t)!;
            final tabs = Rect.fromLTWH(0, h - diameter, tabWidth, diameter);
            final workout = Rect.lerp(
              Rect.fromLTWH(0, 0, w, 49),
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
              Rect.fromLTWH(0, h - 56, w, 56),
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
                              child: workout.width < 235
                                  ? const _WorkoutStrip(compact: true)
                                  : const _WorkoutStrip(compact: false),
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
      IconButton(
        onPressed: onClose,
        tooltip: 'Закрыть поиск',
        icon: const Icon(Icons.close_rounded),
      ),
      gap(4),
    ],
  );
}

class _WorkoutStrip extends StatelessWidget {
  const _WorkoutStrip({required this.compact});
  final bool compact;
  @override
  Widget build(BuildContext context) => live(() {
    final draft = diary.draft;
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
        : booking != null
        ? 'Начать тренировку'
        : planned
        ? 'Начать по плану'
        : 'Начать тренировку';
    final paused = draft?.paused != null;
    return GlassPanel(
      key: const ValueKey('workout-accessory'),
      radius: 25,
      raised: true,
      interactive: true,
      tint: const Color(0x4053575D),
      child: Row(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: () =>
                  start(context, day, planned: planned, initial: booking),
              style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                minimumSize: const Size(0, 48),
                padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 13),
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                splashFactory: NoSplash.splashFactory,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.fitness_center_rounded,
                    color: orange,
                    size: compact ? 18 : 22,
                  ),
                  gap(compact ? 6 : 9),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            draft != null && compact ? 'К тренировке' : name,
                            style: TextStyle(
                              fontSize: compact ? 14 : 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (draft != null)
                            label(
                              paused
                                  ? 'На паузе'
                                  : workingSets(draft.work.length),
                              size: 11,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (draft == null || draft.logged)
                    const Icon(Icons.play_arrow_rounded, size: 27),
                ],
              ),
            ),
          ),
          if (draft != null && !draft.logged)
            IconButton(
              tooltip: paused ? 'Возобновить занятие' : 'Пауза занятия',
              icon: Icon(
                paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                color: Colors.white,
              ),
              onPressed: () => store.change(
                (journal) => journal.draft?.togglePause(nowMs()),
              ),
            ),
        ],
      ),
    );
  });
}
