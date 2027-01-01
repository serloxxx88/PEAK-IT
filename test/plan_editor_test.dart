import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/main.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/home_screen.dart';
import 'package:peakit/widgets/glass_segments.dart';

Finder get selectedWeekdays => find.descendant(
  of: find.byType(GlassSegments<int>),
  matching: find.byKey(const ValueKey('segment-lens')),
);

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  test('182 · the completed plan is counted only in the status row', () {
    expect(planThresholds(2, done: 2), 'Дисциплина не учитывается');
    expect(planThresholds(3, done: 2), 'Дисциплина · 2 из 3');
    expect(planThresholds(3, done: 3), 'Дисциплина · порог достигнут');
    expect(planThresholds(3, done: 1), 'План · 1 из 2\nДисциплина · 1 из 3');
  });

  testWidgets('183 · a booked workout cannot be bypassed from home', (t) async {
    final d = today();
    final plan = Plan('Утро', {
      date(d).weekday: [Move(catalog.first)],
    });
    store.data = Journal()
      ..activate(plan, d)
      ..bookings[d] = WorkoutSeed(day: d, name: 'Футбол');
    store.refresh();
    await t.pumpWidget(const MaterialApp(home: HomeScreen()));
    await t.pumpAndSettle();
    expect(find.text('Выбрать тренировку'), findsOneWidget);
    expect(find.text('Свободная тренировка'), findsNothing);
  });

  testWidgets(
    '070, 071, 076 · no invented date, version number or discipline',
    (t) async {
      final d = today();
      final retired = Plan('Прежняя', {
        1: [Move(catalog.first)],
      });
      final plan = Plan('Зал', {
        1: [Move(catalog.first, target: 2, goal: 8)],
      });
      store.data = Journal()
        ..activate(retired, d)
        ..deletePlan(retired.id, d)
        ..plans.add(plan);
      store.refresh();
      await t.pumpWidget(MaterialApp(home: PlanEditor(plan)));
      await t.pumpAndSettle();
      Future<void> tap(Finder f) => _tap(t, f);

      await tap(find.text('День №1'));
      expect(find.text('Для плана · 2 из 2'), findsOneWidget);
      expect(find.textContaining('Дисциплина'), findsNothing);
      await tap(find.byTooltip('К программе'));
      await tap(find.text('Активировать'));
      await tap(find.text('Зачёт по плану'));
      expect(find.text('Для плана · 2 из 2'), findsOneWidget);
      expect(find.textContaining('Дисциплина'), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(find.byTooltip('Параметры программы'));
      await tap(find.text('Подробности'));
      expect(find.text('Сегодня'), findsNothing);
      await tap(find.text('Указать дату'));
      await tap(find.text('OK'));
      await tap(find.text('Сохранить'));
      expect(find.text('Есть изменения'), findsOneWidget);
      expect(find.textContaining('№0'), findsNothing);
      expect(diary.active(d)!.id, retired.id);
      expect(plan.createdAt, isNull);
      final chosen = diary.planDrafts.single.createdAt!;
      expect(civil(DateTime.fromMillisecondsSinceEpoch(chosen)), d);
      await tap(find.byTooltip('Параметры программы'));
      await tap(find.text('Подробности'));
      expect(find.text('Сегодня'), findsOneWidget);
      await tap(find.text('Сохранить'));
      expect(diary.planDrafts.single.createdAt, chosen);
    },
  );

  test('Existing plans load with no draft, day labels or timer overrides', () {
    final old = Journal()..activate(templates.first.version(), today());
    final json = jsonDecode(jsonEncode(old)) as Json;
    json.remove('planDrafts');
    final plan = json['plans'].first as Json;
    plan.removeWhere((k, _) => !['name', 'id', 'days'].contains(k));
    final loaded = Journal.read(json);
    validate(loaded);
    expect(loaded.planDrafts, isEmpty);
    final p = loaded.active(today())!;
    expect(p.dayInfo, isEmpty);
    expect(p.goal, isNull);
    expect(p.days[1]!.first.settings.work, isNull);
    expect(p.name, templates.first.name);
  });

  test('Unfinished programs survive backup and never enter the calendar', () {
    final j = Journal();
    final p = Plan('Тест', {})..goal = PlanGoal.mobility;
    p.setDay(2, PlanInfo('Вторник', marker: Marker.green, comment: 'Заметка'));
    j.savePlanDraft(p);
    final recovered = restore(backup(j));
    final saved = recovered.planDrafts.single;
    expect(saved.goal, PlanGoal.mobility);
    expect(saved.dayInfo[2]!.comment, 'Заметка');
    expect(saved.dayInfo[2]!.marker, Marker.green);
    expect(recovered.active(today()), isNull);
    expect(
      () => recovered.finishPlan(saved, today(), select: true),
      throwsFormatException,
    );
    expect(recovered.planDrafts, hasLength(1));
    expect(() => saved.setDay(2, PlanInfo('Занято')), throwsFormatException);
    saved.days[2]!.add(Move(catalog.first, target: 3, goal: 8));
    saved.setDay(4, saved.dayInfo[2]!, previous: 2);
    expect(saved.days.keys, [4]);
    expect(saved.days[4]!.single.ex.id, catalog.first.id);
    recovered.finishPlan(saved, today(), select: true);
    expect(recovered.planDrafts, isEmpty);
    final version = saved.version();
    version.dayInfo[4]!.comment = 'Изменено';
    version.days[4]!.clear();
    expect(saved.dayInfo[4]!.comment, 'Заметка');
    expect(saved.ready, isTrue);
    expect(version.id, isNot(saved.id));
    validate(recovered);
  });

  test('Targets and rest respect working sets, warm-ups and last set', () {
    final j = Journal();
    final m = Move(
      catalog.first,
      target: 3,
      goal: 10,
      settings: const SetPlan(step: -1, warm: 30, work: 75, finish: 0),
    );
    final warm = Entry(g: 10000, reps: 5, warm: true);
    final work = Entry(g: 20000, reps: 10);
    m.sets.add(warm);
    expect(m.restAfter(warm, j), 30);
    expect(m.goalAt(m.work.length), 10);
    m.sets.add(work);
    expect(m.restAfter(work, j), 75);
    expect(m.goalAt(m.work.length), 9);
    m.sets.addAll([work, work]);
    expect(m.restAfter(work, j), 0);
    expect(m.goalAt(m.work.length), 8);
    final normal = Move(catalog.first);
    expect(normal.restAfter(warm, j), isNull);
    expect(normal.restAfter(work, j), j.rest);
    j.auto = false;
    expect(normal.restAfter(work, j), isNull);
    final invalid = Move(
      catalog.first,
      target: 3,
      goal: 2,
      settings: const SetPlan(step: -1),
    );
    j.savePlanDraft(
      Plan('Тест', {
        1: [invalid],
      }),
    );
    expect(() => validate(j), throwsFormatException);
  });

  testWidgets(
    'Edit a draft day, rearrange exercises and keep its notes after moving it',
    (t) async {
      final timed = catalog.firstWhere((e) => e.kind == Format.time);
      final p = Plan('Тест', {})..setDay(1, PlanInfo('День А'));
      p.days[1]!.addAll([
        Move(catalog.first, target: 3, goal: 8),
        Move(timed, target: 2, goal: 30, note: 'Держать спину прямо'),
      ]);
      store.data = Journal()..savePlanDraft(p);
      store.refresh();
      await t.pumpWidget(const MaterialApp(home: Programs()));
      Future<void> tap(String text) => _tap(t, find.text(text).last);

      await tap('Тест');
      await tap('День А');
      final handles = find.byIcon(Icons.drag_indicator);
      final drag = await t.startGesture(t.getCenter(handles.first));
      await t.pump();
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, 8));
        await t.pump(const Duration(milliseconds: 35));
      }
      await drag.up();
      await t.pumpAndSettle();
      expect(diary.planDrafts.single.days[1]!.first.ex.id, timed.id);
      await tap('Комментарий');
      await t.enterText(find.byType(TextField).last, 'Заметка');
      await tap('Сохранить');
      await tap('День А');
      expect(find.text('День недели'), findsNothing);
      expect(find.text('Ср'), findsNothing);
      await tap('Сохранить');
      expect(find.text('Заметка'), findsOneWidget);
      await tap(timed.name);
      expect(find.text('Секунды'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '0x10');
      await t.enterText(find.byType(TextField).last, '0x10');
      await tap('Сохранить');
      expect(find.text('От 1 до 100 подходов'), findsOneWidget);
      expect(
        find.text('В каждом подходе от 1 до 86 400 секунд'),
        findsOneWidget,
      );
      await t.enterText(find.byType(TextField).first, '2');
      await t.enterText(find.byType(TextField).last, '45');
      await t.pumpAndSettle();
      expect(find.text('От 1 до 100 подходов'), findsNothing);
      expect(find.text('В каждом подходе от 1 до 86 400 секунд'), findsNothing);
      await tap('Сохранить');
      expect(diary.planDrafts.single.days[1]!.first.goal, 45);
      expect(diary.planDrafts.single.days[1], hasLength(2));
      await t.tap(find.byTooltip('К программе'));
      await t.pumpAndSettle();
      await tap('Активировать');
      await tap('Ср');
      await tap('Подтвердить');
      final persisted = store
          .decode(jsonEncode(diary.meta()), [])
          .active(today())!;
      expect(persisted.days.keys, [3]);
      expect(persisted.dayInfo[3]!.comment, 'Заметка');
      expect(persisted.days[3]!.first.ex.id, timed.id);
      expect(persisted.days[3]!.first.goal, 45);
      expect(persisted.days[3]!.first.note, 'Держать спину прямо');
    },
  );

  testWidgets('Adding a day keeps existing template days distinct', (t) async {
    store.data = Journal();
    store.refresh();
    final template = templates.first;
    await t.pumpWidget(MaterialApp(home: PlanEditor(template)));
    await t.ensureVisible(find.byTooltip('Добавить день'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Добавить день'));
    await t.pumpAndSettle();
    await t.tap(find.text('Добавить в программу'));
    await t.pumpAndSettle();
    final expanded = diary.planDrafts.single;
    final keys = expanded.days.keys.toList()..sort();
    expect(keys.map(expanded.dayName), ['День №1', 'День №2', 'День №3']);
    expect(template.dayInfo, isEmpty);
    expect(template.days, hasLength(2));
    expect(diary.schedule, isEmpty);
  });

  testWidgets(
    'Schedule a saved program, swap days and delete it with confirmation',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 680);
      addTearDown(t.view.reset);
      final p =
          Plan('Цикл', {
              1: [Move(catalog.first)],
              2: [Move(catalog.last)],
            })
            ..dayInfo[1] = PlanInfo('День А')
            ..dayInfo[2] = PlanInfo('День Б');
      store.data = Journal()..savePlanDraft(p);
      store.refresh();
      await t.pumpWidget(const MaterialApp(home: Programs()));
      Future<void> tap(Finder f) => _tap(t, f);

      await tap(find.text('Цикл'));
      await t.dragUntilVisible(
        find.text('Сохранить программу'),
        find.byType(ListView).first,
        const Offset(0, -180),
      );
      await tap(find.text('Сохранить программу'));
      expect(diary.planDrafts, isEmpty);
      expect(diary.visiblePlans.single.id, p.id);
      expect(diary.schedule, isEmpty);
      expect(find.textContaining('Пн '), findsNothing);
      await tap(find.text('Цикл'));
      await tap(find.text('Активировать'));
      await tap(find.text('Ср').first);
      await tap(find.byType(BackButton));
      expect(diary.schedule, isEmpty);
      await tap(find.text('Активировать'));
      expect(selectedWeekdays, findsNothing);
      await tap(find.text('Ср').first);
      await tap(find.text('Ср').last);
      expect(selectedWeekdays, findsOneWidget);
      await tap(find.text('Сб').last);
      await tap(find.text('Сб').first);
      expect(find.textContaining('поменялись местами'), findsOneWidget);
      final swapped = find.text('День А — Сб · День Б — Ср');
      expect(swapped, findsOneWidget);
      await tap(find.text('Отменить'));
      expect(find.textContaining('поменялись местами'), findsNothing);
      expect(swapped, findsNothing);
      expect(
        t
            .widgetList<GlassSegments<int>>(find.byType(GlassSegments<int>))
            .map((row) => row.value),
        [3, 6],
      );
      await tap(find.text('Сб').first);
      expect(swapped, findsOneWidget);
      await tap(find.text('Подтвердить'));
      final active = diary.active(today())!;
      expect(diary.visiblePlans.single.id, p.id);
      expect(active.dayName(6), 'День А');
      expect(active.days[6]!.single.ex.id, catalog.first.id);
      expect(active.dayName(3), 'День Б');
      expect(active.days[3]!.single.ex.id, catalog.last.id);
      await tap(find.text('Цикл'));
      await tap(find.text('Изменить расписание'));
      expect(selectedWeekdays, findsNWidgets(2));
      await tap(find.text('Подтвердить'));
      expect(diary.visiblePlans.single.id, p.id);
      final delete = find.byTooltip('Действия · Цикл');
      await tap(delete);
      await tap(find.text('Удалить программу'));
      expect(find.textContaining('версию №1?'), findsOneWidget);
      await tap(find.text('Отмена'));
      expect(diary.visiblePlans.single.id, p.id);
      await tap(delete);
      await tap(find.text('Удалить программу'));
      await tap(find.text('Удалить версию'));
      expect(find.text('Цикл'), findsNothing);
      expect(delete, findsNothing);
      expect(find.text(templates.first.name), findsOneWidget);
      final recovered = restore(backup(diary));
      expect(recovered.visiblePlans, isEmpty);
      expect(recovered.active(today())?.id, p.id);
      expect(recovered.active(today() + 1), isNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Only an incompatible transfer requires consent', (t) async {
    final d = today();
    final src = d + 1, dst = d + 2;
    final plan = Plan('Переносы', {
      date(src).weekday: [Move(catalog.first)],
      date(d).weekday: [Move(catalog.last)],
    });
    final edit = plan.editDraft()..removeDay(date(src).weekday);
    store.data = Journal()
      ..activate(plan, d - 7)
      ..transfers[src] = dst
      ..transfers[d + 7] = d + 10
      ..savePlanDraft(edit);
    store.refresh();
    await t.pumpWidget(const MaterialApp(home: Programs()));
    Future<void> tap(String text) => _tap(t, find.text(text));
    await tap(plan.name);
    await tap('Сохранить изменения');
    expect(find.textContaining(stamp(dst)), findsOneWidget);
    expect(find.textContaining(stamp(d + 10)), findsNothing);
    await tap('Отмена');
    expect(diary.slot(dst)?.source, src);
    expect(diary.editFor(plan), isNotNull);
    await tap('Сохранить изменения');
    await tap('Сохранить');
    final saved = restore(backup(diary));
    expect(saved.transfers, {d + 7: d + 10});
    expect(saved.visiblePlans.single.days, hasLength(1));
    expect(saved.planDrafts, isEmpty);
  });

  testWidgets('Rescheduling also saves edits to the same program', (t) async {
    final d = today();
    final plan = Plan('Утро', {
      1: [Move(catalog.first)],
    });
    store.data = Journal()..activate(plan, d - 7);
    store.refresh();
    await t.pumpWidget(const MaterialApp(home: Programs()));
    Future<void> tap(String text) => _tap(t, find.text(text));

    await tap(plan.name);
    await t.enterText(find.byType(TextField), 'Вечер');
    await t.pumpAndSettle();
    await tap('Изменить расписание');
    await tap('Пт');
    await tap('Подтвердить');
    expect(find.text('Вечер'), findsOneWidget);
    expect(find.text('Утро'), findsNothing);
    final saved = restore(backup(diary));
    expect(saved.planDrafts, isEmpty);
    expect(saved.active(d + 1), saved.visiblePlans.single);
    expect(saved.active(d + 1)!.name, 'Вечер');
    expect(saved.active(d + 1)!.days.keys, [5]);
    expect(saved.active(d - 1)!.name, 'Утро');
    expect(saved.active(d - 1)!.days.keys, [1]);
  });

  for (final width in [320.0, 402.0]) {
    testWidgets('Edit and extend an active program at $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final d = today();
      final monday = d + 8 - date(d).weekday;
      final plan = Plan('Мой зал', {
        1: [Move(catalog.first, target: 3, goal: 8)],
      });
      store.data = Journal()..activate(plan, d - 14);
      store.refresh();
      await t.pumpWidget(const MaterialApp(home: Programs()));
      Future<void> tap(Finder target) => _tap(t, target);
      Future<void> text(String name) => tap(find.text(name));
      await tap(find.byTooltip('Действия · Мой зал'));
      await text('Изменить');
      await text('День №1');
      await text(catalog.first.name);
      await t.enterText(find.byType(TextField).last, '12');
      await text('Сохранить');
      await tap(find.byTooltip('К программе'));
      await tap(find.byTooltip('Добавить день'));
      await t.enterText(find.byType(TextField).first, 'Второй день');
      await text('Ср');
      await text('Добавить в программу');
      await tap(find.byTooltip('К программе'));
      await tap(find.byType(BackButton));

      store.data = restore(backup(diary));
      store.refresh();
      await t.pumpAndSettle();
      expect(find.text(plan.name), findsOneWidget);
      expect(diary.planDrafts, hasLength(1));
      await text(plan.name);
      await text('Второй день');
      await text('Добавить упражнение');
      await text(catalog.first.muscle);
      await text(catalog.first.name);
      await text('Добавить в день');
      await tap(find.byTooltip('К программе'));
      expect(diary.slot(monday)!.moves.single.goal, 8);
      expect(diary.slot(monday + 2), isNull);
      await text('Сохранить изменения');
      expect(find.text(plan.name), findsOneWidget);
      expect(find.textContaining('Активна'), findsOneWidget);
      final saved = restore(backup(diary));
      expect(saved.planDrafts, isEmpty);
      expect(saved.active(monday), saved.visiblePlans.single);
      expect(saved.slot(monday - 14)!.moves.single.goal, 8);
      expect(saved.slot(monday)!.moves.single.goal, 12);
      expect(saved.slot(monday + 1), isNull);
      expect(saved.slot(monday + 2)!.moves.single.ex.id, catalog.first.id);
      expect(saved.visiblePlans.single.dayName(3), 'Второй день');
      expect(t.takeException(), isNull);
    });

    testWidgets('Program → day → muscle → exercise → calendar at $width', (
      t,
    ) async {
      store.data = Journal();
      store.refresh();
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      Future<void> tap(Finder target) => _tap(t, target);
      Future<void> text(String name) => tap(find.text(name).last);
      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await tap(find.byKey(const ValueKey('profile-navigation-button')));
      await text('Программы');
      await text('Создать программу');
      await t.enterText(find.byType(TextField).first, 'Цикл');
      await text('Цель');
      await text('Сила и объём');
      await text('Создать черновик');
      expect(diary.planDrafts.single.goal, PlanGoal.strength);
      expect(diary.active(today()), isNull);
      await tap(find.byTooltip('Добавить день'));
      expect(find.text('День недели'), findsNothing);
      expect(find.text('Ср'), findsNothing);
      await t.enterText(find.byType(TextField).first, 'Первый день');
      await text('Добавить в программу');
      expect(diary.planDrafts.single.days.values.single, isEmpty);
      await text('Добавить упражнение');
      expect(find.text(catalog.first.name), findsNothing);
      await text(catalog.first.muscle);
      await text(catalog.first.name);
      await text('Стратегия выполнения');
      await text('По возрастанию');
      await text('Рабочий подход');
      await t.enterText(find.byType(TextField).last, '55');
      await text('Применить');
      await t.drag(find.byType(ListView).first, const Offset(0, 900));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Рабочие подходы'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, '0');
      await text('Добавить в день');
      expect(find.text('От 1 до 100 подходов'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '3');
      await t.pumpAndSettle();
      expect(find.text('От 1 до 100 подходов'), findsNothing);
      expect(find.text('8, 9, 10 повторений'), findsOneWidget);
      await text('Добавить в день');
      expect(find.byType(Library), findsNothing);
      expect(find.text(catalog.first.name), findsOneWidget);
      await tap(find.byTooltip('К программе'));
      await tap(find.byType(BackButton));
      expect(find.textContaining('Черновик ·'), findsOneWidget);
      await text('Цикл');
      await text('Активировать');
      expect(diary.active(today()), isNull);
      expect(selectedWeekdays, findsNothing);
      await text('Подтвердить');
      expect(diary.active(today()), isNull);
      await text(week[date(today()).weekday - 1]);
      expect(selectedWeekdays, findsOneWidget);
      await text('Подтвердить');
      expect(diary.planDrafts, isEmpty);
      final j = restore(backup(diary));
      final slot = j.slot(today())!;
      expect(slot.plan.name, 'Цикл');
      expect(slot.plan.dayInfo[date(today()).weekday]!.name, 'Первый день');
      expect(slot.moves.single.settings.work, 55);
      expect(slot.moves.single.goalAt(1), 9);
      expect(slot.moves.single.ex.id, catalog.first.id);
      expect(t.takeException(), isNull);
    });
  }
}
