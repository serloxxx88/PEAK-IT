import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/calculators.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/glass_segments.dart';

void main() {
  testWidgets('A week uses two rows only below the touch target threshold', (
    t,
  ) async {
    for (final width in [335.0, 336.0]) {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: GlassSegments<int>(
                options: {for (final (i, day) in week.indexed) i: day},
                value: 0,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      final days = find.byType(TextButton);
      expect(days, findsNWidgets(7));
      final rows = <double>{};
      for (int i = 0; i < 7; i++) {
        final rect = t.getRect(days.at(i));
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        rows.add(rect.top);
      }
      expect(rows, hasLength(width < 336 ? 2 : 1));
    }
  });

  testWidgets('Day counter clears both the day number and menu at 200%', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 720);
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      MaterialApp(home: PlanEditor(Plan('А', {})..setDay(1, PlanInfo('Б')))),
    );
    final sub = t.getRect(find.text('0 упражнений'));
    expect(sub.left, 30);
    expect(sub.width, 260);
    expect(
      sub.top,
      greaterThanOrEqualTo(t.getBottomLeft(find.text('01')).dy + 4),
    );
  });

  testWidgets(
    'Catalogue search and calculator groups align after the toolbar',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(402, 874);
      t.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      addTearDown(t.view.reset);
      const theme = AppBarTheme(toolbarHeight: 58);
      Future<void> mount(Widget screen) => t.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: ThemeData(appBarTheme: theme),
          home: screen,
        ),
      );
      await mount(const Library());
      expect(t.getTopLeft(find.byType(TextField)), const Offset(16, 96));
      await mount(const Calculators());
      expect(t.getTopLeft(find.text('В зале')), const Offset(20, 98));
      await t.tap(find.text('Одноповторный максимум'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.byType(TextFormField).first).dx, 16);
    },
  );
}
