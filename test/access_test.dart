import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/accounts.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/access.dart';
import 'package:peakit/screens/navigation_shell.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/sunrise.dart';

class _Accounts implements AccountRepository {
  Profile? active;
  AccessFailure? failure;
  Completer<void>? wait;
  int attempts = 0, commits = 0;
  final haptics = <bool>[];
  List<dynamic>? pulses;
  bool vibrate = true;

  PendingProfile _pending(Profile profile) => PendingProfile(profile, () async {
    commits++;
    active = profile;
  });

  @override
  PendingProfile guest() => _pending(Profile.guest);

  @override
  Future<Profile?> restore() async => active;

  @override
  Future<void> signOut(Profile profile) async => active = null;

  @override
  Future<PendingProfile> authenticate(
    String login,
    String password, {
    required bool create,
  }) async {
    attempts++;
    await wait?.future;
    if (failure != null) throw failure!;
    return _pending(Profile('user', login));
  }
}

const _pass = ' sample  password ';
Finder _field(int i) => find.byKey(ValueKey('access-$i'));
Finder get _dawn => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is SunrisePainter,
);
double _progress(WidgetTester t) =>
    (t.widget<CustomPaint>(_dawn).painter! as SunrisePainter).time.value;

Future<_Accounts> _start(
  WidgetTester t, {
  double width = 402,
  double height = 874,
  bool reduced = false,
}) async {
  final accounts = _Accounts();
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  store.accounts = accounts;
  store.profile = null;
  final messenger = t.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(local, (call) async {
    if (call.method == 'sunriseHaptics') {
      accounts.pulses = call.arguments as List<dynamic>?;
      accounts.haptics.add(accounts.pulses != null);
      return null;
    }
    expect(call.method, 'open');
    if (call.arguments == 'guest') {
      return {
        'meta': jsonEncode((Journal()..name = 'Ирина').meta()),
        'sessions': <String>[],
      };
    }
    return {
      'meta': jsonEncode((Journal()..vibrate = accounts.vibrate).meta()),
      'sessions': <String>[],
    };
  });
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, height);
  if (reduced) {
    t.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  }
  addTearDown(() {
    messenger.setMockMethodCallHandler(local, null);
    t.view.reset();
    t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue();
    store.accounts = const LocalAccounts();
    store.pulse?.cancel();
    store.persistent = false;
    store.profile = Profile.guest;
    store.data = Journal();
  });
  await t.pumpWidget(const PeakItApp());
  await t.pump(const Duration(milliseconds: 1500));
  await t.pumpAndSettle();
  expect(_progress(t), 0);
  return accounts;
}

Future<void> _tap(WidgetTester t, String label) async {
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, {bool create = true}) async {
  await _tap(t, create ? 'Создать аккаунт' : 'Войти');
  await t.enterText(_field(0), 'Climber');
  await t.enterText(_field(1), create ? _pass : 'old');
  if (create) await t.enterText(_field(2), _pass);
  await t.pumpAndSettle();
}

