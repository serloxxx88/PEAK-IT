import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../accounts.dart';
import '../domain/registration.dart';
import '../ui.dart';
import '../widgets/start_transition.dart';
import '../widgets/sunrise.dart';
import 'navigation_shell.dart';
import 'restore_diary.dart';

part 'access_form.dart';
part 'registration_level.dart';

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

/// The existing login and the onboarding scene share the same sunrise clock.
class AccessScreen extends StatefulWidget {
  const AccessScreen({super.key, this.login, this.art, this.category});
  final String? login;
  final String? category;
  final StartArt? art;
  bool get created => art != null;

  @override
  State<AccessScreen> createState() => _AccessScreenState();
}

class _AccessScreenState extends State<AccessScreen>
    with SingleTickerProviderStateMixin {
  final _ratingKey = GlobalKey();
  late final _dawn = AnimationController(
    vsync: this,
    duration: sunriseDuration,
  );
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
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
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
        recover: () => recoverAtLogin(context, Profile.guest),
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
    gap(24 * factor),
    const Text(
      'Записи хранятся на этом телефоне.\nДля отдельного дневника создайте аккаунт.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 16, height: 1.55, color: muted),
    ),
    gap(100 * factor),
    action(
      'Создать аккаунт',
      _busy ? null : () => _form(true),
      accent: true,
      fontSize: 17,
    ),
    gap(13),
    action(
      'Продолжить без аккаунта',
      _busy ? null : _guest,
      radius: 28,
      fontSize: 17,
      background: const Color(0xff1d1d21),
      primary: false,
      busy: _busy,
    ),
    gap(28 * factor),
    TextButton(
      onPressed: _busy ? null : () => _form(false),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        children: [
          label('Уже есть аккаунт?', size: 16),
          const Text(
            'Войти',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _result(double factor) => [
    gap(9),
    const _Heading('С возвращением!'),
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
    if (widget.art case final art?) {
      return StartTransition(
        dawn: _dawn,
        art: art,
        login: widget.login!,
        category: widget.category!,
        ratingKey: _ratingKey,
        home: NavigationShell(ratingKey: _ratingKey),
      );
    }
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
            final top = math.max(76 * factor, padding.top + 26);
            return SingleChildScrollView(
              child: Center(
                child: SizedBox(
                  width: width,
                  child: Stack(
                    children: [
                      Positioned(
                        top: _success ? top : top - 11,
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
                          14,
                          top + height - 22,
                          14,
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
  Widget build(BuildContext context) {
    final heading = Text(
      title,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize:
            !form &&
                MediaQuery.textScalerOf(context).scale(28) * 5.7 >
                    MediaQuery.sizeOf(context).width - 48
            ? 23
            : form
            ? 28
            : 29,
        height: form ? 32 / 27 : 34 / 29,
        fontWeight: FontWeight.w700,
        letterSpacing: -.55,
        color: Colors.white,
      ),
    );
    return Semantics(
      header: true,
      child: form && !title.contains(' ')
          ? FittedBox(fit: BoxFit.scaleDown, child: heading)
          : heading,
    );
  }
}
