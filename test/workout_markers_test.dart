import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/workout_marker.dart';

void main() {
  final day = today();
  final lift = knownExercises['bench']!;
  final plan = Plan('Верх тела', {
    date(day).weekday: [Move(lift, target: 3, goal: 8)],
  });
  Move work(int count, {bool warm = false}) => Move(
    lift,
    sets: [
      if (warm) Entry(g: 20000, reps: 6, warm: true),
      for (int i = 0; i < count; i++) Entry(g: 60000, reps: 8),
    ],
  );
  Journal sample() => Journal()
    ..sportVersion = 4
    ..body.add(Measure(day, 0, 80000))
    ..periods.add(Period(day, 1, 80, 'M', [day]))
    ..activate(plan, day);

  setUp(() {
    final old = diary;
    addTearDown(() {
      store.data = old;
      store.refresh();
    });
  });

  testWidgets('A5 and B5 keep separate visits and mark credit, not rewards', (
    t,
  ) async {
    final free = Session(day, [work(2)], start: 10, end: 10000);
    final linked = Session(
      day,
      [work(1)],
      start: 15000,
      end: 25000,
      plan: plan.id,
    );
    store.data = sample()..history.addAll([free, linked]);
    store.refresh();
    await t.pumpWidget(const MaterialApp(home: History()));
    await t.pumpAndSettle();
    final markers = t.widgetList<WorkoutMarker>(find.byType(WorkoutMarker));
    expect(markers.map((m) => (m.planned, m.filled)), [
      (true, false),
      (false, true),
    ]);
    for (final (label, session) in [
      ('Свободная', free),
      ('По плану', linked),
    ]) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
      expect(t.widget<Summary>(find.byType(Summary)).id, session.id);
      expect(find.text(label), findsOneWidget);
      expect(
        t.widget<WorkoutMarker>(find.byType(WorkoutMarker)).filled,
        session == free,
      );
      await t.pageBack();
      await t.pumpAndSettle();
    }
  });

  testWidgets('B2 excludes warmups and shows the daily total for a booking', (
    t,
  ) async {
    store.data = sample()
      ..history.add(Session(day, [work(1)], start: 10, end: 10000))
      ..draft = Session(
        day,
        [work(1, warm: true)],
        plan: plan.id,
        booking: day,
      );
    store.refresh();
    await t.pumpWidget(const MaterialApp(home: Workout()));
    expect(find.text('Свободная'), findsOneWidget);
    expect(find.text('Зачёт дня'), findsOneWidget);
    expect(find.text('2 из 3'), findsOneWidget);
    expect(t.widget<WorkoutMarker>(find.byType(WorkoutMarker)).filled, isFalse);
    expect(
      t.getBottomLeft(find.text('Зачёт дня')).dy,
      lessThan(t.getTopLeft(find.text('Отдых')).dy),
    );
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('B2.3 forecasts both accounts before B5 commits plan credit', (
    t,
  ) async {
    store.data = sample()
      ..history.add(Session(day, [work(3)], start: 10, end: 10000))
      ..draft = Session(
        day,
        [work(2, warm: true)],
        plan: plan.id,
        logged: true,
      );
    store.refresh();
    await t.pumpWidget(const MaterialApp(home: Workout()));
    expect(find.text('По плану · 2 из 3'), findsOneWidget);
    expect(find.text('Порог зачёта достигнут'), findsOneWidget);
    expect(find.textContaining('2 из 3 по плану'), findsOneWidget);
    expect(t.widget<WorkoutMarker>(find.byType(WorkoutMarker)).filled, isFalse);
    await t.tap(find.text('Сохранить запись'));
    await t.pumpAndSettle();
    expect(find.text('Прогноз после сохранения'), findsOneWidget);
    expect(find.text('+5'), findsOneWidget);
    expect(find.text('+20'), findsOneWidget);
    expect((store.sport!.days.season, store.sport!.days.personal), (15, 0));
    await t.enterText(find.byType(TextField).first, '15');
    await t.enterText(find.byType(TextField).last, '00');
    await t.ensureVisible(find.text('Сохранить'));
    await t.pumpAndSettle();
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    expect(find.byType(Summary), findsOneWidget);
    expect(t.widget<WorkoutMarker>(find.byType(WorkoutMarker)).filled, isTrue);
    expect((store.sport!.days.season, store.sport!.days.personal), (20, 20));
    expect(store.sport!.discipline!.current.done, 0);
    await t.ensureVisible(find.text('Рейтинг'));
    await t.pumpAndSettle();
    await t.tap(find.text('Рейтинг'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.textContaining('Зачёт недели'),
      140,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Зачёт недели · 0 из 1.'), findsOneWidget);
  });
}
