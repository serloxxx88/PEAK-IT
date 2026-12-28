import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:peakit/main.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/screens/quick_search.dart';
import 'package:peakit/widgets/liquid_dock.dart';

void main() {
  Future<void> launch(WidgetTester t, {double width = 390}) async {
    t.view.physicalSize = Size(width * 2, width * 4.4);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const PeakItApp());
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
  }

  final tabs = find.byKey(const ValueKey('navigation-glass'));
  final pages = find.byKey(const ValueKey('navigation-pages'));
  final lens = find.byKey(const ValueKey('selection-lens'));
  final strip = find.byKey(const ValueKey('workout-accessory'));
  final search = find.byKey(const ValueKey('dock-search'));
  final input = find.byKey(const ValueKey('quick-search-input'));
  final icons = find.descendant(of: tabs, matching: find.byType(SvgPicture));
  final blur = find.descendant(
    of: tabs,
    matching: find.byWidgetPredicate((w) => w is ImageFiltered && w.enabled),
  );

  // The bow of the 40 dp sphere is smaller than one logical pixel.
  const scale = 4;
  const side = 38 * scale;
  Future<List<int>> readButton(WidgetTester t) async {
    final boundary = find.byKey(const ValueKey('navigation-boundary'));
    final origin =
        (t.getCenter(tabs) - t.getTopLeft(boundary)) * scale.toDouble();
    final layer = t.renderObject<RenderRepaintBoundary>(boundary);
    return (await t.runAsync(() async {
      final image = await layer.toImage(pixelRatio: scale.toDouble());
      try {
        final pixels = (await image.toByteData())!;
        return [
          for (int y = -side ~/ 2; y < side ~/ 2; y++)
            for (int x = -side ~/ 2; x < side ~/ 2; x++)
              pixels.getUint8(
                4 *
                    ((origin.dy.round() + y) * image.width +
                        origin.dx.round() +
                        x),
              ),
        ];
      } finally {
        image.dispose();
      }
    }))!;
  }

  testWidgets('The workout button stays put across tabs and in setup', (
    t,
  ) async {
    store.data = Journal();
    await launch(t, width: 402);
    final rect = t.getRect(strip);
    final icon = find.byIcon(Icons.fitness_center_rounded);
    final title = find.text('Начать тренировку');
    final label = t.getRect(title);
    final iconX = t.getCenter(find.descendant(of: strip, matching: icon)).dx;
    void check(Finder button, {bool setup = false}) {
      final frame = t.getRect(button);
      if (!setup) expect(frame, rect);
      expect(frame.size, rect.size);
      expect(frame.left, rect.left);
      expect(t.getRect(title).center.dx, closeTo(label.center.dx, .01));
      expect(
        t.getCenter(find.descendant(of: button, matching: icon)).dx,
        closeTo(iconX, .01),
      );
      final ink = t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Начать тренировку'),
          )
          .style!
          .foregroundColor!
          .resolve({});
      expect(ink, AppColors.ink);
    }

    for (final tab in ['statistics', 'profile', 'home']) {
      await t.tap(find.byKey(ValueKey('$tab-navigation-button')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 95));
      check(strip);
      await t.pumpAndSettle();
      check(strip);
    }
    await t.tap(title);
    await t.pumpAndSettle();
    expect(find.text('Подготовка'), findsOneWidget);
    check(strip, setup: true);
  });

  testWidgets('Soft dock aligns with the cards without shrinking tab icons', (
    t,
  ) async {
    store.data = Journal();
    await launch(t, width: 360);
    addTearDown(t.binding.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (width, scale) in [(360.0, 1.0), (320.0, 2.0)]) {
      t.view.physicalSize = Size(2 * width, 1560);
      t.binding.platformDispatcher.textScaleFactorTestValue = scale;
      await t.pumpAndSettle();
      final rail = t.getRect(tabs);
      final circle = t.getRect(search);
      expect(rail.left, Space.page);
      expect(rail.height, 60);
      expect(rail.top - t.getBottomLeft(strip).dy, 12);
      expect(circle.size, const Size.square(60));
      expect(circle.right, width - Space.page);
      expect(circle.left - rail.right, 8);
      expect(circle.top, rail.top);
      expect(t.getSize(lens).height, 52);
      for (final icon in icons.evaluate()) {
        expect(t.getRect(find.byWidget(icon.widget)).height, closeTo(20, .01));
      }
      for (final key in ['statistics', 'home', 'profile']) {
        final tab = find.byKey(ValueKey('$key-navigation-button'));
        expect(tab.hitTestable(), findsOneWidget);
        expect(t.getSize(tab).shortestSide, greaterThanOrEqualTo(48));
      }
    }
  });

  testWidgets('154 · The lens bends a stripe only at the rim', (t) async {
    await t.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      );
      final shader = program.fragmentShader();
      const bounds = Rect.fromLTWH(0, 0, 160, 240);
      Future<ui.Image> draw(void Function(Canvas) paint) async {
        final recorder = ui.PictureRecorder();
        paint(Canvas(recorder));
        final picture = recorder.endRecording();
        final image = await picture.toImage(160, 240);
        picture.dispose();
        return image;
      }

      final scene = await draw((canvas) {
        canvas.drawRect(bounds, Paint()..color = Colors.black);
        for (final y in [73.0, 113.0]) {
          canvas.drawRect(
            Rect.fromLTWH(0, y, 160, 4),
            Paint()..color = Colors.red,
          );
        }
      });
      try {
        // At 2x, the rail starts at y=70. The other lenses are off screen.
        final params = <double>[
          160,
          240,
          2,
          80,
          110,
          60,
          40,
          -100,
          -100,
          40,
          40,
          -100,
          -100,
          40,
          40,
          1,
        ];
        for (final (i, v) in params.indexed) {
          shader.setFloat(i, v);
        }
        shader.setImageSampler(0, scene);
        final result = await draw(
          (canvas) => canvas.drawRect(bounds, Paint()..shader = shader),
        );
        final pixels = (await result.toByteData())!;
        result.dispose();
        int red(int y) => pixels.getUint8(4 * (y * 160 + 80));
        expect(red(70), greaterThan(200));
        expect(red(110), 0);
        expect(red(113), Colors.red.toARGB32() >> 16 & 255);
      } finally {
        shader.dispose();
        scene.dispose();
      }
    });
  });

  testWidgets(
    '154 · Clear glass reveals the backdrop, amber keeps its colour',
    (t) async {
      store.data = Journal();
      final page = PageController();
      final query = TextEditingController();
      addTearDown(page.dispose);
      addTearDown(query.dispose);
      final scene = GlobalKey();

      Future<List<int>?> sample(
        Color background, [
        GlassPreferences glass = defaultGlass,
      ]) async {
        await t.pumpWidget(
          MaterialApp(
            home: Center(
              child: RepaintBoundary(
                key: scene,
                child: SizedBox(
                  width: 390,
                  height: LiquidDock.height,
                  child: ColoredBox(
                    color: background,
                    child: GlassStyle(
                      values: glass,
                      child: LiquidDock(
                        currentIndex: 0,
                        controller: page,
                        onSelected: (_) {},
                        compact: false,
                        onSearch: () {},
                        searching: false,
                        query: query,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        return t.runAsync(() async {
          final image = await captureImage(scene.currentContext! as Element);
          try {
            final pixels = (await image.toByteData())!;
            // Sample unlettered areas inside each of the three capsules.
            return [
              for (final (x, y) in [(299, 24), (26, 87), (340, 87)])
                pixels.getUint8(4 * (y * image.width + x)) -
                    pixels.getUint8(4 * (y * image.width + x) + 2),
            ];
          } finally {
            image.dispose();
          }
        });
      }

      final red = await sample(const Color(0xFFFF0000));
      expect(red, everyElement(greaterThan(35)));
      final blue = await sample(const Color(0xFF0000FF));
      expect(blue!.first, greaterThan(100));
      expect(red!.first - blue.first, inInclusiveRange(1, 25));
      expect(blue.skip(1), everyElement(lessThan(-35)));

      // A red-blue difference of ±255 rules out even a faint tint.
      const clear = (brightness: 100, transparency: 100, blur: 0);
      const solid = (brightness: 50, transparency: 0, blur: 0);
      const scarlet = Color(0xFFFF0000);
      const azure = Color(0xFF0000FF);
      expect((await sample(scarlet, clear))!.skip(1), [255, 255]);
      expect((await sample(azure, clear))!.skip(1), [-255, -255]);
      expect(await sample(scarlet, solid), await sample(azure, solid));
    },
  );

  testWidgets('Drag the lens, minimize on scroll, and restore on reverse', (
    t,
  ) async {
    store.data = Journal();
    await launch(t);
    final controller = t.widget<PageView>(pages).controller!;
    final center = t.getCenter(lens);
    final drag = await t.startGesture(center);
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(35, 0));
    await t.pump(const Duration(milliseconds: 110));
    expect(t.getCenter(lens).dx, greaterThan(center.dx + 40));
    await drag.up();
    await t.pumpAndSettle();
    expect(controller.page, 2);
    await t.tap(find.byKey(const ValueKey('home-navigation-button')));
    await t.pumpAndSettle();
    expect(controller.page, 1);
    final top = t.getTopLeft(strip).dy;
    await t.dragFrom(const Offset(160, 470), const Offset(0, -195));
    await t.pump();
    await t.pump(const Duration(milliseconds: 180));
    expect(t.getSize(tabs).width, lessThan(280));
    await t.pumpAndSettle();
    expect(t.getSize(tabs).width, 50);
    expect(t.getTopLeft(strip).dy, greaterThan(top));
    expect(t.getCenter(tabs).dy, closeTo(t.getCenter(strip).dy, .01));
    expect(t.getCenter(strip).dy, closeTo(t.getCenter(search).dy, .01));
    expect(t.getRect(strip).overlaps(t.getRect(search)), isFalse);
    await t.dragFrom(const Offset(160, 260), const Offset(0, 125));
    await t.pumpAndSettle();
    expect(t.getTopLeft(strip).dy, closeTo(top, .01));
    expect(t.getRect(strip).overlaps(t.getRect(tabs)), isFalse);
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  for (final width in [320.0, 402.0]) {
    testWidgets('Swipes restore the dock for the destination at $width', (
      t,
    ) async {
      store.data = Journal();
      await launch(t, width: width);
      t.view.physicalSize = Size(2 * width, 1408);
      await t.pumpAndSettle();
      final controller = t.widget<PageView>(pages).controller!;
      final expanded = t.getSize(tabs).width;

      Future<void> scrollDown() async {
        await t.dragFrom(const Offset(140, 450), const Offset(0, -400));
        await t.pumpAndSettle();
        expect(t.getSize(tabs).width, 50);
      }

      Future<void> swipeTo(int index, {bool stayCompact = false}) async {
        final left = index > controller.page!;
        // Start outside the calendar so the gesture moves the whole tab.
        await t.dragFrom(
          Offset(left ? width - 6 : 6, 125),
          Offset(width * (left ? -.8 : .8), 0),
        );
        if (stayCompact) {
          await t.pump();
          await t.pump(const Duration(milliseconds: 150));
          expect(t.getSize(tabs).width, 50);
        }
        await t.pumpAndSettle();
        expect(controller.page, index);
      }

      await scrollDown();
      final week = t.getTopLeft(find.text('За неделю')).dy;
      await swipeTo(2);
      expect(t.getSize(tabs).width, expanded);
      await scrollDown();
      final settings = t.getTopLeft(find.text('Настройки')).dy;
      final center = t.getCenter(tabs);
      expect(t.getCenter(icons), center);
      final swipe = await t.startGesture(const Offset(15, 135));
      await swipe.moveBy(const Offset(24, 0));
      await swipe.moveBy(Offset(width * .46, 0));
      await t.pump();
      expect(controller.page, inExclusiveRange(1.5, 1.65));
      expect(blur, findsNWidgets(2));
      final first = await readButton(t);
      // The inner edge of the profile grid must bow out in the middle.
      // A rotated flat panel would keep all three rows on one straight line.
      Iterable<int> lit(List<int> pixels, int y) =>
          Iterable<int>.generate(side).where((x) => pixels[side * y + x] > 128);
      int profileEdge(List<int> pixels, int y) =>
          lit(pixels, y).firstWhere((x) => x >= side ~/ 2);
      int homeEdge(List<int> pixels) =>
          lit(pixels, side ~/ 2).lastWhere((x) => x < side ~/ 2);
      final middle = profileEdge(first, side ~/ 2);
      for (final y in [8 * scale, side - 8 * scale - 1]) {
        expect(middle - profileEdge(first, y), inInclusiveRange(1, 5));
      }
      await swipe.moveBy(Offset(width * .18, 0));
      await t.pump();
      expect(controller.page, lessThan(1.5));
      final next = await readButton(t);
      expect(profileEdge(next, side ~/ 2), greaterThan(middle));
      expect(homeEdge(next), greaterThan(homeEdge(first)));
      await swipe.moveBy(Offset(-width * .18, 0));
      await t.pump();
      expect(await readButton(t), orderedEquals(first));
      await swipe.cancel();
      await t.pumpAndSettle();
      expect(controller.page, 2);
      expect(t.getCenter(icons), center);
      expect(blur, findsNothing);
      await swipeTo(1, stayCompact: true);
      expect(t.getTopLeft(find.text('За неделю')).dy, closeTo(week, .1));
      expect(t.getSize(tabs).width, 50);
      // The mountain is wider than the other icons. Switching from the SVG
      // to the projection should preserve its height at the start of a drag.
      final still = await readButton(t);
      final start = await t.startGesture(Offset(width - 6, 125));
      await start.moveBy(const Offset(-24, 0));
      await start.moveBy(const Offset(-4, 0));
      await t.pump();
      expect(controller.page, greaterThan(1));
      final moving = await readButton(t);
      int height(List<int> pixels) =>
          pixels.lastIndexWhere((p) => p > 128) ~/ side -
          pixels.indexWhere((p) => p > 128) ~/ side;
      expect(height(moving), closeTo(height(still), scale));
      await start.cancel();
      await t.pumpAndSettle();
      await swipeTo(2, stayCompact: true);
      expect(t.getTopLeft(find.text('Настройки')).dy, closeTo(settings, .1));
      expect(t.getSize(tabs).width, 50);

      await t.dragFrom(const Offset(140, 130), const Offset(0, 400));
      await t.pumpAndSettle();
      expect(t.getSize(tabs).width, expanded);
      await swipeTo(1);
      expect(t.getSize(tabs).width, 50);
      await swipeTo(2);
      expect(t.getSize(tabs).width, expanded);

      await t.tap(find.byKey(const ValueKey('home-navigation-button')));
      await t.pumpAndSettle();
      expect(t.getSize(tabs).width, 50);
      // When all content fits, the restored offset is clamped back to zero.
      t.view.physicalSize = Size(2 * width, 3200);
      await t.pumpAndSettle();
      final home = Scrollable.of(t.element(find.text('За неделю'))).position;
      expect(home.maxScrollExtent, 0);
      expect(home.pixels, 0);
      expect(t.getSize(tabs).width, expanded);
    });
  }

  testWidgets('Reduced motion keeps one centred, sharp icon during a swipe', (
    t,
  ) async {
    t.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    store.data = Journal();
    await launch(t, width: 320);
    await t.dragFrom(const Offset(140, 450), const Offset(0, -400));
    await t.pumpAndSettle();
    expect(t.getSize(tabs).width, 50);
    final swipe = await t.startGesture(const Offset(314, 125));
    await swipe.moveBy(const Offset(-24, 0));
    await swipe.moveBy(const Offset(-135, 0));
    await t.pump();
    final page = t.widget<PageView>(pages).controller!.page;
    expect(page, inExclusiveRange(1.3, 1.5));
    expect(icons, findsOneWidget);
    expect(t.getCenter(icons), t.getCenter(tabs));
    expect(t.getSize(icons).width, closeTo(28.5, .05));
    expect(t.getSize(icons).height, 24);
    expect(blur, findsNothing);
    await swipe.cancel();
    await t.pumpAndSettle();
    await t.tap(tabs);
    await t.pumpAndSettle();
    expect(icons, findsNWidgets(3));
  });

  testWidgets('Cancelling a lens drag returns it to the active tab', (t) async {
    store.data = Journal();
    await launch(t);
    final controller = t.widget<PageView>(pages).controller!;
    final center = t.getCenter(lens);
    final drag = await t.startGesture(center);
    await t.pump(const Duration(milliseconds: 220));
    await drag.moveBy(const Offset(-40, 0));
    await drag.moveBy(const Offset(-40, 0));
    await t.pump(const Duration(milliseconds: 150));
    expect(t.getCenter(lens).dx, lessThan(center.dx - 40));
    await drag.cancel();
    await t.pumpAndSettle();
    expect(controller.page, 1);
    expect(t.getCenter(lens), center);
  });

  testWidgets('Search opens from the dock and navigates to a real exercise', (
    t,
  ) async {
    store.data = Journal();
    await launch(t, width: 320);
    await t.tap(search);
    await t.pumpAndSettle();
    expect(find.byType(QuickSearch), findsOneWidget);
    expect(t.getSize(search).width, greaterThan(270));
    t.view.viewInsets = const FakeViewPadding(bottom: 520);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(search).dy, lessThan(444));
    await t.enterText(input, 'неттакогораздела');
    await t.pumpAndSettle();
    expect(find.text('Ничего не найдено'), findsOneWidget);
    await t.tap(find.byTooltip('Очистить'));
    await t.enterText(input, 'жим штанги лежа');
    await t.pumpAndSettle();
    t.view.resetViewInsets();
    await t.tap(find.text('Жим штанги лёжа').first);
    await t.pumpAndSettle();
    expect(find.text('Динамика упражнения'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.byType(QuickSearch), findsOneWidget);
    expect(t.widget<TextField>(input).controller!.text, 'жим штанги лежа');
    expect(t.testTextInput.isVisible, isFalse);
    expect(find.byType(LiquidDock), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(QuickSearch), findsNothing);
    expect(find.byType(LiquidDock), findsOneWidget);
  });
  testWidgets('Accessory pauses and resumes only the current draft', (t) async {
    store.data = Journal()..draft = Session(today(), []);
    store.refresh();
    await launch(t);
    expect(find.text('Продолжить тренировку'), findsOneWidget);
    await t.tap(find.byTooltip('Пауза занятия'));
    await t.pumpAndSettle();
    expect(diary.draft!.paused, isNotNull);
    await t.tap(find.byTooltip('Возобновить занятие'));
    await t.pumpAndSettle();
    expect(diary.draft!.paused, isNull);
    expect(diary.history, isEmpty);
  });
}
