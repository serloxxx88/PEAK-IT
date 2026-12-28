import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/ui.dart';

void main() {
  for (final (width, exercise) in [
    (320.0, catalog.first),
    (402.0, catalog.firstWhere((e) => e.kind == Format.time)),
  ]) {
    testWidgets('A day accepts an exercise without targets at width $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final plan = Plan('Тест', {})..setDay(1, PlanInfo('День А'));
      store.data = Journal()..savePlanDraft(plan);
      store.refresh();
      await t.pumpWidget(MaterialApp(home: PlanEditor(plan, draft: true)));
      Future<void> tap(Finder target) async {
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      Future<void> text(String name) => tap(find.text(name).last);
      Move saved() => restore(backup(diary)).planDrafts.single.days[1]!.single;
      void expectFree() {
        final move = saved();
        expect(move.ex.id, exercise.id);
        expect(move.target, 0);
        expect(move.goal, 0);
        expect(move.settings.step, 0);
        expect(move.settings.work, 0);
      }

      await text('День А');
      await text('Добавить упражнение');
      await t.enterText(find.byType(TextField), exercise.name);
      await t.pumpAndSettle();
      await text(exercise.name);
      expect(find.text('Не задано'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await text('Рабочий подход');
      await text('Без отдыха');
      await text('Добавить в день');
      expect(find.byType(Library), findsNothing);
      expectFree();

      await text(exercise.name);
      expect(find.text('Не задано'), findsOneWidget);
      await text('Стратегия выполнения');
      await text('По убыванию');
      expect(find.text('Рабочие подходы'), findsOneWidget);
      expect(
        find.text(
          exercise.kind.timed ? 'Первый подход, с' : 'Первый подход, повт.',
        ),
        findsOneWidget,
      );
      await t.enterText(find.byType(TextField).first, '4');
      await t.enterText(find.byType(TextField).last, '10');
      await text('Сохранить');
      expect(saved().target, 4);
      expect(saved().goalAt(3), 7);
      await text(exercise.name);
      expect(find.text('По убыванию'), findsOneWidget);
      await text('Стратегия выполнения');
      await text('Не задано');
      expect(find.byType(TextField), findsNothing);
      await text('Сохранить');
      expectFree();
      expect(t.takeException(), isNull);
    });
  }
}
