import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/widgets/bench/bench_sequence.dart';

void main() {
  const channel = MethodChannel('peakit/bench31');
  const sceneKey = ValueKey('test-scene');
  const quoteKey = ValueKey('test-quote');
  Finder getStart() => find.byKey(const ValueKey('bench-start'));
  Finder getLift() => find.byKey(const ValueKey('bench-press'));
  Future<void> mount(
    WidgetTester t, {
    bool reduced = false,
    bool accessible = false,
    bool sound = true,
    bool vibrate = true,
    double scale = 1,
    Size size = const Size(402, 874),
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            disableAnimations: reduced,
            accessibleNavigation: accessible,
            textScaler: TextScaler.linear(scale),
          ),
          child: RepaintBoundary(
            key: sceneKey,
            child: BenchSequence(
              dawn: kAlwaysCompleteAnimation,
              sound: sound,
              vibrate: vibrate,
              success: const Material(child: Text('Аккаунт создан')),
              home: Material(
                child: Column(
                  children: [
                    const SizedBox(height: 50),
                    const BenchHomeQuote(
                      background: Color(0xff0f1014),
                      child: ColoredBox(
                        key: quoteKey,
                        color: Colors.white,
                        child: SizedBox(width: 100, height: 20),
                      ),
                    ),
                    const SizedBox(height: 55),
                    SizedBox(
                      key: key,
                      width: size.width,
                      height: size.width * 96 / 402,
                    ),
                    const Text('Главная'),
                  ],
                ),
              ),
              ratingKey: key,
              badge: (a) => const Text('1'),
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('Bench • reduced motion, narrow screen, no session', (t) async {
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      c,
    ) async {
      calls.add(c);
      return null;
    });
    await mount(t, reduced: true, scale: 1.55, size: const Size(320, 568));
    expect(getStart(), findsOneWidget);
    expect(find.text('Начать'), findsOneWidget);
    expect(
      find.descendant(of: getStart(), matching: find.byType(Icon)),
      findsNothing,
    );
    expect(getLift(), findsNothing);
    await t.tap(getStart());
    await t.pump();
    expect(getStart(), findsNothing);
    expect(calls, isEmpty);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Bench • accessible navigation skips media and exposes only Start',
    (t) async {
      final calls = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      await mount(t, accessible: true);
      expect(find.semantics.byLabel('Главная'), findsNothing);
      expect(find.semantics.byLabel('Начать'), findsOne);
      t.semantics.tap(find.semantics.byLabel('Начать'));
      await t.pumpAndSettle();
      expect(getStart(), findsNothing);
      expect(find.semantics.byLabel('Главная'), findsOne);
      expect(calls, isEmpty);
    },
  );
  testWidgets('Bench • decoder unavailable still opens home', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      c,
    ) async {
      if (c.method == 'open') throw PlatformException(code: 'decode');
      return null;
    });
    await mount(t);
    await t.pump();
    expect(getStart(), findsOneWidget);
    await t.tap(getStart());
    await t.pump();
    expect(getStart(), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('Bench • one press per tap with live playback events', (t) async {
    final calls = <MethodCall>[];
    final bus = t.binding.defaultBinaryMessenger;
    bus.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return c.method == 'open' ? 42 : null;
    });
    await mount(t, vibrate: false, sound: false);
    await t.pump();
    await t.pump();
    final owner = calls.first.arguments['session'] as int;
    Future<void> event(String name, int i) async {
      final packet = const StandardMethodCodec().encodeMethodCall(
        MethodCall(name, {'session': owner, 'index': i, 'position': 0}),
      );
      await bus.handlePlatformMessage(channel.name, packet, (_) {});
      await t.pump();
      await t.pump();
    }

    int plays() => calls.where((m) => m.method == 'play').length;
    final video = find.byType(Texture);
    late Element scene;
    void expectSameScene() {
      expect(identical(t.element(video), scene), isTrue);
      expect(t.widget<Texture>(video).textureId, 42);
      expect(t.getRect(video), const Rect.fromLTWH(0, 0, 402, 874));
      expect(
        find.ancestor(
          of: video,
          matching: find.byWidgetPredicate(
            (w) => w is Opacity && w.opacity < 1,
          ),
        ),
        findsNothing,
      );
      expect(find.byType(Image), findsNothing);
    }

    for (int i = 0; i < 7; i++) {
      expect(
        calls.where((m) => m.method == 'prepare').last.arguments['index'],
        i,
      );
      await event('ready', i);
      if (i != 0) {
        expect(plays(), i);
        await t.pump(const Duration(seconds: 3));
        expectSameScene();
        if (i == 2) {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          await t.pump();
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await t.pump();
          expectSameScene();
        }
        expect(plays(), i);
        if (i == 1) {
          await t.sendKeyEvent(LogicalKeyboardKey.enter);
        } else {
          await t.tap(getLift());
        }
        await t.pump();
        await t.tap(getLift(), warnIfMissed: false);
        await t.pump();
        expectSameScene();
      }
      expect(plays(), i + 1);
      await event('firstFrame', i);
      if (i == 0) scene = t.element(video);
      expectSameScene();
      if (i == 6) {
        await t.pump(const Duration(milliseconds: 1250));
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await t.pump();
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pump();
        expect(calls.where((m) => m.method == 'pause'), isNotEmpty);
        expect(calls.where((m) => m.method == 'resume'), isNotEmpty);
      }
      await t.pump(const Duration(seconds: 4));
      await event('complete', i);
      expectSameScene();
      await event('complete', i);
    }
    expect(getStart(), findsNothing);
    await t.pump(const Duration(milliseconds: 800));
    expectSameScene();
    await t.pump(const Duration(milliseconds: 1200));
    expect(identical(t.element(video), scene), isTrue);
    expect(t.getRect(video).left, inExclusiveRange(-270.5, 0));
    await t.pump(const Duration(milliseconds: 1550));
    final dock = t.getRect(video);
    // The white plate on the last video frame lands on HomeRating.
    expect(dock.left + 320.5, closeTo(50, .5));
    expect(dock.top + 392, closeTo(125 + 48, .5));
    final quote = find.byKey(quoteKey);
    final original = t.element(quote);
    // Sample the real overlay, including its mask, at the centre of the
    // white stand-in for the home quote. A mounted but covered quote fails.
    Future<int?> quoteBrightness() async {
      final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(sceneKey),
      );
      final point = t.getCenter(quote);
      return t.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return data!.getUint8(
            (image.width * point.dy.floor() + point.dx.floor()) * 4,
          );
        } finally {
          image.dispose();
        }
      });
    }

    await t.pump(const Duration(milliseconds: 3100)); // 6650 ms
    expect(video, findsNothing);
    expect(await quoteBrightness(), 0);
    await t.pump(const Duration(milliseconds: 405));
    expect(await quoteBrightness(), inInclusiveRange(126, 129));
    await t.pump(const Duration(milliseconds: 1605));
    expect(await quoteBrightness(), 255);
    expect(getStart(), findsOneWidget);
    expect(
      find.descendant(of: getStart(), matching: find.byType(Icon)),
      findsNothing,
    );
    expect(find.text('решением начать'), findsOneWidget);
    expect(plays(), 7);
    expect(t.getCenter(find.text('Начать')), t.getCenter(getStart()));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(await quoteBrightness(), 255);
    await t.pump(const Duration(seconds: 2));
    expect(identical(t.element(quote), original), isTrue);
    expect(await quoteBrightness(), 255);
    expect(getStart(), findsNothing);
    expect(calls.last.method, 'close');
    expect(calls.where((m) => m.method == 'sound'), isEmpty);
    expect(calls.every((m) => m.arguments['vibrate'] == false), isTrue);
    expect(t.takeException(), isNull);
  });
  testWidgets('Bench • timeline and linear motor limits', (t) async {
    final json = jsonDecode(
      await rootBundle.loadString('assets/bench/bench.json'),
    );
    final clips = json['segments'] as List;
    expect(clips.length, 7);
    expect(clips.first['pulses'], isEmpty);
    for (int i = 1; i <= 5; i++) {
      final pulse = (clips[i]['pulses'] as List).single;
      expect(pulse['kind'], 'lockout');
      expect(pulse['at'], clips[i]['lockout']);
      expect(pulse['percent'], [26, 31, 36, 41, 46][i - 1]);
    }
    final pulses = clips.last['pulses'] as List;
    int previous = 0;
    for (final p in pulses.take(pulses.length - 1)) {
      expect(p['kind'], 'shake');
      expect(p['percent'], greaterThan(previous));
      previous = p['percent'] as int;
      expect(p['at'] + p['ms'], lessThanOrEqualTo(json['drop']['slip']));
    }
    expect(previous, 50);
    expect(pulses.last['kind'], 'impact');
    expect(pulses.last['at'], 2500);
    expect(pulses.last['percent'], 95);
    expect(json['finale']['startLabel'], 'Начать');
  });
}
