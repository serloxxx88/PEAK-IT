import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/home_screen.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/workout_setup.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/home_rating.dart';

void main() {
  // Match Android text metrics when measuring the transition targets.
  setUpAll(() async {
    final fonts = Directory('test/fonts').uri;
    final loader = FontLoader('Roboto');
    for (final face in ['regular', 'bold']) {
      final file = File.fromUri(fonts.resolve('roboto-$face.ttf'));
      loader.addFont(file.readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  });

  setUp(() {
    final old = store.data;
    addTearDown(() {
      store.data = old;
      store.refresh();
    });
    final d = today();
    store.data = Journal()
      ..body.add(Measure(d, 0, 70000))
      ..periods.add(Period(d, 1, 70, 'M', [d]))
      ..current!.credits.add(EloCredit('gift', d, 5000, 'Личные очки'));
    store.refresh();
  });

  testWidgets(
    'Переход после регистрации попадает на пустую штангу без уровня',
    (t) async {
      final plate = GlobalKey(), disc = GlobalKey();
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 780);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: RatingAnchors(
            plate: plate,
            disc: disc,
            child: const HomeScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('plate-1')), findsNothing);
      expect(find.byWidget(sportPlaceholder), findsOneWidget);
      final target = t.getRect(find.byKey(plate));
      final badge = t.getRect(find.byKey(disc));
      expect(target.center.dy, closeTo(badge.center.dy, .01));
      expect(target.right, lessThan(badge.left));
      expect(t.getSize(find.byType(HomeRating)).height, 98);
      expect(find.text('Собрано 0 из 4'), findsOneWidget);
      diary.current!.credits.clear();
      store.refresh();
      await t.pumpAndSettle();
      expect(t.getRect(find.byKey(plate)), target);
      expect(t.getRect(find.byKey(disc)), badge);
      expect(find.text('0 ELO'), findsNothing);
      expect(find.text('Собрано 0 из 4'), findsOneWidget);
    },
  );

  for (final width in [320.0, 360.0]) {
    testWidgets('Главная и профиль до и после четвёртого направления, $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      Future<void> open(Widget screen) async {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Scaffold(body: screen),
          ),
        );
        await t.pumpAndSettle();
      }

      await open(const ProfileScreen());
      expect(find.textContaining('Собрано'), findsNothing);
      await t.ensureVisible(find.text('Рейтинг'));
      await t.pumpAndSettle();
      await t.tap(find.text('Рейтинг'));
      await t.pumpAndSettle();
      expect(find.byType(RatingPage), findsOneWidget);
      expect(find.text('Собрано 0 из 4'), findsOneWidget);
      await open(const HomeScreen());
      expect(find.text('Собрано 0 из 4'), findsOneWidget);
      expect(find.text('5 000 ELO'), findsNothing);
      final moves = <Move>[
        for (final (id, kg) in [('bench', 100), ('barrow', 95), ('squat', 150)])
          Move(knownExercises[id]!, sets: [Entry(g: kg * 1000, reps: 1)]),
      ];
      diary.history.add(Session(today(), moves, start: 10000, end: 70000));
      store.refresh();
      await t.pumpAndSettle();
      expect(t.widget<Barbell>(find.byType(Barbell)).rank, 0);
      expect(find.text('Собрано 3 из 4'), findsOneWidget);
      expect(find.textContaining(' ELO'), findsNothing);
      await open(const ProfileScreen());
      final collected = find.text('Собрано 3 из 4');
      expect(collected, findsNothing);
      await t.ensureVisible(find.text('Рейтинг'));
      await t.pumpAndSettle();
      await t.tap(find.text('Рейтинг'));
      await t.pumpAndSettle();
      expect(find.byType(RatingPage), findsOneWidget);
      expect(collected, findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      moves.add(
        Move(knownExercises['deadlift']!, sets: [Entry(g: 180000, reps: 1)]),
      );
      store.refresh();
      await t.pumpAndSettle();
      expect(find.textContaining(' ELO'), findsNothing);
      await open(const HomeScreen());
      final card = find.byType(HomeRating);
      for (final text in ['1 400 ELO', '1 400', '1 650']) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(t.widget<Barbell>(find.byType(Barbell)).rank, 8);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'Направления учитывают всю программу и подсказывают только пробелы',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 680);
      addTearDown(t.view.reset);
      for (final (i, plan) in templates.indexed) {
        final count = [3, 4, 4, 4][i];
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: WorkoutSetup(
              day: today(),
              planned: false,
              initial: WorkoutSeed(
                day: today(),
                source: plan.id,
                weekday: plan.days.keys.first,
              ),
              onConfirm: (_, _) async => true,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.text('Направления ELO в программе · $count из 4'),
          findsNothing,
        );
        final rule = find.text('Как считается зачёт');
        await t.scrollUntilVisible(
          rule,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.tap(rule);
        await t.pumpAndSettle();
        await t.scrollUntilVisible(
          find.text('Направления ELO в программе · $count из 4'),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(
          find.textContaining('укажите передачу блока'),
          [0, 3].contains(i) ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Можно выполнить отдельно'),
          count == 4 ? findsNothing : findsOneWidget,
        );
        expect(
          find.text('• ${knownExercises['dbpress']!.name}'),
          i == 0 ? findsOneWidget : findsNothing,
        );
        expect(
          find.textContaining('Для зачёта силы подтвердите вариант'),
          i < 3 ? findsOneWidget : findsNothing,
        );
        expect(diary.plans, isEmpty);
        expect(diary.schedule, isEmpty);
        expect(diary.draft, isNull);
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Программа без силовых упражнений подсказывает все четыре направления',
    (t) async {
      final plan = Plan('Кор', {
        1: [Move(knownExercises['plank']!)],
      });
      await t.pumpWidget(MaterialApp(home: Scaffold(body: planCoverage(plan))));
      expect(find.text('Направления ELO в программе · 0 из 4'), findsOneWidget);
      expect(find.textContaining('• '), findsNWidgets(4));
      expect(plan.days[1]!.single.ex.id, 'plank');
    },
  );
}
