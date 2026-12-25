import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

void main() {
  Exercise exercise(Format kind) =>
      knownExercises.values.firstWhere((ex) => ex.kind == kind);
  test(
    'Working sets only, with no artificial volume from assistance or timed loads',
    () {
      final weighted = Move(
        exercise(Format.weight),
        sets: [
          Entry(g: 10000, reps: 6, warm: true),
          Entry(g: 20000, reps: 3, effort: Effort.medium),
          Entry(g: 30000, reps: 2, effort: Effort.maximum),
          Entry(g: 40000, reps: 1),
        ],
      );
      expect(weighted.exerciseStats, (
        sets: 3,
        amount: 6,
        grams: 160000,
        effort: 75,
      ));
      for (final kind in [
        Format.assist,
        Format.body,
        Format.time,
        Format.carry,
      ]) {
        final move = Move(
          exercise(kind),
          sets: [
            Entry(
              g: kind == Format.body || kind == Format.time ? 0 : 5000,
              reps: kind.timed ? 0 : 7,
              seconds: kind.timed ? 45 : 0,
            ),
          ],
        );
        expect(move.exerciseStats, (
          sets: 1,
          amount: kind.timed ? 45 : 7,
          grams: 0,
          effort: null,
        ));
      }
    },
  );

  testWidgets('Added weight, reps and effort match the exercise reference', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 780);
    addTearDown(t.view.reset);
    final move = Move(
      exercise(Format.body),
      sets: [Entry(g: 70000, reps: 12, effort: Effort.high)],
    );
    store.data = Journal()..draft = Session(today(), [move]);
    await t.pumpWidget(const MaterialApp(home: Workout()));
    await t.tap(find.text(move.ex.name));
    await t.pumpAndSettle();
    final text = find.text('0,84 т • 1 / 12 • 75%');
    final summary = t.widget<Text>(text);
    expect(summary.textAlign, TextAlign.right);
    final effort = (summary.textSpan! as TextSpan).children!.last;
    expect(effort.style!.color, effortColor(Effort.high));
    expect(find.textContaining('Повторить'), findsNothing);
    final timer = find.byKey(const ValueKey('exercise-clock'));
    final add = find.widgetWithText(FilledButton, 'Добавить подход');
    final finish = find.text('Завершить упражнение');
    expect(t.getSize(add).width, greaterThanOrEqualTo(320));
    expect(t.getCenter(add).dx, closeTo(180, 1));
    expect(t.getBottomRight(timer).dy, lessThan(t.getTopLeft(finish).dy));
    expect(t.getBottomRight(finish).dy, lessThan(t.getTopLeft(add).dy));
    expect(add.hitTestable(), findsOneWidget);
    expect(finish.hitTestable(), findsOneWidget);
    await t.tap(find.text('Фильтр подходов'));
    await t.pumpAndSettle();
    expect(find.text('Текущие'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('History follows the set filter and comments stay editable', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 688);
    addTearDown(t.view.reset);
    final move = Move(exercise(Format.weight));
    store.data = Journal()..draft = Session(today(), [move]);
    await t.pumpWidget(const MaterialApp(home: Workout()));

    Future<void> tap(String title) async {
      final target = find.text(title);
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await tap(move.ex.name);
    final history = find.widgetWithText(ListTile, 'Предыдущие результаты');
    final comment = find.widgetWithText(ListTile, 'Комментарий');
    await t.drag(find.byType(ListView), const Offset(0, -360));
    await t.pumpAndSettle();
    expect(find.text('Нет более ранних записей'), findsOneWidget);
    expect(t.getTopLeft(history).dy, lessThan(t.getTopLeft(comment).dy));
    expect(t.widget<ListTile>(comment).subtitle, isNull);
    await tap('Текущие');
    expect(history, findsNothing);
    await tap('Комментарий');
    await t.enterText(find.byType(TextField), 'Пауза внизу');
    await tap('Сохранить');
    expect(diary.draft!.moves.single.note, 'Пауза внизу');
    await tap('+ Предыдущие');
    await t.drag(find.byType(ListView), const Offset(0, -360));
    await t.pumpAndSettle();
    expect(history, findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Пауза внизу'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
