import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/workout_markers.dart';

void main() {
  final day = civil(DateTime.utc(2024, 1, 25));
  final weekday = date(day).weekday;
  final bench = knownExercises['bench']!;
  late Journal journal;
  late Plan plan;

  void schedule({int target = 10}) {
    plan = Plan('Верх тела', {
      weekday: [Move(bench, target: target, goal: 5)],
    });
    journal = Journal()
      ..body.add(Measure(day, 0, 80000))
      ..periods.add(Period(day, 1, 80, 'M', [day]))
      ..activate(plan, day);
  }

  setUp(() => schedule());

  WorkoutDay view({Day? date, Day? now}) =>
      WorkoutDay(journal, date ?? day, today: now ?? day);

  WorkoutSeed program({Day? date}) => WorkoutSeed(
    day: date ?? day,
    minute: 18 * 60,
    source: plan.id,
    weekday: weekday,
  );
  final free = WorkoutSeed(day: day, minute: 8 * 60, name: 'Руки');

  Entry work() => Entry(g: 40000, reps: 5);
  Session save(WorkoutSeed seed, int sets, {bool booked = false}) {
    final w = journal.draft = seed.begin(
      journal,
      seed.source == null ? null : plan,
      logged: true,
      booking: booked ? seed.day : null,
    );
    if (w.moves.isEmpty) w.moves.add(Move(bench));
    w.moves.single.sets.addAll(List.generate(sets, (_) => work()));
    journal.finish(w, 1200, w.start + 1200000);
    return w;
  }

  test('Свободная оставляет план открытым. Обе записи читаются из JSON', () {
    expect(view().hasPlan, isTrue);
    expect(view().planDone, isFalse);
    expect(view().hasFree, isFalse);
    save(free, 2);
    expect(view().freeDone, isTrue);
    expect(view().planDone, isFalse);
    expect(view().planStatus, 'Предстоит');
    expect(view().canStartPlan, isTrue);
    save(program(), 6);
    journal = Journal.read(jsonDecode(jsonEncode(journal)));
    final saved = view();
    expect(saved.planDone, isTrue);
    expect(saved.planStatus, 'План зачтён');
    expect(saved.freeDone, isTrue);
    expect(saved.canStartPlan, isFalse);
    expect(saved.planSession, same(saved.linked));
    expect(saved.freeSessions.single.setup!.name, 'Руки');
    expect(journal.history, hasLength(2));
  });

  test('Сначала план, затем несколько свободных и ещё одно назначение', () {
    final completed = save(program(), 6);
    expect(view().hasFree, isFalse);
    final a = save(WorkoutSeed(day: day, minute: 19 * 60), 1);
    final b = save(WorkoutSeed(day: day, minute: 20 * 60), 2);
    journal.bookings[day] = WorkoutSeed(day: day, minute: 21 * 60);
    final result = WorkoutDay(
      journal,
      day,
      today: day,
      sessions: [b, completed, a],
    );
    expect(result.planSession, same(completed));
    expect(result.planDone, isTrue);
    expect(result.freeDone, isTrue);
    expect(result.freeSessions, [a, b]);
    expect(result.booking!.time, '21:00');
    a.changeDay(day - 1);
    journal.history.remove(b);
    expect(view().freeDone, isFalse);
    expect(view().hasFree, isTrue);
    expect(view(date: day - 1).freeSessions.single, same(a));
  });

  test(
    'Назначение свободной можно перенести и убрать. Отмена черновика сохраняет назначение',
    () {
      final next = day + 5;
      journal.bookings[next] = WorkoutSeed(
        day: next,
        name: 'Плечи',
        minute: 660,
      );
      expect(view(date: next).hasPlan, isFalse);
      expect(view(date: next).hasFree, isTrue);
      expect(view(date: next).freeDone, isFalse);
      expect(view(date: next).booking!.time, '11:00');
      final old = journal.bookings.remove(next)!;
      journal.bookings[next + 1] = WorkoutSeed(
        day: next + 1,
        name: old.name,
        minute: old.minute,
      );
      expect(view(date: next).hasFree, isFalse);
      expect(view(date: next + 1).booking!.time, '11:00');
      journal.bookings.remove(next + 1);
      expect(view(date: next + 1).hasFree, isFalse);
      journal.bookings[day] = free;
      journal.draft = free.begin(journal, null, logged: true, booking: day);
      expect(view().bookingStatus, 'В процессе');
      expect(view().canStartPlan, isFalse);
      expect(view().freeDone, isFalse);
      journal.draft = null;
      expect(view().booking, same(free));
      expect(view().bookingStatus, 'Предстоит');
      expect(view().canStartPlan, isTrue);
      save(free, 2, booked: true);
      expect(view().booking, isNull);
      expect(view().freeSessions, hasLength(1));
      expect(view().freeDone, isTrue);
    },
  );

  test(
    'Разминка и добавочное упражнение не закрывают план. Исправление и удаление пересчитывают отметку',
    () {
      final w = save(program(), 5);
      w.moves.first.sets.add(Entry(g: 20000, reps: 5, warm: true));
      w.moves.add(Move(knownExercises['squat']!, sets: [work()]));
      expect(view().slot!.count(w), 5);
      expect(view().planSession, same(w));
      expect(view().hasFree, isFalse);
      expect(view().planDone, isFalse);
      expect(view().planStatus, 'Выполнено частично');
      expect(view().canStartPlan, isFalse);
      w.moves.first.sets.add(work());
      expect(view().planDone, isTrue);
      journal.history.remove(w);
      expect(view().planDone, isFalse);
      expect(view().canStartPlan, isTrue);
    },
  );

  test('Порог плана независим от дисциплины, а черновик не даёт зачёт', () {
    for (final total in [2, 3]) {
      schedule(target: total);
      final w = journal.draft = program().begin(journal, plan, logged: true);
      w.moves.single.sets.addAll([work(), work()]);
      expect(view().planDone, isFalse);
      expect(view().planStatus, 'В процессе');
      expect(view().canStartPlan, isFalse);
      journal.finish(w, 1200, w.start + 1200000);
      expect(view().planDone, isTrue);
    }
    journal.breaks[day] = day;
    expect(view().paused, isTrue);
    expect(view().planStatus, 'Пауза');
    expect(view().hasPlan, isFalse);
    expect(view().planDone, isFalse);
    expect(view().canStartPlan, isFalse);
  });

  test('Перенос через границу месяца, пропуск и запись задним числом', () {
    final to = day + 8;
    journal.transfers[day] = to;
    expect(view().movedTo, to);
    expect(view().hasPlan, isFalse);
    expect(view().canStartPlan, isFalse);
    expect(view(date: to).slot!.source, day);
    expect(view(date: to).canStartPlan, isFalse);
    final missed = view(date: to, now: to + 1);
    expect(missed.hasPlan, isTrue);
    expect(missed.planDone, isFalse);
    expect(missed.planStatus, 'Нет занятия по плану');
    expect(missed.canStartPlan, isTrue);
    save(program(date: to), 6);
    expect(view(date: to, now: to + 1).planDone, isTrue);
    expect(view().planDone, isFalse);
  });

  test('Без периода рейтинга назначенная тренировка остаётся свободной', () {
    journal.periods.clear();
    final seed = journal.bookings[day] = program();
    save(seed, 6, booked: true);
    expect(view().planDone, isFalse);
    expect(view().freeDone, isTrue);
    expect(view().canStartPlan, isTrue);
  });

  test('Бронь из старого дневника не закрывает и не блокирует план', () {
    final seed = journal.bookings[day] = program();
    final booked = save(seed, 6, booked: true);
    final raw = jsonDecode(jsonEncode(journal));
    raw['history'].single
      ..remove('setup')
      ..['plan'] = plan.id;
    journal = Journal.read(raw);
    final after = view();
    expect(after.linked, isNull);
    expect(after.planSession, isNull);
    expect(after.freeSessions.single.id, booked.id);
    expect(after.freeSessions.single.source, plan.id);
    expect(after.freeSessions.single.plan, isNull);
    expect(after.planDone, isFalse);
    expect(after.canStartPlan, isTrue);
    save(program(), 6);
    journal = restore(backup(journal));
    expect(view().planDone, isTrue);
    expect(view().freeSessions.single.id, booked.id);
    expect(view().freeSessions.single.source, plan.id);
  });
}
