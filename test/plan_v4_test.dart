import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/workout_setup.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/workout_marker.dart';

final d = today();
final dayKey = date(d).weekday;

Plan activate(int sets, {int version = 4}) {
  final plan = Plan('Утренняя', {
    dayKey: [Move(knownExercises['bench']!, target: sets, goal: 5)],
  })..dayInfo[dayKey] = PlanInfo('Жимы');
  store.data = Journal()
    ..sportVersion = version
    ..body.add(Measure(d, 0, 70000))
    ..periods.add(Period(d, 1, 70, 'M', [d]))
    ..activate(plan, d);
  return plan;
}

void main() {
  setUp(() {
    final old = diary;
    addTearDown(() => store.data = old);
  });

  test(
    'Разовая запись на дату той же программы не становится плановой в 4.0',
    () {
      for (final version in [2, 3, 4]) {
        final plan = activate(3, version: version);
        final seed = WorkoutSeed(day: d, source: plan.id, weekday: dayKey);
        expect(seed.begin(diary, plan, logged: false).plan, plan.id);
        final booking = seed.begin(diary, plan, logged: false, booking: d);
        expect(booking.plan, version == 4 ? null : plan.id);
        booking.moves.single.sets.addAll([
          for (int i = 0; i < 3; i++) Entry(g: 30000, reps: 4),
        ]);
        final legacy = Session(
          d,
          booking.moves,
          plan: plan.id,
          booking: d,
          end: nowMs(),
        );
        expect(diary.passedForRating(legacy), version != 4);
      }
    },
  );

  for (final width in [320.0, 402.0]) {
    testWidgets('Пороги в расписании, редакторе и перед запуском · $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      Future<void> show(Widget child) async {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            builder: (context, body) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(width == 320 ? 1.25 : 1),
              ),
              child: body!,
            ),
            home: child,
          ),
        );
        await t.pumpAndSettle();
      }

      Future<void> reveal(String text) async {
        await t.scrollUntilVisible(
          find.textContaining(text),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(find.textContaining(text), findsOneWidget);
        expect(t.takeException(), isNull);
      }

      Future<void> setup({bool planned = true, WorkoutSeed? booking}) => show(
        WorkoutSetup(
          day: d,
          planned: planned,
          initial: booking,
          onConfirm: (_, _) async => true,
        ),
      );

      void checkType(bool planned) {
        expect(find.text(planned ? 'По плану' : 'Свободная'), findsOneWidget);
        final marker = t.widget<WorkoutMarker>(find.byType(WorkoutMarker));
        expect(marker.planned, planned);
        expect(marker.filled, isFalse);
      }

      final short = activate(2);
      await show(PlanEditor(short));
      await reveal('Жимы');
      await t.tap(find.text('Жимы'));
      await t.pumpAndSettle();
      await reveal('Дисциплина не учитывается');
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.text('Изменить расписание'));
      await t.pumpAndSettle();
      await reveal('Дисциплина не учитывается');
      await setup();
      await reveal('Дисциплина не учитывается');
      final plan = activate(3);
      await setup();
      await reveal('Дисциплина · 3 из 3');
      checkType(true);
      expect(find.textContaining('План · 2 из 3'), findsOneWidget);
      await setup(
        booking: WorkoutSeed(day: d, source: plan.id, weekday: dayKey),
      );
      await reveal('3 рабочих подхода за день');
      checkType(false);
      expect(find.textContaining('Разовая'), findsNothing);
      await setup(planned: false);
      await reveal('3 рабочих подхода за день');
      checkType(false);
      activate(6);
      await setup();
      await reveal('Для плана и дисциплины · 4 из 6');
      expect(find.text('Как считается зачёт'), findsOneWidget);
      for (final version in [2, 3]) {
        final legacy = activate(2, version: version);
        await setup();
        await reveal('Для плана · 2 из 2');
        checkType(true);
        await setup(
          booking: WorkoutSeed(day: d, source: legacy.id, weekday: dayKey),
        );
        await reveal('Для плана · 2 из 2');
        checkType(true);
        expect(find.textContaining('2 из 2'), findsOneWidget);
        expect(find.textContaining('Дисциплина не учитывается'), findsNothing);
      }
    });
  }
}
