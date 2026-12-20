import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:peakit/main.dart';
import 'package:peakit/store.dart';
import 'package:peakit/ui.dart' show months;
import 'package:peakit/widgets/calendar_lens.dart';
import 'package:peakit/widgets/glass.dart';
import 'package:peakit/screens/navigation_shell.dart';
import 'package:peakit/screens/splash_screen.dart';
import 'package:peakit/widgets/peak_bottom_navigation.dart';

void main() {
  final pages = find.byKey(const ValueKey('navigation-pages'));

  testWidgets('opens home and switches fixed bottom navigation', (
    WidgetTester tester,
  ) async {
    const installed = '0.1-beta · сборка 42';
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(local, (call) async {
      expect(call.method, 'appVersion');
      return installed;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(local, null);
      store.appVersion = null;
    });
    await store.loadVersion();
    await tester.pumpWidget(const PeakItApp());

    expect(find.byType(SplashScreen), findsOneWidget);
    final artwork = tester.widget<Image>(
      find.byKey(const ValueKey('splash-artwork')),
    );
    expect((artwork.image as AssetImage).assetName, 'design/assets/tog.png');
    expect(artwork.fit, BoxFit.fitWidth);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationShell), findsOneWidget);
    void checkSelection(int selected) {
      final panel = find.byKey(const ValueKey('navigation-glass'));
      final indicator = find.byKey(const ValueKey('selection-lens'));
      final button = find.byKey(
        ValueKey(
          '${['statistics', 'home', 'profile'][selected]}-navigation-button',
        ),
      );
      final bounds = tester.getRect(panel);
      final active = tester.getRect(indicator);
      expect(active, rectMoreOrLessEquals(tester.getRect(button)));
      expect(active.top - bounds.top, closeTo(3, .01));
      expect(bounds.bottom - active.bottom, closeTo(3, .01));
      if (selected == 0) expect(active.left - bounds.left, closeTo(3, .01));
      if (selected == 2) expect(bounds.right - active.right, closeTo(3, .01));
      expect(
        tester.widget<GlassPanel>(indicator).radius,
        tester.widget<GlassPanel>(panel).radius - 3,
      );

      final icons = tester.widgetList<SvgPicture>(
        find.descendant(
          of: find.byType(PeakBottomNavigation),
          matching: find.byType(SvgPicture),
        ),
      );
      expect(icons, hasLength(3));
      for (final (index, icon) in icons.indexed) {
        expect(
          icon.colorFilter,
          ColorFilter.mode(
            index == selected ? Colors.white : const Color(0xffc1c1c5),
            BlendMode.srcIn,
          ),
        );
      }
    }

    checkSelection(1);
    final navigation = find.byKey(const ValueKey('navigation-glass'));
    final bar = tester.widget<GlassPanel>(navigation);
    expect(bar.radius, 31);
    expect(bar.raised, isTrue);
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(
      find.ancestor(
        of: navigation,
        matching: find.byKey(const ValueKey('navigation-boundary')),
      ),
      findsOneWidget,
    );
    expect(
      tester.getBottomLeft(pages).dy,
      greaterThan(tester.getBottomLeft(navigation).dy),
    );
    final lens = find.byKey(const ValueKey('selection-lens'));
    expect(
      tester.getCenter(lens).dx,
      closeTo(tester.getCenter(navigation).dx, .1),
    );
    PageController pageController = tester.widget<PageView>(pages).controller!;
    expect(pageController.page, 1);

    final statisticsButton = find.byKey(
      const ValueKey('statistics-navigation-button'),
    );
    await tester.tap(statisticsButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(pageController.page, lessThan(1));
    expect(
      tester.getCenter(lens).dx,
      lessThan(tester.getCenter(navigation).dx),
    );
    await tester.pumpAndSettle();
    expect(pageController.page, 0);
    checkSelection(0);

    final navigationTopBeforeScroll = tester.getTopLeft(statisticsButton).dy;
    await tester.drag(
      find.byKey(const ValueKey('statistics-scroll-view')),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(tester.getTopLeft(statisticsButton).dy, navigationTopBeforeScroll);

    await tester.tap(find.byKey(const ValueKey('profile-navigation-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(pageController.page, greaterThan(0));
    await tester.pumpAndSettle();

    pageController = tester.widget<PageView>(pages).controller!;
    expect(pageController.page, 2);
    checkSelection(2);

    await tester.drag(
      find.byType(ListView).hitTestable().first,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();
    final version = find.text(installed);
    expect(version, findsOneWidget);
    expect(
      tester.getTopLeft(version).dy,
      greaterThan(tester.getBottomLeft(find.text('Настройки')).dy),
    );
    expect(
      tester.getBottomLeft(version).dy,
      lessThan(navigationTopBeforeScroll),
    );

    await tester.drag(pages, const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(pageController.page, 1);
    checkSelection(1);

    await tester.drag(
      find.byKey(const ValueKey('rating-glass')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(pageController.page, 2);
  });

  testWidgets('Only a swipe on the calendar takes priority during a tab tap', (
    t,
  ) async {
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const PeakItApp());
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    final tabs = t.widget<PageView>(pages).controller!;
    final grid = find.descendant(
      of: find.byKey(const ValueKey('calendar-glass')),
      matching: find.byType(PageView),
    );
    final initial = t.widget<PageView>(grid).controller!.initialPage;
    Future<void> returnHome() async {
      await t.tap(find.byKey(const ValueKey('statistics-navigation-button')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('home-navigation-button')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(tabs.page, inExclusiveRange(.5, 1));
    }

    await returnHome();
    await t.timedDragFrom(
      t.getCenter(grid) + const Offset(70, 0),
      const Offset(-240, 0),
      const Duration(milliseconds: 140),
    );
    await t.pumpAndSettle();
    expect(tabs.page, 1);
    expect(t.widget<PageView>(grid).controller!.page, initial + 1);

    await returnHome();
    await t.timedDragFrom(
      t.getCenter(find.text('СБ')),
      const Offset(-240, 0),
      const Duration(milliseconds: 140),
    );
    await t.pumpAndSettle();
    expect(tabs.page, 2);
  });

  for (final width in [320.0, 402.0]) {
    testWidgets('Calendar takes a second swipe while Home settles at $width', (
      t,
    ) async {
      t.view.physicalSize = Size(width, width * 2.15);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      final tabs = t.widget<PageView>(pages).controller!;
      final calendar = find.byKey(const ValueKey('calendar-glass'));
      final grid = find.descendant(
        of: calendar,
        matching: find.byType(PageView),
      );
      final startMonth = t.widget<PageView>(grid).controller!.initialPage;
      for (final side in [0, 2]) {
        final direction = side - 1;
        await t.drag(
          find.byKey(const ValueKey('rating-glass')),
          Offset(-direction * width * .8, 0),
        );
        await t.pumpAndSettle();
        expect(tabs.page, side);
        // Return with a swipe, then immediately swipe again in the same
        // direction on the incoming calendar before the outer PageView rests.
        await t.drag(pages, Offset(direction * width * .72, 0));
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expect(tabs.page!.round(), 1);
        expect(tabs.position.isScrollingNotifier.value, isTrue);
        final months = t.widget<PageView>(grid).controller!;
        final from =
            t.getCenter(calendar) + Offset(-direction * width * .25, 0);
        await t.timedDragFrom(
          from,
          Offset(direction * width * .67, 0),
          const Duration(milliseconds: 140),
        );
        await t.pumpAndSettle();
        expect(tabs.page, 1);
        expect(months.page, startMonth - direction);
        expect(find.byType(BottomSheet), findsNothing);
        await t.tap(find.textContaining(RegExp(r'\d{4} г$')));
        await t.pumpAndSettle();
        expect(months.page, startMonth);
      }
    });

    testWidgets(
      'Only the calendar follows a horizontal calendar swipe at $width',
      (t) async {
        t.view.physicalSize = Size(width, width * 2.15);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(const PeakItApp());
        await t.pump(const Duration(seconds: 2));
        await t.pumpAndSettle();
        final tabs = t.widget<PageView>(pages).controller!;
        final calendar = find.byKey(const ValueKey('calendar-glass'));
        final now = DateTime.now();
        Finder caption(int offset) {
          final m = DateTime.utc(now.year, now.month + offset);
          return find.text('${months[m.month - 1].toUpperCase()} ${m.year} г');
        }

        final rect = t.getRect(calendar);
        final fixed = {
          for (final finder in [
            find.text('ПН'),
            find.text('ВС'),
            find.byTooltip('Предыдущий месяц'),
            find.byTooltip('Следующий месяц'),
          ])
            finder: t.getRect(finder),
        };
        final monthCenter = t.getCenter(caption(0));
        final grids = find.descendant(
          of: calendar,
          matching: find.byType(Table),
        );
        final lens = find.descendant(
          of: calendar,
          matching: find.byType(CalendarLens),
        );
        final originalLens = t.state(lens);
        final overlays = find.descendant(
          of: calendar,
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.foregroundPainter != null,
            description: 'fixed glass overlay',
          ),
        );
        void expectFixedFrame() {
          expect(calendar, findsOneWidget);
          expect(t.getRect(calendar), rect);
          expect(lens, findsOneWidget);
          expect(t.state(lens), same(originalLens));
          expect(t.getRect(lens), rect);
          expect(
            find.descendant(of: lens, matching: find.byType(Table)),
            findsNWidgets(grids.evaluate().length),
          );
          for (final entry in fixed.entries) {
            expect(entry.key, findsOneWidget);
            expect(t.getRect(entry.key), entry.value);
          }
          final label = find.textContaining(RegExp(r'\d{4} г$'));
          expect(label, findsOneWidget);
          expect(t.getCenter(label), offsetMoreOrLessEquals(monthCenter));
          expect(overlays, findsWidgets);
          for (final overlay in t.widgetList<CustomPaint>(overlays)) {
            expect(t.getRect(find.byWidget(overlay)), rect);
          }
          // Straight borders follow the real cell bounds on both pages.
          for (final table in t.widgetList<Table>(grids)) {
            final border = table.border;
            expect(border, isNotNull);
            expect(border!.borderRadius, BorderRadius.zero);
            expect(border.horizontalInside.style, BorderStyle.solid);
            expect(border.verticalInside, border.horizontalInside);
            expect(
              border.left.width + border.right.width,
              closeTo(border.verticalInside.width, .001),
            );
            final bounds = t.getRect(find.byWidget(table));
            for (final (row, cells) in table.children.indexed) {
              for (final (column, cell) in cells.children.indexed) {
                final expected = Rect.fromLTWH(
                  bounds.left + column * rect.width / 7,
                  bounds.top + row * rect.height / 6,
                  rect.width / 7,
                  rect.height / 6,
                );
                expect(
                  t.getRect(find.byWidget(cell)),
                  rectMoreOrLessEquals(expected),
                );
              }
            }
          }
        }

        final start = rect.center + Offset(rect.width * .35, 0);
        final gesture = await t.startGesture(start);
        await gesture.moveBy(const Offset(-35, 0));
        await gesture.moveBy(Offset(-rect.width * .6, 0));
        await t.pump();
        expect(tabs.page, 1);
        expectFixedFrame();
        expect(grids, findsNWidgets(2));
        expect(
          t.getRect(grids.first).right,
          closeTo(t.getRect(grids.last).left, .001),
        );
        expect(t.getTopLeft(grids.first).dx, lessThan(rect.left));
        expect(
          t.getTopLeft(grids.last).dx,
          inExclusiveRange(rect.left, rect.right),
        );
        await gesture.up();
        await t.pumpAndSettle();
        expectFixedFrame();
        expect(caption(1).hitTestable(), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(tabs.page, 1);

        await t.dragFrom(
          rect.centerLeft + const Offset(18, 0),
          Offset(rect.width * .75, 0),
        );
        await t.pumpAndSettle();
        expect(caption(0).hitTestable(), findsOneWidget);
        expect(tabs.page, 1);
        await t.tap(find.byTooltip('Предыдущий месяц'));
        await t.pumpAndSettle();
        expect(caption(-1).hitTestable(), findsOneWidget);
        await t.tap(caption(-1));
        await t.pumpAndSettle();
        expect(caption(0).hitTestable(), findsOneWidget);
        await t.tap(find.byTooltip('Следующий месяц'));
        await t.pumpAndSettle();
        expect(caption(1).hitTestable(), findsOneWidget);
        await t.tap(find.byTooltip('Предыдущий месяц'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        expectFixedFrame();
        await t.pumpAndSettle();
        expect(caption(0).hitTestable(), findsOneWidget);
        final shortDrag = await t.startGesture(rect.center);
        await shortDrag.moveBy(const Offset(-35, 0));
        await shortDrag.moveBy(const Offset(-30, 0));
        await shortDrag.cancel();
        await t.pumpAndSettle();
        expect(caption(0).hitTestable(), findsOneWidget);
        expect(tabs.page, 1);
        await t.tap(calendar);
        await t.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();

        // The labels and arrow buttons are outside the swipeable date grid.
        for (final (target, direction) in [
          (find.text('ВС'), -1),
          (caption(0), 1),
          (find.byTooltip('Следующий месяц'), -1),
          (find.byTooltip('Предыдущий месяц'), 1),
          (find.byKey(const ValueKey('rating-glass')), 1),
        ]) {
          await t.drag(target, Offset(direction * width * .8, 0));
          await t.pumpAndSettle();
          expect(tabs.page, 1 - direction, reason: target.toString());
          await t.tap(find.byKey(const ValueKey('home-navigation-button')));
          await t.pumpAndSettle();
          expect(tabs.page, 1);
          expect(caption(0).hitTestable(), findsOneWidget);
        }
      },
    );
  }

  testWidgets(
    'Pixso sheet uses one glass calendar and month changes stay local',
    (t) async {
      t.view.physicalSize = const Size(804, 1748);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      final title = t.widget<Container>(
        find.byKey(const ValueKey('sheet-Главная')),
      );
      final sheet = title.decoration! as BoxDecoration;
      expect(sheet.color, Colors.black);
      expect(
        sheet.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(15)),
      );
      final scaffold = t.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, const Color(0xFF0F1014));
      final calendar = find.byKey(const ValueKey('calendar-glass'));
      final rating = find.byKey(const ValueKey('rating-glass'));
      final originalRating = t.widget<GlassPanel>(rating);
      expect(originalRating.raised, isTrue);
      expect(t.widget<GlassPanel>(calendar).interactive, isTrue);
      expect(
        find.descendant(of: calendar, matching: find.byType(GlassPanel)),
        findsNothing,
      );
      final table = find.descendant(of: calendar, matching: find.byType(Table));
      final rows = t.widget<Table>(table).children;
      expect(rows, hasLength(6));
      expect(rows.every((r) => r.children.length == 7), isTrue);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        find.descendant(of: calendar, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      expect(find.byType(ImageFiltered), findsNothing);
      await t.tap(find.byTooltip('Следующий месяц'));
      await t.pumpAndSettle();
      expect(t.widget<GlassPanel>(rating), same(originalRating));
      final beforeScroll = t.getTopLeft(calendar).dy;
      final gesture = await t.startGesture(t.getCenter(calendar));
      await t.pump(const Duration(milliseconds: 90));
      await gesture.moveBy(const Offset(0, -95));
      await gesture.moveBy(const Offset(0, -30));
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(t.getTopLeft(calendar).dy, lessThan(beforeScroll));
      expect(t.hasRunningAnimations, isFalse);
    },
  );

  testWidgets('Soft calendar glass lights only the rim and respects contrast', (
    t,
  ) async {
    t.view.physicalSize = const Size(804, 1748);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const PeakItApp());
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();

    final calendar = find.byKey(const ValueKey('calendar-glass'));
    // Sample the rim against a clear patch of the same cell, away from dates
    // and grid lines. The glass should stop affecting the image within 8 dp.
    Future<List<int>?> rim() => t.runAsync(() async {
      final image = await captureImage(t.element(calendar));
      try {
        final pixels = (await image.toByteData())!;
        int red(int x, int y) => pixels.getUint8(4 * (y * image.width + x));
        final w = image.width, h = image.height;
        return [
          red(157, 3) - red(157, 9),
          red(2, 64) - red(9, 64),
          red(w - 3, 64) - red(w - 10, 64),
          red(157, h - 4) - red(157, h - 10),
          red(157, 8) - red(157, 12),
        ];
      } finally {
        image.dispose();
      }
    });

    expect(await rim(), [
      inInclusiveRange(9, 19),
      inInclusiveRange(6, 14),
      inInclusiveRange(4, 12),
      inInclusiveRange(-10, -2),
      0,
    ]);
    t.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(highContrast: true);
    addTearDown(
      t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await t.pumpAndSettle();
    expect(await rim(), [0, 0, 0, 0, 0]);
  });

  testWidgets('Compact home keeps the start action above the fixed bar', (
    t,
  ) async {
    t.view.physicalSize = const Size(640, 1400);
    t.view.devicePixelRatio = 2;
    t.view.padding = const FakeViewPadding(top: 48, bottom: 40);
    addTearDown(t.view.reset);
    await t.pumpWidget(const PeakItApp());
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    final start = find.text('Начать тренировку');
    final bar = find.byKey(const ValueKey('navigation-glass'));
    final action = find.ancestor(
      of: start,
      matching: find.byType(FilledButton),
    );
    expect(t.getBottomLeft(action).dy, lessThan(t.getTopLeft(bar).dy));
    expect(start.hitTestable(), findsOneWidget);
    final now = DateTime.now();
    final month = find.text(
      '${months[now.month - 1].toUpperCase()} ${now.year} г',
    );
    await t.tap(find.byTooltip('Следующий месяц'));
    await t.pumpAndSettle();
    expect(month, findsNothing);
    await t.tap(find.byTooltip('Предыдущий месяц'));
    await t.pumpAndSettle();
    expect(month, findsOneWidget);
    // The entire control, including its highlights, must be independent of
    // the content moving directly above it.
    Future<List<int>?> panelPixels() => t.runAsync(() async {
      final image = await captureImage(
        t.element(find.byKey(const ValueKey('navigation-boundary'))),
      );
      try {
        return (await image.toByteData())!.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    });
    final before = await panelPixels();
    expect(before, isNotEmpty);
    await t.drag(
      find.byKey(const PageStorageKey('home-scroll-view')),
      const Offset(0, -380),
    );
    await t.pumpAndSettle();
    expect(find.text('Выбрать программу').hitTestable(), findsOneWidget);
    final surface = find.byKey(const ValueKey('navigation-glass'));
    expect(t.getSize(surface).width, closeTo(50, .1));
    expect(start.hitTestable(), findsOneWidget);
    final compact = await panelPixels();
    await t.drag(
      find.byKey(const PageStorageKey('home-scroll-view')),
      const Offset(0, -95),
    );
    await t.pumpAndSettle();
    expect(await panelPixels(), orderedEquals(compact!));
    await t.tap(surface);
    await t.pumpAndSettle();
    expect(await panelPixels(), orderedEquals(before!));
  });

  testWidgets('High contrast and reduced motion preserve navigation', (
    t,
  ) async {
    t.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          highContrast: true,
          disableAnimations: true,
        );
    addTearDown(
      t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await t.pumpWidget(const PeakItApp());
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    final profile = find.byKey(const ValueKey('profile-navigation-button'));
    await t.tap(profile);
    await t.pump();
    expect(t.widget<PageView>(pages).controller!.page, 2);
    expect(
      t.getCenter(find.byKey(const ValueKey('selection-lens'))).dx,
      closeTo(t.getCenter(profile).dx, .1),
    );
  });
}
