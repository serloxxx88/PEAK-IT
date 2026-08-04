import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:peakit/main.dart';
import 'package:peakit/screens/navigation_shell.dart';
import 'package:peakit/screens/splash_screen.dart';

void main() {
  testWidgets('opens home and switches fixed bottom navigation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const PeakItApp());

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('splash-artwork')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationShell), findsOneWidget);
    PageController pageController = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    expect(pageController.page, 1);

    final statisticsButton = find.byKey(
      const ValueKey('statistics-navigation-button'),
    );
    await tester.tap(statisticsButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(pageController.page, lessThan(1));
    await tester.pumpAndSettle();
    expect(pageController.page, 0);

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

    pageController = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(pageController.page, 2);

    await tester.drag(find.byType(PageView), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(pageController.page, 1);

    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(pageController.page, 2);
  });
}
