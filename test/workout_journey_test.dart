import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/screens/workout_entry.dart';
import 'package:peakit/screens/workout_options.dart';
import 'package:peakit/ui.dart';

Plan sample(Day day) => Plan('Личный план', {
  date(day).weekday: [
    Move(catalog.first, target: 2, goal: 5, settings: const SetPlan(warm: 0)),
    Move(catalog[1], target: 1, goal: 8),
  ],
  date(day + 1).weekday: [Move(catalog.last, target: 1, goal: 15)],
});

void main() {
  test('Only the scheduled version and source weekday may satisfy a slot', () {
    final j = Journal();
    final d = today() - 2;
    final p = sample(d);
    j.activate(p, d);
    j.transfers[d] = today();
    WorkoutSeed seed(int weekday) =>
        WorkoutSeed(day: today(), source: p.id, weekday: weekday);
    final selected = seed(date(d).weekday);
    final other = seed(date(d + 1).weekday);
    expect(other.begin(j, p, logged: false).plan, isNull);
    expect(selected.countsForPlan(j), isTrue);
    j.breaks[today()] = today();
    expect(selected.countsForPlan(j), isFalse);
    j.breaks.clear();
    final w = selected.begin(j, p, logged: false);
    j.draft = w;
    w.moves.first.sets.addAll([
      Entry(g: 45500, reps: 5),
      Entry(g: 47500, reps: 6),
    ]);
    expect(p.days[date(d).weekday]!.first.sets, isEmpty);
    j.finish(w, 1500, nowMs());
    expect(j.passed(w), isTrue);
    expect(selected.begin(j, p, logged: false).plan, isNull);
    expect(j.schedule.length, 1);
    expect(restore(backup(j)).history.single.plan, p.id);
  });

  test(
    'Logged sets, effort, exercise state and one-off plans survive reopening',
    () {
      final j = Journal();
      final d = today() - 4;
      final p = sample(d);
      j.plans.add(p);
      final seed = WorkoutSeed(
        day: d,
        minute: 420,
        source: p.id,
        weekday: date(d).weekday,
        name: 'Утро',
        goal: 'Техника',
        marker: Marker.orange,
      );
      j.bookings[d] = seed;
      final w = seed.begin(j, p, logged: true, booking: d);
      expect(w.seconds(nowMs()), 0);
      j.draft = w;
      w.moves.first
        ..note = 'Комментарий'
        ..finished = true
        ..sets.add(
          Entry(
            g: 38500,
            reps: 6,
            effort: Effort.high,
            suggestionId: 'example',
          ),
        );
      final db = DiaryStore().decode(jsonEncode(j.meta()), [jsonEncode(w)]);
      expect(db.draft!.setup!.toJson(), seed.toJson());
      expect(db.bookings[d]!.minute, 420);
      expect(db.history, isEmpty);
      final loaded = restore(backup(db));
      final current = loaded.draft!;
      expect(current.moves.first.finished, isTrue);
      expect(current.moves.first.note, 'Комментарий');
      expect(current.work.single.effort, Effort.high);
      expect(current.work.single.suggestionId, 'example');
      expect(current.logged, isTrue);
      loaded.finish(current, 1800, nowMs());
      expect(loaded.bookings, isEmpty);
      expect(loaded.schedule, isEmpty);
      final prev = current.start;
      current.changeDay(d + 1);
      expect(current.start, prev + millis);
      expect(current.setup!.day, d + 1);
      expect(current.seconds(0), 1800);
    },
  );

  test('Old records have no implied effort or completed exercises', () {
    final old = Session(today() - 1, [
      Move(catalog.first, sets: [Entry(g: 45500, reps: 4)]),
    ]);
    final loaded = old.clone();
    expect(loaded.setup, isNull);
    expect(loaded.moves.single.finished, isFalse);
    expect(loaded.work.single.effort, isNull);
    expect(loaded.logged, isFalse);
    expect(loaded.moves.single.note, isEmpty);
  });

  testWidgets(
    'A previous row is a suggestion, an explicit finish moves the exercise below active ones',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 860);
      addTearDown(t.view.reset);
      final d = today(), p = sample(today());
      final old = Session(
        d - 7,
        [
          Move(
            catalog.first,
            settings: const SetPlan(warm: 60, work: 45, finish: 100),
            sets: [
              Entry(g: 40000, reps: 4),
              Entry(g: 45000, reps: 5, effort: Effort.medium),
              Entry(g: 50000, reps: 6, effort: Effort.high),
            ],
          ),
        ],
        start: nowMs() - 7 * millis,
        end: nowMs() - 7 * millis + 300000,
      );
      store.data = Journal()
        ..history.add(old)
        ..activate(p, d);
      store.refresh();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await tap(find.text('Начать по плану'));
      expect(diary.draft, isNull);
      await tap(find.text('Начать тренировку'));
      final w = diary.draft!;
      expect(w.moves.first.settings.warm, 0);
      expect(w.moves.first.settings.work, 45);
      expect(w.moves.first.settings.finish, 100);
      await tap(find.text(catalog.first.name));
      await tap(find.byTooltip('Действия с упражнением'));
      await tap(find.text('Настройки упражнения'));
      expect(find.byType(WorkoutOptions), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(find.byKey(const ValueKey('suggest-3')));
      expect(find.byType(WorkoutEntry), findsOneWidget);
      expect(w.work, isEmpty);
      await tap(find.text('Добавить подход'));
      expect(w.work.single.g, 50000);
      expect(w.work.single.effort, isNull);
      expect(old.work.last.effort, Effort.high);
      expect(w.restEnd, isNotNull);
      expect(find.byKey(const ValueKey('suggest-3')), findsNothing);
      expect(find.byKey(const ValueKey('suggest-1')), findsOneWidget);
      await tap(find.text('Текущие'));
      expect(find.byKey(const ValueKey('suggest-1')), findsNothing);
      await tap(find.text('Завершить упражнение'));
      expect(w.moves.first.finished, isTrue);
      expect(
        t.getTopLeft(find.text(catalog.first.name)).dy,
        greaterThan(t.getTopLeft(find.text(catalog[1].name)).dy),
      );
      expect(diary.history.length, 1);
      expect(old.moves.first.sets.length, 3);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'One-off planning from the dock does not start a timer or enter history',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 860);
      addTearDown(t.view.reset);
      store.data = Journal();
      store.refresh();
      Future<void> tap(String title) async {
        await t.tap(find.text(title).last);
        await t.pumpAndSettle();
      }

      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await tap('Начать тренировку');
      await tap('Позже');
      await t.enterText(find.byType(TextField).first, 'Круговая');
      await tap('Запланировать');
      expect(diary.bookings[today()]!.name, 'Круговая');
      expect(diary.draft, isNull);
      expect(diary.history, isEmpty);
      expect(diary.slot(today()), isNull);
      await tap('Начать тренировку');
      expect(find.text('Круговая'), findsOneWidget);
      await tap('Начать тренировку');
      expect(diary.draft!.booking, today());
      expect(find.byType(Workout), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Logged entry requires actual duration and does not run either clock',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 860);
      addTearDown(t.view.reset);
      store.data = Journal();
      store.refresh();
      Future<void> tap(String title) async {
        final match = find.text(title).first;
        await t.ensureVisible(match);
        await t.pumpAndSettle();
        await t.tap(match);
        await t.pumpAndSettle();
      }

      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await tap('Начать тренировку');
      await tap('Внести');
      await tap('Внести тренировку');
      expect(diary.draft!.logged, isTrue);
      expect(find.byTooltip('Начать отдых'), findsNothing);
      await tap('Добавить упражнение');
      await tap(catalog.first.muscle);
      await tap(catalog.first.name);
      await tap('Добавить подход');
      await t.enterText(find.byType(TextField).at(0), '40');
      await t.enterText(find.byType(TextField).at(1), '4');
      await tap('Добавить подход');
      expect(diary.draft!.restEnd, isNull);
      await tap('Завершить упражнение');
      await tap('Сохранить запись');
      await tap('Сохранить');
      expect(diary.history, isEmpty);
      await t.enterText(find.byType(TextField).first, '32');
      await t.enterText(find.byType(TextField).last, '18');
      await tap('Сохранить');
      expect(diary.history.single.seconds(0), 1938);
      expect(diary.draft, isNull);
    },
  );
}
