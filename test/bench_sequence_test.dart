import 'dart:convert';
import 'package:peakit/widgets/home_rating.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/widgets/bench/bench_sequence.dart';

void main() {
  const channel = MethodChannel('peakit/bench31');
  const sceneKey = ValueKey('test-scene');

  Finder getStart() => find.byKey(const ValueKey('bench-start'));
  Finder getLift() => find.byKey(const ValueKey('bench-press'));
  Finder getSkip() => find.text('Пропустить');

  Future<void> event(WidgetTester t, int owner, String name, int i) async {
    final packet = const StandardMethodCodec().encodeMethodCall(
      MethodCall(name, {'session': owner, 'index': i, 'position': 0}),
    );
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      packet,
      (_) {},
    );
    await t.pump();
    await t.pump();
  }

  Future<void> mount(
    WidgetTester t, {
    bool reduced = false,
    bool accessible = false,
    bool sound = true,
    bool vibrate = true,
    double scale = 1,
    EdgeInsets safe = EdgeInsets.zero,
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
            viewPadding: safe,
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
                    SizedBox(
                      key: key,
                      width: size.width,
                      height: 108,
                      child: Builder(
                        builder: (c) {
                          final targets = RatingAnchors.of(c)!;
                          return Stack(
                            children: [
                              Positioned(
                                left: 45,
                                top: 20.5,
                                child: SizedBox(
                                  key: targets.plate,
                                  width: 10,
                                  height: 67,
                                ),
                              ),
                              Positioned(
                                left: 124,
                                top: 29,
                                child: SizedBox.square(
                                  key: targets.disc,
                                  dimension: 50,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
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
    expect(getSkip(), findsNothing);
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
      expect(getSkip(), findsNothing);
      t.semantics.tap(find.semantics.byLabel('Начать'));
      await t.pumpAndSettle();
      expect(getStart(), findsNothing);
      expect(find.semantics.byLabel('Главная'), findsOne);
      expect(calls, isEmpty);
    },
  );
  testWidgets('Bench • video failure still fades into home', (t) async {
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
    await t.pump(const Duration(milliseconds: 365));
    expect(t.widget<TextButton>(getStart()).enabled, isFalse);
    expect(find.byType(Texture), findsNothing);
    await t.pumpAndSettle();
    expect(getStart(), findsNothing);
    expect(t.takeException(), isNull);
  });
  for (final (phase, index) in [
    ('intro', 0),
    ('ready', 1),
    ('lifting', 1),
    ('drop', 6),
  ]) {
    testWidgets('Bench • skip during $phase fades into the same Start screen', (
      t,
    ) async {
      final calls = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        c,
      ) async {
        calls.add(c);
        return c.method == 'open' ? 42 : null;
      });
      await mount(
        t,
        size: const Size(320, 568),
        scale: 1.55,
        safe: const EdgeInsets.only(top: 36, right: 8),
      );
      final owner = calls.first.arguments['session'] as int;
      await event(t, owner, 'ready', 0);
      await event(t, owner, 'firstFrame', 0);
      await t.pump(const Duration(milliseconds: 1800));
      for (int i = 1; i <= index; i++) {
        await event(t, owner, 'complete', i - 1);
        await event(t, owner, 'ready', i);
        if (phase != 'ready') {
          await t.tap(getLift());
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
        }
      }

      final button = find.byKey(const ValueKey('bench-skip'));
      expect(t.getTopLeft(button).dy, greaterThanOrEqualTo(36));
      expect(t.getTopRight(button).dx, lessThanOrEqualTo(312));
      expect(t.getSize(button).height, greaterThanOrEqualTo(48));
      expect(find.semantics.byLabel('Пропустить'), findsOne);
      final video = find.byType(Texture);
      final frame = t.getRect(video);
      final skipAt = t.getCenter(getSkip());
      await t.tapAt(skipAt);
      await t.tapAt(skipAt);
      await t.pump();
      expect(calls.where((m) => m.method == 'skip'), hasLength(1));
      final count = calls.length;
      await event(t, owner, 'complete', index);
      await event(t, owner, 'failed', index);
      await t.pump(const Duration(milliseconds: 565));
      expect(t.getRect(video), frame);
      expect(
        t
            .widget<Opacity>(
              find.ancestor(of: video, matching: find.byType(Opacity)).first,
            )
            .opacity,
        closeTo(.5, .01),
      );
      expect(getStart(), findsNothing);
      expect(calls, hasLength(count));
      await t.pumpAndSettle();
      expect(video, findsNothing);
      expect(getLift(), findsNothing);
      expect(getSkip(), findsNothing);
      expect(find.text('решением начать'), findsOneWidget);
      expect(find.semantics.byLabel('Главная'), findsNothing);
      await t.tap(getStart());
      await t.pump();
      await t.pump(const Duration(milliseconds: 365));
      expect(t.widget<TextButton>(getStart()).enabled, isFalse);
      await t.pumpAndSettle();
      expect(find.semantics.byLabel('Главная'), findsOne);
      expect(calls.where((m) => m.method == 'close'), hasLength(1));
      expect(t.takeException(), isNull);
    });
  }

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
      await event(t, owner, 'ready', i);
      if (i != 0) {
        expect(plays(), i);
        expect(find.text('Выжать'), findsOneWidget);
        expect(find.semantics.byLabel('Выжать'), findsOne);
        expect(getSkip(), findsOneWidget);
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
      await event(t, owner, 'firstFrame', i);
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
      await event(t, owner, 'complete', i);
      expectSameScene();
      await event(t, owner, 'complete', i);
    }
    expect(getSkip(), findsNothing);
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
    expect(dock.top + 392, closeTo(50 + 54, .5));
    final message = find.text('Каждое великое достижение');
    double reveal() => t
        .widgetList<Opacity>(
          find.ancestor(of: message, matching: find.byType(Opacity)),
        )
        .map((w) => w.opacity)
        .reduce((a, b) => a * b);
    expect(message, findsNothing);
    await t.pump(const Duration(milliseconds: 2535)); // 6085 ms
    expect(
      t
          .widget<Opacity>(
            find.ancestor(of: video, matching: find.byType(Opacity)).first,
          )
          .opacity,
      closeTo(.5, .01),
    );
    await t.pump(const Duration(milliseconds: 565)); // 6650 ms
    expect(video, findsNothing);
    expect(reveal(), 0);
    final firstY = t.getTopLeft(message).dy;
    await t.pump(const Duration(milliseconds: 405));
    expect(reveal(), closeTo(.5, .01));
    final middleY = t.getTopLeft(message).dy;
    expect(middleY, lessThan(firstY));
    await t.pump(const Duration(milliseconds: 1605));
    expect(reveal(), 1);
    expect(t.getTopLeft(message).dy, lessThan(middleY));
    expect(find.text('Майк Ментцер'), findsNothing);
    expect(find.textContaining('Больше не значит лучше'), findsNothing);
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
    await t.pump(const Duration(milliseconds: 365));
    expect(reveal(), closeTo(.5, .01));
    await t.pump(const Duration(milliseconds: 535));
    expect(reveal(), 0);
    // At 900 ms the white Home surface is appearing from the top.
    // The panel at y=50..158 must remain fully visible throughout.
    final sceneLayer = t.renderObject<RenderRepaintBoundary>(
      find.byKey(sceneKey),
    );
    await t.runAsync(() async {
      final image = await sceneLayer.toImage();
      try {
        final pixels = (await image.toByteData())!;
        int light(int y) => pixels.getUint8(4 * (y * image.width + 200));
        expect(light(820), greaterThan(0));
        expect(light(12), inExclusiveRange(light(820), light(100)));
        expect(light(100), greaterThan(225));
      } finally {
        image.dispose();
      }
    });
    await t.pump(const Duration(seconds: 2));
    expect(message, findsNothing);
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
