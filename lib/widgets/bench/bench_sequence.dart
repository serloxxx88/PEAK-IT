import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../home_rating.dart';

enum _Step { dawn, waiting, running, finale, leaving, done }

const _exitDuration = 1630;
double _homeFade(double fraction) => _BenchSequenceState._flow(
  290,
  _exitDuration.toDouble(),
  fraction * _exitDuration,
);

/// Wrap the single, live NavigationShell. Put ratingKey on the actual HomeRating.
/// success contains the mountain, wordmark, login and weight class, without controls.
class BenchSequence extends StatefulWidget {
  const BenchSequence({
    super.key,
    required this.dawn,
    required this.success,
    required this.home,
    required this.ratingKey,
    required this.badge,
    required this.vibrate,
    required this.sound,
  });
  final Animation<double> dawn;
  final Widget success, home;
  final GlobalKey ratingKey;
  final Widget Function(double glow) badge;
  final bool vibrate, sound;

  @override
  State<BenchSequence> createState() => _BenchSequenceState();
}

class _BenchSequenceState extends State<BenchSequence>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _channel = MethodChannel('peakit/bench31');
  static int _serial = 0;
  static int? _owner;
  final _session = ++_serial;
  final _stack = GlobalKey();
  final _plateKey = GlobalKey(), _discKey = GlobalKey();
  final _clock = ValueNotifier<int>(0);
  late final AnimationController _anim;
  _Step _step = _Step.dawn;
  int _index = 0;
  int? _texture;
  bool _ready = false, _introStarted = false, _reduced = false;
  bool _interrupted = false, _continueClock = false;
  Rect? _rating, _plate, _disc;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _anim =
        AnimationController(
            vsync: this,
            animationBehavior: AnimationBehavior.preserve,
          )
          ..addListener(
            () => _clock.value =
                (_anim.value * (_anim.duration?.inMilliseconds ?? 0)).round(),
          )
          ..addStatusListener((s) {
            if (s == AnimationStatus.completed && _step == _Step.leaving) {
              _finish();
            }
          });
    widget.dawn.addStatusListener(_dawn);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _dawn(widget.dawn.status);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (reduce && !_reduced && _step != _Step.dawn && _step != _Step.done) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fallback();
      });
    }
    _reduced = reduce;
  }

  @override
  void didUpdateWidget(BenchSequence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dawn != widget.dawn) {
      oldWidget.dawn.removeStatusListener(_dawn);
      widget.dawn.addStatusListener(_dawn);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dawn(widget.dawn.status);
      });
    }
    if (_owner == _session &&
        (oldWidget.sound != widget.sound ||
            oldWidget.vibrate != widget.vibrate)) {
      unawaited(_call('settings'));
    }
  }

  void _dawn(AnimationStatus s) {
    if (!mounted || !s.isCompleted || _step != _Step.dawn || _interrupted) {
      return;
    }
    if (_reduced) {
      _fallback();
      return;
    }
    _step = _Step.waiting;
    _owner = _session;
    _channel.setMethodCallHandler(_event);
    unawaited(_open());
  }

  Future<void> _open() async {
    final id = await _call('open');
    if (!mounted || _owner != _session) return;
    if (id is! int) {
      _fallback();
      return;
    }
    _texture = id;
    await _call('prepare');
  }

  Future<Object?> _call(String method, [String? file]) async {
    try {
      final operation = _channel.invokeMethod<Object?>(method, {
        'session': _session,
        'index': _index,
        'vibrate': widget.vibrate,
        'sound': widget.sound,
        'file': ?file,
      });
      if (method == 'close') return await operation;
      return await operation.timeout(const Duration(seconds: 4));
    } catch (_) {
      if (mounted &&
          _owner == _session &&
          const ['prepare', 'play', 'open', 'resume'].contains(method)) {
        _fallback();
      }
      return null;
    }
  }

  void _time(int length, [int position = 0]) {
    _anim.stop();
    _anim.duration = Duration(milliseconds: length);
    _anim.forward(from: (position / length).clamp(0, 1));
    if (_interrupted) {
      _continueClock = true;
      _anim.stop();
    }
  }

  Future<void> _event(MethodCall call) async {
    final data = call.arguments as Map;
    if (!mounted ||
        _owner != _session ||
        data['session'] != _session ||
        data['index'] != _index) {
      return;
    }
    switch (call.method) {
      case 'failed':
        _fallback();
      case 'ready':
        if (_step != _Step.waiting) return;
        setState(() => _ready = true);
        if (_index == 0) _play();
      case 'firstFrame':
        if (_index != 0 || _step != _Step.running || _introStarted) return;
        _introStarted = true;
        _time(3600, data['position'] as int);
      case 'complete':
        if (_step != _Step.running) return;
        if (_index == 6) {
          _measure();
          setState(() => _step = _Step.finale);
          _time(8640);
          if (widget.sound) unawaited(_call('sound', 'finale.m4a'));
        } else {
          setState(() {
            _step = _Step.waiting;
            _index++;
            _ready = false;
          });
          unawaited(_call('prepare'));
        }
    }
  }

  void _play() {
    if (!_ready || _step != _Step.waiting || _interrupted) return;
    setState(() {
      _ready = false;
      _step = _Step.running;
    });
    if (_index != 0) _time(360);
    unawaited(_call('play'));
  }

  void _measure() {
    _rating = _bounds(widget.ratingKey);
    _plate = _bounds(_plateKey);
    _disc = _bounds(_discKey);
  }

  Rect? _bounds(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final stack = _stack.currentContext?.findRenderObject();
    if (box is RenderBox &&
        stack is RenderBox &&
        box.attached &&
        box.hasSize &&
        stack.hasSize &&
        !box.size.isEmpty) {
      final a = stack.globalToLocal(box.localToGlobal(Offset.zero));
      final b = stack.globalToLocal(
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      );
      if (a.isFinite && b.isFinite) return Rect.fromPoints(a, b);
    }
    return null;
  }

  void _fallback() {
    if (_step == _Step.done) return;
    if (_step == _Step.leaving) {
      _finish();
      return;
    }
    _release();
    _anim.stop();
    _continueClock = false;
    _measure();
    setState(() {
      _step = _Step.finale;
      _texture = null;
      _clock.value = 8640;
    });
  }

  void _start() {
    if (_step != _Step.finale || _clock.value < 8640 || _interrupted) return;
    if (_reduced || _texture == null) {
      _finish();
      return;
    }
    setState(() => _step = _Step.leaving);
    _time(_exitDuration);
    if (widget.sound) unawaited(_call('sound', 'start.m4a'));
  }

  void _finish() {
    if (!mounted || _step == _Step.done) return;
    _release();
    setState(() => _step = _Step.done);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_step == _Step.done) return;
    if (state != AppLifecycleState.resumed) {
      if (_interrupted) return;
      _interrupted = true;
      _continueClock = _anim.isAnimating;
      _anim.stop();
      if (_owner == _session) unawaited(_call('pause'));
    } else {
      _interrupted = false;
      if (_owner == _session) unawaited(_call('resume'));
      if (_continueClock) {
        _continueClock = false;
        _anim.forward();
      }
      if (_index == 0 && _ready) _play();
      _dawn(widget.dawn.status);
    }
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _step != _Step.done) setState(_measure);
    });
  }

  void _release() {
    if (_owner != _session) return;
    unawaited(_call('close'));
    _owner = null;
    _channel.setMethodCallHandler(null);
  }

  @override
  void dispose() {
    _release();
    widget.dawn.removeStatusListener(_dawn);
    WidgetsBinding.instance.removeObserver(this);
    _anim.dispose();
    _clock.dispose();
    super.dispose();
  }

  static double _ease(double a, double b, num t) {
    final u = ((t - a) / (b - a)).clamp(0.0, 1.0);
    return u * u * (3 - 2 * u);
  }

  static double _flow(double a, double b, num t) {
    final u = ((t - a) / (b - a)).clamp(0.0, 1.0);
    return .62 * _ease(a, b, t) + .38 * u * u * u * (10 + u * (6 * u - 15));
  }

  Widget _button(
    Size size,
    String title,
    VoidCallback? tap,
    double alpha, [
    double scale = 1,
  ]) {
    final safe = MediaQuery.viewPaddingOf(context);
    final width = math.min(size.width * 346 / 402, 420.0);
    final bottom = math.max(safe.bottom + 12, size.height * 118 / 874);
    return Positioned(
      left: (size.width - width) / 2,
      width: width,
      bottom: bottom,
      child: Opacity(
        opacity: alpha,
        child: Transform.scale(
          scale: scale,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xffffb780),
                  Color(0xff974519),
                  Color(0xff431e0d),
                  Color(0xff9c541d),
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(1),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xff513023),
                      Color(0xff372014),
                      Color(0xff24130e),
                    ],
                  ),
                ),
                child: TextButton(
                  key: ValueKey(
                    title == 'Начать' ? 'bench-start' : 'bench-press',
                  ),
                  autofocus: tap != null,
                  onPressed: tap,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xffffa35f),
                    disabledForegroundColor: const Color(0xffffa35f),
                    minimumSize: const Size(0, 50),
                    enableFeedback: false,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay(BuildContext context, BoxConstraints box) {
    final size = box.biggest;
    final unit = math.min(size.width / 402, size.height / 874);
    final area = Alignment.center.inscribe(
      Size(402 * unit, 874 * unit),
      Offset.zero & size,
    );
    final post = _step == _Step.finale || _step == _Step.leaving;
    final leaving = _step == _Step.leaving;
    final ms = _clock.value;
    final t = leaving ? 8640 : ms;
    final alpha = leaving ? 1 - _homeFade(_anim.value) : 1.0;
    final end = leaving ? 1 - _ease(0, 730, ms) : 1.0;
    final panel = _rating;
    final drift = post ? _flow(800, 3450, t) : 0.0;
    final target = _plate;
    // The exported video is 804 x 1748, at 2x design resolution.
    final scale = (target?.height ?? 67) / 134;
    final landing = target == null
        ? area
        : (target.center - const Offset(641, 784) * scale) &
              (const Size(804, 1748) * scale);
    final frame = Rect.lerp(
      area,
      landing,
      drift,
    )!.translate(0, -68 * unit * drift * (1 - drift));
    final reveal = post ? _flow(5520, 6650, t) : 0.0;
    final active = _step == _Step.waiting && _ready && _index > 0;
    final first = _index == 0;
    final tap = _step == _Step.running && !first
        ? 1 - .05 * _ease(0, 93, t) * (1 - _ease(103, 270, t))
        : 1.0;
    final buttonAlpha = first
        ? .29 * _ease(2400, 3100, t)
        : _step == _Step.running
        ? (_index == 6 ? 1 - _ease(0, 360, t) : 1 - .71 * _ease(0, 240, t))
        : active
        ? 1.0
        : .29;
    final quoteTop = math.min(
      math.max((panel?.bottom ?? 0) + 16, size.height * .48),
      math.max(0.0, size.height * .66),
    );
    final lower = math.max(
      MediaQuery.viewPaddingOf(context).bottom + 12,
      size.height * 118 / 874,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _Shade(panel, alpha)),
        // Fade the complete scene as one layer. This keeps the frame's black
        // background and the empty area beside it identical during the reveal.
        if (reveal < 1)
          Opacity(
            opacity: 1 - reveal,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Colors.black),
                if (_texture != null)
                  Positioned.fromRect(
                    rect: frame,
                    child: Texture(textureId: _texture!),
                  ),
                if (post && _disc != null && t >= 3750)
                  Positioned.fromRect(
                    rect: _disc!,
                    child: Opacity(
                      opacity: _ease(3750, 4350, t),
                      child: widget.badge(_ease(4600, 5350, t)),
                    ),
                  ),
              ],
            ),
          ),
        if (!post) ...[
          if (first)
            Opacity(opacity: 1 - _ease(850, 1600, t), child: widget.success),
          if (buttonAlpha > 0.001)
            _button(size, 'Выжать', active ? _play : null, buttonAlpha, tap),
        ] else ...[
          if (t >= 6650)
            Positioned(
              top: quoteTop,
              left: 12,
              right: 12,
              bottom: lower + 72,
              child: Opacity(
                opacity: end,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        opacity: _ease(6650, 7460, t),
                        child: const SizedBox(
                          width: 330,
                          child: Column(
                            children: [
                              Text(
                                'Больше не значит лучше. Нужно ровно столько, сколько требуется',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                'Майк Ментцер',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white54,
                                ),
                              ),
                              SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),
                      for (final (i, s) in const [
                        'Каждое великое достижение',
                        'когда-то было лишь',
                        'решением начать',
                      ].indexed)
                        Opacity(
                          opacity: _ease(6650 + i * 240, 7460 + i * 240, t),
                          child: Text(
                            s,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              height: 34 / 25.5,
                              letterSpacing: -.9,
                              fontSize: 25.5,
                              fontWeight: FontWeight.w700,
                              color: i == 2
                                  ? const Color(0xffff873e)
                                  : const Color(0xfff2f1f1),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (t >= 8000 && end > 0)
            _button(
              size,
              'Начать',
              !leaving && t >= 8640 ? _start : null,
              end * _ease(8000, 8640, t),
              leaving
                  ? 1 - .05 * _ease(0, 110, ms) * (1 - _ease(140, 410, ms))
                  : 1,
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = _step == _Step.done;
    return PopScope(
      canPop: done,
      child: Stack(
        key: _stack,
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: !done,
            child: ExcludeSemantics(
              excluding: !done,
              child: IgnorePointer(
                ignoring: !done,
                child: RatingAnchors(
                  plate: _plateKey,
                  disc: _discKey,
                  child: widget.home,
                ),
              ),
            ),
          ),
          if (!done)
            Material(
              type: MaterialType.transparency,
              child: ValueListenableBuilder<int>(
                valueListenable: _clock,
                builder: (context, _, child) =>
                    LayoutBuilder(builder: _overlay),
              ),
            ),
        ],
      ),
    );
  }
}

class _Shade extends CustomPainter {
  _Shade(this.slot, this.alpha);
  final Rect? slot;
  final double alpha;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint()..color = Colors.black.withValues(alpha: alpha);
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds);
    if (slot case final panel? when panel.overlaps(bounds)) {
      mask.addRect(panel.intersect(bounds));
    }
    canvas.drawPath(mask, paint);
  }

  @override
  bool shouldRepaint(_Shade old) => old.slot != slot || old.alpha != alpha;
}
