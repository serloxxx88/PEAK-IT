import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/sport.dart';

final start = civil(DateTime.utc(2027, 1, 4));

Journal diary(Day day, {int kg = 70, String group = 'M'}) => Journal()
  ..body.add(Measure(day, 0, kg * 1000))
  ..periods.add(Period(day, day * millis, kg, group, [day]));

Move lift(
  String id,
  num kg, {
  int sets = 1,
  int reps = 1,
  bool both = false,
  Cable cable = Cable.unknown,
  bool control = false,
  String equipment = '',
}) => Move(
  knownExercises[id]!,
  sets: [
    for (var i = 0; i < sets; i++)
      Entry(
        g: (kg * 1000).round(),
        reps: reps,
        bothSides: both,
        cable: cable,
        control: control,
        equipment: equipment,
      ),
  ],
);

Session workout(
  Day day,
  List<Move> moves, {
  int hour = 12,
  String? id,
  Plan? plan,
}) {
  final at = day * millis + hour * 3600000;
  return Session(
    day,
    moves,
    plan: plan?.id,
    start: at - 60000,
    end: at,
    completedAt: at,
    id: id,
  );
}

List<Move> alternatives() => [
  lift('dbpress', 86),
  lift('pull', 42.5),
  lift('split', 76, both: true),
  lift('rdl', 135),
];

