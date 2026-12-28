import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/sport.dart';

final monday = civil(DateTime.utc(2027, 1, 4));
const male70 = [100, 95, 150, 180];

Move lift(
  String id,
  num kg, {
  int reps = 1,
  int sets = 1,
  bool control = false,
}) => Move(
  knownExercises[id]!,
  sets: [
    for (var i = 0; i < sets; i++)
      Entry(g: (kg * 1000).round(), reps: reps, control: control),
  ],
);

Session workout(
  int day,
  List<Move> moves, {
  String? plan,
  int hour = 12,
  String? id,
}) {
  final at = day * millis + hour * 3600000;
  return Session(
    day,
    moves,
    plan: plan,
    id: id,
    start: at - 60000,
    end: at,
    completedAt: at,
  );
}

Session assessment(Day day, [List<num> weights = male70]) => workout(day, [
  for (final (i, id) in ['bench', 'barrow', 'squat', 'deadlift'].indexed)
    lift(id, weights[i], reps: 5),
]);

Session scheduled(Day day, {int sets = 3, String? id}) => workout(
  day,
  [lift('legpress', 80, sets: sets)],
  plan: 'weekly',
  hour: 18,
  id: id,
);

// Every prior week has five prescribed days. Only the scheduled sessions
// below count as completed. Rating starts on the Monday after the last week.
Journal journal({
  int kg = 70,
  String group = 'M',
  List<int> previous = const [],
}) {
  final j = Journal()
    ..sportVersion = 4
    ..body.add(Measure(monday, 0, kg * 1000))
    ..periods.add(Period(monday, monday * millis, kg, group, [monday]));
  if (previous.isEmpty) return j;
  final first = monday - previous.length * 7;
  j.activate(
    Plan('Пять дней', {
      for (var weekday = 1; weekday <= 5; weekday++)
        weekday: [Move(knownExercises['legpress']!, target: 3)],
    }, id: 'weekly'),
    first,
  );
  for (final (week, done) in previous.indexed) {
    for (var i = 0; i < done; i++) {
      j.history.add(scheduled(first + week * 7 + i));
    }
  }
  return j;
}

