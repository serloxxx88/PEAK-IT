import 'dart:async';
import 'dart:convert';

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:peakit/widgets/start_transition.dart';
import 'package:peakit/domain/registration.dart';
import 'package:peakit/legal.dart';
import 'package:peakit/accounts.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/navigation_shell.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/sunrise.dart';

class _Accounts implements AccountRepository {
  String? suggestion;
  @override
  Future<String?> suggestedLogin(String login) async => suggestion;

  Profile? active;
  AccessFailure? failure;
  Completer<void>? wait;
  int attempts = 0, commits = 0;
  final haptics = <bool>[];
  List<dynamic>? pulses;
  bool vibrate = true;
  final holds = <Map>[];
  final stops = <int>[];
  String? registered;
  bool failSave = false;
  bool missingMotor = false;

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
  Future<void> deleteAccount(Profile profile, String password) async {
    expect(profile, same(active));
    attempts++;
    await wait?.future;
    if (failSave) throw PlatformException(code: 'disk-full');
    if (password != _pass) throw const AccessFailure(AccessProblem.denied);
    active = null;
  }

  @override
  Future<PendingProfile> authenticate(
    String login,
    String password, {
    required bool create,
  }) async {
    attempts++;
    await wait?.future;
    if (failure != null) throw failure!;
    final pending = _pending(Profile('user', login));
    if (!create) return pending;
    return PendingProfile(
      pending.profile,
      pending.commit,
      register: (meta) async {
        if (failSave) throw PlatformException(code: 'disk-full');
        registered = meta;
        await pending.commit();
      },
    );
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
  // Registration tests exercise the explicit no-decoder path. Native callbacks
  // for all seven clips are injected in bench_sequence_test.dart.
  const bench = MethodChannel('peakit/bench31');
  messenger.setMockMethodCallHandler(bench, (call) async {
    if (call.method == 'open') throw MissingPluginException();
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(bench, null));
  messenger.setMockMethodCallHandler(local, (call) async {
    if (call.method == 'holdHaptics') {
      if (accounts.missingMotor) throw MissingPluginException();
      accounts.holds.add(call.arguments as Map);
      return null;
    }
    if (call.method == 'stopHoldHaptics') {
      accounts.stops.add(call.arguments as int);
      return null;
    }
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
    if (accounts.vibrate) return null;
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
  await t.pumpWidget(
    const RepaintBoundary(key: ValueKey('access-scene'), child: PeakItApp()),
  );
  await t.pump(const Duration(milliseconds: 1500));
  await t.pumpAndSettle();
  expect(_progress(t), 0);
  return accounts;
}

Future<void> _tap(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label));
  await t.pump();
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, {bool create = true}) async {
  await _tap(t, create ? 'Создать аккаунт' : 'Войти');
  await t.enterText(_field(0), 'Climber');
  await t.enterText(_field(1), create ? _pass : 'old');
  if (create) await t.enterText(_field(2), _pass);
  await t.pumpAndSettle();
  if (!create) {
    await t.ensureVisible(find.text('Войти'));
    await t.pump();
  }
}

Finder get _startButton => find.byKey(const ValueKey('bench-start'));
Finder get _weight => find.byKey(const ValueKey('registration-weight'));
Finder get _height => find.byKey(const ValueKey('registration-height'));
Future<void> _level(WidgetTester t) async {
  await _tap(t, 'Далее');
  await t.enterText(_weight, '78,5');
  await t.pump();
  await _tap(t, 'Мужской');
  await _tap(t, 'Мне есть 18 лет');
  await t.ensureVisible(find.text('Создать аккаунт'));
  await t.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await StartArt.load();
  });