void main() {
  test(
    'Утром до включения рейтинга не начисляются ни очки, ни оценки силы',
    () {
      for (final before in [2, 3]) {
        final j = diary(start);
        j.periods[0] = Period(start, start * millis + 12 * 3600000, 70, 'M', [
          start,
        ]);
        j.history.add(
          workout(start, [lift('bench', 100, sets: before)], hour: 9),
        );
        if (before == 2) {
          j.history.add(workout(start, [lift('squat', 150)], hour: 16));
        }
        final score = sportReplay(j, start)!;
        expect(score.collected, before == 2 ? 1 : 0);
        expect(score.days.seasonEarned, 0);
        expect(score.best.containsKey('bench'), isFalse);
      }
    },
  );

  test('Медали остаются после истечения результата, удаление отменяет их', () {
    final j = diary(start);
    j.history.add(workout(start, [lift('bench', 100), lift('dbcurl', 40)]));
    final score = sportReplay(j, start + 90)!;
    expect(score.best, isEmpty);
    expect(score.medals, {'bench': 2000});
    expect(score.accessoryMedals['dbcurl'], inInclusiveRange(10000, 20000));
    expect(score.collected, 0);
    j.history.clear();
    final removed = sportReplay(j, start + 90)!;
    expect(removed.medals, isEmpty);
    expect(removed.accessoryMedals, isEmpty);
  });

  test('Медали за вспомогательные упражнения не завершают калибровку', () {
    final j = diary(start, kg: 80)
      ..history.add(
        workout(start, [
          lift('laterals', 9.6),
          lift('cross', 10, both: true, cable: Cable.two),
          lift('rope', 100),
          lift('atlas054', 50, cable: Cable.one),
          Move(
            knownExercises['dbcurl']!,
            sets: [
              Entry(g: 40000, reps: 1, warm: true),
              Entry(g: 40000, reps: 1, assisted: true),
            ],
          ),
        ]),
      );
    final score = sportReplay(restore(backup(j)), start)!;
    expect(score.accessoryMedals, {'laterals': 4800, 'cross': 5000});
    expect(score.medals, isEmpty);
    expect((score.collected, score.elo, score.rank), (0, null, null));
  });

  test('Без периода нет оценки, с одной группой нет общего ELO и уровня', () {
    expect(sportReplay(Journal(), start), isNull);
    final j = diary(start);
    expect(sportReplay(j, start - 1), isNull);
    final empty = sportReplay(j, start)!;
    expect((empty.elo, empty.rank, empty.collected), (null, null, 0));
    j.history.add(workout(start, [lift('bench', 100), lift('dbpress', 86)]));
    final partial = sportReplay(j, start)!;
    expect((partial.elo, partial.rank, partial.collected), (null, null, 1));
    expect(partial.leaders.first!.points, 2000);
    expect(partial.best.keys, unorderedEquals(['bench', 'dbpress']));
  });

  test('М90 · жим 97,5 × 5 засчитывается как 95, итог 980 на уровне 5', () {
    final j = diary(start, kg: 90);
    final day = start + 35;
    j.history.add(
      workout(day, [
        lift('bench', 97.5, reps: 5),
        lift('barrow', 85),
        lift('squat', 135),
        lift('deadlift', 165),
      ]),
    );
    final s = sportReplay(j, day)!;
    expect(s.best['bench']!.grams, 95000);
    expect(s.leaders.map((r) => r!.points), [
      1400,
      1400,
      1400,
      closeTo(1421.42857, .0001),
    ]);
    expect((s.discipline.q, s.elo, s.rank), (0, 980, 5));
    expect(s.total!.strength, 1400);
    expect(s.total!.limiter, isNotEmpty);
    j.body.add(Measure(day + 1, 0, 69000));
    expect(sportReplay(j, day + 1)!.elo, 980);
  });

  test('М70 · четыре замены, из двух жимов выбирается лучшая оценка', () {
    final j = diary(start);
    j.history.add(workout(start, alternatives()));
    final s = sportReplay(j, start)!;
    expect(s.leaders.map((r) => r!.grams), [43000, 42500, 38000, 135000]);
    expect(s.leaders.map((r) => r!.points), everyElement(2000));
    expect((s.days.season, s.days.personal, s.elo, s.rank), (15, 0, 1400, 8));
    expect(s.awards[8], start);
    expect(s.awards[9], isNull);
    j.history.add(workout(start + 1, [lift('bench', 135)]));
    final improved = sportReplay(j, start + 1)!;
    expect(improved.leaders.first!.id, 'bench');
    expect(improved.leaders.first!.points, 3500);
    expect(
      (improved.best.length, improved.collected, improved.elo),
      (5, 4, 1400),
    );
  });

  test(
    'Разминка, помощь, сторона, передача блока и вспомогательные упражнения',
    () {
      final j = diary(start)
        ..history.add(
          workout(start, [
            Move(
              knownExercises['bench']!,
              sets: [
                Entry(g: 100000, reps: 5, warm: true),
                Entry(g: 110000, reps: 1, assisted: true),
                Entry(g: 19000, reps: 5),
              ],
            ),
            lift('latWide', 150),
            lift('split', 76),
            lift('laterals', 40),
            lift('legpress', 160),
          ]),
        );
      final s = sportReplay(j, start)!;
      expect((s.collected, s.days.personal, s.days.season), (0, 0, 15));
      expect(s.excluded.keys.map((e) => e.reason).toSet(), hasLength(7));
      expect(s.excluded.values.reduce((a, b) => a + b), 7);
      j.history.add(
        workout(start + 1, [
          lift('latWide', 120, cable: Cable.two),
          lift('atlas021', 240, cable: Cable.four),
          lift('rowV', 60, cable: Cable.handle),
          lift('pull', 0),
        ]),
      );
      final included = sportReplay(j, start + 1)!;
      expect(included.collected, 1);
      for (final id in ['latWide', 'atlas021', 'rowV']) {
        expect(included.best[id]!.grams, 60000);
      }
      expect(included.best['pull']!.grams, 0);
    },
  );

  test('Передачи блока и повторные контроли за одну дату не смешиваются', () {
    final j = diary(start);
    Move cable(num kg, Cable marking, {bool control = true}) =>
        lift('latWide', kg, cable: marking, equipment: 'A', control: control);
    j.history.addAll([
      workout(start, [cable(160, Cable.two, control: false)]),
      workout(start + 1, [cable(140, Cable.two)]),
      workout(start + 1, [cable(150, Cable.two)], hour: 18),
      workout(start + 2, [cable(70, Cable.one)]),
      workout(start + 3, [cable(74, Cable.handle)]),
      workout(start + 4, [cable(140, Cable.two)]),
    ]);
    SportResult mark(int offset) =>
        sportReplay(j, start + offset)!.best['latWide']!;
    expect(mark(3).grace, isNull);
    expect(mark(4).grace, isNotNull);
    expect(mark(32).grams, 80000);
    expect(mark(33).grams, 75000);
  });

  test('Пауза останавливает срок силы и исключает новые подходы', () {
    final j = diary(start);
    j.history.add(workout(start, alternatives()));
    j.breaks[start + 1] = start + 56;
    j.history.add(workout(start + 50, [lift('bench', 200, sets: 3)]));
    final s = sportReplay(j, start + 56)!;
    expect((s.active, s.days.personal, s.days.season), (1, 0, 15));
    expect((s.total!.strength, s.elo), (2000, 1400));
    expect(s.best.containsKey('bench'), isFalse);
    expect(s.best['rdl']!.grace, isNull);
    expect(sportReplay(j, start + 56 + 84)!.elo, 1400);
    expect(sportReplay(j, start + 56 + 85)!.elo, isNull);
  });

  test('Два сопоставимых контрольных дня, возврат к действующему жиму', () {
    final j = diary(start);
    void bench(
      int offset,
      int kg, {
      bool control = true,
      String equipment = 'A',
    }) {
      j.history.add(
        workout(start + offset, [
          lift('bench', kg, control: control, equipment: equipment),
        ]),
      );
    }

    bench(0, 100, control: false);
    bench(1, 80);
    bench(2, 70, equipment: 'B');
    bench(3, 60, control: false);
    bench(29, 85);
    SportResult mark(int offset) =>
        sportReplay(j, start + offset)!.best['bench']!;
    expect(mark(28).grace, isNull);
    expect(mark(29).grace, isNotNull);
    expect(mark(57).grams, 100000);
    expect(mark(58).grams, 85000);
    bench(57, 100, control: false);
    expect(mark(58).grams, 100000);
    expect(mark(58).grace, isNull);
  });

  test('После срока лучшего движения группа получает запасную оценку', () {
    final j = diary(start)
      ..history.add(workout(start, [lift('bench', 135)]))
      ..history.add(workout(start + 30, alternatives()));
    final last = sportReplay(j, start + 84)!;
    expect(last.leaders.first!.id, 'bench');
    expect(last.best['bench']!.grace, isNotNull);
    final fallback = sportReplay(j, start + 85)!;
    expect(fallback.leaders.first!.id, 'dbpress');
    expect(fallback.total!.strength, 2000);
    expect(fallback.collected, 4);
    expect(sportReplay(j, start + 115)!.collected, 0);
  });

  test('Переход М70 → М80 · по времени завершения, одна награда на дату', () {
    final j = diary(start);
    final day = start + 10;
    final evidence = [start + 1, start + 4, day];
    j.body.addAll([for (final d in evidence) Measure(d, 0, 80000)]);
    j.periods.add(Period(day, day * millis + 12 * 3600000, 80, 'M', evidence));
    final morning = workout(day, alternatives(), hour: 10);
    final noon = workout(day, [lift('bench', 110, sets: 3)]);
    j.history.addAll([morning, noon]);
    final old = sportReceipt(j, morning)!.after;
    expect((old.bodyGrams, old.collected, old.elo), (70000, 4, 1400));
    final next = sportReceipt(j, noon)!;
    expect((next.before.collected, next.before.elo), (0, null));
    final s = sportReplay(restore(backup(j)), day)!;
    expect((s.bodyGrams, s.collected, s.elo), (80000, 1, null));
    expect(s.best['bench']!.points, 2000);
    expect(
      (s.days.personal, s.days.season, s.days.archives.single.season),
      (0, 0, 15),
    );
    expect(s.days.training!.totalReward, 15);
  });

  test(
    'Зачёт короткого плана сохраняется через квартал и повторный импорт',
    () {
      final sep = civil(DateTime.utc(2026, 9, 30));
      final oct = sep + 1;
      final j = diary(sep);
      final plan = Plan('Тяга', {
        date(oct).weekday: [Move(knownExercises['pull']!)],
      });
      j.activate(plan, sep);
      j.history.addAll([
        workout(sep, alternatives()),
        workout(oct, [lift('pull', 0)], plan: plan),
      ]);
      final initial = sportReplay(j, oct)!;
      expect(
        (initial.days.personal, initial.days.season, initial.days.streak),
        (8, 8, 0),
      );
      j.current!.credits.add(EloCredit('m', sep, 1000, 'Личные'));
      final copy = restore(backup(restore(backup(j))));
      for (final s in [
        sportReplay(j, oct)!,
        sportReplay(copy, oct)!,
        sportReplay(copy, oct, history: [...j.history, ...copy.history])!,
      ]) {
        expect(s.elo, initial.elo);
        expect(s.elo, isNotNull);
        expect((s.days.seasonEarned, s.days.seasonLost), (23, 0));
        expect((s.days.personal, s.days.season), (508, 8));
        expect(s.days.log.map((e) => e.personalDelta), [0, 1000, -500, 8]);
        expect(s.days.archives.single.season, 15);
        expect(s.days.log.last.reason, contains('подряд'));
      }
    },
  );

  test(
    'Перенос записи заменяет исходный ID даже если новая дата позже среза',
    () {
      final j = diary(start);
      final first = workout(start, alternatives(), id: 'moved');
      final moved = workout(start + 2, alternatives(), id: first.id);
      j.history.addAll([first, moved]);
      final early = sportReplay(j, start)!;
      expect((early.elo, early.days.personal), (null, 0));
      final late = sportReplay(j, start + 2)!;
      expect((late.elo, late.days.personal, late.days.season), (1400, 0, 15));
      expect(late.days.log.single.day, start + 2);
    },
  );
}
