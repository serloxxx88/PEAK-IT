import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

void main() {
  for (final width in [320.0, 402.0]) {
    testWidgets('Exercise clocks stay visible together at $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      int now() => t.binding.clock.now().millisecondsSinceEpoch;
      store.data = Journal()
        ..rest = 90
        ..draft = Session(today(), [
          Move(catalog.first),
        ], start: now() - 3598000);
      await t.pumpWidget(MaterialApp(home: Workout(now: now)));
      await t.tap(find.text(catalog.first.name));
      await t.pumpAndSettle();
      final timer = find.byKey(const ValueKey('exercise-clock'));
      final bounds = t.getRect(timer);
      expect(bounds.height, 56);
      expect(
        bounds.bottom,
        lessThan(t.getTopLeft(find.text('Добавить подход')).dy),
      );
      Finder inside(Finder target) =>
          find.descendant(of: timer, matching: target);
      Future<void> tap(Finder target) async {
        await t.tap(inside(target));
        await t.pump();
      }

      expect(inside(find.text('59:58')), findsOneWidget);
      expect(inside(find.text('01:30')), findsOneWidget);
      await tap(find.byTooltip('Начать отдых'));
      await t.pump(const Duration(seconds: 3));
      expect(inside(find.text('01:00:01')), findsOneWidget);
      expect(inside(find.text('01:27')), findsOneWidget);
      await tap(find.byTooltip('Пауза отдыха'));
      await tap(find.text('+15 с'));
      await t.pump(const Duration(seconds: 3));
      expect(inside(find.text('01:42')), findsOneWidget);
      await tap(find.byTooltip('Пауза занятия'));
      await tap(find.byTooltip('Продолжить отдых'));
      await t.pump(const Duration(seconds: 3));
      expect(inside(find.text('01:00:04')), findsOneWidget);
      expect(inside(find.text('01:39')), findsOneWidget);
      final after = t.getRect(timer);
      expect(after.bottom, bounds.bottom);
      expect(
        after.height,
        width < 360 ? greaterThan(bounds.height) : bounds.height,
      );
      await tap(find.byTooltip('Сбросить отдых'));
      expect(diary.draft!.restEnd, isNull);
      expect(diary.draft!.restLeft, isNull);
      expect(inside(find.text('01:30')), findsOneWidget);
      await tap(find.byTooltip('Продолжить занятие'));
      await t.pump(const Duration(seconds: 2));
      expect(inside(find.text('01:00:06')), findsOneWidget);
      expect(t.getRect(timer), after);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'Workout and rest tick independently without rebuilding exercises',
    (t) async {
      int now() => t.binding.clock.now().millisecondsSinceEpoch;
      store.data = Journal()
        ..rest = 30
        ..draft = Session(today(), [Move(catalog.first)], start: now());
      final workout = Workout(now: now);
      Future<void> show(bool visible) => t.pumpWidget(
        MaterialApp(
          home: TickerMode(enabled: visible, child: workout),
        ),
      );
      Future<void> tap(Finder target) async {
        await t.tap(target);
        await t.pump();
      }

      void expectClocks(int elapsed, int remaining) {
        expect(find.text(clock(elapsed).substring(3)), findsOneWidget);
        final rest = clock(remaining == 0 ? 30 : remaining).substring(3);
        expect(find.text(rest), findsOneWidget);
      }

      final toggleWorkout = find.byTooltip('Пауза занятия');
      await show(true);
      expectClocks(0, 0);
      await tap(find.byTooltip('Начать отдых'));
      expectClocks(0, 30);
      final exercise = find.text(catalog.first.name);
      final beforeTick = t.widget<Text>(exercise);
      await t.pump(const Duration(seconds: 3));
      expectClocks(3, 27);
      expect(t.widget<Text>(exercise), same(beforeTick));

      await tap(find.text('+15 с'));
      expectClocks(3, 42);
      await tap(find.byTooltip('Пауза отдыха'));
      await t.pump(const Duration(seconds: 4));
      expectClocks(7, 42);
      await tap(find.text('+15 с'));
      expectClocks(7, 57);
      await tap(find.byTooltip('Продолжить отдых'));

      await tap(toggleWorkout);
      expect(find.text('На паузе'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      expectClocks(7, 52);
      await tap(find.byTooltip('Продолжить занятие'));
      expect(find.text('На паузе'), findsNothing);
      await t.pump(const Duration(seconds: 2));
      expectClocks(9, 50);

      await show(false);
      await t.pump(const Duration(seconds: 5));
      expectClocks(9, 50);
      await show(true);
      expectClocks(14, 45);
      await t.pump(const Duration(seconds: 45));
      expectClocks(59, 0);
      expect(find.byTooltip('Начать отдых'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final slim in [false, true]) {
    testWidgets(
      '009, 109, 110 · раздельные часы, короткий запуск, добавка на паузе · B${slim ? 3 : 2}',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(360, 780);
        addTearDown(t.view.reset);
        int now() => t.binding.clock.now().millisecondsSinceEpoch;
        final w = Session(today(), [Move(catalog.first)], start: now());
        store.data = Journal()
          ..rest = 90
          ..draft = w;
        await t.pumpWidget(MaterialApp(home: Workout(now: now)));
        if (slim) {
          await t.tap(find.text(catalog.first.name));
          await t.pumpAndSettle();
          expect(find.text('Занятие'), findsOneWidget);
        }
        expect(find.text('Отдых'), findsOneWidget);
        Future<void> press(String label) async {
          final command = find.bySemanticsLabel(label);
          expect(command, findsOneWidget);
          expect(t.getSize(command).shortestSide, greaterThanOrEqualTo(48));
          await t.tap(command);
          await t.pump();
        }

        for (int i = 0; i < 3; i++) {
          await press('Начать отдых на 15 секунд');
          expect(w.restEnd, now() + 15000);
          await press('Сбросить отдых');
        }
        await press('Начать отдых');
        expect(w.restEnd, now() + 90000);
        await t.pump(const Duration(seconds: 10));
        expect(
          t.getSemantics(find.bySemanticsLabel('Пауза отдыха')).value,
          '01:20',
        );
        await press('Пауза отдыха');
        expect(w.restLeft, 80);
        await press('Добавить 15 секунд отдыха');
        expect(w.restLeft, 95);
        expect(w.restEnd, isNull);
        expect(w.paused, isNull);
        await press('Пауза занятия');
        await press('Продолжить отдых');
        final end = w.restEnd!;
        await press('Добавить 15 секунд отдыха');
        expect(w.restEnd, end + 15000);
        expect(w.paused, isNotNull);
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
