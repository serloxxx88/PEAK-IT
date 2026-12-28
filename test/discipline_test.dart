import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/discipline.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/sport_scale.dart';

final first = civil(DateTime.utc(2026, 12, 28));
const exercises = ['bench', 'squat', 'deadlift'];

Move sets(String id, int n, {String? original, int warm = 0}) => Move(
  knownExercises[id]!,
  original: original,
  sets: [for (var i = 0; i < n; i++) Entry(g: 40000, reps: 1, warm: i < warm)],
);

Plan plan(List<int> days, {List<int> targets = const [3]}) => Plan('План', {
  for (final day in days)
    day: [
      for (final (i, n) in targets.indexed)
        Move(knownExercises[exercises[i]]!, target: n),
    ],
});

Session session(Day day, Plan? p, {List<int> count = const [3]}) => Session(
  day,
  [for (final (i, n) in count.indexed) sets(exercises[i], n)],
  plan: p?.id,
  start: day * millis,
  end: day * millis + 60000,
);

Discipline run(Journal j, Day last) {
  final tracker = DisciplineTracker(j);
  for (var d = first; d <= last; d++) {
    tracker.add(d, j.history.where((s) => s.day == d).toList());
  }
  return tracker.snapshot();
}

void main() {
  test('F04 · ошибки недельных счётчиков и длины окна', () {
    for (final (p, f) in [(-1, 0), (1, -1), (2, 3), (8, 1)]) {
      expect(() => weekUnits(p, f), throwsArgumentError);
    }
    for (final list in [
      List.filled(25, 0),
      List.filled(27, 0),
      List.filled(26, -1),
      List.filled(26, 421),
    ]) {
      expect(() => disciplineUnits(list), throwsArgumentError);
    }
    expect(disciplinePercent(8063).toStringAsFixed(2), '79.99');
    expect(disciplinePercent(8064), 80);
    expect(disciplinePercent(8065).toStringAsFixed(2), '80.01');
  });

  test('F01 · таблицы недель и истории при силе 2 000', () {
    for (final (p, f, w) in [
      (0, 0, 0),
      (1, 1, 210),
      (2, 1, 210),
      (2, 2, 420),
      (3, 2, 280),
      (4, 3, 315),
      (5, 3, 252),
      (7, 7, 420),
    ]) {
      expect(weekUnits(p, f), w);
    }
    for (final (n, p, f, q, elo) in [
      (0, 0, 0, 0, 1400),
      (1, 2, 2, 420, 1431),
      (12, 2, 2, 5040, 1775),
      (26, 1, 1, 5040, 1775),
      (26, 3, 2, 6720, 1900),
      (26, 5, 4, 8064, 2000),
      (19, 2, 2, 7980, 1993),
      (20, 2, 2, 8400, 2016),
      (23, 2, 2, 9660, 2079),
      (24, 2, 2, 10080, 2100),
      (26, 2, 2, 10080, 2100),
    ]) {
      final result = disciplineUnits([
        for (var i = 0; i < 26; i++) i < n ? weekUnits(p, f) : 0,
      ]);
      expect(result, q);
      expect(ratingV4(2000, result).elo, elo);
    }
  });

  test('D01 · разная частота, дополнительные свободные занятия', () {
    for (final p in [2, 3, 6]) {
      final program = plan(List.generate(p, (i) => i + 1));
      final j = Journal()..activate(program, first);
      for (var i = 0; i < p; i++) {
        j.history.add(session(first + i, program));
        j.history.add(session(first + i, null));
      }
      final result = run(j, first + 7);
      expect((result.q, result.closedCount, result.current.done), (420, 1, 0));
      expect(result.weeks.last.done, p);
    }
  });

  test(
    'D02 · пороги плана, лимиты по позициям, короткие и свободные занятия',
    () {
      for (final (target, count, linked, passed, p, f) in [
        ([1, 1], [1, 1], true, true, 0, 0),
        ([3], [2], true, true, 1, 0),
        ([3], [3], true, true, 1, 1),
        ([3, 2], [2, 1], true, true, 1, 1),
        ([3, 2], [0, 5], true, false, 1, 0),
        ([4, 2], [3, 0], true, false, 1, 0),
        ([4, 2], [3, 1], true, true, 1, 1),
        ([3, 2], [5], false, false, 1, 0),
        ([0, 0, 0], [1, 1, 1], true, true, 1, 1),
      ]) {
        final program = plan([1], targets: target);
        final j = Journal()..activate(program, first);
        final w = session(first, linked ? program : null, count: count);
        j.history.add(w);
        final week = run(j, first).current;
        expect(
          (j.passed(w), week.planned, week.done),
          (passed, p, f),
          reason: '$target $count',
        );
      }
      final program = plan([1]);
      final j = Journal()..activate(program, first);
      final w = session(first, program);
      j.history.add(w);
      w.moves[0] = sets('squat', 3, original: 'bench', warm: 1);
      expect(run(j, first).current.done, 0);
      w.moves[0] = sets('squat', 3, original: 'bench');
      expect(run(j, first).current.done, 1);
    },
  );

  test(
    'D03 · воскресенье перенесено в следующую неделю, в том числе в цикле',
    () {
      for (final cycle in [false, true]) {
        final p = plan([7]);
        if (cycle) p.cycle = TrainingCycle.every([7], 7);
        final j = Journal()..activate(p, first, start: first + 6);
        j.transfers[first + 6] = first + 7;
        j.history.add(session(first + 7, p));
        final score = run(j, first + 7);
        expect(score.weeks.last.planned, 0);
        expect((score.current.planned, score.current.done), (2, 1));
        expect(j.slot(first + 7)!.source, first + 6);
        final next = plan([3]);
        j.activate(next, first + 7);
        final revised = run(j, first + 14);
        expect((revised.weeks.last.planned, revised.weeks.last.done), (2, 1));
        expect(j.slot(first + 7)!.plan.id, p.id);
      }
    },
  );

  test('D04 · пауза исключает план, перенос квартала не закрывает неделю', () {
    final p = plan([1, 4]);
    final j = Journal()..activate(p, first);
    j.breaks[first] = first;
    j.history.addAll([session(first, p), session(first + 3, p)]);
    final jan = run(j, first + 4);
    expect(jan.nextMonday, civil(DateTime.utc(2027, 1, 4)));
    expect((jan.q, jan.current.planned, jan.current.done), (0, 1, 1));
    expect(run(j, first + 7).q, 210);
  });

  test('D05 · бронь, копия, черновик, две неполные сессии, повторы', () {
    final p = plan([1]);
    final j = Journal()..activate(p, first);
    j.history.addAll([
      Session(first, [sets('bench', 4)], plan: p.id, booking: first, end: 5),
      Session(
        first,
        [sets('bench', 4)],
        setup: WorkoutSeed(day: first, source: p.id, weekday: 1),
        end: 5,
      ),
      session(first, p)..end = null,
      session(first, p, count: [2]),
      session(first, p, count: [1]),
    ]);
    expect(run(j, first + 7).q, 0);
    final w = session(first, p);
    j.history.addAll([w, w]);
    expect(run(j, first + 7).q, 210);
  });

  test('D06 · прошлую среду учитывает только следующий понедельник', () {
    final p = plan([3]);
    final j = Journal()..activate(p, first);
    final w = session(first + 2, p);
    j.history.add(w);
    expect(run(j, first + 6).q, 0);
    expect(run(j, first + 7).q, 210);
    j.history.clear();
    expect(run(j, first + 7).q, 0);
    j.history.add(w);
    expect(run(j, first + 7).q, 210);
  });

  test('Прогноз учитывает весь план, закрытые пропуски и занятые даты', () {
    final p = plan([1, 2, 3, 4, 5]);
    final j = Journal()..activate(p, first);
    j.history.add(session(first + 1, p));
    var t = run(j, first + 2);
    expect(
      (t.current.planned, t.current.done, t.available, t.lowQ, t.highQ),
      (5, 1, 3, 84, 336),
    );
    j.history.add(session(first + 2, p, count: [2]));
    t = run(j, first + 2);
    expect((t.q, t.available, t.lowQ, t.highQ), (0, 2, 84, 252));
    expect(run(j, first + 7).q, t.lowQ);
    expect(t.weeks.first.start, civil(DateTime.utc(2026, 6, 29)));
  });

  test(
    'D07 · 26 недель, старшие равные исключаются первыми, затем три пустые',
    () {
      final p = plan([1, 3]);
      final j = Journal()..activate(p, first);
      final tracker = DisciplineTracker(j);
      for (var i = 0; i <= 30 * 7; i++) {
        final week = i ~/ 7;
        final day = first + i;
        final linked = week < 26 || week == 29;
        tracker.add(day, [
          if (j.slot(day) != null && linked) session(day, p),
          session(day, null),
        ]);
        if (week < 26 || i % 7 != 0) continue;
        final result = tracker.snapshot();
        expect(result.closedCount, 26);
        expect(result.q, week <= 28 ? 10080 : 9660);
        // The Monday of week 29 is already done (210 units) at this cut.
        expect(result.lowQ, [10080, 10080, 9660, 9450, 9240][week - 26]);
        expect(result.highQ, week <= 28 ? 10080 : 9660);
        expect(result.weeks.where((w) => w.excluded), hasLength(2));
        if (week == 26) {
          expect(result.weeks.take(2).every((w) => w.excluded), isTrue);
          expect(tracker.lastClosed.excluded, isFalse);
        }
        if (week == 27) expect(tracker.lastClosed.excluded, isTrue);
      }
    },
  );
}
