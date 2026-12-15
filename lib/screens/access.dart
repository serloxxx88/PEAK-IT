import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../accounts.dart';
import '../ui.dart';
import '../widgets/sunrise.dart';
import 'navigation_shell.dart';

part 'access_form.dart';

PageRoute<void> _fade(BuildContext context, Widget page, int ms) {
  final duration = Duration(
    milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : ms,
  );
  return PageRouteBuilder<void>(
    pageBuilder: (_, _, _) => page,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    transitionsBuilder: (_, progress, _, child) => FadeTransition(
      opacity: progress.drive(
        CurveTween(curve: const Cubic(.215, .61, .355, 1)),
      ),
      child: child,
    ),
  );
}

void _root(BuildContext context, Widget page, int ms) {
  Navigator.of(
    context,
  ).pushAndRemoveUntil(_fade(context, page, ms), (_) => false);
}

Future<void> switchProfile(BuildContext context) async {
  final current = store.profile;
  if (current == null) return;
  final guest = current.login == null;
  final confirmed = await confirm(
    context,
    guest
        ? 'Этот дневник останется на телефоне. Чтобы вернуться к нему, выберите «Продолжить без аккаунта». У каждого аккаунта свой дневник.'
        : 'Выйти из аккаунта ${current.login}? Дневник останется на телефоне. Для входа понадобятся логин и пароль.',
    yes: guest ? 'Продолжить' : 'Выйти',
  );
  if (!confirmed || !context.mounted || current != store.profile) return;
  try {
    if (!await store.signOut()) {
      hint('Дождитесь сохранения и повторите попытку.');
      return;
    }
    if (context.mounted) _root(context, const AccessScreen(), 140);
  } catch (_) {
    hint('Не удалось выйти. Попробуйте ещё раз.');
  }
}

/// The settings switch previews the same effect as the successful sign-in.
Future<void> sunriseHaptics(bool play, {int elapsedMs = sunriseCueMs}) async {
  final pulses = play ? sunrisePulses(elapsedMs) : null;
  if (pulses != null && pulses.isEmpty) return;
  try {
    await local.invokeMethod<void>('sunriseHaptics', pulses);
  } on MissingPluginException {
    // Platforms without the Android effect still play the visual sequence.
  } on PlatformException {
    // A hardware failure must not interrupt sign-in.
  }
}

/// R01 / R07 / R23 share the same landscape, logo and baseline.
class AccessScreen extends StatefulWidget {
  const AccessScreen({super.key, this.login, this.created = false});
  final String? login;
  final bool created;

  @override
  State<AccessScreen> createState() => _AccessScreenState();
}

