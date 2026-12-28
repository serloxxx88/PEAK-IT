import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/access.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/calculators.dart';
import 'package:peakit/screens/glass_settings.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/navigation_shell.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/screens/workout_entry.dart';
import 'package:peakit/screens/workout_setup.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/app_surface.dart';
import 'package:peakit/widgets/home_rating.dart';

void main() {
  // Flutter's square test glyphs cannot reproduce Russian word wrapping.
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

  testWidgets(
    '038 · границы интервала сохранены в календаре и в ручном вводе',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 780);
      addTearDown(t.view.reset);
      for (final range in [
        DateTimeRange(
          start: DateTime(2024, 12, 25),
          end: DateTime(2024, 12, 25),
        ),
        DateTimeRange(start: DateTime(2024, 12, 31), end: DateTime(2025, 1, 1)),
      ]) {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: ThemeData(fontFamily: 'Roboto'),
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async {
                    expect(await pickJournalPeriod(c, range), isNull);
                  },
                  child: const Text('Период'),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Период'));
        await t.pumpAndSettle();
        expect(
          t
              .widget<DateRangePickerDialog>(find.byType(DateRangePickerDialog))
              .initialDateRange,
          range,
        );
        await t.tap(find.byTooltip('Переключиться на ручной ввод'));
        await t.pumpAndSettle();
        final heading = find.textContaining(' – ');
        expect(heading, findsOneWidget);
        expect(
          t
              .renderObject<RenderParagraph>(
                find.descendant(of: heading, matching: find.byType(RichText)),
              )
              .didExceedMaxLines,
          isFalse,
        );
        final fields = t.widgetList<TextField>(find.byType(TextField)).toList();
        expect(fields.map((f) => f.decoration!.labelText), ['С', 'По']);
        expect(fields.map((f) => f.controller!.text), [
          stamp(civil(range.start)),
          stamp(civil(range.end)),
        ]);
        await t.tap(find.text('Отмена'));
        await t.pumpAndSettle();
      }
    },
  );
  testWidgets(
    '030 · в недельной сводке два занятия, суммарное время и подходы',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 780);
      addTearDown(t.view.reset);
      final day = today();
      final journal = Journal();
      for (final minutes in [20, 27]) {
        final start = day * millis + (minutes - 18) * 3600000;
        journal.history.add(
          Session(
            day,
            [
              Move(
                knownExercises['bench']!,
                sets: [Entry(g: 40000, reps: 5), Entry(g: 42500, reps: 3)],
              ),
            ],
            start: start,
            end: start + minutes * 60000,
          ),
        );
      }
      await store.change((_) {}, replace: journal);
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          home: const NavigationShell(),
        ),
      );
      await t.pumpAndSettle();
      final total = find.text('2 занятия · 47 мин · 4 подхода');
      expect(total, findsOneWidget);
      expect(t.renderObject<RenderParagraph>(total).didExceedMaxLines, isFalse);
      await t.ensureVisible(total);
      await t.pumpAndSettle();
      expect(total.hitTestable(), findsOneWidget);
    },
  );

  testWidgets('E2 welcome actions follow the 402 dp artwork', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(402, 874);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: AccessScreen()));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.byType(FilledButton).first).dy, closeTo(638, 2));
    expect(t.getTopLeft(find.byType(FilledButton).last).dy, closeTo(707, 2));
  });

  void startRating() {
    final oldData = store.data;
    final oldGroups = store.groups;
    addTearDown(() {
      store.data = oldData;
      store.groups = oldGroups;
      store.refresh();
    });
    store.groups = jsonDecode(
      File('assets/rating_rules_v1.json').readAsStringSync(),
    )['groups'];
    final day = today();
    store.data = Journal()
      ..body.add(Measure(day, 0, 80000))
      ..periods.add(Period(day, nowMs(), 80, 'M', [day]));
    store.refresh();
  }

  void checkBounds(WidgetTester t, String lower, String upper) {
    final card = find.byType(HomeRating);
    Rect bounds(Finder child) =>
        t.getRect(find.descendant(of: card, matching: child));
    final bar = bounds(find.byType(ClipRRect));
    final left = bounds(find.text(lower));
    final right = bounds(find.text(upper));
    final stats = bounds(find.byTooltip('Статистика'));
    final frame = bounds(find.byKey(const ValueKey('rating-glass')));
    final narrow = frame.width < 324;
    final inset = narrow ? 14 : 16;
    final gap = narrow ? 6 : 11;
    expect(left.left - frame.left, closeTo(inset, .01));
    expect(frame.right - right.right, closeTo(inset, .01));
    expect(bar.left - left.right, closeTo(gap, .01));
    expect(right.left - bar.right, closeTo(gap, .01));
    expect(left.center.dy, closeTo(bar.center.dy, .01));
    expect(right.center.dy, closeTo(bar.center.dy, .01));
    expect(bar.height, 8);
    expect(bar.width, greaterThan(72));
    expect(frame.bottom - bar.bottom, greaterThanOrEqualTo(12));
    if (frame.height == 98) {
      expect(bar.center.dy - frame.top, closeTo(77, .01));
    }
    expect(stats.size, const Size.square(48));
    expect(stats.bottom, lessThan(left.top));
    expect(right.overlaps(stats), isFalse);
    expect(bar.overlaps(stats), isFalse);
  }

  testWidgets('A1 bounds stay aligned at narrow and wide text sizes', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    startRating();
    diary.periods.single.credits.add(EloCredit('test', today(), 1999, ''));
    store.refresh();
    for (final width in [320.0, 360.0, 402.0]) {
      t.view.physicalSize = Size(width, 780);
      for (final scale in [1.0, 1.3, 2.0]) {
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Center(
                child: HomeRating(
                  score: store.score,
                  onOpen: () {},
                  onStats: () {},
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        checkBounds(t, '1 650', '2 000');
        final value = t.getRect(find.text('1 999 ELO'));
        final stats = t.getRect(find.byTooltip('Статистика'));
        expect(value.overlaps(stats), isFalse);
        expect(value.bottom, lessThan(t.getTopLeft(find.text('1 650')).dy));
        if (scale == 1) {
          expect(t.getSize(find.byType(HomeRating)).height, 98);
          expect(value.center.dy, closeTo(stats.center.dy, .01));
        }
        expect(t.takeException(), isNull);
      }
    }
  });

  testWidgets('A1 on S23 keeps its spacing through and beyond level 10', (
    t,
  ) async {
    t.view.devicePixelRatio = 3;
    t.view.physicalSize = const Size(1080, 2340);
    t.view.padding = const FakeViewPadding(top: 98);
    t.view.viewPadding = t.view.padding;
    addTearDown(t.view.reset);
    startRating();
    await t.pumpWidget(const PeakItApp());
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();

    final heading = find.descendant(
      of: find.byKey(const PageStorageKey('home-scroll-view')),
      matching: find.text('Главная'),
    );
    final safeTop = t.view.padding.top / t.view.devicePixelRatio;
    for (final elo in [0, 720, 1650, 1999, 2000, 2100, 12000]) {
      if (elo > 0) {
        diary.periods.single.credits
          ..clear()
          ..add(EloCredit('test', today(), elo, ''));
        store.refresh();
        await t.pumpAndSettle();
      }
      expect(find.text('${grouped(elo)} ELO'), findsOneWidget);
      final rating = t.getRect(find.byKey(const ValueKey('rating-glass')));
      final calendar = t.getRect(find.byKey(const ValueKey('calendar-glass')));
      final week = t.getCenter(find.text('За неделю')).dy;
      expect(rating.top - safeTop, closeTo(68, .01));
      expect(t.getCenter(heading).dy, closeTo((safeTop + rating.top) / 2, .01));
      expect(rating.size, const Size(328, 98));
      final value = t.getRect(find.text('${grouped(elo)} ELO'));
      expect(value.left - rating.left, 147);
      expect(value.center.dy - rating.top, closeTo(35, .01));
      expect(value.right, lessThanOrEqualTo(rating.right - 48));
      final score = store.score!;
      checkBounds(
        t,
        grouped(score.lower),
        score.upper == null ? '∞' : grouped(score.upper!),
      );
      expect(t.getSize(find.text(grouped(score.lower))).height, lessThan(20));
      expect(find.text(score.caption), findsNothing);
      expect(calendar.top - rating.bottom, closeTo(12, .01));
      expect(calendar.size, const Size(328, 382));
      final grid = t.getRect(find.byKey(const ValueKey('calendar-grid')));
      expect(grid.height, 288);
      for (final name in ['По плану', 'Свободная', 'Сегодня']) {
        final label = t.getRect(
          find.descendant(
            of: find.byKey(const ValueKey('calendar-glass')),
            matching: find.text(name),
          ),
        );
        expect(label.top, greaterThanOrEqualTo(grid.bottom));
        expect(calendar.bottom - label.bottom, inInclusiveRange(8, 10));
      }
      final buttonTop = t.getTopLeft(find.byType(WorkoutButton)).dy;
      expect(buttonTop, 642);
      expect(week - calendar.bottom, closeTo(24, .01));
      expect(week, closeTo((calendar.bottom + buttonTop) / 2, 1));
      expect(find.text('За неделю').hitTestable(), findsOneWidget);
    }

    final homeY = t.getCenter(heading).dy;
    final edge = find.byType(ScrollEdge);
    expect(t.widget<ScrollEdge>(edge).shortFade, isTrue);
    await t.tap(find.byKey(const ValueKey('statistics-navigation-button')));
    await t.pumpAndSettle();
    final statsHeading = find.descendant(
      of: find.byKey(const ValueKey('statistics-scroll-view')),
      matching: find.text('Статистика'),
    );
    expect(t.getCenter(statsHeading).dy, closeTo(homeY, .01));
    expect(t.widget<ScrollEdge>(edge).shortFade, isFalse);
  });

  testWidgets('At 320 dp manual ELO can grow beyond 2100 at level 10', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 720);
    addTearDown(t.view.reset);
    startRating();
    diary.periods.single.credits.add(EloCredit('test', today(), 2100, ''));
    store.refresh();
    await t.pumpWidget(const MaterialApp(home: RatingPage()));
    await t.pumpAndSettle();
    expect(find.text('Высший уровень'), findsOneWidget);
    expect(find.text('2 100'), findsNothing);
    await t.tap(find.text('Добавить ELO'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '9223372036854775807');
    await t.pumpAndSettle();
    expect(find.text('Слишком большое число'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '9900');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Начислить'));
    await t.pumpAndSettle();
    await t.tap(find.text('Начислить'));
    await t.pumpAndSettle();
    expect(store.score?.r, 12000);
    expect(find.text('12 000 ELO'), findsOneWidget);
    expect(find.text('Высший уровень'), findsOneWidget);
  });

  testWidgets('S23 shows both trends and the original profile menu', (t) async {
    t.view.devicePixelRatio = 3;
    t.view.physicalSize = const Size(1080, 2340);
    t.view.padding = const FakeViewPadding(top: 98);
    t.view.viewPadding = t.view.padding;
    addTearDown(t.view.reset);
    final oldData = store.data;
    final oldGroups = store.groups;
    addTearDown(() {
      store.data = oldData;
      store.groups = oldGroups;
      store.refresh();
    });
    final day = today();
    store.groups = jsonDecode(
      File('assets/rating_rules_v1.json').readAsStringSync(),
    )['groups'];
    store.data = Journal()
      ..name = 'Test'
      ..periods.add(Period(day, 1, 80, 'M', [day]))
      ..history.add(
        Session(
          day,
          [
            Move(
              knownExercises['legpress']!,
              sets: [Entry(g: 75000, reps: 10)],
            ),
          ],
          start: 1,
          end: 3600001,
        ),
      );
    store.refresh();
    await t.pumpWidget(const PeakItApp());
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    Future<void> check(String tab, String text) async {
      await t.tap(find.byKey(ValueKey('$tab-navigation-button')));
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(find.text(text)).dy,
        lessThan(t.getTopLeft(find.byType(WorkoutButton)).dy),
      );
    }

    await check('statistics', 'Плотность нагрузки');
    expect(t.getSize(find.text('За всё время')).height, lessThan(30));
    await check('profile', 'Рекорды и достижения');
    expect(
      t.getCenter(find.text('Test')).dx,
      lessThan(t.getCenter(find.text('Последний рекорд')).dx),
    );
    Rect row(String name) => t.getRect(
      find.ancestor(of: find.text(name), matching: find.byType(InkWell)).first,
    );
    final heading = t.getRect(find.text('Прогресс'));
    expect(heading.top - row('История').bottom, closeTo(18, .01));
    expect(row('Замеры').top - heading.bottom, closeTo(9, .01));
    expect(
      row('Настройки').top - row('Рекорды и достижения').bottom,
      closeTo(18, .01),
    );
    final toolsTop = t.getTopLeft(find.text('Настройки')).dy;
    diary.lb = true;
    store.refresh();
    await t.pumpAndSettle();
    expect(find.text(diary.weight(75000)), findsOneWidget);
    expect(t.getTopLeft(find.text('Настройки')).dy, closeTo(toolsTop, 1));
    await t.drag(find.text('Прогресс'), const Offset(0, -250));
    await t.pumpAndSettle();
    for (final name in ['Справочник', 'Калькуляторы', 'Настройки']) {
      expect(find.text(name).hitTestable(), findsOneWidget);
      expect(
        row(name).bottom,
        lessThan(t.getTopLeft(find.byType(WorkoutButton)).dy),
      );
    }
  });

  testWidgets(
    'Holding the centered month opens its dates without a separate button',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 780);
      addTearDown(t.view.reset);
      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Предыдущий месяц'));
      await t.pumpAndSettle();
      final now = date(today());
      final first = DateTime.utc(now.year, now.month - 1);
      final calendar = find.byKey(const ValueKey('calendar-glass'));
      expect(
        find.descendant(of: calendar, matching: find.byType(IconButton)),
        findsNWidgets(2),
      );
      expect(find.byIcon(Icons.format_list_bulleted_rounded), findsNothing);
      final caption = '${months[first.month - 1]} ${first.year}';
      expect(
        t.getCenter(find.text(caption)).dx,
        closeTo(t.getCenter(calendar).dx, .01),
      );
      final month = find.widgetWithText(TextButton, caption);
      expect(t.getSize(month).shortestSide, greaterThanOrEqualTo(48));
      await t.longPress(month);
      await t.pumpAndSettle();
      final day = stamp(civil(first));
      final row = find.widgetWithText(
        ListTile,
        '${week[first.weekday - 1]} · $day',
      );
      expect(t.getSize(row).height, greaterThanOrEqualTo(48));
      await t.tap(row);
      await t.pumpAndSettle();
      expect(
        find.textContaining(RegExp(r'^\S+,\s1\s[а-я]+( \d{4})?$')),
        findsOneWidget,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text(caption), findsOneWidget);
      await t.tap(month);
      await t.pumpAndSettle();
      expect(find.text('Выбрать дату'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text('Сегодня'));
      await t.pumpAndSettle();
      expect(find.text('${months[now.month - 1]} ${now.year}'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
    },
  );

  testWidgets('Empty home ends at the accessible workout history', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 780);
    addTearDown(t.view.reset);
    startRating();
    await t.pumpWidget(const MaterialApp(home: NavigationShell()));
    await t.pumpAndSettle();
    final home = find.byKey(const PageStorageKey('home-scroll-view'));
    expect(
      find.descendant(of: home, matching: find.text('Первая тренировка')),
      findsNothing,
    );
    await t.drag(home, const Offset(0, -600));
    await t.pumpAndSettle();
    expect(find.text('Выбрать программу').hitTestable(), findsOneWidget);
    final history = find.text('История тренировок').hitTestable();
    expect(history, findsOneWidget);
    await t.tap(history);
    await t.pumpAndSettle();
    expect(find.byType(History), findsOneWidget);
  });

  testWidgets('The search field uses the dock edges and its full tap height', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(402, 874);
    t.view.padding = const FakeViewPadding(top: 24, bottom: 16);
    addTearDown(t.view.reset);
    await t.pumpWidget(const PeakItApp());
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    final search = find.byKey(const ValueKey('dock-search'));
    await t.tap(search);
    await t.pumpAndSettle();
    final input = find.byKey(const ValueKey('quick-search-input'));
    expect(t.getRect(search), const Rect.fromLTWH(14, 786, 374, 64));
    expect(t.getSemantics(input).rect.height, greaterThanOrEqualTo(48));
    for (final offset in [
      const Offset(24, 32),
      const Offset(96, 10),
      const Offset(96, 54),
    ]) {
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.tapAt(t.getTopLeft(search) + offset);
      await t.pumpAndSettle();
      expect(
        t.testTextInput.isVisible,
        isTrue,
        reason: 'search offset $offset',
      );
    }
    await t.enterText(input, 'жим');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Очистить'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(input).controller!.text, isEmpty);
  });

  for (final width in [320.0, 360.0, 402.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('QA-001–006 / UI-007 at $width dp × $scale', (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(
          width,
          width == 320
              ? 720
              : width == 360
              ? 780
              : 874,
        );
        addTearDown(t.view.reset);
        final day = DateTime.utc(2026, 12, 25).millisecondsSinceEpoch ~/ millis;
        final sessions = [
          for (final minutes in [1, 2])
            Session(
              day,
              [
                if (minutes == 1)
                  Move(
                    knownExercises['rowV']!,
                    sets: [Entry(g: 67000, reps: 9)],
                  )
                else
                  Move(
                    catalog.firstWhere((e) => e.kind == Format.body),
                    sets: [Entry(reps: 9)],
                  ),
              ],
              start: day * millis + minutes * 3600000,
              end: day * millis + minutes * 3660000,
            ),
        ];
        await store.change(
          (_) {},
          replace: Journal()..history.addAll(sessions),
        );
        final app =
            const PeakItApp().build(t.element(find.byType(View).first))
                as MaterialApp;
        Future<void> show(Widget screen) async {
          await t.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: app.theme,
              locale: app.locale,
              supportedLocales: app.supportedLocales,
              localizationsDelegates: app.localizationsDelegates,
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(
                  c,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: screen,
            ),
          );
          await t.pumpAndSettle();
        }

        void readable(String text) {
          final p = t.renderObject<RenderParagraph>(find.text(text).first);
          expect(p.didExceedMaxLines, isFalse, reason: text);
          for (final word in RegExp(r'\S+').allMatches(text)) {
            final boxes = p.getBoxesForSelection(
              TextSelection(baseOffset: word.start, extentOffset: word.end),
            );
            expect(
              boxes.map((b) => b.top).toSet(),
              hasLength(1),
              reason: word.group(0),
            );
          }
        }

        if (width == 320 && scale == 2) {
          await show(const AccessScreen());
          readable('Дневник тренировок');
          await t.ensureVisible(find.text('Войти'));
          await t.pumpAndSettle();
          expect(find.text('Войти').hitTestable(), findsOneWidget);
          await show(
            PlanEditor(Plan('Верх и низ', {})..setDay(1, PlanInfo('Спина'))),
          );
          readable('Тренировочные дни');
          await t.ensureVisible(find.text('Добавить день'));
          await t.pumpAndSettle();
          expect(find.text('Добавить день').hitTestable(), findsOneWidget);
          await show(const Calculators());
          readable('Одноповторный максимум');
          readable('Килограммы и фунты');
          await t.scrollUntilVisible(find.text('Расход калорий'), 300);
          await t.pumpAndSettle();
          expect(find.text('Расход калорий').hitTestable(), findsOneWidget);
        }
        await show(const NavigationShell());
        readable('За неделю');
        final month = date(today());
        final caption = '${months[month.month - 1]} ${month.year}';
        readable(caption);
        if (width == 320 && scale == 2) {
          expect(
            t.getBottomLeft(find.text(caption)).dy,
            lessThanOrEqualTo(
              t.getTopLeft(find.byTooltip('Следующий месяц')).dy,
            ),
          );
        }
        if (width >= 360 && scale == 1) {
          expect(
            t.getSize(find.byKey(const ValueKey('calendar-grid'))).height,
            288,
          );
          expect(
            t.getBottomLeft(find.text('За неделю')).dy,
            lessThan(t.getTopLeft(find.text('Начать тренировку')).dy - 30),
          );
        }
        await show(const History());
        expect(find.text('Свободная тренировка'), findsNWidgets(2));
        readable('25');
        readable('Свободная тренировка');

        await show(const Settings());
        final kg = find.widgetWithText(OutlinedButton, 'Килограммы');
        final lb = find.widgetWithText(OutlinedButton, 'Фунты');
        for (final button in [lb, kg]) {
          await t.ensureVisible(button);
          await t.pumpAndSettle();
          readable('Килограммы');
          readable('Фунты');
          expect(t.getSize(kg), t.getSize(lb));
          await t.tap(button);
          await t.pumpAndSettle();
          expect(diary.lb, button == lb);
        }

        await show(
          WorkoutSetup(
            day: today(),
            planned: false,
            onConfirm: (_, _) async => false,
          ),
        );
        const name = 'Название тренировки';
        readable(name);
        final field = find.byType(TextField).first;
        await t.enterText(field, 'Жим');
        await t.pumpAndSettle();
        expect(find.text('Жим'), findsOneWidget);
        readable(name);

        await show(Summary(sessions.first.id));
        readable('Свободная тренировка');
        readable('Повторения');
        readable('Длительность');
        readable('Тоннаж тренировки');
        expect(find.text(diary.weight(603000)), findsWidgets);
        expect(find.text('1 мин'), findsOneWidget);
        expect(find.text('Объём'), findsNothing);
        expect(
          records(sessions).any((p) => p.type == 'Тоннаж' && p.value == 603000),
          isTrue,
        );
        await show(Summary(sessions.last.id));
        expect(find.text('Тоннаж тренировки'), findsNothing);
        readable('Рабочие подходы');
        readable('Длительность');
        readable('Повторения');
        expect(find.text('2 мин'), findsOneWidget);

        if (width == 360 && scale == 1) {
          diary.lb = true;
          await show(Summary(sessions.first.id));
          Future<void> openGroup(Finder row) async {
            await t.ensureVisible(row);
            await t.pumpAndSettle();
            await t.tap(row);
            await t.pumpAndSettle();
          }

          await openGroup(find.text('Личные рекорды'));
          await openGroup(find.textContaining('Лучшая попытка').first);
          expect(find.text('Повторы с ${diary.weight(67000)}'), findsOneWidget);
          expect(find.text('Повторы · 67 кг'), findsNothing);
          await show(const Achievements());
          await t.scrollUntilVisible(find.text('История рекордов'), 380);
          await t.pumpAndSettle();
          await openGroup(find.text(knownExercises['rowV']!.name).first);
          expect(
            find.textContaining('Повторы с ${diary.weight(67000)}'),
            findsOneWidget,
          );
          readable(knownExercises['rowV']!.name);
          diary.lb = false;
        }

        await show(const Achievements());
        await t.scrollUntilVisible(find.text('История рекордов'), 380);
        await t.pumpAndSettle();
        final firstResult = find.textContaining('Первый результат').first;
        await t.ensureVisible(firstResult);
        await t.pumpAndSettle();
        await t.tap(firstResult);
        await t.pumpAndSettle();
        final link = find
            .descendant(
              of: find.byType(ExpansionTile).first,
              matching: find.byIcon(Icons.chevron_right_rounded),
            )
            .first;
        await t.ensureVisible(link);
        await t.pumpAndSettle();
        await t.tap(link);
        await t.pumpAndSettle();
        expect(find.byType(Summary), findsOneWidget);

        await show(const Library());
        expect(find.text('Грудь').hitTestable(), findsOneWidget);
        await t.tap(find.text('Избранное'));
        await t.pumpAndSettle();
        expect(find.text('Открыть каталог'), findsOneWidget);
        await t.tap(find.text('Открыть каталог'));
        await t.pumpAndSettle();
        expect(find.text('Группы мышц'), findsOneWidget);

        if (width == 360 && scale == 1) {
          t.view.padding = const FakeViewPadding(top: 33);
          t.view.viewPadding = t.view.padding;
          await t.pumpAndSettle();
          expect(
            find.text('Пресс и косые мышцы живота').hitTestable(),
            findsOneWidget,
          );
          await show(const GlassSettings());
          final reset = find.text('По умолчанию');
          expect(reset.hitTestable(), findsOneWidget);
          for (final slider in find.byType(Slider).evaluate()) {
            expect(
              slider.size!.height,
              greaterThanOrEqualTo(kMinInteractiveDimension),
            );
          }
          await show(
            WorkoutEntry(
              move: sessions.first.moves.first,
              initial: Entry(g: 32500, reps: 8),
              editing: false,
              onSave: (_) async => false,
            ),
          );
          final comment = find.byType(TextField).last;
          expect(comment.hitTestable(), findsOneWidget);
          expect(
            t.getBottomLeft(comment).dy,
            lessThanOrEqualTo(
              t
                      .getTopLeft(
                        find.widgetWithText(FilledButton, 'Добавить подход'),
                      )
                      .dy -
                  8,
            ),
          );
        }
      });
    }
  }
}
