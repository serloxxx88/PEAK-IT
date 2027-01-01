import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/workout_markers.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/home_screen.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/screens/workout_day_sheet.dart';
import 'package:peakit/screens/workout_setup.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/exercise_photo.dart';

Future<void> tap(WidgetTester t, Finder f) async {
  if (f.hitTestable().evaluate().isEmpty) {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
  }
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

Future<void> show(WidgetTester t, Widget page) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(360, 780);
  addTearDown(t.view.reset);
  store.refresh();
  await t.pumpWidget(MaterialApp(home: page));
  await t.pumpAndSettle();
}

Future<void> openDay(WidgetTester t, Day d) async {
  await show(
    t,
    Builder(
      builder: (c) => TextButton(
        onPressed: () => showWorkoutDay(c, d),
        child: const Text('Дата'),
      ),
    ),
  );
  await tap(t, find.text('Дата'));
}

void main() {
  final d = today();
  final key = date(d).weekday;
  final bench = knownExercises['bench']!;
  Move press() => Move(bench, target: 3, goal: 8);
  setUp(() {
    store.data = Journal();
  });

  testWidgets('Фильтр программы объединяет занятия до и после изменения', (
    t,
  ) async {
    final old = Plan('Старое название', {
      key: [Move(bench)],
    });
    void record(Day day, Plan plan) {
      diary.history.add(
        Session(
          day,
          [
            Move(bench, sets: [Entry(g: 40000, reps: 6)]),
          ],
          plan: plan.id,
          start: day * millis,
          end: day * millis + 60000,
        ),
      );
    }

    diary.activate(old, d - 7);
    record(d - 7, old);
    final latest = diary.updatePlan(old.id, old.version()..name = 'Жим', d);
    record(d, latest);
    expect(diary.history.every(diary.passed), isTrue);
    await show(t, const StatisticsScreen(standalone: true));
    await tap(t, find.text('Все программы'));
    expect(find.textContaining(old.name), findsNothing);
    await tap(t, find.text('Жим · №1'));
    await t.scrollUntilVisible(find.text('Выполнение плана'), 250);
    expect(find.text('2 из 2'), findsOneWidget);
    final row = find
        .ancestor(of: find.text('Тренировок'), matching: find.byType(Row))
        .first;
    expect(find.descendant(of: row, matching: find.text('2')), findsOneWidget);
    diary.deletePlan(latest.id, d);
    await t.pumpWidget(const SizedBox.shrink());
    await show(t, const StatisticsScreen(standalone: true));
    await tap(t, find.text('Все программы'));
    expect(find.textContaining(old.name), findsNothing);
    expect(find.text('Жим · удалена'), findsOneWidget);
  });

  testWidgets(
    'Перенесённое занятие открывает для правок актуальную программу',
    (t) async {
      final from = d - 1, to = d + 1;
      final old = Plan('Старое название', {
        date(from).weekday: [press()],
      });
      diary
        ..activate(old, from)
        ..transfers[from] = to;
      final latest = diary.updatePlan(old.id, old.version()..name = 'Жим', d);
      expect(diary.slot(to)!.plan.id, old.id);
      await openDay(t, to);
      await tap(t, find.byTooltip('По плану · День №1 · Действия'));
      await tap(t, find.text('Изменить программу'));
      expect(
        t.widget<PlanEditor>(find.byType(PlanEditor)).original.id,
        latest.id,
      );
      expect(diary.transfers[from], to);
    },
  );

  testWidgets('Выбор дня обновляется после правки программы без копирования', (
    t,
  ) async {
    final plan = Plan('Первое название', {
      key: [press()],
    });
    diary.plans.add(plan);
    WorkoutSeed? started;
    await show(
      t,
      WorkoutSetup(
        day: d,
        planned: false,
        onConfirm: (_, seed) async {
          started = seed;
          return false;
        },
      ),
    );
    await tap(t, find.text('Без программы'));
    await tap(t, find.text(plan.name));
    await tap(t, find.text('День №1'));
    await tap(t, find.text('Добавить день'));
    await t.enterText(find.byType(TextField), 'Жим');
    await t.pumpAndSettle();
    await tap(t, find.text('Сохранить изменения'));
    expect(find.text('Жим'), findsOneWidget);
    await back(t);
    expect(find.text('Жим'), findsOneWidget);
    await tap(t, find.text('День №1'));
    await tap(t, find.text('День №1'));
    await tap(t, find.text('Начать тренировку'));
    expect(started!.source, plan.id);
    expect(diary.visiblePlans.single.name, 'Жим');
  });

  testWidgets(
    '027 · planning retains the entire date and time after live and manual modes',
    (t) async {
      final seed = WorkoutSeed(
        day: d + 1,
        minute: 1110,
        marker: Marker.green,
        goal: 'Плечи',
        name: 'Вечер',
      );
      final submitted = <WorkoutSeed>[];
      await show(
        t,
        WorkoutSetup(
          day: d + 1,
          initial: seed,
          planned: false,
          onConfirm: (mode, s) async {
            expect(mode, WorkoutMode.planned);
            submitted.add(s);
            return false;
          },
        ),
      );
      for (final name in ['Сейчас', 'Внести', 'Позже']) {
        await tap(t, find.text(name));
        expect(diary.bookings, isEmpty);
        expect(diary.draft, isNull);
      }
      expect(find.text(stamp(d + 1)), findsOneWidget);
      expect(find.text('18:30'), findsOneWidget);
      await tap(t, find.text('Запланировать'));
      expect(submitted.single.toJson(), seed.toJson());
      await tap(t, find.byTooltip('Сбросить время'));
      await tap(t, find.text('Сейчас'));
      await tap(t, find.text('Позже'));
      await tap(t, find.text('Запланировать'));
      expect(submitted.last.day, d + 1);
      expect(submitted.last.minute, isNull);
    },
  );

  testWidgets(
    '183, 028 · identical day and primary choices, booking independent of plan',
    (t) async {
      final p = Plan('Комплекс', {
        key: [press()],
      })..dayInfo[key] = PlanInfo('Спина');
      diary
        ..activate(p, d)
        ..bookings[d] = WorkoutSeed(
          day: d,
          minute: 1110,
          name: 'Растяжка',
          marker: Marker.green,
        );
      final day = WorkoutDay(diary, d, today: d);
      expect(day.startLabel, 'Выбрать тренировку');
      await show(
        t,
        Builder(
          builder: (c) => TextButton(
            onPressed: () => openWorkoutChoice(c, day),
            child: Text(day.startLabel),
          ),
        ),
      );
      await tap(t, find.text('Выбрать тренировку'));
      expect(find.text('18:30'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Зелёная метка')), findsWidgets);
      await tap(t, find.text('Спина'));
      expect(t.widget<WorkoutSetup>(find.byType(WorkoutSetup)).planned, isTrue);
      await back(t);
      await tap(t, find.text('Выбрать тренировку'));
      await tap(t, find.text('Растяжка'));
      expect(
        t.widget<WorkoutSetup>(find.byType(WorkoutSetup)).initial,
        diary.bookings[d],
      );
      expect(diary.draft, isNull);
      await back(t);
      expect(diary.history, isEmpty);
    },
  );

  testWidgets(
    '094, 095 · failed transfer stays visible, a free booking can share the destination',
    (t) async {
      final from = d + 1, to = d + 2, other = d + 4;
      final p = Plan('A', {
        date(from).weekday: [press()],
        date(other).weekday: [press()],
      });
      diary
        ..activate(p, d)
        ..bookings[to] = WorkoutSeed(day: to, name: 'Дыхание');
      await openDay(t, from);
      await tap(t, find.text('Добавить вторую тренировку'));
      final setup = t.widget<WorkoutSetup>(find.byType(WorkoutSetup));
      expect(setup.planned, isFalse);
      expect(setup.day, from);
      await back(t);
      await tap(t, find.text('Дата'));
      await tap(
        t,
        find.byTooltip(
          'По плану · ${p.dayName(date(from).weekday)} · Действия',
        ),
      );
      await tap(t, find.text('Перенести занятие'));
      expect(transferConflict(diary, other), contains('уже есть занятие'));
      expect(transferConflict(diary, to), isNull);
      for (var i = 0; i < 3; i++) {
        await tap(t, find.byTooltip('Ввести дату'));
        await t.enterText(find.byType(TextField), stamp(other));
        await tap(t, find.text('Перенести'));
        expect(
          find.textContaining('уже есть занятие по плану'),
          findsOneWidget,
        );
        expect(diary.transfers, isEmpty);
        await tap(t, find.text('Выбрать другую дату'));
      }
      await tap(t, find.text('Перенести'));
      final j = Journal.read(jsonDecode(jsonEncode(diary)));
      expect(j.transfers[from], to);
      expect(j.bookings[to]!.name, 'Дыхание');
      expect(j.slot(to)!.source, from);
      expect(j.slot(from), isNull);
    },
  );

  testWidgets(
    '208, 181 · actual season includes plan loss and partially completed work',
    (t) async {
      // A completed pair in the same quarter, even on January 1–3.
      final current = date(d);
      final b = civil(DateTime(current.year, current.month, 0)), a = b - 2;
      final p = Plan('Нагрузка', {
        date(b).weekday: [Move(bench, target: 11, goal: 8)],
      });
      Session work(Day day, {bool plan = false}) => Session(
        day,
        [
          Move(
            bench,
            sets: [
              for (int i = 0; i < (plan ? 6 : 3); i++) Entry(g: 30000, reps: 5),
            ],
          ),
        ],
        plan: plan ? p.id : null,
        start: day * millis + 10000,
        end: day * millis + 110000,
      );
      diary
        ..body.add(Measure(a, 0, 80000))
        ..periods.add(Period(a, 1, 80, 'M', [a]))
        ..activate(p, a)
        ..history.addAll([work(a), work(b, plan: true)]);
      await openDay(t, b);
      final events = store.sport!.days.log.where((e) => e.day == b);
      final net = events.fold<int>(0, (n, e) => n + e.seasonDelta);
      expect(events, hasLength(2));
      expect(net, -5);
      expect(find.text('Выполнено частично'), findsOneWidget);
      expect(find.text('Для зачёта · 6 из 7'), findsOneWidget);
      expect(find.text(signed(net)), findsOneWidget);
      await tap(t, find.text('Сезон за день'));
      expect(find.text('План'), findsOneWidget);
      expect(find.text('Тренировка'), findsOneWidget);
    },
  );

  testWidgets(
    '071, 070 · unchanged active program closes and explicit copy stays inactive',
    (t) async {
      final p = Plan('Приседания', {
        key: [press()],
      });
      diary.activate(p, d);
      await show(t, const Programs());
      for (int i = 0; i < 3; i++) {
        await tap(t, find.text(p.name));
        expect(find.text('Версия №1 · Активна'), findsOneWidget);
        expect(find.textContaining('Создана'), findsNothing);
        await tap(t, find.text('Закрыть'));
      }
      expect(diary.planDrafts, isEmpty);
      expect(diary.visiblePlans, hasLength(1));
      await tap(t, find.text(p.name));
      await tap(t, find.text('День №1'));
      await tap(t, find.text(bench.name));
      await t.enterText(find.byType(TextField).last, '9');
      await tap(t, find.text('Сохранить'));
      expect(diary.planDrafts, hasLength(1));
      await tap(t, find.text(bench.name));
      await t.enterText(find.byType(TextField).last, '8');
      await tap(t, find.text('Сохранить'));
      expect(diary.planDrafts, isEmpty);
      await back(t);
      expect(find.text('Закрыть'), findsOneWidget);
      await tap(t, find.byTooltip('Параметры программы'));
      await tap(t, find.text('Создать копию'));
      expect(diary.visiblePlans, hasLength(2));
      expect(diary.active(d)!.id, p.id);
      expect(diary.visiblePlans.last.id, isNot(p.id));
    },
  );

  test('076 · one shared threshold or two truly different thresholds', () {
    expect(planThresholds(1), 'План · 1 из 1\nДисциплина не учитывается');
    expect(planThresholds(2), contains('2 из 2'));
    expect(planThresholds(3), 'План · 2 из 3\nДисциплина · 3 из 3');
    expect(planThresholds(4), 'Для плана и дисциплины · 3 из 4');
    expect(planThresholds(8), 'Для плана и дисциплины · 5 из 8');
    expect(planThresholds(11), 'Для плана и дисциплины · 7 из 11');
  });

  testWidgets(
    '085,088,089,092,226 · favourites, editable search, canonical group',
    (t) async {
      await show(t, const Library());
      await tap(t, find.text('Избранное'));
      expect(find.textContaining('Нажмите звезду'), findsOneWidget);
      await tap(t, find.text('Открыть каталог'));
      await t.enterText(find.byType(TextField), '  Растяжка у стены  ');
      await t.pumpAndSettle();
      await tap(t, find.text('Создать «Растяжка у стены»'));
      final fields = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      expect(
        t.widget<TextField>(fields.first).controller!.text,
        'Растяжка у стены',
      );
      await t.enterText(fields.first, '  ');
      await tap(t, find.text('Сохранить'));
      expect(find.text('Введите название'), findsOneWidget);
      await t.enterText(fields.first, 'Растяжка у стены');
      await t.enterText(fields.at(1), '  ГРУДЬ   ');
      await t.pumpAndSettle();
      expect(find.text('Введите название'), findsNothing);
      await tap(t, find.text('Сохранить'));
      expect(diary.custom.single.muscle, 'Грудь');
      expect(diary.custom.single.gear, 'Без снаряда');
      await tap(t, find.byTooltip('Очистить поиск'));
      expect(find.text('Грудь'), findsOneWidget);
      expect(find.text('19'), findsWidgets);
    },
  );

  testWidgets(
    '090,091 · undo archive and restore by ID in the program picker',
    (t) async {
      final exercise = Exercise(
        'own',
        'Своя тяга',
        'Спина',
        'Блок',
        Format.weight,
        '',
      );
      diary.custom.add(exercise);
      await show(t, const Library(pick: true));
      await t.enterText(find.byType(TextField), exercise.name);
      await t.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await tap(t, find.byTooltip('Описание'));
        expect(find.text('В готовых планах останется'), findsOneWidget);
        await tap(t, find.text('В архив'));
        expect(diary.archived, contains('own'));
        if (i == 0) await tap(t, find.text('Отменить'));
      }
      expect(find.text('Создать «Своя тяга»'), findsNothing);
      await tap(t, find.text('Открыть архив'));
      await tap(t, find.byTooltip('Описание'));
      expect(find.text('Добавить'), findsNothing);
      await tap(t, find.text('Вернуть в каталог'));
      expect(find.text('Архив пуст'), findsOneWidget);
      await back(t);
      expect(diary.archived, isEmpty);
      expect(find.byKey(const ValueKey('exercise-own')), findsOneWidget);
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        exercise.name,
      );
    },
  );

  testWidgets('104 · swipe phase, zoom and return to selected frame', (
    t,
  ) async {
    final many = catalog.where((e) => e.images.length > 1).toList();
    expect(many, hasLength(9));
    expect(many.expand((e) => e.images), hasLength(19));
    final move = many.firstWhere((e) => e.images.length == 3);
    await show(t, Scaffold(body: ExerciseHero(move)));
    await t.drag(find.byType(ExerciseHero), const Offset(-290, 0));
    await t.pumpAndSettle();
    expect(find.text('2 из 3'), findsOneWidget);
    await tap(t, find.byTooltip('Увеличить изображение'));
    expect(find.text('2 / 3'), findsOneWidget);
    await tap(t, find.byTooltip('Следующая фаза'));
    await back(t);
    expect(find.text('3 из 3'), findsOneWidget);
    await tap(t, find.byTooltip('Предыдущая фаза'));
    expect(find.text('2 из 3'), findsOneWidget);
  });

  testWidgets(
    '169, 003, 107 · previous work excludes warmups, pre-activation and other days',
    (t) async {
      final before = d * millis + 1000, after = before + 2000;
      diary
        ..body.add(Measure(d, 0, 80000))
        ..periods.add(Period(d, before + 100, 80, 'M', [d]));
      Session earlier(int at) => Session(
        d,
        [
          Move(
            bench,
            sets: [
              Entry(g: 30000, reps: 5),
              Entry(g: 30000, reps: 5),
              Entry(g: 30000, reps: 5, warm: true),
            ],
          ),
        ],
        start: at,
        end: at + 10,
      );
      final counted = earlier(after);
      diary.history.addAll([earlier(before), counted]);
      Future<void> setup(WorkoutMode mode) async {
        await show(
          t,
          WorkoutSetup(
            key: UniqueKey(),
            day: d,
            initialMode: mode,
            planned: false,
            onConfirm: (_, _) async => false,
          ),
        );
      }

      await setup(WorkoutMode.live);
      expect(find.text('За день 2 из 3 · остался 1 подход'), findsOneWidget);
      await t.drag(find.byType(ListView), const Offset(0, -500));
      await t.pumpAndSettle();
      expect(find.text('Автоотдых · 1 мин 30 с'), findsOneWidget);
      counted.moves.single.sets.add(Entry(g: 30000, reps: 5));
      await setup(WorkoutMode.logged);
      expect(find.text('День уже зачтён'), findsOneWidget);
      expect(find.textContaining('Автоотдых'), findsNothing);
      expect(find.text('Настройки отдыха'), findsNothing);
      diary.periods.clear();
      await setup(WorkoutMode.live);
      expect(find.text('Без программы'), findsOneWidget);
      expect(find.text('Свободная'), findsNothing);
      expect(find.text('Как считается зачёт'), findsNothing);
    },
  );

  testWidgets(
    '072 · same name, separate IDs and delete only a chosen inactive copy',
    (t) async {
      final active = Plan('Копия', {
        key: [press()],
      });
      final duplicate = active.version();
      diary
        ..activate(active, d)
        ..plans.add(duplicate);
      await show(t, const Programs());
      final menus = find.byTooltip('Действия · Копия');
      await tap(t, menus.last);
      await tap(t, find.text('Удалить программу'));
      expect(find.textContaining('версию №1?'), findsOneWidget);
      await tap(t, find.text('Отмена'));
      await tap(t, menus.first);
      await tap(t, find.text('Удалить программу'));
      expect(find.textContaining('версию №2?'), findsOneWidget);
      await tap(t, find.text('Удалить версию'));
      expect(diary.plans.single.id, active.id);
      expect(diary.active(d)!.id, active.id);
    },
  );

  testWidgets(
    '082, 084 · no draft until successful confirmation, error clears during typing',
    (t) async {
      await show(t, const Programs());
      expect(find.text('Мои программы'), findsNothing);
      await tap(t, find.text('Создать программу'));
      expect(find.text('Дата и время составления'), findsNothing);
      await t.enterText(find.byType(TextField).first, '  ');
      await tap(t, find.byTooltip('Готово'));
      expect(find.text('Введите название'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Зал');
      await t.pumpAndSettle();
      expect(find.text('Введите название'), findsNothing);
      expect(diary.planDrafts, isEmpty);
      await tap(t, find.text('Создать черновик'));
      expect(diary.planDrafts.single.name, 'Зал');
      expect(find.text('Черновик'), findsOneWidget);
      expect(diary.schedule, isEmpty);
    },
  );

  testWidgets('075,077 · schedule expansion and selected intervals', (t) async {
    await show(t, PlanEditor(templates.first));
    await tap(t, find.text('Активировать'));
    await tap(t, find.text('Ещё 2').first);
    expect(find.text(knownExercises['bridge']!.name), findsOneWidget);
    await tap(t, find.text('Свернуть'));
    expect(find.text(knownExercises['bridge']!.name), findsNothing);
    await tap(t, find.text('Интервал'));
    expect(find.text('Через день'), findsOneWidget);
    await tap(t, find.byTooltip('Уменьшить · Интервал между тренировками'));
    expect(find.text('Каждый день'), findsOneWidget);
    for (int i = 0; i < 2; i++) {
      await tap(t, find.byTooltip('Увеличить · Интервал между тренировками'));
    }
    expect(find.text('Каждые 3 дня'), findsOneWidget);
    expect(diary.schedule, isEmpty);
  });

  testWidgets('002, 162, 185 · ongoing pause is visible until its last date', (
    t,
  ) async {
    await show(t, const HomeScreen());
    expect(find.text('Настроить рейтинг'), findsOneWidget);
    diary
      ..body.add(Measure(d, 0, 80000))
      ..periods.add(Period(d, 1, 80, 'M', [d]))
      ..breaks[d - 1] = d;
    store.refresh();
    await t.pumpAndSettle();
    expect(find.textContaining('Пауза по '), findsOneWidget);
    expect(
      find.text('Пауза · ${breakLabel(diary.breaks.entries.single)}'),
      findsOneWidget,
    );
    diary.breaks.clear();
    store.refresh();
    await t.pumpAndSettle();
    expect(find.textContaining('Пауза по '), findsNothing);
    expect(find.textContaining('Пауза · '), findsNothing);
    expect(find.text('Силовые направления'), findsOneWidget);
  });
}