class _AccessScreenState extends State<AccessScreen>
    with SingleTickerProviderStateMixin {
  late final _dawn = AnimationController(
    vsync: this,
    duration: sunriseDuration,
  );
  late final _reveal = _dawn.drive(CurveTween(curve: const Interval(.8, 1)));
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _hapticsStarted = false;
  bool _started = false, _leaving = false, _busy = false;
  bool get _success => widget.login != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_success || _started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _dawn.value = 1;
      if (!widget.created) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _open());
      }
    } else {
      if (diary.vibrate) {
        _lifecycle = AppLifecycleListener(
          // A password manager can briefly take focus without hiding the app.
          onInactive: () {
            if (_hapticsStarted) _silence();
          },
          onHide: _silence,
        );
        _dawn.addListener(_cueHaptics);
      }
      if (!widget.created) {
        _dawn.addListener(() {
          if (_dawn.value == 1) {
            _timer ??= Timer(const Duration(milliseconds: 540), _open);
          }
        });
      }
      _dawn.forward();
    }
  }

  // Follow the animation clock, including the first frame after navigation.
  // Android runs the entire intensity curve without per-frame platform calls.
  void _cueHaptics() {
    final elapsed = (_dawn.value * sunriseDuration.inMilliseconds).round();
    if (elapsed < sunriseCueMs) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == AppLifecycleState.inactive && !_dawn.isCompleted) return;
    _dawn.removeListener(_cueHaptics);
    if (_dawn.isCompleted ||
        !diary.vibrate ||
        state != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _hapticsStarted = true;
    unawaited(sunriseHaptics(true, elapsedMs: elapsed));
  }

  void _silence() {
    _dawn.removeListener(_cueHaptics);
    if (_hapticsStarted && !_dawn.isCompleted) unawaited(sunriseHaptics(false));
    _hapticsStarted = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _silence();
    _lifecycle?.dispose();
    _dawn.dispose();
    super.dispose();
  }

  void _open() {
    if (!mounted || _leaving || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _leaving = true;
    _silence();
    _root(
      context,
      const NavigationShell(),
      _success && !widget.created ? 230 : 250,
    );
  }

  void _form(bool create) {
    if (_busy || !ModalRoute.of(context)!.isCurrent) return;
    Navigator.of(
      context,
    ).push(_fade(context, _AccessForm(create: create), 140));
  }

  Future<void> _guest() async {
    if (_busy || !ModalRoute.of(context)!.isCurrent) return;
    setState(() => _busy = true);
    try {
      if (await store.enter(
        store.accounts.guest(),
        stillHere: () => mounted && ModalRoute.of(context)!.isCurrent,
        committing: () {},
      )) {
        _open();
        return;
      }
    } catch (_) {
      if (mounted) hint('Не удалось открыть дневник. Попробуйте ещё раз.');
    }
    if (mounted) setState(() => _busy = false);
  }

  List<Widget> _welcome(double factor) => [
    const _Heading('Дневник тренировок'),
    gap(20 * factor),
    const Text(
      'Создайте аккаунт для отдельного\nдневника на этом телефоне.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 16, height: 23 / 16, color: muted),
    ),
    gap(53 * factor),
    action(
      'Создать аккаунт',
      _busy ? null : () => _form(true),
      warm: true,
      forward: true,
      height: 52,
    ),
    gap(),
    action(
      'Войти',
      _busy ? null : () => _form(false),
      warm: true,
      primary: false,
      height: 52,
    ),
    gap(24 * factor),
    TextButton(
      onPressed: _busy ? null : _guest,
      style: TextButton.styleFrom(
        foregroundColor: muted,
        minimumSize: const Size(0, 50),
      ),
      child: const Text(
        'Продолжить без аккаунта',
        style: TextStyle(fontSize: 15),
      ),
    ),
  ];

  List<Widget> _result(double factor) => [
    gap(9),
    _Heading(widget.created ? 'Аккаунт создан' : 'С возвращением!'),
    gap(27 * factor),
    const Text(
      'Вы вошли как',
      textAlign: TextAlign.center,
      style: TextStyle(color: muted, fontSize: 16, height: 19 / 16),
    ),
    gap(10),
    Text(
      widget.login!,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 21,
        height: 25 / 21,
      ),
    ),
    gap(100 * factor),
    if (widget.created)
      AnimatedBuilder(
        animation: _reveal,
        builder: (_, child) => IgnorePointer(
          ignoring: _reveal.value == 0,
          child: Opacity(opacity: _reveal.value, child: child),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            action(
              'Открыть дневник',
              _open,
              warm: true,
              forward: true,
              height: 52,
            ),
            gap(26 * factor),
            label('Аватар можно изменить в профиле.', align: TextAlign.center),
          ],
        ),
      )
    else
      const Padding(
        padding: EdgeInsets.only(top: 16),
        child: Text(
          'Открываем дневник…',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted, fontSize: 15),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return PopScope(
      canPop: !_success && !_busy,
      child: Scaffold(
        backgroundColor: nightColor,
        body: LayoutBuilder(
          builder: (context, box) {
            final factor = ((box.maxHeight - 560) / 314).clamp(.45, 1.0);
            final width = math.min(box.maxWidth, 480.0);
            final height = width * 376 / 402;
            final top = math.max(80 * factor, padding.top + 26);
            return SingleChildScrollView(
              child: Center(
                child: SizedBox(
                  width: width,
                  child: Stack(
                    children: [
                      Positioned(
                        top: top,
                        left: 0,
                        right: 0,
                        height: height,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: SunrisePainter(_dawn),
                            willChange: _success,
                          ),
                        ),
                      ),
                      Positioned(
                        top: top - 11,
                        left: 0,
                        right: 0,
                        child: Center(child: logo(width: 221)),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          18,
                          top + height - 7,
                          18,
                          padding.bottom + 18,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _success
                              ? _result(factor)
                              : _welcome(factor),
                        ),
                      ),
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
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.form = false});
  final String title;
  final bool form;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: form ? 27 : 29,
        height: form ? 32 / 27 : 34 / 29,
        fontWeight: FontWeight.w700,
        letterSpacing: -.55,
        color: Colors.white,
      ),
    ),
  );
}
