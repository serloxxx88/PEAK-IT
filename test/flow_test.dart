import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/main.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/calculators.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/screens/home_screen.dart';
import 'package:peakit/screens/navigation_shell.dart';
import 'package:peakit/screens/workout_options.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/widgets/home_rating.dart';

void main() {
  testWidgets('Unchanged weight keeps the period and manual ELO', (t) async {
    final day = today();
    final reading = Measure(day, 0, 72000);
    final period = Period(
      day,
      1,
      80,
      'M',
      [day],
      credits: [EloCredit('test', day, 150, '')],
    );
    final previous = store.data;
    addTearDown(() => store.data = previous);
    store.data = Journal()
      ..body.add(reading)
      ..periods.add(period);
    await t.pumpWidget(const MaterialApp(home: Measurements()));
    await t.tap(find.text(stamp(day)).last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '72,000');
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    expect(find.text('Изменить вес и сбросить периоды'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(diary.current!.credits.single.points, 150);
    expect(diary.body.single, same(reading));
    await t.tap(find.text(stamp(day)).last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '73');
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    expect(find.text('Изменить вес и сбросить периоды'), findsOneWidget);
  });

  test('Exercise overview groups only consecutive identical sets', () {
    final rows = [
      for (final at in [1, 2]) Entry(g: 65000, reps: 8, at: at),
      Entry(g: 65000, reps: 8, effort: Effort.high),
      Entry(g: 65000, reps: 8, warm: true),
      Entry(g: 65000, reps: 8, assisted: true),
      Entry(g: 65000, reps: 8, note: 'Пауза'),
      Entry(g: 65000, reps: 8),
      Entry(g: 65000, reps: 8),
    ];
    expect(setRanges(rows).map((b) => b.numbers), [
      '1–2',
      '3',
      '4',
      '5',
      '6',
      '7–8',
    ]);
    expect(rows.length, 8);
  });

  test('Level 10 starts at 2000 and keeps a full gauge as ELO grows', () {
    final score = Score(Period(today(), nowMs(), 80, 'M', [today()]), {
      for (final id in lifts.keys)
        id: [50000, 65000, 80000, 100000, 120000, 140000],
    });
    for (final (elo, rank, fraction) in [
      (0, 1, 0.0),
      (720, 4, .6),
      (1950, 9, 300 / 350),
      (1999, 9, 349 / 350),
      (2000, 10, 1.0),
      (2100, 10, 1.0),
      (12000, 10, 1.0),
    ]) {
      score.manual = elo;
      expect(score.rank, rank);
      expect(score.fraction, closeTo(fraction, 1e-6));
      if (rank == 10) {
        expect(score.upper, isNull);
        expect(score.caption, 'Высший уровень');
      }
      if (elo == 1999) expect(score.caption, 'До уровня 10 ещё 1 ELO');
    }
  });

  testWidgets(
    'Rating and chart have separate routes, preserving the selected month',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(402, 874);
      addTearDown(t.view.reset);
      final old = store.data;
      final rules = store.groups;
      addTearDown(() {
        store.data = old;
        store.groups = rules;
        store.refresh();
      });
      final d = today(), now = nowMs();
      store.groups = {
        'M80': {
          for (final id in lifts.keys)
            id: [50000, 65000, 80000, 100000, 120000, 140000],
        },
      };
      store.data = Journal()
        ..periods.add(
          Period(
            d - 10,
            now - 10 * millis,
            80,
            'M',
            [d - 10],
            credits: [EloCredit('test', d, 720, 'Баллы')],
          ),
        );
      for (int i = 8; i >= 0; i--) {
        final start = now - i * millis - 3600000;
        diary.history.add(
          Session(
            d - i,
            [
              Move(catalog.first, sets: [Entry(g: 65000, reps: 8)]),
            ],
            start: start,
            end: start + 1800000,
          ),
        );
      }
      store.refresh();
      await t.pumpWidget(const MaterialApp(home: NavigationShell()));
      await t.pumpAndSettle();
      expect(find.text('720 ELO'), findsOneWidget);
      expect(find.text('600'), findsOneWidget);
      expect(find.text('800'), findsOneWidget);
      expect(find.textContaining('ещё 80 ELO'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('До уровня 5 ещё 80 ELO')),
        findsOneWidget,
      );
      await t.tap(find.byTooltip('Предыдущий месяц'));
      await t.pumpAndSettle();
      final nowDate = date(d);
      final month = DateTime.utc(nowDate.year, nowDate.month - 1);
      final caption = find.text('${months[month.month - 1]} ${month.year}');
      expect(caption, findsOneWidget);
      await t.tap(find.text('800'));
      await t.pumpAndSettle();
      expect(find.byType(RatingPage), findsOneWidget);
      expect(find.text('До уровня 5 ещё 80 ELO'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(caption, findsOneWidget);
      await t.tap(find.byTooltip('Статистика'));
      await t.pumpAndSettle();
      expect(find.byType(RatingPage), findsNothing);
      expect(find.byType(StatisticsScreen), findsOneWidget);
      expect(find.text('Тоннаж'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('home-navigation-button')));
      await t.pumpAndSettle();
      expect(caption.hitTestable(), findsOneWidget);
      await t.tap(find.byTooltip('Поиск'));
      await t.pumpAndSettle();
      await t.tap(find.text('Закрыть'));
      await t.pumpAndSettle();
      expect(caption.hitTestable(), findsOneWidget);

      await t.pumpWidget(const MaterialApp(home: Achievements()));
      await t.pumpAndSettle();
      expect(find.text('9 из 10'), findsOneWidget);
      expect(find.text('Ещё 80 ELO'), findsOneWidget);
      expect(store.score!.r, 720);
    },
  );

  for (final width in [320.0, 360.0, 402.0]) {
    testWidgets(
      'Bar contours stay at least 20 dp from badge through each load at $width',
      (t) async {
        final group = {
          for (final id in lifts.keys)
            id: [50000, 65000, 80000, 100000, 120000, 140000],
        };
        final score = Score(
          Period(today(), nowMs(), 80, 'M', [today()]),
          group,
        );
        final disc = GlobalKey(), plate = GlobalKey();
        for (final value in [
          -1,
          0,
          200,
          600,
          1400,
          1999,
          2000,
          2100,
          12000,
          1400,
          600,
          200,
          0,
          -1,
        ]) {
          score.manual = value;
          await t.pumpWidget(
            MaterialApp(
              home: Center(
                child: SizedBox(
                  width: width,
                  child: RatingAnchors(
                    plate: plate,
                    disc: disc,
                    child: HomeRating(
                      score: value < 0 ? null : score,
                      onOpen: () {},
                      onStats: () {},
                    ),
                  ),
                ),
              ),
            ),
          );
          final count = value < 0 ? 0 : plateCount(score.rank);
          for (int i = 0; i <= 11; i++) {
            if (i > 0) await t.pump(const Duration(milliseconds: 40));
            final badge = t.getRect(find.byKey(disc));
            final frame = t.getRect(find.byKey(const ValueKey('rating-glass')));
            final edge = badge.left;
            expect(badge.size, const Size.square(44));
            expect(badge.center.dy - frame.top, closeTo(35, .01));
            expect(badge.center.dx - frame.left, switch (width) {
              320 => 97,
              360 => 113,
              _ => 129,
            });
            expect(
              t.getCenter(find.byType(Barbell)).dy,
              closeTo(badge.center.dy, .01),
            );
            for (final name in [
              'bar-shaft',
              'bar-clip',
              for (int j = 1; j <= count; j++) 'plate-$j',
            ]) {
              final target = find.byKey(ValueKey(name));
              if (name.startsWith('plate-')) {
                expect(t.getBottomLeft(target).dx, greaterThan(frame.left));
              }
              for (final corner in [
                t.getTopRight(target),
                t.getBottomRight(target),
              ]) {
                expect(
                  edge - corner.dx,
                  greaterThanOrEqualTo(20),
                  reason: '$name $value frame $i',
                );
              }
            }
          }
        }
      },
    );
  }

  testWidgets('Orange plate has one narrow stripe with dark edges', (t) async {
    await t.pumpWidget(
      Center(
        child: RepaintBoundary(
          child: SvgPicture.asset('design/assets/home/plate-4.svg', width: 80),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final image = await captureImage(t.element(find.byType(SvgPicture)));
      addTearDown(image.dispose);
      final rgba = (await image.toByteData())!;
      // Check the rim and the hub. The stripe takes about 1/4 of the width.
      for (final y in [image.height ~/ 4, image.height ~/ 2]) {
        final orangePixels = <int>[];
        for (var x = 0; x < image.width; x++) {
          final offset = (y * image.width + x) * 4;
          if (rgba.getUint8(offset) > 100 && rgba.getUint8(offset + 2) < 70) {
            orangePixels.add(x);
          }
        }
        expect(orangePixels.length / image.width, inInclusiveRange(.20, .30));
        expect(orangePixels.last - orangePixels.first + 1, orangePixels.length);
      }
    });
  });

  testWidgets('Each new color adds one plate and increases the bend', (
    t,
  ) async {
    const counts = [0, 1, 2, 2, 3, 3, 3, 3, 4, 4, 5];
    double previousTilt = 0;
    for (final (rank, count) in counts.indexed) {
      await t.pumpWidget(
        MaterialApp(
          home: Center(child: Barbell(rank: rank)),
        ),
      );
      await t.pumpAndSettle();
      for (int i = 1; i <= 5; i++) {
        expect(
          find.byKey(ValueKey('plate-$i')),
          i <= count ? findsOneWidget : findsNothing,
          reason: 'level $rank',
        );
      }
      if (count == 0) continue;
      final first = find.byKey(const ValueKey('plate-1'));
      final last = find.byKey(ValueKey('plate-$count'));
      final tilt = t.getTopLeft(first).dx - t.getBottomLeft(first).dx;
      if (count == 1) {
        expect(tilt, 0);
      } else if (count == counts[rank - 1]) {
        expect(tilt, closeTo(previousTilt, .001));
      } else {
        expect(tilt, greaterThan(previousTilt));
      }
      previousTilt = tilt;
      // The stack stays rigid and leaves space for its shadow inside the card.
      expect(
        t.getTopLeft(last).dx - t.getBottomLeft(last).dx,
        closeTo(tilt, .001),
      );
      final center = t.getCenter(find.byType(Barbell));
      expect(t.getBottomRight(last).dy - center.dy, lessThan(43));
    }
  });

  testWidgets(
    'Load changes animate on return to Home and reverse to straight',
    (t) async {
      final first = find.byKey(const ValueKey('plate-1'));
      double tilt() => t.getTopLeft(first).dx - t.getBottomLeft(first).dx;
      Future<void> show(int rank, {bool visible = true}) => t.pumpWidget(
        MaterialApp(
          home: TickerMode(
            enabled: visible,
            child: Center(child: Barbell(rank: rank)),
          ),
        ),
      );
      await show(1);
      await t.pumpAndSettle();
      await show(1, visible: false);
      await show(10, visible: false);
      await t.pump(const Duration(seconds: 2));
      await show(10);
      await t.pump(const Duration(milliseconds: 180));
      final midway = tilt();
      await t.pumpAndSettle();
      final loaded = tilt();
      expect(midway, greaterThan(0));
      expect(midway, lessThan(loaded));
      await show(1);
      await t.pump(const Duration(milliseconds: 180));
      expect(tilt(), inExclusiveRange(0, loaded));
      await t.pumpAndSettle();
      expect(tilt(), 0);
    },
  );
  testWidgets('Level glow changes at the same five plate thresholds', (
    t,
  ) async {
    const groups = [1, 2, 2, 4, 4, 4, 4, 8, 8, 10];
    for (final (index, group) in groups.indexed) {
      await t.pumpWidget(
        MaterialApp(home: Center(child: levelIcon(index + 1))),
      );
      final glow = t.widget<Image>(find.byType(Image));
      expect(
        (glow.image as AssetImage).assetName,
        'design/assets/levels_v1/glow-$group.png',
      );
      expect(
        t.getSize(find.byType(Image)).width,
        inInclusiveRange(117.0, 122.0),
      );
    }
  });
  testWidgets(
    'Program copy, weekly schedule, profile and local ranking opt-in',
    (t) async {
      store.data = Journal();
      store.groups = {
        'F60': {
          for (final id in lifts.keys)
            id: [50000, 65000, 80000, 100000, 120000, 140000],
        },
      };
      store.refresh();
      t.view.physicalSize = const Size(400, 910);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> tap(String name) async {
        final finder = find.text(name).last;
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await tap('Выбрать программу');
      await tap(templates.first.name);
      await t.enterText(find.byType(TextField).first, 'Мой план');
      await tap('Активировать');
      await tap('Подтвердить');
      expect(diary.active(today())?.name, 'Мой план');
      expect(templates.first.name, isNot('Мой план'));
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      await t.drag(find.byType(HomeScreen), const Offset(0, 600));
      await t.pumpAndSettle();
      await tap('Настроить рейтинг');
      await tap('Настроить рейтинг');
      await t.enterText(find.byType(TextField).last, '55');
      await tap('Сохранить');
      await tap('Женская');
      await tap('Мне есть 18 лет');
      await tap('Включить рейтинг');
      expect(store.score?.period.key, 'F60');
      expect(diary.sportVersion, 4);
      expect(store.sport?.rank, isNull);
      expect(find.text('Собрано 0 из 4'), findsOneWidget);
      expect(diary.body.single.value, 55000);
      await t.scrollUntilVisible(
        find.text('Сравнить расчёты'),
        360,
        scrollable: find.byType(Scrollable).first,
      );
      await tap('Сравнить расчёты');
      await tap('ELO 2.0');
      await tap('Вернуть ELO 2.0');
      expect(store.sport, isNull);
      expect(store.score?.rank, 1);
      await t.scrollUntilVisible(
        find.text('Добавить ELO'),
        -360,
        scrollable: find.byType(Scrollable).first,
      );
      await tap('Добавить ELO');
      await t.enterText(find.byType(TextField).first, '0');
      await t.pump();
      expect(find.text('Введите целое число больше нуля'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '2101');
      await t.pump();
      expect(find.text('2101 ELO'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(store.score?.r, 0);
      await t.enterText(find.byType(TextField).first, '1250');
      await t.enterText(find.byType(TextField).last, 'Перенос');
      await t.pump();
      await tap('Начислить');
      expect(store.score?.rank, 7);
      expect(store.score?.manual, 1250);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.text('1 250 ELO'), findsOneWidget);
      expect(find.byKey(const ValueKey('plate-3')), findsOneWidget);
      await tap('1 250 ELO');
      await tap('Убрать ELO');
      await t.enterText(find.byType(TextField).first, '1251');
      await t.pump();
      expect(find.text('Введите целое число от 1 до 1250'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '1250');
      await t.pump();
      await tap('Списать');
      expect(store.score?.r, 0);
      expect(store.score?.rank, 1);
      await tap('История рейтинга');
      await t.scrollUntilVisible(
        find.text('Ручное списание'),
        450,
        scrollable: find.byType(Scrollable).first,
      );
      await tap('Ручное списание');
      await tap('Отменить списание');
      expect(store.score?.r, 1250);
      await t.scrollUntilVisible(
        find.text('Ручное начисление · Перенос'),
        450,
        scrollable: find.byType(Scrollable).first,
      );
      await tap('Ручное начисление · Перенос');
      await tap('Отменить начисление');
      expect(store.score?.r, 0);
    },
  );
  testWidgets('Profile shows six Pixso shadows for an actual record', (
    t,
  ) async {
    final day = today();
    store.data = Journal()
      ..history.add(
        Session(
          day,
          [
            Move(catalog.first, sets: [Entry(g: 100000, reps: 5)]),
          ],
          start: day * millis,
          end: day * millis + 2400000,
        ),
      );
    store.refresh();
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProfileScreen())),
    );
    await t.pumpAndSettle();
    expect(find.text('100 кг'), findsOneWidget);
    expect(find.text('Последний рекорд'), findsOneWidget);
    expect(find.text('500 кг'), findsNothing);
    expect(find.text('116,667 кг'), findsNothing);
    final exercise = t.widget<Text>(find.text(catalog.first.name));
    final shadows = exercise.style!.shadows!;
    expect(shadows, hasLength(6));
    for (final (index, factor) in [1, 2, 7, 14, 24, 42].indexed) {
      expect(
        shadows[index].blurSigma,
        closeTo(2.1641016 * factor / 3, 0.00001),
      );
      expect(shadows[index].color, const Color(0xFF575757));
      expect(shadows[index].offset, Offset.zero);
    }
  });

  testWidgets('Failed serialization rolls back all linked edits', (t) async {
    final db = DiaryStore();
    expect(await db.change((j) => j.name = 'Первый'), true);
    expect(
      await db.change((j) {
        j.name = 'Второй';
        j.draft = Session(today(), [], plan: 'missing');
      }),
      false,
    );
    expect(db.data.name, 'Первый');
    expect(db.data.draft, isNull);
  });
  testWidgets(
    'Free workout: reject empty, save, confirm prefilled set, finish, edit, delete',
    (t) async {
      store.data = Journal();
      store.refresh();
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> tap(String text) async {
        final finder = find.text(text).first;
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await tap('Начать тренировку');
      expect(diary.draft, isNull);
      await tap('Начать тренировку');
      await tap('Добавить упражнение');
      await tap('Грудь');
      await tap('Жим штанги лёжа');
      await tap('Добавить подход');
      await tap('Добавить подход');
      expect(diary.draft!.work, isEmpty);
      await t.enterText(find.byType(TextField).at(0), '60,5');
      await t.enterText(find.byType(TextField).at(1), '5');
      await tap('Добавить подход');
      expect(diary.draft!.work.single.g, 60500);
      expect(find.textContaining('Повторить'), findsNothing);
      await tap('Добавить подход');
      expect(diary.draft!.work.length, 1);
      expect(
        t.widget<TextField>(find.byType(TextField).first).controller!.text,
        '60,5',
      );
      await tap('Добавить подход');
      expect(diary.draft!.work.last.reps, 5);
      await tap('Завершить упражнение');
      await tap('Завершить тренировку');
      await tap('Сохранить');
      expect(diary.history.single.work.length, 2);
      expect(diary.draft, isNull);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Действия с тренировкой'));
      await t.pumpAndSettle();
      await tap('Редактировать');
      await tap('Жим штанги лёжа');
      await t.tap(find.byKey(const ValueKey('entry-1')));
      await t.pumpAndSettle();
      await t.dragUntilVisible(
        find.text('Удалить подход'),
        find.byType(ListView).first,
        const Offset(0, -230),
      );
      await t.pumpAndSettle();
      await tap('Удалить подход');
      await tap('Удалить');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap('Сохранить изменения');
      await tap('Сохранить');
      expect(diary.history.single.work.length, 1);
      await t.tap(find.byTooltip('Действия с тренировкой'));
      await t.pumpAndSettle();
      await tap('Удалить тренировку');
      await tap('Удалить');
      expect(diary.history, isEmpty);
    },
  );
  testWidgets(
    'Small portrait screens, text scale, five entry types, active rating',
    (t) async {
      store.groups = {
        'M80': {
          for (final id in lifts.keys)
            id: [50000, 65000, 80000, 100000, 120000, 140000],
        },
      };
      final now = today();
      store.data = Journal()
        ..body.add(Measure(now, 0, 80000))
        ..periods.add(Period(now, nowMs(), 80, 'M', [now]))
        ..draft = Session(now, [
          for (final kind in Format.values)
            Move(knownExercises.values.firstWhere((e) => e.kind == kind)),
        ]);
      store.refresh();
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final width in [320.0, 430.0]) {
        t.view.physicalSize = Size(width, width * 2);
        for (final page in [
          const HomeScreen(),
          const StatisticsScreen(),
          const ProfileScreen(),
          const RatingPage(),
          const Settings(),
          const Library(),
          PlanEditor(templates.first),
          const Measurements(),
          const Workout(),
          const Calculators(),
        ]) {
          await t.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, width * 2),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: Scaffold(body: page),
              ),
            ),
          );
          await t.pump();
          expect(t.takeException(), isNull, reason: '$width $page');
        }
      }
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
