import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/exercise_library.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/exercise_photo.dart';

void main() {
  test('Atlas order, group counts, local phases and four templates', () {
    final counts = <String, int>{};
    for (final e in catalog) {
      counts.update(e.muscle, (v) => v + 1, ifAbsent: () => 1);
      expect(e.info, isNotEmpty);
      expect(e.gear, isNotEmpty);
    }
    expect(
      counts.values,
      orderedEquals([
        18,
        9,
        13,
        5,
        21,
        28,
        21,
        8,
        18,
        4,
        3,
        2,
        1,
        12,
        10,
        8,
        8,
      ]),
    );
    expect(catalog.map((e) => e.name).toSet().length, 189);
    expect(
      catalog.where((e) => e.images.isEmpty).map((e) => e.id),
      unorderedEquals(['deadlift', 'split', 'face']),
    );
    expect(knownExercises.length, catalog.length + legacyExercises.length);
    final paths = catalog.expand((e) => e.images).toList();
    expect(paths, hasLength(196));
    expect(paths.toSet(), hasLength(196));
    expect(paths.every((path) => File(path).lengthSync() > 0), isTrue);
    expect(catalog.last.images, hasLength(3));
    expect(knownExercises['plank']!.kind, Format.time);
    expect(knownExercises['platePinch']!.kind, Format.carry);
    for (final plan in templates) {
      for (final day in plan.days.values) {
        expect(day.every((move) => catalog.contains(move.ex)), isTrue);
      }
    }
  });

  test(
    'Old IDs, controls and ELO round-trip. Pre-v2 atlas sets stay unscored',
    () {
      final d = today();
      final period = Period(d, 1, 80, 'M', [d]);
      final rules = <String, dynamic>{
        'M80': {
          for (final id in lifts.keys)
            id: [50000, 65000, 80000, 100000, 120000, 140000],
        },
      };
      final j = Journal()
        ..periods.add(period)
        ..body.add(Measure(d, 0, 80000));
      final prior = Exercise.read(knownExercises['bench']!.toJson());
      final old = Entry(g: 60000, reps: 1, control: true, at: 1).toJson()
        ..remove('eloV2')
        ..remove('strength');
      final workout = Session(
        d,
        [
          Move(prior, sets: [Entry.read(old)], original: 'goblet'),
        ],
        start: 10,
        end: 100010,
      );
      j.history.add(workout);
      j.plans.add(
        Plan('Старая программа', {
          1: [for (final e in legacyExercises) Move(e)],
        }),
      );
      j.favorites.addAll(['bench', 'deadlift', 'assisted']);
      j.custom.add(
        const Exercise('mine', 'Своя тяга', 'Спина', 'Блок', Format.weight, ''),
      );
      j.archived.add('mine');
      j.draft = Session(d, [
        Move(knownExercises['farmer']!, sets: [Entry(g: 10000, seconds: 10)]),
      ]);
      final before = restore(backup(j));
      expect(replay(before, rules, d).single.s, 40);
      expect(before.favorites, j.favorites);
      expect(before.plans.single.days[1], hasLength(legacyExercises.length));
      expect(before.archived, contains('mine'));
      expect(before.draft!.moves.single.ex.kind, Format.carry);
      before.history.single.moves.single.sets.add(
        Entry(g: 170000, reps: 1, eloV2: false),
      );
      for (final e in catalog.where((e) => e.kind == Format.weight)) {
        before.history.single.moves.add(
          Move(e, sets: [Entry(g: 180000, reps: 2, eloV2: false)]),
        );
      }
      final after = restore(backup(before));
      expect(replay(after, rules, d).single.s, 40);
      after.history.single.moves.first.sets.removeAt(0);
      expect(replay(after, rules, d).single.s, 0);
      after.history.single.moves.first.sets.add(Entry(g: 45000, reps: 12));
      expect(replay(restore(backup(after)), rules, d).single.s, 50);
      expect(jsonEncode(after), isNot(contains('assets/exercises')));
      after.favorites.add('unknown id');
      expect(() => validate(after), throwsFormatException);
    },
  );

  testWidgets('Reintroduced exercises can be selected by their original IDs', (
    t,
  ) async {
    store.data = Journal()..favorites.addAll(['face', 'split', 'deadlift']);
    final chosen = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Library(
          pick: true,
          configure: (exercise) async {
            chosen.add(exercise.id);
            return false;
          },
        ),
      ),
    );
    for (final id in ['face', 'split', 'deadlift']) {
      final name = knownExercises[id]!.name;
      await t.enterText(find.byType(TextField), name);
      await t.pumpAndSettle();
      expect(find.byType(ExercisePhoto), findsOneWidget);
      await t.tap(find.byWidgetPredicate((w) => w is Text && w.data == name));
      await t.pumpAndSettle();
      expect(chosen.last, id);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('Opening the last group brings its first row into view', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 780);
    addTearDown(t.view.reset);
    store.data = Journal();
    await t.pumpWidget(const MaterialApp(home: Library(pick: true)));
    final last = find.text('Всё тело');
    await t.dragUntilVisible(
      last,
      find.byType(ListView),
      const Offset(0, -210),
    );
    await t.ensureVisible(last);
    await t.pumpAndSettle();
    await t.tap(last);
    await t.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    expect(find.text('Взятие штанги на грудь').hitTestable(), findsOneWidget);
  });

  for (final width in [320.0, 402.0]) {
    testWidgets('Atlas expands, collapses and searches with photos at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      store.data = Journal();
      store.refresh();
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: t.view.physicalSize,
              textScaler: TextScaler.linear(width == 320 ? 1.3 : 1),
            ),
            child: const Library(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Грудь'), findsOneWidget);
      expect(find.text('18'), findsWidgets);
      expect(find.text(catalog.first.name), findsNothing);
      await t.tap(find.text('Грудь'));
      await t.pumpAndSettle();
      expect(find.text(catalog.first.name), findsOneWidget);
      final thumb = t.widget<ExercisePhoto>(find.byType(ExercisePhoto).first);
      expect(thumb.exercise.id, 'bench');
      await t.tap(find.text('Грудь'));
      await t.pumpAndSettle();
      expect(find.byType(ExercisePhoto), findsNothing);
      await t.enterText(find.byType(TextField), 'гирИ толчок грудь');
      await t.pumpAndSettle();
      expect(find.text(catalog.last.name), findsOneWidget);
      await t.tap(find.byTooltip('Описание').first);
      await t.pumpAndSettle();
      expect(find.byType(ExercisePictures), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ExercisePictures),
          matching: find.byType(Image),
        ),
        findsNWidgets(3),
      );
      await t.tap(
        find
            .descendant(
              of: find.byType(ExercisePictures),
              matching: find.byType(Image),
            )
            .last,
      );
      await t.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      final add = find.text('Добавить в избранное');
      await t.ensureVisible(add);
      await t.pumpAndSettle();
      await t.tap(add);
      await t.pumpAndSettle();
      expect(diary.favorites, contains(catalog.last.id));
      expect(t.takeException(), isNull);
    });
  }
}