  testWidgets(
    'Privacy is available before guest access and preserves signup input',
    (t) async {
      final auth = await _start(t, width: 360, height: 780);
      await _tap(t, privacyPolicy.title);
      expect(find.text(privacyPolicy.summary), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await _fill(t);
      await _level(t);
      expect(
        t.getTopLeft(find.text(privacyPolicy.title)).dy,
        greaterThan(t.getBottomLeft(find.text('Создать аккаунт')).dy),
      );
      await _tap(t, privacyPolicy.title);
      expect(find.text(privacyPolicy.summary), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.widget<TextField>(_weight).controller!.text, '78,5');
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Создать аккаунт'),
            )
            .onPressed,
        isNotNull,
      );
      expect(auth.attempts, 0);
      expect(store.profile, isNull);
    },
  );

  testWidgets(
    '229, 177 · занятый логин и проверка необычных значений до создания',
    (t) async {
      final auth = await _start(t);
      auth.suggestion = 'Climber_2';
      await _fill(t);
      await _tap(t, 'Далее');
      expect(find.text('Этот логин уже занят'), findsOneWidget);
      expect(auth.attempts, 0);
      await _tap(t, 'Взять Climber_2');
      auth.suggestion = null;
      await _level(t);
      await t.enterText(_weight, '785');
      await t.enterText(_height, '35');
      await _tap(t, 'Создать аккаунт');
      expect(find.textContaining('785 кг и 35 см'), findsOneWidget);
      await _tap(t, 'Исправить');
      expect(auth.attempts, 0);
      await _tap(t, 'Создать аккаунт');
      await _tap(t, 'Оставить как есть');
      expect(auth.commits, 1);
      expect(diary.body.single.value, 785000);
      expect(diary.heightCm, 35);
      store.pulse?.cancel();
    },
  );

  test('172, 173 · уточняем одну ошибку с длиной по символам', () {
    expect(loginError('тест'), 'Переключитесь на латиницу');
    expect(loginError('a' * 26), 'Сократите на 2 символа');
    expect(passwordError('😺' * 6), 'Добавьте ещё 2 символа');
    expect(passwordError(''), 'Введите пароль');
  });

  test('First measurement uses the existing limits, category and evidence', () {
    for (final s in ['', '0', '-1', 'a', '0,0001', '1000.001', 'NaN']) {
      expect(RegistrationLevel.parseWeight(s), isNull);
    }
    for (final entry in {
      '78,5': 80,
      '78.5': 80,
      '80': 80,
      '80,1': 90,
      '1000': 130,
    }.entries) {
      final level = RegistrationLevel(
        RegistrationLevel.parseWeight(entry.key)!,
        'F',
        adult: true,
      );
      final j = level.initialJournal();
      expect(j.body.single.value, grams(entry.key, false));
      expect(j.heightCm, isNull);
      expect(j.periods.single.group, 'F');
      expect(j.periods.single.kg, entry.value);
      expect(j.periods.single.evidence, [j.body.single.day]);
    }
    expect(
      () => const RegistrationLevel(80000, '', adult: true).initialJournal(),
      throwsFormatException,
    );
    expect(
      () => const RegistrationLevel(80000, 'M', adult: false).initialJournal(),
      throwsFormatException,
    );
  });

  test(
    'Height is optional, uses whole centimetres and leaves the category unchanged',
    () {
      for (final s in ['', '0', '-1', 'a', '170.5', '0x80', '301']) {
        expect(RegistrationLevel.parseHeight(s), isNull);
      }
      for (final cm in [1, 170, 197, 300]) {
        final level = RegistrationLevel(
          80000,
          'M',
          adult: true,
          heightCm: RegistrationLevel.parseHeight('$cm'),
        );
        final j = level.initialJournal();
        expect(j.heightCm, cm);
        expect(j.periods.single.key, 'M80');
        expect(store.decode(jsonEncode(j.meta()), []).heightCm, cm);
      }
      expect(
        () => const RegistrationLevel(
          80000,
          'M',
          adult: true,
          heightCm: 301,
        ).initialJournal(),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'Step two preserves input, gates consent and retries only failed activation',
    (t) async {
      final auth = await _start(t);
      await _fill(t);
      await _tap(t, 'Далее');
      expect(auth.attempts, 0);
      expect(find.text('Шаг 2 из 2'), findsOneWidget);
      expect(find.text('Данные для рейтинга'), findsOneWidget);
      for (final (field, unit) in [(_weight, 'кг'), (_height, 'см')]) {
        final input = t.widget<TextField>(field);
        expect(input.controller!.text, isEmpty);
        expect(input.decoration!.hintText, isNull);
        expect(
          find.descendant(of: field, matching: find.text(unit)),
          findsOneWidget,
        );
      }
      FilledButton button() => t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Создать аккаунт'),
      );
      expect(button().onPressed, isNull);
      await t.enterText(_weight, '0');
      await t.pump();
      expect(find.textContaining('Проверьте массу тела'), findsOneWidget);
      await _tap(t, 'Женский');
      await _tap(t, 'Мне есть 18 лет');
      expect(button().onPressed, isNull);
      await t.enterText(_weight, '80,1');
      await t.pump();
      expect(find.text('Категория · до 90 кг'), findsOneWidget);
      expect(button().onPressed, isNotNull);
      await t.enterText(_height, '315');
      await t.pump();
      expect(button().onPressed, isNull);
      expect(find.textContaining('Укажите рост'), findsOneWidget);
      await t.enterText(_height, '176');
      await t.pump();
      expect(button().onPressed, isNotNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.widget<TextField>(_field(1)).controller!.text, _pass);
      await _tap(t, 'Далее');
      expect(t.widget<TextField>(_weight).controller!.text, '80,1');
      expect(t.widget<TextField>(_height).controller!.text, '176');
      auth.failSave = true;
      await _tap(t, 'Создать аккаунт');
      expect(store.profile, isNull);
      expect(auth.commits, 0);
      expect(find.text('Категория · до 90 кг'), findsOneWidget);
      auth.failSave = false;
      await _tap(t, 'Создать аккаунт');
      expect(auth.commits, 1);
      expect(diary.periods.single.key, 'F90');
      expect(diary.body.single.value, 80100);
      expect(diary.heightCm, 176);
      expect(jsonDecode(auth.registered!)['heightCm'], 176);
      expect(jsonDecode(auth.registered!)['periods'], hasLength(1));
      expect(auth.registered, isNot(contains(_pass)));
      store.pulse?.cancel();
    },
  );

  test(
    'Curves are bounded and the three sections contain each pulse once',
    () async {
      final m = (await StartArt.load()).motion;
      expect(m.events, hasLength(24));
      expect(m.events.last.click, isTrue);
      expect(m.events.last.peak, 4280);
      expect(m.shake(3520).logo, Offset.zero);
      expect(m.shake(3630).logo.distance, closeTo(.54, .0001));
      expect(m.shake(3930).button.distance, closeTo(2.85, .0001));
      expect(m.shake(4280).button, Offset.zero);
      for (final curve in [m.radius, m.brandY, m.brandScale, m.buttonScale]) {
        for (var i = 1; i < curve.x.length; i++) {
          final start = curve.y[i - 1], end = curve.y[i];
          expect(curve.at(curve.x[i]), closeTo(end, .001));
          var prev = start;
          for (var t = curve.x[i - 1]; t <= curve.x[i]; t += 5) {
            final value = curve.at(t);
            expect((value - prev) * (end - start), greaterThanOrEqualTo(-1e-8));
            prev = value;
          }
        }
      }
      final peaks = <int>[];
      for (var i = 0; i < 3; i++) {
        for (final p in m.section(1, i, 0)['events'] as List) {
          peaks.add((p['peak'] as int) + [0, 3300, 4000][i]);
          if (i < 2) expect(p['click'], isFalse);
        }
      }
      expect(peaks, m.events.map((e) => e.peak));
      for (var i = 1; i < peaks.length; i++) {
        expect(peaks[i], greaterThan(peaks[i - 1]));
      }
      expect(m.section(1, 2, 205)['events'], hasLength(1));
      expect(m.section(1, 2, 281)['events'], isEmpty);
      expect(m.section(1, 2, 340)['events'], isEmpty);
    },
  );

  test('Hold reaches full motor output without boosting the artwork', () async {
    final m = (await StartArt.load()).motion;
    final pulses = [
      for (final (phase, offset) in [0, m.hold, m.collapse].indexed)
        for (final e in m.section(1, phase, 0)['events'] as List)
          (
            peak: offset + (e['peak'] as int),
            start: offset + (e['start'] as int),
            end: offset + (e['end'] as int),
            strength: e['strength'] as int,
          ),
    ];
    expect(pulses.map((p) => p.peak), m.events.map((e) => e.peak));
    expect(pulses.first.strength, 52);
    for (final (i, p) in pulses.indexed) {
      expect(p.strength, inInclusiveRange(1, 100));
      if (i > 0) {
        expect(p.start - pulses[i - 1].end, greaterThanOrEqualTo(50));
        if (p.peak < m.collapse) {
          expect(p.strength, greaterThanOrEqualTo(pulses[i - 1].strength));
        }
      }
      if (p.peak >= m.hold && p.peak < m.collapse || p.peak == m.point) {
        expect(p.strength, 100);
        expect(p.end - p.peak, greaterThanOrEqualTo(30));
      }
    }
    expect(pulses.where((p) => p.strength == 100).first.peak, m.hold);
    expect(pulses.last.end, lessThan(m.end));
    expect(m.shake(3930).strength, closeTo(.92, .001));
    expect(m.shake(m.point.toDouble()).strength, closeTo(.80, .001));
    expect(m.section(1, 1, 25)['events'], hasLength(6));
  });

  Future<_Accounts> signup(WidgetTester t, {bool reduced = false}) async {
    final a = await _start(t, reduced: reduced);
    await _fill(t);
    await _level(t);
    await _tap(t, 'Создать аккаунт');
    store.pulse?.cancel();
    return a;
  }

  for (final (width, height, top, bottom, scale) in [
    (360.0, 780.0, 24.0, 24.0, 1.0),
    (402.0, 874.0, 24.0, 24.0, 1.0),
    (384.0, 948.0, 54.0, 48.0, 1.5),
  ]) {
    testWidgets(
      'Level, IME and accessible fallback at $width x $height, scale $scale',
      (t) async {
        await _start(t, width: width, height: height);
        await _fill(t);
        await _tap(t, 'Далее');
        t.view.padding = t.view.viewPadding = FakeViewPadding(
          top: top,
          bottom: bottom,
        );
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpAndSettle();
        expect(
          t.getTopLeft(find.byType(BackButton)).dy,
          greaterThanOrEqualTo(top),
        );
        if (scale == 1) {
          expect(
            t.getTopLeft(find.text('Данные для рейтинга')).dy,
            closeTo(width == 360 ? 201 : 238, 1),
          );
          final caption = find.textContaining('Вес определяет');
          expect(
            t.getTopLeft(_weight).dy,
            greaterThan(t.getBottomLeft(caption).dy),
          );
          expect(find.text('Масса тела'), findsOneWidget);
        }
        await t.enterText(_weight, '80');
        t.view.viewInsets = const FakeViewPadding(bottom: 345);
        await t.pumpAndSettle();
        expect(find.text('Категория · до 80 кг'), findsOneWidget);
        expect(t.getBottomLeft(_weight).dy, lessThan(height - 345));
        expect(t.getTopLeft(_weight).dy, greaterThan(top + 48));
        await t.testTextInput.receiveAction(TextInputAction.next);
        await t.pumpAndSettle();
        expect(t.widget<TextField>(_height).focusNode!.hasFocus, isTrue);
        await t.enterText(_height, '170');
        await t.pumpAndSettle();
        expect(t.getBottomLeft(_height).dy, lessThan(height - 345));
        expect(t.getTopLeft(_height).dy, greaterThan(top + 48));
        t.view.viewInsets = FakeViewPadding.zero;
        await t.pumpAndSettle();
        await _tap(t, 'Женский');
        await _tap(t, 'Мне есть 18 лет');
        await t.ensureVisible(find.text('Создать аккаунт'));
        await _tap(t, 'Создать аккаунт');
        store.pulse?.cancel();
        expect(_startButton, findsOneWidget);
        final button = t.getRect(_startButton);
        expect(button.height, greaterThanOrEqualTo(48));
        expect(button.bottom, lessThanOrEqualTo(height - bottom));
        final rating = find.byKey(const ValueKey('rating-glass'));
        final position = t.getRect(rating);
        final scene = t.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('access-scene')),
        );
        await t.runAsync(() async {
          final image = await scene.toImage();
          try {
            final pixels = (await image.toByteData())!;
            int rgb(Offset point) =>
                pixels.getUint32(
                  4 * (point.dy.floor() * image.width + point.dx.floor()),
                ) >>>
                8;
            for (final point in [
              position.centerLeft - const Offset(4, 0),
              position.centerRight + const Offset(4, 0),
              position.topLeft + const Offset(2, 2),
              position.topRight + const Offset(-2, 2),
              position.bottomLeft + const Offset(2, -2),
              position.bottomRight - const Offset(2, 2),
            ]) {
              expect(rgb(point), 0, reason: 'Фон у края карточки в $point');
            }
            expect(rgb(position.topCenter + const Offset(0, 5)), isNot(0));
          } finally {
            image.dispose();
          }
        });
        expect(find.text('Майк Ментцер'), findsNothing);
        expect(find.textContaining('Больше не значит лучше'), findsNothing);
        final message = find.text('Каждое великое достижение');
        expect(t.getTopLeft(message).dy, greaterThan(position.bottom));
        expect(
          t.getBottomLeft(find.text('решением начать')).dy,
          lessThan(button.top),
        );
        await t.tap(_startButton);
        await t.pumpAndSettle();
        expect(message, findsNothing);
        expect(t.getRect(rating), position);
        expect(find.byType(NavigationShell), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  // The six decoded segments and repeated taps have their own controlled channel test.
  for (final mode in [
    'fallback',
    'reduced',
    'semantics',
    'keyboard',
    'back',
    'focus',
  ]) {
    testWidgets('Bench launch after signup with $mode', (t) async {
      final a = await signup(t, reduced: mode == 'reduced');
      expect(_startButton, findsOneWidget);
      final home = find.byType(NavigationShell);
      expect(home, findsOneWidget);
      final profile = find
          .byKey(const ValueKey('profile-navigation-button'))
          .hitTestable();
      expect(profile, findsNothing);
      if (mode == 'back') {
        await t.binding.handlePopRoute();
        await t.pump();
        expect(_startButton, findsOneWidget);
      }
      if (mode == 'focus') {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await t.pump();
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pump();
      }
      if (mode == 'semantics') {
        t.semantics.tap(find.semantics.byLabel('Начать'));
      } else if (mode == 'keyboard') {
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
      } else {
        await t.tap(_startButton);
      }
      await t.pumpAndSettle();
      expect(a.holds, isEmpty);
      expect(a.commits, 1);
      expect(_startButton, findsNothing);
      expect(home, findsOneWidget);
      expect(profile, findsOneWidget);
      expect(diary.draft, isNull);
      expect(Navigator.of(t.element(home)).canPop(), false);
    });
  }
  for (final create in [true, false]) {
    final submit = create ? 'Создать аккаунт' : 'Войти';
    testWidgets('$submit opens sunrise without requesting autofill or saving', (
      t,
    ) async {
      final auth = await _start(t);
      t.testTextInput.log.clear();
      await _fill(t, create: create);
      if (create) await _level(t);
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
    expect(pulses.map((p) => p['strength']), [30, 44, 60, 78, 92, 100]);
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
    final error = find.textContaining('Добавьте ещё 1 символ');
    expect(error, findsOneWidget);
    // №174. The correction belongs to the field immediately above it.
    final gap = t.getTopLeft(error).dy - t.getBottomLeft(_field(1)).dy;
    expect(gap, inInclusiveRange(4, 6));
    expect(
      t.getTopLeft(find.text('Повторите пароль').first).dy -
          t.getBottomLeft(error).dy,
      greaterThanOrEqualTo(12),
    );
    expect(auth.attempts, 0);
    await t.enterText(_field(1), 'North421');
    await t.enterText(_field(2), 'North421');
    await t.pump();
    expect(find.text('Пароли совпадают'), findsOneWidget);
    await _level(t);
    await _tap(t, 'Создать аккаунт');
    expect(auth.commits, 1);
    expect(_startButton, findsOneWidget);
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

  testWidgets(
    'Deleting an account requires an explicit, successful password check',
    (t) async {
      final auth = await _start(t, width: 320, height: 600, reduced: true);
      await _fill(t, create: false);
      await _tap(t, 'Войти');
      final current = auth.active!;
      final original = diary..name = 'Дневник';
      await t.tap(find.byKey(const ValueKey('profile-navigation-button')));
      await t.pumpAndSettle();
      await t.drag(
        find.byType(ListView).hitTestable().first,
        const Offset(0, -950),
      );
      await t.pumpAndSettle();
      await _tap(t, 'Настройки');
      await t.scrollUntilVisible(
        find.text('Управление аккаунтом'),
        230,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('Управление аккаунтом'), findsOneWidget);
      await _tap(t, 'Удалить аккаунт');
      expect(find.text('Удалить аккаунт Climber?'), findsOneWidget);
      final confirm = find.widgetWithText(FilledButton, 'Удалить аккаунт');
      expect(t.widget<FilledButton>(confirm).onPressed, isNull);
      await _tap(t, 'Отмена');
      expect(auth.active, same(current));
      expect(auth.attempts, 1);
      await _tap(t, 'Удалить аккаунт');
      await _tap(t, 'Создать резервную копию');
      await _tap(t, 'Отмена');
      expect(auth.attempts, 1);
      expect(diary, same(original));
      await _tap(t, 'Удалить аккаунт');
      final field = find.byType(TextField);
      expect(t.widget<TextField>(field).obscureText, isTrue);
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      await t.enterText(field, _pass.trim());
      await t.pumpAndSettle();
      expect(t.getBottomLeft(confirm).dy, lessThanOrEqualTo(340));
      await t.tap(confirm);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(find.text('Неверный пароль'), findsOneWidget);
      expect(auth.active, same(current));
      expect(diary, same(original));
      auth.failSave = true;
      await t.enterText(field, _pass);
      await t.pumpAndSettle();
      await t.ensureVisible(confirm);
      await t.pumpAndSettle();
      await t.tap(confirm);
      await t.pumpAndSettle();
      expect(find.textContaining('Не удалось удалить аккаунт'), findsOneWidget);
      expect(store.profile, same(current));
      expect(diary, same(original));
      expect(auth.attempts, 3);
      auth.failSave = false;
      auth.wait = Completer<void>();
      await t.ensureVisible(confirm);
      await t.pumpAndSettle();
      await t.tap(confirm);
      await t.tap(confirm);
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pump();
      expect(auth.attempts, 4);
      expect(await store.signOut(), isFalse);
      expect(await store.change((j) => j.name = 'stale'), isFalse);
      expect(diary.name, 'Дневник');
      auth.wait!.complete();
      await t.pumpAndSettle();
      expect(auth.active, isNull);
      expect(store.profile, isNull);
      expect(diary.name, isEmpty);
      expect(store.pulse?.isActive, isNot(true));
      expect(find.byType(NavigationShell, skipOffstage: false), findsNothing);
      expect(find.text('Создать аккаунт'), findsOneWidget);
    },
  );

  testWidgets('R02–R39 one signup, linear time, no replay, tap to open', (
    t,
  ) async {
    final auth = await _start(t);
    expect(t.getRect(_dawn), const Rect.fromLTWH(0, 65, 402, 376));
    await _fill(t);
    expect(t.getTopLeft(_field(0)).dy, closeTo(331, 2));
    expect(t.getTopLeft(_field(2)).dy, closeTo(609, 3));
    expect(find.text('Пароли совпадают'), findsOneWidget);
    await _level(t);
    auth.wait = Completer<void>();
    await t.tap(find.text('Создать аккаунт'));
    await t.tap(find.text('Создать аккаунт'));
    await t.pump();
    expect(auth.attempts, 1);
    expect(find.text('Создаём аккаунт'), findsOneWidget);
    auth.wait!.complete();
    await t.pump();
    await t.pump();
    expect(auth.commits, 1);
    final success = t.widget<StartTransition>(find.byType(StartTransition));
    expect(success.login, 'Climber');
    expect(success.category, 'до 80 кг');
    expect(diary.name, isEmpty);
    await t.pump(const Duration(milliseconds: 499));
    expect(
      find.bySemanticsLabel(RegExp('Аккаунт создан.*Climber.*до 80 кг')),
      findsOneWidget,
    );
    expect(auth.haptics, isEmpty);
    await t.pump(const Duration(milliseconds: 1));
    expect(auth.haptics, [true]);
    expect(auth.pulses, sunrisePulses(500));
    await t.pump(const Duration(milliseconds: 631));
    expect(_progress(t), closeTo(.435, .002));
    expect(_startButton, findsNothing);
    t.view.physicalSize = const Size(400, 870);
    await t.pump(const Duration(milliseconds: 377));
    expect(_progress(t), closeTo(.58, .002));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 3));
    expect(success.dawn.value, 1);
    await t.tap(_startButton);
    await t.pumpAndSettle();
    expect(auth.haptics, [true]);
    expect(find.byType(NavigationShell), findsOneWidget);
    expect(_startButton, findsNothing);
    expect(auth.commits, 1);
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
    expect(find.textContaining('С возвращением, '), findsOneWidget);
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
    await _fill(t, create: false);
    await _tap(t, 'Войти');
    expect(_progress(t), 1);
    expect(auth.haptics, isEmpty);
    store.pulse?.cancel();
  });

  testWidgets('Brief focus loss across the cue does not mute the sunrise', (
    t,
  ) async {
    final auth = await _start(t);
    await _fill(t);
    await _level(t);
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
    await _level(t);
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
      await _level(t);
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
      expect(t.getTopLeft(_field(0)).dy, closeTo(288, 2));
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
      await _level(t);
      await _tap(t, 'Создать аккаунт');
      await _tap(t, 'Взять test_2');
      expect(t.widget<TextField>(_field(0)).controller!.text, 'test_2');
      auth.failure = const AccessFailure(AccessProblem.offline);
      await _tap(t, 'Далее');
      await _tap(t, 'Создать аккаунт');
      expect(find.textContaining('Нет подключения'), findsOneWidget);
      expect(auth.commits, 0);
      auth.failure = null;
      await _tap(t, 'Создать аккаунт');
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

  for (final create in [false, true]) {
    testWidgets('Opening the IME keeps the editor attached (create=$create)', (
      t,
    ) async {
      await _start(t, width: create ? 360 : 402, height: create ? 780 : 874);
      await _tap(t, create ? 'Создать аккаунт' : 'Войти');
      for (var i = 0; i < (create ? 3 : 2); i++) {
        final field = _field(i);
        await t.ensureVisible(field);
        await t.pumpAndSettle();
        await t.tap(field);
        await t.pumpAndSettle();
        final editor = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        final state = t.state<EditableTextState>(editor);
        expect(t.testTextInput.isVisible, isTrue);
        for (final height in [24.0, 170.0, 345.0]) {
          t.view.viewInsets = FakeViewPadding(bottom: height);
          await t.pumpAndSettle();
          expect(t.state<EditableTextState>(editor), same(state));
          expect(t.testTextInput.isVisible, isTrue);
          expect(state.widget.focusNode.hasFocus, isTrue);
        }
        final text = i == 0 ? 'Climber' : _pass;
        t.testTextInput.enterText(text);
        await t.pumpAndSettle();
        expect(state.widget.controller.text, text);
        t.view.viewInsets = FakeViewPadding.zero;
        await t.pumpAndSettle();
        expect(t.state<EditableTextState>(editor), same(state));
      }
    });
  }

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
    expect(t.getTopLeft(_field(0)).dy, closeTo(288, 2));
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
