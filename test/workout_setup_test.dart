import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/workout_setup.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/workout_marker.dart';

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
      expect(started!.source, isNull);
      expect(find.text('Выберите программу'), findsNothing);
      started = null;
      await tap('Без программы');
      expect(find.text('Черновик цикла'), findsNothing);
      expect(find.byTooltip('Действия · ${p.name}'), findsNothing);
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
      await tap('Без программы');
      await tap('Без программы');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Без программы'), findsOneWidget);
      await tap('Начать тренировку');
      expect(started!.source, isNull);
      expect(started!.weekday, isNull);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('«Без программы» открывает общий каталог для одной тренировки', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 780);
    addTearDown(t.view.reset);
    WorkoutSeed? started;
    await t.pumpWidget(
      MaterialApp(
        home: WorkoutSetup(
          day: today(),
          planned: false,
          onConfirm: (_, seed) async {
            started = seed;
            return false;
          },
        ),
      ),
    );
    final template = templates.first;
    final day = template.days.keys.last;
    Future<void> tap(String text) => _tap(t, find.text(text));
    await tap('Без программы');
    expect(find.byType(Programs), findsOneWidget);
    expect(find.text('Выбор программы'), findsOneWidget);
    expect(find.text('Мои программы'), findsNothing);
    expect(find.text('Готовые программы'), findsOneWidget);
    expect(find.text('Создать программу'), findsOneWidget);
    await _tap(t, find.byTooltip('Состав программы').first);
    expect(find.text(template.days[day]!.first.ex.name), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(template.name);
    await tap('Тренировочный день');
    await tap(template.dayName(day));
    await tap(template.name);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap('Начать тренировку');
    expect((started?.source, started?.weekday), (template.id, day));
    expect(diary.plans, isEmpty);
    expect(diary.planDrafts, isEmpty);
    expect(diary.schedule, isEmpty);
  });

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
    expect(find.text('По плану'), findsOneWidget);
    expect(find.text('Для плана · 2 из 2'), findsOneWidget);
    expect(find.text('Как считается зачёт'), findsNothing);
    await _tap(t, find.text('Начать тренировку'));
    expect(selected!.day, day);
    expect(selected!.weekday, weekday);
    expect(selected!.countsForPlan(diary), isTrue);
    expect(diary.transfers[source], day);
  });

  testWidgets(
    'Logged entry checks the selected date, pause and previous link',
    (t) async {
      final day = today() - 3;
      final key = date(day).weekday;
      final plan = Plan('Верх тела', {
        key: [Move(catalog.first, target: 10, goal: 8)],
      });
      diary
        ..sportVersion = 4
        ..periods.add(Period(day, 1, 80, 'M', [day]))
        ..activate(plan, day);
      Future<void> check({required bool planned}) async {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: WorkoutSetup(
              day: day,
              planned: true,
              onConfirm: (_, _) async => true,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text(stamp(day)), findsOneWidget);
        expect(find.text('Внести тренировку'), findsOneWidget);
        final marker = t.widget<WorkoutMarker>(find.byType(WorkoutMarker));
        expect(marker.planned, planned);
        expect(marker.filled, isFalse);
      }

      await check(planned: true);
      expect(find.text('Для плана и дисциплины · 6 из 10'), findsOneWidget);
      diary.breaks[day] = day;
      await check(planned: false);
      expect(find.text('Пауза · без очков и штрафов'), findsOneWidget);
      expect(find.textContaining('3 рабочих подхода за день'), findsNothing);
      diary.breaks.clear();
      diary.history.add(Session(day, [], plan: plan.id, end: nowMs()));
      await check(planned: false);
      expect(find.textContaining('3 рабочих подхода за день'), findsOneWidget);
    },
  );

  testWidgets('A future booking keeps its date and time with a free outline', (
    t,
  ) async {
    final day = today() + 1;
    final key = date(day).weekday;
    final plan = Plan('Плечи', {
      key: [Move(catalog.first, target: 3, goal: 6)],
    });
    diary
      ..sportVersion = 4
      ..periods.add(Period(today(), 1, 80, 'M', [today()]))
      ..activate(plan, day);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final width in [320.0, 360.0, 402.0]) {
      t.view.physicalSize = Size(width, width * 2.15);
      for (final scale in [1.0, 1.3, 2.0]) {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            builder: (context, body) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: body!,
            ),
            home: WorkoutSetup(
              day: day,
              initial: WorkoutSeed(
                day: day,
                minute: 660,
                source: plan.id,
                weekday: key,
              ),
              planned: false,
              onConfirm: (_, _) async => true,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text(stamp(day)), findsOneWidget);
        expect(find.text('11:00'), findsOneWidget);
        final detail = find.textContaining('По шаблону');
        await t.scrollUntilVisible(
          detail,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(find.text('Свободная'), findsOneWidget);
        final marker = t.widget<WorkoutMarker>(find.byType(WorkoutMarker));
        expect(marker.planned, isFalse);
        expect(marker.filled, isFalse);
        expect(t.getRect(detail).right, lessThan(width));
        expect(t.takeException(), isNull);
      }
    }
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
    await _tap(t, find.text('Сейчас'));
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
