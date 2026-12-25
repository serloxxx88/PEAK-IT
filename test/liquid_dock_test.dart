import 'package:flutter_test/flutter_test.dart';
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

  testWidgets(
    'Amber stays opaque while tabs and search transmit the live backdrop',
    (t) async {
      store.data = Journal();
      final page = PageController();
      final query = TextEditingController();
      addTearDown(page.dispose);
      addTearDown(query.dispose);
      final scene = GlobalKey();

      Future<List<int>?> sample(Color background) async {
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

      expect(
        await sample(const Color(0xFFFF0000)),
        everyElement(greaterThan(35)),
      );
      final blue = await sample(const Color(0xFF0000FF));
      expect(blue!.first, greaterThan(100));
      expect(blue.skip(1), everyElement(lessThan(-35)));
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
    expect(find.byType(QuickSearch), findsNothing);
    expect(find.byType(LiquidDock), findsOneWidget);
    await t.tap(search);
    await t.pumpAndSettle();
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