void main() {
  test('М90 · одного жима недостаточно, 97,5 × 1 и × 5 дают по 1 400', () {
    for (final reps in [1, 5]) {
      final j = journal(kg: 90)
        ..history.add(workout(monday, [lift('bench', 97.5, reps: reps)]));
      final score = sportReplay(j, monday)!;
      expect((score.collected, score.total, score.rank), (1, null, null));
      final mark = score.leaders.first!;
      expect((mark.grams, mark.points), (95000, 1400));
    }
  });

  test('Реальные подходы М90, М70, Ж60 и 26 недель до активации', () {
    final perfect = List.filled(26, 5);
    final ninety = [...List.filled(14, 4), ...List.filled(12, 5)];
    for (final (group, kg, loads, history, q, strength, elo, level) in [
      ('M', 90, [97.5, 85, 135, 165], List.filled(26, 0), 0, 1400, 980, 5),
      ('M', 90, [97.5, 85, 135, 165], List.filled(26, 4), 8064, 1400, 1400, 8),
      ('M', 90, [97.5, 85, 135, 165], perfect, 10080, 1400, 1470, 8),
      ('M', 70, male70, ninety, 9072, 2000, 2050, 10),
      ('M', 70, male70, perfect, 10080, 2000, 2100, 10),
      ('F', 60, [55, 50, 95, 115], ninety, 9072, 2000, 2050, 10),
      ('F', 60, [55, 50, 95, 115], perfect, 10080, 2000, 2100, 10),
    ]) {
      final j = journal(group: group, kg: kg, previous: history);
      j.history.add(assessment(monday, loads));
      final score = sportReplay(j, monday)!;
      expect(
        (score.discipline!.q, score.total!.strength, score.elo, score.rank),
        (q, strength, elo, level),
        reason: '$group$kg $q',
      );
      expect(score.awards[8], monday);
      if (q == 9072) {
        final parts = score.total!.v4!;
        expect((parts.base, parts.unlocked, parts.premium), (1400, 600, 50));
      }
    }
  });

  test('D07 · история до активации пополняет только дисциплину', () {
    final j = journal(previous: List.filled(26, 5));
    j.history.add(assessment(monday - 1));
    expect(sportReplay(j, monday - 1), isNull);
    final s = sportReplay(j, monday)!;
    expect((s.discipline!.closedCount, s.discipline!.q), (26, 10080));
    expect(
      (s.elo, s.collected, s.days.season, s.days.personal),
      (null, 0, 0, 0),
    );
    expect(s.medals, isEmpty);
    expect(s.awards, isEmpty);
    expect(s.days.log, isEmpty);
    expect(s.changes.single.day, monday);
    expect(s.excluded.keys.map((e) => e.reason).toSet(), {
      'До включения рейтинга',
    });
  });

  test(
    'Три свободные недели, затем идеальная. Выбывает ещё одна идеальная',
    () {
      final j = journal(previous: List.filled(26, 5))
        ..history.add(assessment(monday))
        ..history.add(workout(monday + 1, [lift('dbpress', 86)]));
      for (var i = 0; i < 21; i++) {
        j.history.add(
          workout(monday + i, [lift('legpress', 100, sets: 3)], hour: 17),
        );
      }
      for (var i = 21; i < 26; i++) {
        j.history.add(scheduled(monday + i));
      }
      final score = sportReplay(j, monday + 28)!;
      expect(score.total!.strength, 2000);
      expect(score.best.length, 5);
      expect(score.collected, 4);
      expect(score.discipline!.q, 9660);
      expect(
        score.changes
            .where((e) => e.reason.contains('Неделя закрыта'))
            .map((e) => (e.day, e.elo)),
        [
          (monday + 7, 2100),
          (monday + 14, 2100),
          (monday + 21, 2079),
          (monday + 28, 2079),
        ],
      );
      expect(score.days.seasonEarned, greaterThan(score.days.personalEarned));
    },
  );

  test(
    'D06 · исправление среды влияет на ELO с понедельника. ID учитывается один раз',
    () {
      final j = journal(previous: [0])..history.add(assessment(monday));
      final day = monday + 2;
      final w = scheduled(day);
      j.history.add(w);
      final complete = sportReplay(j, monday + 7)!;
      expect((complete.discipline!.q, complete.elo), (84, 1406));
      expect(sportReplay(j, monday + 6)!.elo, 1400);
      expect(
        sportReplay(
          j,
          monday + 7,
          history: [...j.history, w],
        )!.days.seasonEarned,
        complete.days.seasonEarned,
      );
      final fixed = scheduled(day, sets: 2, id: w.id);
      j.history.add(fixed);
      final partial = sportReplay(j, monday + 7)!;
      expect((partial.discipline!.q, partial.elo), (0, 1400));
      expect(sportReplay(j, monday + 6)!.elo, 1400);
      j.history.removeWhere((s) => s.id == w.id);
      expect(sportReplay(j, monday + 7)!.elo, 1400);
      j.history.add(w);
      final restored = sportReplay(j, monday + 7)!;
      expect(restored.changes, complete.changes);
      expect(restored.days.personal, complete.days.personal);
    },
  );

  test(
    'Премия открывает уровень 10 после закрытия недели, без фиктивной медали или прибавки за понедельник',
    () {
      final j = journal(previous: List.filled(21, 5))
        ..history.add(assessment(monday, [95, 95, 150, 180]));
      j.current!.credits.add(EloCredit('manual', monday, 9000, ''));
      for (var i = 0; i < 5; i++) {
        j.history.add(scheduled(monday + i));
      }
      final sunday = sportReplay(j, monday + 6)!;
      expect(sunday.total!.strength, 1962.5);
      expect((sunday.elo, sunday.rank, sunday.awards[9]), (1999, 9, null));
      expect((sunday.discipline!.q, sunday.discipline!.lowQ), (8820, 9240));
      final next = monday + 7;
      final closed = sportReplay(j, next)!;
      expect((closed.elo, closed.rank, closed.awards[9]), (2019, 10, next));
      expect(closed.medals['bench'], 200);
      expect(closed.changes.last.reason, contains('Неделя закрыта'));
      final w = scheduled(next);
      j.history.add(w);
      final receipt = sportReceipt(j, w)!;
      expect((receipt.before.elo, receipt.after.elo), (2019, 2019));
      expect(receipt.before.changes, closed.changes);
      expect(receipt.after.changes, closed.changes);
      expect(receipt.after.discipline!.current.done, 1);
      expect(receipt.before.discipline!.current.done, 0);
      expect(receipt.after.awards[9], next);
    },
  );

  test(
    'Изменение дисциплины сохраняется в истории даже при неизменном целочисленном ELO',
    () {
      final j = journal(previous: [0])
        ..history.add(assessment(monday)..moves[0] = lift('shoulder', 0.1))
        ..history.add(scheduled(monday + 1));
      final before = sportReplay(j, monday + 6)!;
      final after = sportReplay(j, monday + 7)!;
      expect(before.elo, isNotNull);
      expect(after.elo, before.elo);
      expect(after.discipline!.q, greaterThan(before.discipline!.q));
      expect(after.changes.last.day, monday + 7);
      expect(after.changes.last.reason, contains('Дисциплина'));
    },
  );

  test(
    'Через 56 + 28 дней срабатывает запасной жим, затем ELO пропадает до нового жима',
    () {
      final j = journal()..history.add(assessment(monday));
      j.history.add(assessment(monday + 30, [95, 95, 150, 180]));
      SportScore at(int days) => sportReplay(j, monday + days)!;
      expect(at(55).best['bench']!.grace, isNull);
      expect(at(56).best['bench']!.grace, isNotNull);
      expect(at(84).elo, 1400);
      final fallback = at(85);
      expect(fallback.best['bench']!.grams, 95000);
      expect(fallback.elo, 1373);
      expect(fallback.changes.last.reason, contains('истёк срок'));
      j.history.add(assessment(monday + 90)..moves.removeAt(0));
      expect(at(114).elo, 1373);
      final expired = at(115);
      expect((expired.collected, expired.elo, expired.rank), (3, null, null));
      expect(expired.medals['bench'], 2000);
      j.history.add(workout(monday + 116, [lift('bench', 100)]));
      expect(at(116).elo, 1400);
    },
  );

  test(
    'Два слабых контрольных дня и подтверждение в последний день восстановления',
    () {
      final j = journal()..history.add(assessment(monday));
      for (final offset in [1, 29]) {
        j.history.add(
          workout(monday + offset, [lift('bench', 95, control: true)]),
        );
      }
      SportScore at(int days) => sportReplay(j, monday + days)!;
      expect(at(28).best['bench']!.grace, isNull);
      expect(at(29).best['bench']!.grace, isNotNull);
      expect(at(57).elo, 1400);
      expect(at(58).elo, 1373);
      j.history.add(workout(monday + 57, [lift('bench', 100)]));
      expect(at(58).elo, 1400);
      expect(at(58).best['bench']!.grace, isNull);
    },
  );
}
