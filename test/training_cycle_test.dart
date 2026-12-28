import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/workout_setup.dart';
import 'package:peakit/ui.dart';

Plan sample() =>
    Plan('Два занятия', {
        6: [Move(catalog[1])],
        2: [Move(catalog.first)],
      })
      ..dayInfo[2] = PlanInfo('День А')
      ..dayInfo[6] = PlanInfo('День Б', comment: 'Заметка');

void main() {
  test('Moving or cancelling a future start preserves the current plan', () {
    final d = today();
    final current = sample()..cycle = TrainingCycle.every([2, 6], 1);
    final future = sample()..cycle = TrainingCycle.every([2, 6], 3);
    final j = Journal()
      ..activate(current, d)
      ..activate(future, d, start: d + 2);
    j.transfers[d + 2] = d + 3;
    expect(j.pendingStart(future.id, d), d + 2);
    j.activateSavedPlan(future.id, {}, d, start: d + 7, cycle: future.cycle);
    expect(j.transfers, isEmpty);
    expect(j.pendingStart(future.id, d), d + 7);
    expect(j.slot(d + 2)?.plan, current);
    expect(j.slot(d + 6)?.plan, current);
    expect(j.slot(d + 7)?.plan, future);
    expect(j.slot(d + 8), isNull);
    j.deletePlan(future.id, d);
    expect(j.slot(d + 8)?.plan, current);
    j.activate(current, d);
    j.deletePlan(current.id, d);
    expect(restore(backup(j)).slot(d + 1), isNull);
    final draft = sample();
    j.savePlanDraft(draft);
    expect(
      () => j.finishPlan(draft, d, select: true, start: d - 1),
      throwsFormatException,
    );
    expect(j.planDrafts.single, draft);
  });

  test('Rest after the final day, zero rest, leap day and missed dates', () {
    final start = civil(DateTime(2024, 2, 27));
    final cycle = TrainingCycle.after({6: 2, 2: 1});
    final j = Journal()
      ..activate(sample()..cycle = cycle, start - 3, start: start);
    expect(j.active(start - 1), isNull);
    expect(cycle.length, 5);
    expect(
      [for (var i = 0; i < 10; i++) j.slot(start + i)?.dayKey],
      [2, null, 6, null, null, 2, null, 6, null, null],
    );
    expect(
      j.slot(civil(DateTime(2024, 2, 29)))!.moves.single.ex.id,
      catalog[1].id,
    );
    expect(j.slot(start + 5002)!.dayKey, 6);
    expect(TrainingCycle.after({2: 0, 6: 0}).keyAt(1), 6);
    expect(TrainingCycle.every([5], 1).keyAt(700), 5);
    j.breaks[start] = start + 5;
    final saved = restore(backup(j));
    for (final e in cycle.upcoming(start).take(16)) {
      expect(saved.slot(e.day)?.dayKey, e.key);
    }
    expect(saved.slot(start + 7)!.plan.dayInfo[6]!.comment, 'Заметка');
  });

  test('Uniform intervals survive transfers, backup and switching modes', () {
    final d = today();
    final p = sample()..cycle = TrainingCycle.every([2, 6], 3);
    final j = Journal()..activate(p, d - 4);
    j.transfers[d - 1] = d;
    expect(j.slot(d - 1), isNull);
    final slot = j.slot(d)!;
    expect(slot.source, d - 1);
    expect(slot.dayKey, 6);
    expect(j.slot(d + 2)?.dayKey, 2);
    WorkoutSeed seed(int key) =>
        WorkoutSeed(day: d, source: p.id, weekday: key);
    expect(seed(2).countsForPlan(j), isFalse);
    final w = seed(6).begin(j, p, logged: false);
    expect(w.plan, p.id);
    expect(w.moves.single.ex.id, catalog[1].id);
    w.moves.single.sets.add(Entry(g: 10000, reps: 8));
    j.draft = w;
    j.finish(w, 60, nowMs());
    final next = j.activateSavedPlan(p.id, {2: 2, 6: 6}, d, start: d + 6);
    expect(next.id, isNot(p.id));
    expect(next.cycle, isNull);
    final saved = restore(backup(j));
    expect(saved.passed(saved.history.single), isTrue);
    expect(saved.slot(d + 2)?.dayKey, 2);
    expect(saved.active(d + 6)?.id, next.id);
    expect(saved.active(d)!.cycle!.interval, 3);
    final retimed = saved.activateSavedPlan(
      next.id,
      {},
      d + 6,
      cycle: TrainingCycle.after({2: 0, 6: 2}),
    );
    expect(saved.slot(d + 7)?.plan, retimed);
    expect(saved.slot(d + 8)?.dayKey, 6);
    expect(saved.slot(d + 9), isNull);
    expect(saved.slot(d + 11)?.dayKey, 2);
    validate(saved);
  });

  test('Reactivating restarts the cycle without rewriting its history', () {
    final d = today(), p = sample()..cycle = TrainingCycle.every([2, 6], 2);
    final j = Journal()..activate(p, d - 2);
    expect(j.slot(d)!.dayKey, 6);
    j.transfers[d + 2] = d + 3;
    final same = j.activateSavedPlan(p.id, {}, d, cycle: p.cycle);
    expect(same, p);
    expect(j.plans, hasLength(1));
    expect(j.transfers, isEmpty);
    expect(j.slot(d)!.dayKey, 6);
    expect(j.slot(d + 1)!.dayKey, 2);
    expect(j.slot(d + 3)!.dayKey, 6);
    final version = j.activateSavedPlan(
      p.id,
      {},
      d + 1,
      cycle: TrainingCycle.every([2, 6], 1),
    );
    expect(version.id, isNot(p.id));
    expect(j.slot(d + 2)!.dayKey, 2);
    expect(j.slot(d + 3)!.dayKey, 6);
    j.deletePlan(version.id, d + 3);
    expect(restore(backup(j)).slot(d + 4), isNull);
  });

  test(
    'Validate days, prevent conflicting transfers, retain edited cycles',
    () {
      final d = today(),
          p = sample()..cycle = TrainingCycle.after({2: 0, 6: 3});
      final j = Journal()..activate(p, d);
      j.transfers[d + 1] = d + 5;
      expect(() => validate(j), throwsFormatException);
      j.transfers.clear();
      expect(
        () => j.activateSavedPlan(
          p.id,
          {},
          d,
          cycle: TrainingCycle.after({2: 3}),
        ),
        throwsFormatException,
      );
      expect(() => TrainingCycle.every([1], 0), throwsFormatException);
      expect(() => TrainingCycle.after({1: -1}), throwsFormatException);
      final copy = p.version()
        ..removeDay(2)
        ..setDay(7, PlanInfo('День В'));
      j.savePlanDraft(copy);
      expect(restore(backup(j)).planDrafts.single.cycle!.rest, {6: 3, 7: 1});
      expect(p.cycle!.rest, {2: 0, 6: 3});
    },
  );

  for (final width in [320.0, 402.0]) {
    testWidgets('Switch timing, preview, confirm and reopen at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final p = sample();
      store.data = Journal()..savePlanDraft(p);
      store.refresh();
      await t.pumpWidget(const MaterialApp(home: Programs()));
      Future<void> tap(Finder f) async {
        if (f.hitTestable().evaluate().isEmpty) await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      Future<void> checkPreview(int offset) async {
        final list = find.byType(ListView);
        await t.drag(list, const Offset(0, -420));
        await t.pumpAndSettle();
        expect(find.textContaining(stamp(today() + offset)), findsOneWidget);
        await t.drag(list, const Offset(0, 600));
        await t.pumpAndSettle();
      }

      await tap(find.text(p.name));
      await tap(find.text('Активировать'));
      await tap(find.text('Цикл'));
      expect(find.text('Ср'), findsNothing);
      await tap(find.byTooltip('Уменьшить · День А'));
      await tap(find.byTooltip('Увеличить · День Б'));
      expect(find.text('Без отдыха'), findsOneWidget);
      expect(find.text('2 дня отдыха'), findsOneWidget);
      await checkPreview(1);
      await tap(find.text('Интервал'));
      await tap(find.byTooltip('Увеличить · Интервал между тренировками'));
      expect(find.text('3 дня'), findsOneWidget);
      await checkPreview(3);
      if (width == 320) {
        await tap(find.text('Цикл'));
        expect(find.text('2 дня отдыха'), findsOneWidget);
      }
      expect(diary.schedule, isEmpty);
      await tap(find.text('Подтвердить'));
      final loaded = DiaryStore().decode(jsonEncode(diary.meta()), []);
      expect(loaded.planDrafts, isEmpty);
      expect(loaded.slot(today())?.dayKey, 2);
      expect(loaded.slot(today() + (width == 320 ? 1 : 3))?.dayKey, 6);
      expect(loaded.slot(today() + (width == 320 ? 4 : 6))?.dayKey, 2);
      final active = loaded.active(today())!;
      expect(
        scheduleLabel(active),
        width == 320 ? 'Цикл · 4 дня' : 'Интервал · 3 дня',
      );
      await tap(find.text(p.name));
      await tap(find.text('Изменить расписание'));
      expect(find.text(width == 320 ? 'Без отдыха' : '3 дня'), findsOneWidget);
      expect(find.text('Пн'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'Failure retains selection and the retry starts the right program day',
    (t) async {
      final p = sample();
      await store.change((_) {}, replace: Journal()..plans.add(p));
      final messenger = t.binding.defaultBinaryMessenger;
      var writes = 0;
      messenger.setMockMethodCallHandler(local, (call) async {
        if (++writes == 1) throw PlatformException(code: 'disk-full');
        return null;
      });
      store.persistent = true;
      addTearDown(() {
        store.persistent = false;
        messenger.setMockMethodCallHandler(local, null);
      });
      await t.pumpWidget(const MaterialApp(home: Programs()));
      for (final name in [p.name, 'Активировать', 'Интервал', 'Подтвердить']) {
        await t.tap(find.text(name));
        await t.pumpAndSettle();
      }
      expect(diary.schedule, isEmpty);
      expect(find.text('2 дня'), findsOneWidget);
      await t.tap(find.text('Подтвердить'));
      await t.pumpAndSettle();
      expect(writes, 2);
      expect(diary.plans.single.id, p.id);
      WorkoutSeed? seed;
      await t.pumpWidget(
        MaterialApp(
          home: WorkoutSetup(
            day: today(),
            planned: true,
            onConfirm: (_, s) async {
              seed = s;
              return false;
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Начать тренировку'));
      await t.pumpAndSettle();
      expect(seed!.weekday, 2);
      expect(seed!.countsForPlan(diary), isTrue);
    },
  );
}
