import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/split.dart';

SplitLoad _load(Map<String, int> counts) => SplitLoad([
  Session(
    1,
    [
      for (final MapEntry(key: id, value: count) in counts.entries)
        Move(
          knownExercises[id] ??
              Exercise(id, 'Жим', 'Грудь', '', Format.weight, ''),
          sets: List.filled(count, Entry(g: 10000, reps: 1)),
        ),
    ],
    end: 1000,
    start: 0,
  ),
]);

void main() {
  test('Все ID каталога и старых записей учтены ровно один раз', () {
    final ids = [...catalog, ...legacyExercises].map((e) => e.id);
    expect(ids, hasLength(204));
    expect(ids, unorderedEquals(knownExercises.keys));
    expect(splitExerciseIds, unorderedEquals(ids));
    final groups = <String>{};
    var mixed = 0;
    for (final id in ids) {
      final load = _load({id: 1});
      final same = load.compare(load);
      expect((same.common, same.possible, same.total), (2, 2, 2), reason: id);
      groups.addAll(same.groups);
      if (same.groups.length == 2) mixed++;
    }
    expect(groups, hasLength(15));
    expect(mixed, 8);
  });

  test('Смешанное движение даёт по половине каждой из двух групп', () {
    for (final (names, left, right) in [
      (['clean', 'kbClean'], 'legcurl', 'shrug'),
      (['pushPress', 'kbJerk', 'doubleJerk'], 'squat', 'shoulder'),
      (['kbSnatch', 'doubleSnatch', 'kbCleanJerk'], 'rdl', 'ohp'),
    ]) {
      for (final id in names) {
        final mixed = _load({id: 3});
        for (final other in [left, right]) {
          final result = mixed.compare(_load({other: 3}));
          expect(
            (result.common, result.possible, result.total),
            (3, 3, 6),
            reason: id,
          );
          expect(result.groups, hasLength(1));
        }
      }
    }
  });

  test('Совпадение считается от меньшего занятия с учётом всех его групп', () {
    final upper = _load({'bench': 6, 'barrow': 4, 'crunch': 2});
    final lower = _load({'legpress': 6, 'rdl': 4, 'plank': 2});
    final overlap = upper.compare(lower);
    expect((overlap.common, overlap.total), (4, 24));
    expect(overlap.groups, ['пресс и косые мышцы живота']);
    final small = _load({'dbpress': 3}).compare(upper);
    expect((small.common, small.total), (6, 6));
    expect(small.groups, ['грудь']);
    for (final (a, b) in [('legpress', 'hack'), ('legcurl', 'atlas168')]) {
      expect(_load({a: 4}).compare(_load({b: 4})).common, 8);
    }
    final half = _load({
      'bench': 4,
      'barrow': 4,
    }).compare(_load({'chest': 4, 'bridge': 4}));
    expect((half.common, half.total), (8, 16));
  });

  test(
    'Неизвестный ID не повторяет группу по названию и ограничен меньшим объёмом',
    () {
      final chest = _load({'bench': 3});
      for (final n in [1, 2, 3]) {
        final mixed = _load({'barrow': 3 - n, 'custom': n});
        for (final result in [mixed.compare(chest), chest.compare(mixed)]) {
          expect((result.common, result.possible, result.total), (0, n * 2, 6));
          expect(result.groups, isEmpty);
        }
      }
      final unknown = _load({
        'custom': 1,
        'dbpress': 2,
      }).compare(_load({'x': 3, 'bench': 2}));
      expect((unknown.common, unknown.possible, unknown.total), (4, 6, 6));
      final none = _load({}).compare(chest);
      expect((none.common, none.possible, none.total), (0, 0, 0));
    },
  );

  test(
    'Фактические подходы из всех сессий без разминки, подмены текста и удвоения сторон',
    () {
      final load = SplitLoad([
        Session(
          1,
          [
            Move(
              const Exercise('split', 'Жим', 'Грудь', '', Format.weight, ''),
              original: 'bench',
              sets: [
                Entry(g: 20000, reps: 1, warm: true),
                Entry(g: 40000, reps: 12, bothSides: true),
              ],
            ),
            Move(knownExercises['plank']!, sets: [Entry(seconds: 20)]),
          ],
          start: 10,
          end: 30100,
        ),
        Session(
          1,
          [
            Move(
              knownExercises['pressup']!,
              sets: [Entry(reps: 3, assisted: true)],
            ),
          ],
          start: 50000,
          end: 61000,
        ),
      ]);
      final expected = _load({'legpress': 1, 'knees': 1, 'dbpress': 1});
      expect(load.sets, 3);
      expect(load.compare(expected).common, 6);
    },
  );
}
