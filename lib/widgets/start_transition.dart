import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../store.dart';
import 'start_motion.dart';
import 'start_painter.dart';
import 'sunrise.dart';

export 'start_motion.dart' show StartArt;

class StartTransition extends StatefulWidget {
  const StartTransition({
    super.key,
    required this.dawn,
    required this.art,
    required this.login,
    required this.category,
    required this.home,
  });
  final Animation<double> dawn;
  final StartArt art;
  final String login, category;
  final Widget home;
  @override
  State<StartTransition> createState() => _StartTransitionState();
}

class _StartTransitionState extends State<StartTransition>
    with SingleTickerProviderStateMixin {
  static int _serial = 0;
  late final _clock = WidgetsBinding.instance.samplingClock.stopwatch();
  late final Ticker _ticker;
  late final AppLifecycleListener _life;
  final _time = ValueNotifier<double>(0);
  StartMotion get _motion => widget.art.motion;
  int? _pointer;
  Duration _down = Duration.zero;
  int _session = 0, _phase = -1, _wait = 0;
  double _returnFrom = 0;
  bool _ready = false,
      _confirmed = false,
      _returning = false,
      _paused = false,
      _done = false;
  bool _waiting = false, _loading = false, _failed = false, _sent = false;
  Timer? _loadingDelay, _timeout;
  int _paintAttempt = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _advance(_clock.elapsedMilliseconds));
    _life = AppLifecycleListener(
      onInactive: _interrupt,
      onHide: _interrupt,
      onResume: _resume,
    );
    widget.dawn.addStatusListener(_onDawn);
  }

  void _onDawn(AnimationStatus s) {
    if (s == AnimationStatus.completed && mounted) setState(() {});
  }

  void _painted(int attempt) {
    if (!mounted || _done || _ready || _paintAttempt != attempt) return;
    _ready = true;
    if (_waiting && !_paused) _continue();
  }

  Future<void> _send(String command, Object data) async {
    try {
      await local.invokeMethod<void>(command, data);
    } on PlatformException {
      // A missing or unavailable actuator must never block the transition.
    } on MissingPluginException {
      // The visual timeline is independent of device support.
    }
  }

  void _play(int phase, int elapsed) {
    if (_phase >= phase) return;
    _phase = phase;
    if (!store.data.vibrate) return;
    final section = _motion.section(_session, phase, elapsed);
    if ((section['events'] as List).isEmpty) return;
    _sent = true;
    unawaited(_send('holdHaptics', section));
  }

  void _stopMotor() {
    if (!_sent) return;
    _sent = false;
    unawaited(_send('stopHoldHaptics', _session));
  }

  void _start(PointerDownEvent event) {
    if (_done ||
        _confirmed ||
        _pointer != null ||
        !widget.dawn.isCompleted ||
        event.buttons != kPrimaryButton ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _pointer = event.pointer;
    _down = event.timeStamp;
    _session = ++_serial;
    _phase = -1;
    _returning = false;
    _time.value = 0;
    _clock
      ..reset()
      ..start();
    _play(0, 0);
    if (!_ticker.isActive) _ticker.start();
  }

  void _release(PointerEvent e) {
    if (_pointer != e.pointer || _confirmed) return;
    // Both stamps belong to the same input clock. Tests and synthetic events
    // may supply no timestamps, in which case use the monotonic stopwatch.
    final duration = e.timeStamp - _down;
    final elapsed = duration > Duration.zero
        ? duration.inMilliseconds
        : _clock.elapsedMilliseconds;
    if (elapsed >= _motion.hold) {
      _advance(math.max(elapsed, _clock.elapsedMilliseconds));
    } else {
      _cancel();
    }
  }

  void _cancel() {
    if (_confirmed || _pointer == null) return;
    _pointer = null;
    _stopMotor();
    _returnFrom = _time.value;
    _returning = true;
    _clock.reset();
    _time.value = -_returnFrom;
  }

  void _advance(int elapsed) {
    if (_done || _paused || _waiting) return;
    if (_returning) {
      if (elapsed >= 190) {
        _time.value = 0;
        _ticker.stop();
        _clock.stop();
        _returning = false;
      } else {
        _time.value = -_returnFrom * math.pow(1 - elapsed / 190, 3);
      }
      return;
    }
    final m = _motion;
    if (!_confirmed && elapsed >= m.hold) {
      _confirm();
      _play(1, elapsed - m.hold);
    }
    final t = math.max(_confirmed ? m.hold : 0, elapsed - _wait);
    if (t >= m.collapse) {
      if (!_ready) {
        _time.value = m.collapse.toDouble();
        _awaitHome();
        return;
      }
      if (t >= m.end) {
        _finish();
        return;
      }
      _play(2, t - m.collapse);
    }
    _time.value = t.toDouble();
  }

  void _confirm() {
    _pointer = null;
    _time.value = _motion.hold.toDouble();
    setState(() => _confirmed = true);
  }

  void _activate() {
    if (_done || _confirmed || !widget.dawn.isCompleted) return;
    _stopMotor();
    _ticker.stop();
    _clock.stop();
    _confirm();
    if (_ready) {
      _finish();
    } else {
      _time.value = _motion.collapse.toDouble();
      _awaitHome();
    }
  }

  void _awaitHome() {
    _ticker.stop();
    setState(() {
      _waiting = true;
      _failed = false;
    });
    // Keep the fully opaque frame still for a short delay. After a longer
    // wait switch to ordinary loading, with no late collapse or click.
    _loadingDelay = Timer(const Duration(milliseconds: 450), () {
      if (!mounted || _ready) return;
      _stopMotor();
      setState(() => _loading = true);
    });
    _timeout = Timer(const Duration(seconds: 3), () {
      if (mounted && !_ready) setState(() => _failed = true);
    });
  }

  void _continue() {
    _loadingDelay?.cancel();
    _timeout?.cancel();
    if (_loading || !_clock.isRunning) {
      _finish();
      return;
    }
    _wait = _clock.elapsedMilliseconds - _motion.collapse;
    setState(() => _waiting = false);
    _play(2, 0);
    _ticker.start();
  }

  void _finish() {
    if (_done) return;
    _loadingDelay?.cancel();
    _timeout?.cancel();
    _ticker.stop();
    _clock.stop();
    _stopMotor();
    setState(() => _done = true);
  }

  void _interrupt() {
    if (_done) return;
    if (!_confirmed &&
        _pointer != null &&
        _clock.elapsedMilliseconds >= _motion.hold) {
      _confirm();
    }
    if (!_confirmed) {
      _cancel();
      return;
    }
    _paused = true;
    _ticker.stop();
    _clock.stop();
    _stopMotor();
  }

  void _resume() {
    if (!_paused || _done) return;
    _paused = false;
    if (_ready) {
      _finish();
    } else if (!_waiting) {
      _awaitHome();
    }
  }

  @override
  void dispose() {
    widget.dawn.removeStatusListener(_onDawn);
    _loadingDelay?.cancel();
    _timeout?.cancel();
    _life.dispose();
    _stopMotor();
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  Widget _control(bool reduced) {
    Widget button = const SizedBox.expand();
    if (reduced) {
      button = GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _activate,
        child: button,
      );
    } else {
      button = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _start,
        onPointerUp: _release,
        onPointerCancel: _release,
        onPointerMove: (e) {
          if ((e.localPosition - const Offset(60, 60)).distance > 84) {
            _release(e);
          }
        },
        child: button,
      );
    }
    return Semantics(
      key: const ValueKey('start-hold'),
      button: true,
      label: 'Начать',
      onTap: _activate,
      child: FocusableActionDetector(
        autofocus: true,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: button,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: _done,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_done && !_confirmed) {
          if (_pointer != null && _clock.elapsedMilliseconds >= _motion.hold) {
            _advance(_clock.elapsedMilliseconds);
          } else {
            _cancel();
          }
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: !_done,
            child: ExcludeSemantics(
              excluding: !_done,
              child: IgnorePointer(
                ignoring: !_done,
                child: RepaintBoundary(
                  child: CustomPaint(
                    foregroundPainter: _done
                        ? null
                        : _HomeFrame(_paintAttempt, _painted),
                    child: widget.home,
                  ),
                ),
              ),
            ),
          ),
          if (!_done)
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final layout = StartLayout(
                      box.biggest,
                      MediaQuery.viewPaddingOf(context),
                      MediaQuery.textScalerOf(context),
                    );
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (!_confirmed) ...[
                          const ColoredBox(color: nightColor),
                          Positioned.fromRect(
                            rect: layout.mountain,
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: SunrisePainter(widget.dawn),
                              ),
                            ),
                          ),
                          Semantics(
                            container: true,
                            label:
                                'Аккаунт создан. ${widget.login}. Весовая категория ${widget.category}',
                          ),
                        ],
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: StartPainter(
                              art: widget.art,
                              layout: layout,
                              time: _time,
                              dawn: widget.dawn,
                              login: widget.login,
                              category: widget.category,
                              reduced: reduced,
                            ),
                          ),
                        ),
                        if (!_confirmed && widget.dawn.isCompleted)
                          Positioned.fromRect(
                            rect: Rect.fromCenter(
                              center: layout.origin,
                              width: 120,
                              height: 120,
                            ),
                            child: _control(reduced),
                          ),
                        if (_loading)
                          ColoredBox(
                            color: nightColor,
                            child: Center(
                              child: _failed
                                  ? TextButton(
                                      onPressed: () {
                                        _paintAttempt++;
                                        _awaitHome();
                                      },
                                      child: const Text(
                                        'Повторить открытие главной',
                                      ),
                                    )
                                  : const CircularProgressIndicator(
                                      semanticsLabel: 'Открываем главную',
                                    ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A constructed or laid-out page can still be waiting for its first paint.
class _HomeFrame extends CustomPainter {
  _HomeFrame(this.attempt, this.painted);
  final int attempt;
  final ValueChanged<int> painted;
  bool _reported = false;

  @override
  void paint(Canvas canvas, Size size) {
    if (_reported || size.isEmpty) return;
    _reported = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => painted(attempt));
  }

  @override
  bool shouldRepaint(_HomeFrame oldDelegate) => oldDelegate.attempt != attempt;
}
