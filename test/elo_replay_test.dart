import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/elo_scale.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/progress.dart';

final _monday = civil(DateTime(2020, 1, 6));
const _groups = {
  'M80': {
    'bench': [50000, 65000, 80000, 100000, 120000, 140000],
  },
};

Journal _diary([int grams = 80000]) => Journal()
  ..body.add(Measure(_monday, 0, grams))
  ..periods.add(
    Period(_monday, _monday * millis, category(grams), 'M', [_monday]),
  );

Score _score(Journal journal, int day) =>
    replay(journal, _groups, _monday + day).last;

Session _session(int day, List<Move> moves, {String? plan}) {
  final start = (_monday + day) * millis + 3600000;
  return Session(
    _monday + day,
    moves,
    plan: plan,
    start: start,
    end: start + 600000,
  );
}

Session _bench(int day, int grams, {bool control = false}) => _session(day, [
  Move(
    knownExercises['bench']!,
    sets: [Entry(g: grams, reps: 1, control: control)],
  ),
]);

Score _single(String id, Entry set) => _score(
  _diary()
    ..history.add(
      _session(0, [
        Move(knownExercises[id]!, sets: [set]),
      ]),
    ),
  0,
);

void main() {
  test('Все 36 результатов складываются и после десятого уровня', () {
    final diary = _diary();
    for (final (day, rule) in eloExercises.values.indexed) {
      final load = rule.steps('M', 80000).last.grams;
      final set = Entry(
        g: rule.pair ? load * 2 : load,
        reps: 1,
        bothSides: rule.perSide,
        cable: rule.cable ? Cable.handle : Cable.unknown,
      );
      diary.history.add(
        _session(day, [
          Move(knownExercises[rule.id]!, sets: [set]),
        ]),
      );
    }
    final score = _score(diary, 35);
    expect(score.best.length, 36);
    expect(score.directionTotals.values, [
      6 * 400 + 7 * 280,
      9 * 400 + 7 * 280,
      7 * 400,
    ]);
    expect((score.s, score.r, score.rank), (12720, 12720, 10));
    expect(score.log.where((event) => event.delta > 0), hasLength(36));
    expect(badges(diary, [score])[9], _monday + 4);
  });

  test('Вес без расчётного максимума, повторы и дубли не умножают награду', () {
    for (final reps in [1, 2, 5, 6, 8, 10, 11, 15]) {
      expect(_single('bench', Entry(g: 40000, reps: reps)).s, 40);
      expect(_single('bench', Entry(g: 39999, reps: reps)).s, 0);
    }
    final diary = _diary()
      ..history.addAll([
        _bench(0, 40000),
        _bench(1, 45000),
        _bench(1, 45000),
        _bench(2, 45000),
      ]);
    final score = _score(diary, 2);
    expect(score.r, 50);
    expect(score.log.map((change) => change.delta), [0, 40, 10]);
    expect(score.nextGoal('bench')!.step.grams, 50000);
    expect(score.nextGoal('bench')!.delta, 10);
    expect(_score(diary, 2).r, 50);
  });

  test('Масса 52 кг · оба жима и махи дают очки в любом порядке', () {
    Move lift(String id, int grams) =>
        Move(knownExercises[id]!, sets: [Entry(g: grams, reps: 1)]);
    final first = [
      lift('bench', 35000),
      lift('dbpress', 45000),
      lift('laterals', 8000),
    ];
    for (final moves in [first, first.reversed.toList()]) {
      final diary = _diary(52000)..history.add(_session(0, moves));
      final initial = _score(diary, 0);
      expect(initial.s, 40 + 85 + 28);
      expect(initial.nextGoal('bench')!.delta, 10);
      expect(initial.nextGoal('laterals')!.delta, 7);
      diary.history.addAll([
        _bench(1, 40000),
        _session(2, [lift('laterals', 10000)]),
      ]);
      final score = _score(diary, 2);
      expect(score.log.map((change) => change.delta), [0, 153, 10, 7]);
      expect(score.contribution('bench'), 50);
      expect(score.contribution('dbpress'), 85);
      expect(score.contribution('laterals'), 35);
      expect(score.directionTotals['Жимы'], 170);
      expect(score.r, 170);
    }
  });

  test(
    'Старые, незавершённые, разминочные и неподходящие записи не проходят',
    () {
      final diary = _diary()..history.add(_bench(0, 200000)..end = null);
      final old = Entry(g: 200000, reps: 1).toJson()..remove('eloV2');
      final heavy = Entry(g: 200000, reps: 1);
      diary.history.add(
        _session(0, [
          Move(
            knownExercises['bench']!,
            sets: [
              Entry.read(old),
              Entry(g: 200000, reps: 0),
              Entry(g: 200000, reps: 1, warm: true),
              Entry(g: 200000, reps: 1, assisted: true),
              Entry(g: 200000, reps: 1, seconds: 5),
            ],
          ),
          Move(knownExercises['legpress']!, sets: [heavy]),
          Move(
            const Exercise(
              'mine',
              'Жим штанги лёжа',
              '',
              '',
              Format.weight,
              '',
            ),
            sets: [heavy],
          ),
          Move(
            const Exercise(
              'bench',
              'Жим штанги лёжа',
              '',
              '',
              Format.assist,
              '',
            ),
            sets: [heavy],
          ),
        ]),
      );
      expect(_score(diary, 0).s, 0);
      expect(_single('bench', heavy).s, 400);
      expect(_single('pull', Entry(reps: 1, assisted: true)).s, 0);
      for (final id in ['pull', 'chin', 'dip']) {
        expect(_single(id, Entry(reps: 1)).s, 40);
        expect(_single(id, Entry(g: 2500, reps: 1)).s, greaterThan(40));
      }
    },
  );

  test('Две гантели, одна гантель и повторы на каждую сторону', () {
    expect(_single('dbpress', Entry(g: 25599, reps: 1)).s, 0);
    expect(_single('dbpress', Entry(g: 25600, reps: 1)).s, 40);
    for (final id in ['dbrow', 'dbLungeForward', 'split']) {
      expect(_single(id, Entry(g: 12800, reps: 1)).s, 0);
      expect(_single(id, Entry(g: 12800, reps: 1, bothSides: true)).s, 40);
    }
    expect(
      _single('atlas159', Entry(g: 25000, reps: 1, bothSides: true)).s,
      40,
    );
    expect(_single('atlas159', Entry(g: 25000, reps: 1)).s, 0);
  });

  test('Блоки сохраняют передачу каждого подхода и не округляют вес вверх', () {
    for (final (mode, grams) in [
      (Cable.handle, 30000),
      (Cable.one, 30000),
      (Cable.two, 60000),
      (Cable.four, 120000),
    ]) {
      final set = Entry(g: grams, reps: 1, cable: mode);
      expect(_single('latWide', Entry.read(set.toJson())).s, 40);
      expect(
        _single('latWide', Entry(g: grams - 1, reps: 1, cable: mode)).s,
        0,
      );
    }
    expect(_single('latWide', Entry(g: 120000, reps: 1)).s, 0);
    for (final (id, grams) in [('cross', 10000), ('atlas054', 5000)]) {
      expect(_single(id, Entry(g: grams, reps: 1, cable: Cable.two)).s, 0);
      expect(
        _single(
          id,
          Entry(g: grams, reps: 1, cable: Cable.two, bothSides: true),
        ).s,
        28,
      );
    }
  });

  test('Максимум в других упражнениях не закрывает цель в жиме', () {
    final diary = _diary()..history.add(_bench(0, 40000));
    diary.history.add(
      _session(1, [
        Move(
          knownExercises['cross']!,
          sets: [
            Entry(g: 40000, reps: 1, cable: Cable.handle, bothSides: true),
          ],
        ),
      ]),
    );
    final score = _score(diary, 1);
    expect(score.contribution('bench'), 40);
    expect(score.contribution('cross'), 280);
    expect(score.nextGoal('cross'), isNull);
    expect(score.nextGoal('bench')!.step.grams, 45000);
    expect(score.nextGoal('bench')!.delta, 10);
    diary.history.add(
      _session(2, [
        Move(knownExercises['dbpress']!, sets: [Entry(g: 185000, reps: 1)]),
      ]),
    );
    final updated = _score(diary, 2);
    expect(updated.s, 40 + 280 + 400);
    expect(updated.nextGoal('dbpress'), isNull);
    expect(updated.nextGoal('bench')!.step.grams, 45000);
    expect(updated.nextGoal('bench')!.delta, 10);
  });

  test('Пауза останавливает отсчёт и не даёт силу за пропущенные дни', () {
    final diary = _diary()
      ..history.addAll([_bench(0, 60000), _bench(2, 200000), _bench(12, 45000)])
      ..breaks[_monday + 1] = _monday + 10;
    expect(_score(diary, 65).daysLeft('bench'), isNull);
    expect(_score(diary, 66).daysLeft('bench'), 28);
    expect(_score(diary, 94).daysLeft('bench'), 0);
    expect(_score(diary, 94).s, 72);
    expect(_score(diary, 95).s, 50);
    diary.history.add(_bench(94, 60000));
    expect(_score(diary, 95).daysLeft('bench'), isNull);
    expect(_score(diary, 95).s, 72);
  });

  test('Два неудачных контроля засчитываются только в разные активные дни', () {
    final diary = _diary()
      ..history.addAll([
        _bench(0, 60000),
        _bench(1, 50000, control: true),
        _bench(1, 50000, control: true),
        _bench(2, 50000),
        _bench(3, 50000, control: true),
      ]);
    expect(_score(diary, 2).daysLeft('bench'), isNull);
    expect(_score(diary, 3).daysLeft('bench'), 28);
    expect(_score(diary, 31).s, 72);
    expect(_score(diary, 32).s, 60);
  });

  test('В одном упражнении шкалы не суммируются, сроки у каждой отдельные', () {
    final diary = _diary()
      ..history.add(
        _session(0, [
          Move(
            knownExercises['bench']!,
            sets: [Entry(g: 65000, reps: 1, legacyStrength: true)],
          ),
        ]),
      )
      ..history.add(_bench(1, 45000));
    final score = _score(diary, 1);
    expect(score.legacyFor('bench'), 100);
    expect(score.best['bench']!.points, 50);
    expect(score.s, 100);
    expect(score.nextGoal('bench')!.step.grams, 90000);
    expect(score.nextGoal('bench')!.delta, 30);
    expect(_score(diary, 84).s, 100);
    expect(_score(diary, 85).s, 50);
    expect(_score(diary, 86).s, 0);
  });

  test('Старый жим штанги не мешает зарабатывать очки за жим гантелей', () {
    final diary = _diary()
      ..history.addAll([
        _session(0, [
          Move(
            knownExercises['bench']!,
            sets: [Entry(g: 65000, reps: 1, legacyStrength: true)],
          ),
        ]),
        _session(1, [
          Move(knownExercises['dbpress']!, sets: [Entry(g: 25600, reps: 1)]),
        ]),
      ]);
    final score = _score(diary, 1);
    expect(score.contribution('bench'), 100);
    expect(score.contribution('dbpress'), 40);
    expect(score.s, 140);
    expect(_score(diary, 85).s, 40);
  });

  test('Перенос и удаление лучшей тренировки возвращают второй результат', () {
    final best = _bench(3, 90000);
    final diary = _diary()..history.addAll([_bench(1, 45000), best]);
    expect(_score(diary, 3).s, 130);
    best.changeDay(_monday + 5);
    expect(_score(diary, 3).s, 50);
    expect(_score(diary, 5).s, 130);
    diary.history.remove(best);
    expect(_score(diary, 5).s, 50);
  });

  test('Только подтверждённая смена категории открывает новую шкалу', () {
    final diary = _diary()..history.add(_bench(0, 40000));
    for (final day in [1, 4, 8]) {
      diary.body.add(Measure(_monday + day, 0, 81000));
    }
    final last = _monday + 8;
    expect(_score(diary, 8).s, 40);
    final evidence = diary.evidence(last);
    diary.periods.add(
      Period(last, last * millis, 90, 'M', evidence.map((m) => m.day).toList()),
    );
    diary.history.add(_bench(8, 40000));
    final scores = replay(diary, _groups, last);
    expect(scores.map((s) => s.s), [40, 0]);
    expect(scores.last.nextGoal('bench')!.step.grams, 45000);
    diary.history.add(_bench(9, 45000));
    expect(_score(diary, 9).s, 40);
  });

  for (final template in templates) {
    test('Четыре тренировки и первые пороги блоков · ${template.name}', () {
      final diary = _diary()..activate(template.version(), _monday);
      for (var day = 0; day < 14 && diary.history.length < 4; day++) {
        final slot = diary.slot(_monday + day);
        if (slot == null) continue;
        final moves = slot.moves.map((m) {
          final set = switch (m.ex.id) {
            'latWide' ||
            'rowV' => Entry(g: 30000, reps: m.goal, cable: Cable.handle),
            'rope' => Entry(g: 7500, reps: m.goal, cable: Cable.handle),
            _ when m.ex.kind.timed => Entry(
              g: m.ex.kind == Format.carry ? 1000 : 0,
              seconds: m.goal,
            ),
            _ => Entry(g: m.ex.kind == Format.body ? 0 : 1000, reps: m.goal),
          };
          return m.copy()..sets.addAll(List.filled(m.target, set));
        }).toList();
        diary.history.add(_session(day, moves, plan: slot.plan.id));
      }
      expect(diary.history, hasLength(4));
      final score = replay(diary, _groups, diary.history.last.day).last;
      final strength = switch (template.id) {
        'template:bodybuilding' => 40 + 28,
        'template:fitness' => 40 + 40 + 40,
        _ => 40 + 40,
      };
      expect((score.s, score.d, score.r), (strength, 46, strength + 46));
      expect(score.contribution('latWide'), 40);
      if (template.id == 'template:bodybuilding') {
        expect(score.contribution('rope'), 28);
      } else {
        expect(score.contribution('rowV'), 40);
      }
      if (template.id == 'template:fitness') {
        expect(score.contribution('pull'), 40);
      }
    });
  }
}
