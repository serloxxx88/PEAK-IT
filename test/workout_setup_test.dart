import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/workout_setup.dart';
import 'package:peakit/ui.dart';

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    store.data = Journal();
    store.refresh();
  });

  for (final width in [320.0, 402.0]) {
    testWidgets('Program and day are separate choices at $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final p = Plan('Мой цикл', {
        1: [Move(catalog.first, target: 3, goal: 8)],
        5: [Move(catalog.last, target: 2, goal: 45)],
      })..dayInfo[5] = PlanInfo('Пятый день');
      diary.plans.add(p);
      diary.savePlanDraft(Plan('Черновик цикла', {}));
      WorkoutSeed? started;
      await t.pumpWidget(
        MaterialApp(
          home: WorkoutSetup(
            day: today(),
            planned: false,
            onConfirm: (mode, seed) async {
              expect(mode, WorkoutMode.live);
              started = seed;
              return false;
            },
          ),
        ),
      );

      Future<void> tap(String text) => _tap(t, find.text(text));
      await tap('Программа');
      await tap('Начать тренировку');
      expect(started, isNull);
      expect(find.text('Выберите программу'), findsOneWidget);
      await tap('Выбрать программу');
      expect(find.text('Черновик цикла'), findsNothing);
      expect(find.text(templates.first.name), findsOneWidget);
      await tap(p.name);
      await tap('Начать тренировку');
      expect(started, isNull);
      await tap('Тренировочный день');
      await tap('Пятый день');
      await _tap(t, find.byTooltip('Состав дня'));
      expect(find.text(catalog.last.name), findsOneWidget);
      expect(find.text(catalog.first.name), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap('Начать тренировку');
      expect(started!.source, p.id);
      expect(started!.weekday, 5);
      expect(started!.countsForPlan(diary), isFalse);
      expect(diary.draft, isNull);
      expect(diary.schedule, isEmpty);

      await t.drag(find.byType(ListView), const Offset(0, 600));
      await t.pumpAndSettle();
      await tap('Отменить выбор программы');
      await tap('Начать тренировку');
      expect(started!.source, isNull);
      expect(started!.weekday, isNull);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('A transferred day uses the original weekday', (t) async {
    final day = today();
    final source = day - 1;
    final weekday = date(source).weekday;
    final p = Plan('Расписание', {
      weekday: [Move(catalog.first, target: 2, goal: 6)],
    });
    diary.plans.add(p);
    diary.schedule[source] = p.id;
    diary.transfers[source] = day;
    WorkoutSeed? selected;
    await t.pumpWidget(
      MaterialApp(
        home: WorkoutSetup(
          day: day,
          planned: true,
          onConfirm: (_, seed) async {
            selected = seed;
            return true;
          },
        ),
      ),
    );
    await _tap(t, find.text('Начать тренировку'));
    expect(selected!.day, day);
    expect(selected!.weekday, weekday);
    expect(selected!.countsForPlan(diary), isTrue);
    expect(diary.transfers[source], day);
  });

  testWidgets('Editing a booking preserves time, marker and the template day', (
    t,
  ) async {
    final p = templates.first;
    final booked = WorkoutSeed(
      day: today(),
      minute: 555,
      name: 'Пробный день',
      goal: 'Цель дня',
      source: p.id,
      weekday: p.days.keys.last,
      marker: Marker.yellow,
    );
    final requests = <WorkoutMode>[];
    final seeds = <WorkoutSeed>[];
    await t.pumpWidget(
      MaterialApp(
        home: WorkoutSetup(
          day: booked.day,
          planned: false,
          initial: booked,
          initialMode: WorkoutMode.planned,
          onConfirm: (mode, seed) async {
            requests.add(mode);
            seeds.add(seed);
            return false;
          },
        ),
      ),
    );
    expect(find.text('09:15'), findsOneWidget);
    await _tap(t, find.text('Запланировать').last);
    expect(seeds.single.toJson(), booked.toJson());
    await _tap(t, find.text('Начать'));
    await _tap(t, find.text('Начать тренировку'));
    expect(seeds.last.minute, isNull);
    await _tap(t, find.text('Внести'));
    await _tap(t, find.text('Внести тренировку'));
    expect(seeds.last.minute, inInclusiveRange(0, 1439));
    expect(requests, [
      WorkoutMode.planned,
      WorkoutMode.live,
      WorkoutMode.logged,
    ]);
  });

  testWidgets(
    'Prevent duplicate submission and allow retry without losing text',
    (t) async {
      final previous = today() - 3;
      final pending = Completer<bool>();
      final requests = <WorkoutSeed>[];
      await t.pumpWidget(
        MaterialApp(
          home: WorkoutSetup(
            day: previous,
            planned: false,
            onConfirm: (mode, seed) {
              expect(mode, WorkoutMode.logged);
              requests.add(seed);
              return pending.future;
            },
          ),
        ),
      );
      await t.enterText(find.byType(TextField).first, '  Запись  ');
      final button = find.text('Внести тренировку');
      await t.tap(button);
      await t.tap(button);
      await t.pump();
      expect(requests.single.day, previous);
      pending.complete(false);
      await t.pumpAndSettle();
      await _tap(t, button);
      expect(requests, hasLength(2));
      expect(requests.last.name, 'Запись');
      expect(diary.draft, isNull);
    },
  );
}
