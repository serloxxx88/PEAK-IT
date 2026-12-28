import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/ui.dart';

void main() {
  setUpAll(() async {
    final fonts = Directory('test/fonts').uri;
    final loader = FontLoader('Roboto');
    for (final weight in ['regular', 'medium', 'bold']) {
      loader.addFont(
        File.fromUri(
          fonts.resolve('roboto-$weight.ttf'),
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
  });

  setUp(() {
    store.data = Journal();
    store.refresh();
  });

  Future<void> show(
    WidgetTester t,
    Widget page, {
    double width = 402,
    double scale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(
      width,
      width == 402
          ? 874
          : width == 360
          ? 780
          : 720,
    );
    t.view.padding = const FakeViewPadding(top: 24, bottom: 16);
    t.view.viewPadding = t.view.padding;
    addTearDown(t.view.reset);
    final app =
        const PeakItApp().build(t.element(find.byType(View).first))
            as MaterialApp;
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: app.theme,
        locale: app.locale,
        supportedLocales: app.supportedLocales,
        localizationsDelegates: app.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: app.builder!(context, child),
        ),
        home: page,
      ),
    );
    await t.pumpAndSettle();
  }

  Finder row(String title) => find
      .ancestor(of: find.text(title).first, matching: find.byType(InkWell))
      .first;

  for (final width in [320.0, 360.0, 402.0]) {
    testWidgets('Категория видна в строке настроек рейтинга при $width', (
      t,
    ) async {
      final day = today();
      final (group, grams, expected) = width == 320
          ? ('F', 125000, 'Женская · свыше 120 кг')
          : ('M', 52000, 'Мужская · до 60 кг');
      diary.body.add(Measure(day, 0, grams));
      diary.periods.add(Period(day, nowMs(), category(grams), group, [day]));
      store.refresh();
      await show(t, const RatingPage(), width: width);
      expect(find.textContaining('категория до'), findsNothing);
      expect(find.textContaining('категория свыше'), findsNothing);
      await t.scrollUntilVisible(
        find.text('Группа и категория'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      final settings = row('Группа и категория');
      expect(
        find.descendant(of: settings, matching: find.text(expected)),
        findsOneWidget,
      );
      await t.tap(find.text(expected));
      await t.pumpAndSettle();
      expect(find.text('Рейтинговая категория'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('A3 guest has separate edit and rating targets at $width', (
      t,
    ) async {
      final day = today();
      diary.history.add(
        Session(day, [
          Move(catalog.first, sets: [Entry(g: 65000, reps: 8)]),
        ]),
      );
      await show(
        t,
        const Scaffold(body: SafeArea(child: ProfileScreen())),
        width: width,
      );
      final rating = t.getRect(row('Включить рейтинг'));
      expect(rating.height, greaterThanOrEqualTo(48));
      expect(rating.overlaps(t.getRect(row('Мой профиль'))), isFalse);
      if (width == 402) {
        expect(t.getBottomLeft(row('Настройки')).dy, lessThanOrEqualTo(708));
      }
      await t.tap(find.text('Включить рейтинг'));
      await t.pumpAndSettle();
      expect(find.byType(RatingPage), findsOneWidget);
      final rules = t.getTopLeft(row('Правила PEAK-IT')).dy;
      final setup = t
          .getBottomLeft(find.widgetWithText(FilledButton, 'Настроить рейтинг'))
          .dy;
      expect(rules - setup, 16);
      expect(find.text('Добавить ELO'), findsNothing);
    });
  }

  testWidgets('D2 measurement and D4 settings follow Pixso at 402', (t) async {
    final day = today();
    diary.body.addAll([Measure(day - 7, 0, 79500), Measure(day, 0, 78500)]);
    await show(t, const Measurements());
    expect(t.getTopLeft(row('Масса тела')).dy, 96);
    expect(t.getTopLeft(find.byType(Trend)).dy, 169);
    expect(t.getTopLeft(row(stamp(day))).dy, closeTo(489, 2));
    await show(t, const Settings());
    expect(t.getTopLeft(row('Фон')).dy, closeTo(134, 2));
    final outlines = find.widgetWithText(SwitchListTile, 'Обводка карточек');
    expect(t.getTopLeft(outlines).dy, closeTo(250, 2));
    expect(t.getSize(outlines).height, 57);
    expect(
      t.getTopLeft(find.text('Обводка карточек')).dx,
      t.getTopLeft(find.text('Liquid Glass')).dx,
    );
    expect(
      t.getTopLeft(find.widgetWithText(OutlinedButton, 'Килограммы')).dy,
      closeTo(369, 2),
    );
    expect(
      t
          .getTopLeft(
            find.widgetWithText(SwitchListTile, 'После рабочего подхода'),
          )
          .dy,
      closeTo(486, 2),
    );
  });
}