void main() {
  for (final create in [true, false]) {
    final submit = create ? 'Создать аккаунт' : 'Войти';
    testWidgets('$submit opens sunrise without requesting autofill or saving', (
      t,
    ) async {
      final auth = await _start(t);
      t.testTextInput.log.clear();
      await _fill(t, create: create);
      await t.tap(find.text(submit));
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(auth.commits, 1);
      expect(auth.haptics, [true]);
      expect(_progress(t), closeTo(500 / 2600, .001));
      store.pulse?.cancel();

      final log = t.testTextInput.log;
      final finishes = log
          .where((call) => call.method == 'TextInput.finishAutofillContext')
          .map((call) => call.arguments);
      expect(finishes, isNotEmpty);
      expect(finishes, everyElement(isFalse));
      expect(
        log.any((call) => call.method == 'TextInput.requestAutofill'),
        isFalse,
      );
      final clients = log.where((call) => call.method == 'TextInput.setClient');
      expect(clients.length, greaterThanOrEqualTo(create ? 3 : 2));
      for (final client in clients) {
        final config = client.arguments[1] as Map;
        expect(config['autofill'], isNull);
        expect(config['fields'], isNull);
      }
    });
  }

  test('Sunrise impacts get wider, stronger and farther apart', () {
    final pulses = sunrisePulses(0);
    expect(pulses.map((p) => p['peak']), [572, 832, 1144, 1508, 1898, 2444]);
    var gap = 0, width = 0, strength = 0, end = 0;
    for (final (i, p) in pulses.indexed) {
      expect(p['start'], greaterThan(end));
      expect(p['peak'], inInclusiveRange(p['start']! + 1, p['end']! - 1));
      expect(p['strength'], greaterThan(strength));
      expect(p['end']! - p['start']!, greaterThan(width));
      if (i > 0) {
        final interval = p['peak']! - pulses[i - 1]['peak']!;
        expect(interval, greaterThan(gap));
        gap = interval;
      }
      width = p['end']! - p['start']!;
      end = p['end']!;
      strength = p['strength']!;
    }
    expect(end, sunriseDuration.inMilliseconds);
    expect(strength, 100);
    expect(sunrisePulses(2450), isEmpty);
  });

  test('Login is ASCII and new passwords count graphemes without trimming', () {
    for (final login in ['ab', 'a' * 25, 'кириллица', 'test.me', 'A B']) {
      expect(loginError(login), isNotNull);
    }
    expect(loginError('Ab_0'), isNull);
    expect(loginError('a' * 24), isNull);
    expect(passwordError('👨‍👧' * 7), isNotNull);
    expect(passwordError(' 👨‍👧${'b' * 6}'), isNull);
    expect(passwordError(_pass), isNull);
  });

  testWidgets('Signup rejects seven characters and accepts eight', (t) async {
    final auth = await _start(t, width: 360, height: 780);
    await _tap(t, 'Создать аккаунт');
    expect(find.text('Не менее 8 символов'), findsOneWidget);
    await t.enterText(_field(0), 'Climber');
    await t.enterText(_field(1), 'North42');
    await t.enterText(_field(2), 'North42');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(find.textContaining('от 8 символов'), findsOneWidget);
    expect(auth.attempts, 0);
    await t.enterText(_field(1), 'North421');
    await t.enterText(_field(2), 'North421');
    await t.pump();
    expect(find.text('Пароли совпадают'), findsOneWidget);
    await _tap(t, 'Создать аккаунт');
    expect(auth.commits, 1);
    expect(find.text('Аккаунт создан'), findsOneWidget);
    store.pulse?.cancel();
  });

  testWidgets(
    'R01 guest opens the existing diary, logout returns to the first screen',
    (t) async {
      final auth = await _start(t);
      await _tap(t, 'Продолжить без аккаунта');
      expect(auth.active!.id, 'guest');
      expect(auth.haptics, isEmpty);
      expect(diary.name, 'Ирина');
      expect(find.byType(NavigationShell), findsOneWidget);
      expect(_dawn, findsNothing);
      await t.tap(find.byKey(const ValueKey('profile-navigation-button')));
      await t.pumpAndSettle();
      await t.drag(
        find.byType(ListView).hitTestable().first,
        const Offset(0, -950),
      );
      await t.pumpAndSettle();
      await _tap(t, 'Войти или создать аккаунт');
      await _tap(t, 'Продолжить');
      expect(_progress(t), 0);
      expect(auth.active, isNull);
      expect(diary.name, isEmpty);
      expect(find.byType(NavigationShell, skipOffstage: false), findsNothing);
    },
  );

  testWidgets('R02–R07 one signup, linear time, no replay, explicit open', (
    t,
  ) async {
    final auth = await _start(t);
    expect(t.getRect(_dawn), const Rect.fromLTWH(0, 80, 402, 376));
    await _fill(t);
    expect(t.getTopLeft(_field(0)).dy, closeTo(311, 2));
    expect(t.getTopLeft(_field(2)).dy, closeTo(519, 3));
    expect(find.text('Пароли совпадают'), findsOneWidget);
    auth.wait = Completer<void>();
    await t.tap(find.text('Создать аккаунт'));
    await t.tap(find.text('Создать аккаунт'));
    await t.pump();
    expect(auth.attempts, 1);
    expect(find.text('Создаём аккаунт…'), findsOneWidget);
    auth.wait!.complete();
    await t.pump();
    await t.pump();
    expect(auth.commits, 1);
    expect(find.text('Аккаунт создан'), findsOneWidget);
    expect(find.text('Climber'), findsWidgets);
    expect(diary.name, isEmpty);
    await t.pump(const Duration(milliseconds: 499));
    expect(auth.haptics, isEmpty);
    await t.pump(const Duration(milliseconds: 1));
    expect(auth.haptics, [true]);
    expect(auth.pulses, sunrisePulses(500));
    await t.pump(const Duration(milliseconds: 631));
    expect(_progress(t), closeTo(.435, .002));
    expect(find.text('Открыть дневник').hitTestable(), findsNothing);
    t.view.physicalSize = const Size(400, 870);
    await t.pump(const Duration(milliseconds: 377));
    expect(_progress(t), closeTo(.58, .002));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 3));
    expect(_progress(t), 1);
    await _tap(t, 'Открыть дневник');
    expect(auth.haptics, [true]);
    expect(find.byType(NavigationShell), findsOneWidget);
    expect(find.byType(AccessScreen, skipOffstage: false), findsNothing);
    expect(find.byType(TextField, skipOffstage: false), findsNothing);
    store.pulse?.cancel();
  });

  testWidgets('R15 failed login stays dark, success waits 2600 + 540 ms', (
    t,
  ) async {
    final auth = await _start(t);
    await _fill(t, create: false);
    auth.failure = const AccessFailure(AccessProblem.denied);
    await _tap(t, 'Войти');
    expect(
      find.text('Не удалось войти. Проверьте логин и пароль.'),
      findsOneWidget,
    );
    expect(auth.commits, 0);
    expect(auth.haptics, isEmpty);
    expect(t.widget<TextField>(_field(1)).controller!.text, 'old');
    auth.failure = null;
    await t.enterText(_field(1), 'fixed');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    await t.pump();
    expect(find.text('С возвращением!'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 900));
    expect(auth.haptics, [true]);
    expect(auth.pulses, sunrisePulses(900));
    expect(auth.pulses!.first['peak'], 1144 - 900);
    expect(auth.pulses!.last['end'], 2600 - 900);
    await t.pump(sunriseDuration - const Duration(milliseconds: 900));
    expect(_progress(t), 1);
    await t.pump(const Duration(milliseconds: 539));
    expect(find.byType(NavigationShell), findsNothing);
    await t.pump(const Duration(milliseconds: 1));
    await t.pumpAndSettle();
    expect(find.byType(NavigationShell), findsOneWidget);
    expect(auth.commits, 1);
    expect(auth.haptics, [true]);
    store.pulse?.cancel();
  });

  testWidgets('Sunrise follows the incoming profile vibration setting', (
    t,
  ) async {
    final auth = await _start(t);
    auth.vibrate = false;
    await _fill(t);
    await _tap(t, 'Создать аккаунт');
    expect(_progress(t), 1);
    expect(auth.haptics, isEmpty);
    store.pulse?.cancel();
  });

  testWidgets('Brief focus loss across the cue does not mute the sunrise', (
    t,
  ) async {
    final auth = await _start(t);
    await _fill(t);
    await t.tap(find.text('Создать аккаунт'));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump(const Duration(milliseconds: 900));
    expect(auth.haptics, isEmpty);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(milliseconds: 25));
    expect(auth.pulses, sunrisePulses(1325));
    expect(auth.pulses!.length, 3);
    await t.pumpAndSettle();
    expect(auth.haptics, [true]);
    store.pulse?.cancel();
  });

  testWidgets('Backgrounding before sunrise cancels the pending cue', (
    t,
  ) async {
    final auth = await _start(t);
    await _fill(t);
    await t.tap(find.text('Создать аккаунт'));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 450));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pumpAndSettle();
    expect(auth.haptics, isEmpty);
    store.pulse?.cancel();
  });

  testWidgets(
    'Leaving mid-rise stops the motor and resume does not replay it',
    (t) async {
      final auth = await _start(t);
      await _fill(t);
      await t.tap(find.text('Создать аккаунт'));
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 1000));
      expect(auth.haptics, [true]);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(auth.haptics, [true, false]);
      store.pulse?.cancel();
    },
  );

  testWidgets(
    'R08–R13 independent eyes, validation after blur, occupied login and retry',
    (t) async {
      final auth = await _start(t, width: 360, height: 780);
      await _tap(t, 'Создать аккаунт');
      expect(t.getTopLeft(_field(0)).dy, closeTo(264, 2));
      await t.enterText(_field(0), 'bad name');
      expect(find.text('Уберите пробел в логине'), findsNothing);
      await t.enterText(_field(1), _pass);
      await t.pump();
      expect(find.text('Уберите пробел в логине'), findsOneWidget);
      await t.enterText(_field(0), 'test');
      await t.enterText(_field(2), 'wrong');
      await t.pump();
      expect(find.text('Пароли не совпадают'), findsNothing);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump();
      expect(find.text('Пароли не совпадают'), findsOneWidget);
      await t.enterText(_field(2), _pass);
      final field = t.widget<TextField>(_field(2));
      field.controller!.selection = const TextSelection.collapsed(offset: 4);
      await t.tap(find.byTooltip('Показать повтор пароля'));
      await t.pump();
      expect(t.widget<TextField>(_field(2)).obscureText, false);
      expect(t.widget<TextField>(_field(1)).obscureText, true);
      expect(field.controller!.selection.baseOffset, 4);
      expect(field.focusNode!.hasFocus, isTrue);
      await t.tap(find.byTooltip('Показать пароль'));
      await t.pump();
      expect(t.widget<TextField>(_field(1)).obscureText, false);
      auth.failure = const AccessFailure(AccessProblem.taken, 'test_2');
      await _tap(t, 'Создать аккаунт');
      await _tap(t, 'Взять test_2');
      expect(t.widget<TextField>(_field(0)).controller!.text, 'test_2');
      auth.failure = const AccessFailure(AccessProblem.offline);
      await _tap(t, 'Создать аккаунт');
      expect(find.textContaining('Нет подключения'), findsOneWidget);
      expect(auth.commits, 0);
      auth.failure = null;
      await _tap(t, 'Повторить');
      expect(auth.active!.login, 'test_2');
      store.pulse?.cancel();
    },
  );

  testWidgets(
    'Changing forms keeps a single Back step and ignores late responses',
    (t) async {
      final auth = await _start(t);
      await _tap(t, 'Создать аккаунт');
      await _tap(t, 'Войти');
      await t.enterText(_field(0), 'alfa');
      await t.enterText(_field(1), _pass);
      await t.pumpAndSettle();
      auth.wait = Completer<void>();
      await t.tap(find.text('Войти'));
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      auth.wait!.complete();
      await t.pumpAndSettle();
      expect(auth.attempts, 1);
      expect(auth.active, isNull);
      expect(_progress(t), 0);
    },
  );

  testWidgets('R21 active repeat and submit stay above a real-sized IME', (
    t,
  ) async {
    await _start(t, width: 360, height: 780);
    await _fill(t);
    t.view.viewInsets = const FakeViewPadding(bottom: 345);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(_field(2)).focusNode!.hasFocus, isTrue);
    expect(t.getTopLeft(_field(2)).dy, greaterThanOrEqualTo(90));
    expect(
      t.getBottomLeft(find.byType(FilledButton)).dy,
      lessThanOrEqualTo(435),
    );
    t.view.viewInsets = FakeViewPadding.zero;
    await t.pumpAndSettle();
    expect(t.getTopLeft(_field(0)).dy, closeTo(264, 2));
  });

  testWidgets('Reduced motion immediately shows the end and skips login wait', (
    t,
  ) async {
    final auth = await _start(t, reduced: true);
    await _fill(t, create: false);
    await t.tap(find.text('Войти'));
    await t.pumpAndSettle();
    expect(auth.haptics, isEmpty);
    expect(find.byType(NavigationShell), findsOneWidget);
    store.pulse?.cancel();
  });
}
