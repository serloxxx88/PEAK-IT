import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

void main() {
  for (final width in [320.0, 402.0]) {
    testWidgets('Exercise clocks stay in a single bottom row at $width', (
      t,
    ) async {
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
      await tap(find.byTooltip('Запустить отдых'));
      await t.pump(const Duration(seconds: 3));
      expect(inside(find.text('01:00:01')), findsOneWidget);
      expect(inside(find.text('01:27')), findsOneWidget);
      await tap(find.byTooltip('Пауза или продолжение'));
      await tap(find.text('+15 с'));
      await t.pump(const Duration(seconds: 3));
      expect(inside(find.text('01:42')), findsOneWidget);
      await tap(find.byTooltip('Пауза занятия'));
      await tap(find.byTooltip('Пауза или продолжение'));
      await t.pump(const Duration(seconds: 3));
      expect(inside(find.text('01:00:04')), findsOneWidget);
      expect(inside(find.text('01:39')), findsOneWidget);
      expect(t.getRect(timer), bounds);
      await tap(find.byTooltip('Сброс'));
      expect(diary.draft!.restEnd, isNull);
      expect(diary.draft!.restLeft, isNull);
      expect(inside(find.text('01:30')), findsOneWidget);
      await tap(find.byTooltip('Возобновить занятие'));
      await t.pump(const Duration(seconds: 2));
      expect(inside(find.text('01:00:06')), findsOneWidget);
      expect(t.getRect(timer), bounds);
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

      final toggleRest = find.byTooltip('Пауза или продолжение');
      final toggleWorkout = find.byTooltip('Пауза занятия');
      await show(true);
      expectClocks(0, 0);
      await tap(find.byTooltip('Запустить отдых'));
      expectClocks(0, 30);
      final exercise = find.text(catalog.first.name);
      final beforeTick = t.widget<Text>(exercise);
      await t.pump(const Duration(seconds: 3));
      expectClocks(3, 27);
      expect(t.widget<Text>(exercise), same(beforeTick));

      await tap(find.text('+15 с'));
      expectClocks(3, 42);
      await tap(toggleRest);
      await t.pump(const Duration(seconds: 4));
      expectClocks(7, 42);
      await tap(find.text('+15 с'));
      expectClocks(7, 57);
      await tap(toggleRest);

      await tap(toggleWorkout);
      expect(find.text('На паузе'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      expectClocks(7, 52);
      await tap(find.byTooltip('Возобновить занятие'));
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
      expect(find.byTooltip('Запустить отдых'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
