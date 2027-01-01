import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/glass_segments.dart';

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
      final details = find.text(
        '$expected\nПри подтверждении · ${diary.weight(grams)} · ${stamp(day)}',
      );
      expect(find.descendant(of: settings, matching: details), findsOneWidget);
      await t.ensureVisible(details);
      await t.pumpAndSettle();
      await t.tap(details);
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
      expect(find.text('Включить рейтинг'), findsNothing);
      final rating = t.getRect(row('Рейтинг'));
      expect(rating.height, greaterThanOrEqualTo(48));
      expect(rating.overlaps(t.getRect(row('Мой профиль'))), isFalse);
      if (width == 402) {
        expect(t.getBottomLeft(row('Настройки')).dy, lessThanOrEqualTo(708));
      }
      await t.ensureVisible(find.text('Рейтинг'));
      await t.pumpAndSettle();
      await t.tap(find.text('Рейтинг'));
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

  testWidgets('Settings toggles keep their full row, state and drag gesture', (
    t,
  ) async {
    await show(t, const Settings(), width: 360);
    for (final name in [
      'Обводка карточек',
      'После рабочего подхода',
      'Звук',
      'Вибрация',
    ]) {
      final tile = find.widgetWithText(ListTile, name);
      final control = find.descendant(of: tile, matching: find.byType(Switch));
      final toggle = t.widget<Switch>(control);
      expect(t.getSize(tile).height, greaterThanOrEqualTo(48));
      expect(
        t.getSemantics(tile),
        isSemantics(hasToggledState: true, isToggled: toggle.value),
      );
      for (final states in [
        <WidgetState>{},
        {WidgetState.selected},
      ]) {
        expect(toggle.thumbIcon?.resolve(states)?.icon, isNull);
      }
    }
    final title = find.text('Обводка карточек');
    await t.tap(title);
    await t.pumpAndSettle();
    expect(diary.cardOutlines, isTrue);
    await t.drag(find.byType(Switch).first, const Offset(-36, 0));
    await t.pumpAndSettle();
    expect(diary.cardOutlines, isFalse);
  });

  testWidgets('D2 measurement and D4 settings follow Pixso at 402', (t) async {
    final day = today();
    diary.body.addAll([Measure(day - 7, 0, 79500), Measure(day, 0, 78500)]);
    await show(t, const Measurements());
    expect(t.getTopLeft(row('Масса тела')).dy, 96);
    expect(t.getTopLeft(find.byType(Trend)).dy, 169);
    // At a year boundary the chart axis also shows the full date.
    final measurement = find.ancestor(
      of: find.text(stamp(day)),
      matching: find.byWidgetPredicate((w) => w is InkWell && w.onTap != null),
    );
    expect(t.getTopLeft(measurement).dy, closeTo(489, 2));
    await show(t, const Settings());
    expect(t.getTopLeft(row('Фон')).dy, closeTo(134, 2));
    final outlines = find.widgetWithText(ListTile, 'Обводка карточек');
    expect(t.getTopLeft(outlines).dy, closeTo(250, 2));
    expect(t.getSize(outlines).height, 57);
    expect(
      t.getTopLeft(find.text('Обводка карточек')).dx,
      t.getTopLeft(find.text('Liquid Glass')).dx,
    );
    expect(t.getTopLeft(find.byType(GlassSegments<bool>)).dy, closeTo(369, 2));
    expect(
      t.getTopLeft(find.widgetWithText(ListTile, 'После рабочего подхода')).dy,
      closeTo(488, 2),
    );
  });
}
