import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/main.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/screens/home_screen.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/widgets/home_rating.dart';

void main() {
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

  testWidgets('Each new level color adds exactly one plate', (t) async {
    const counts = [0, 1, 2, 2, 3, 3, 3, 3, 4, 4, 5];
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
    }
  });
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
      await tap('Сохранить и выбрать');
      expect(diary.active(today())?.name, 'Мой план');
      expect(templates.first.name, isNot('Мой план'));
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      await t.drag(find.byType(HomeScreen), const Offset(0, 600));
      await t.pumpAndSettle();
      await tap('Включить рейтинг');
      await tap('Настроить рейтинг');
      await t.enterText(find.byType(TextField).last, '55');
      await tap('Сохранить');
      await tap('Женская');
      await tap('Мне есть 18 лет');
      await tap('Включить рейтинг');
      expect(store.score?.period.key, 'F60');
      expect(store.score?.rank, 1);
      expect(diary.body.single.value, 55000);
      await tap('Добавить ELO');
      await t.enterText(find.byType(TextField).first, '2101');
      await t.pump();
      expect(find.text('Введите целое число от 1 до 2100'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '1250');
      await t.enterText(find.byType(TextField).last, 'Перенос');
      await t.pump();
      await tap('Начислить');
      expect(store.score?.rank, 7);
      expect(store.score?.manual, 1250);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.text('1250'), findsOneWidget);
      expect(find.byKey(const ValueKey('plate-3')), findsOneWidget);
      await tap('1250');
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
            Move(catalog.first, sets: [Entry(g: 100000, reps: 1)]),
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
    'Free workout: reject empty, save, repeat, finish, edit, delete',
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
      await tap('Добавить упражнение');
      await tap('Жим штанги лёжа');
      await tap('Подход');
      await tap('Записать подход');
      expect(diary.draft!.work, isEmpty);
      await t.enterText(find.byType(TextField).at(0), '60,5');
      await t.enterText(find.byType(TextField).at(1), '5');
      await tap('Записать подход');
      expect(diary.draft!.work.single.g, 60500);
      await tap('Повторить · 60,5 кг × 5');
      await tap('Завершить');
      await tap('Сохранить');
      expect(diary.history.single.work.length, 2);
      expect(diary.draft, isNull);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      await tap('Редактировать');
      await tap('1.  60,5 кг × 5');
      await tap('Удалить подход');
      await tap('Сохранить изменения');
      await tap('Сохранить');
      expect(diary.history.single.work.length, 1);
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
            Move(catalog.firstWhere((e) => e.kind == kind)),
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
