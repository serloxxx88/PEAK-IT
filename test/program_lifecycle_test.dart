import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/journal.dart';

void main() {
  final day = today(), key = date(day).weekday;
  final other = date(day + 1).weekday;
  Plan sample() => Plan('Цикл', {
    key: [Move(catalog.first), Move(catalog[1])],
    other: [Move(catalog.last, target: 3, goal: 30)],
  })..dayInfo[key] = PlanInfo('А', comment: 'Заметка');
  test('Unprescribed exercises count once each and only for working sets', () {
    final p = sample(), j = Journal()..activate(p, day);
    final slot = j.slot(day)!;
    final w = WorkoutSeed(
      day: day,
      source: p.id,
      weekday: key,
    ).begin(j, p, logged: false);
    j.draft = w;
    expect(slot.moves.first.prescription, isEmpty);
    expect(slot.requiredSets, 2);
    w.moves.first.sets.add(Entry(g: 10000, reps: 5, warm: true));
    expect(slot.count(w), 0);
    w.moves.first.sets.addAll([
      Entry(g: 20000, reps: 3),
      Entry(g: 30000, reps: 2),
    ]);
    expect(slot.count(w), 1);
    expect(j.passed(w), isFalse);
    w.moves.last.sets.add(Entry(g: 20000, reps: 6));
    expect(j.passed(w), isTrue);
    j.finish(w, 300, nowMs());
    j.deletePlan(p.id, day);
    final saved = restore(backup(j));
    expect(saved.visiblePlans, isEmpty);
    expect(saved.passed(saved.history.single), isTrue);
    expect(saved.slot(day + 1), isNull);
  });

  test(
    'Changing a schedule preserves the previous version and active draft',
    () {
      final p = sample(), j = Journal()..activate(p, day);
      j.draft = WorkoutSeed(
        day: day,
        source: p.id,
        weekday: key,
      ).begin(j, p, logged: false);
      expect(
        () => j.activateSavedPlan(p.id, {key: other, other: other}, day),
        throwsFormatException,
      );
      expect(
        () => j.activateSavedPlan(p.id, {key: other}, day),
        throwsFormatException,
      );
      expect(j.plans, hasLength(1));
      final next = j.activateSavedPlan(p.id, {key: other, other: key}, day);
      expect(next.id, isNot(p.id));
      expect(next.dayInfo[other]?.comment, 'Заметка');
      j.deletePlan(p.id, day);
      final saved = restore(backup(j));
      expect(saved.draft!.source, p.id);
      expect(saved.slot(day)?.plan.id, p.id);
      expect(saved.visiblePlans.single.id, next.id);
      expect(saved.slot(day + 1)?.plan.id, next.id);
    },
  );

  test(
    'Deletion drops unused plans, protects bookings and unrelated transfers',
    () {
      final unused = sample(), p = sample(), next = sample();
      final j = Journal()
        ..plans.add(unused)
        ..activate(p, day - 7);
      j.deletePlan(unused.id, day);
      expect(j.plans.single, p);
      j.activate(next, day);
      j.transfers[day + 1] = day + 2;
      j.bookings[day + 3] = WorkoutSeed(
        day: day + 3,
        source: p.id,
        weekday: key,
      );
      j.deletePlan(p.id, day);
      expect(j.slot(day + 2)?.plan.id, next.id);
      j.deletePlan(next.id, day);
      final saved = restore(backup(j));
      expect(saved.slot(day + 2), isNull);
      expect(saved.transfers, isEmpty);
      expect(saved.bookings[day + 3]!.source, p.id);
      expect(saved.plans.single.id, p.id);
      expect(saved.visiblePlans, isEmpty);
    },
  );
}
