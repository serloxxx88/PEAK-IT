import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

Future<void> tap(WidgetTester t, Finder target) async {
  expect(target, findsOneWidget);
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> open(WidgetTester t, String id, List<Entry> sets) async {
  final ex = knownExercises[id]!;
  final start = nowMs() - millis;
  final old = Session(
    today() - 1,
    [Move(ex, sets: sets)],
    start: start,
    end: start + 60000,
  );
  final data = Journal()
    ..lb = true
    ..history.add(old)
    ..draft = Session(today(), [Move(ex)]);
  expect(await store.change((_) {}, replace: data), isTrue);
  await t.pumpWidget(const MaterialApp(home: Workout()));
  await t.pumpAndSettle();
  await tap(t, find.text(ex.name));
}

void main() {
  final repeat = find.byKey(const ValueKey('repeat-1'));

  testWidgets('Timed warm-up repeats seconds without starting work rest', (
    t,
  ) async {
    await open(t, 'plank', [
      Entry(seconds: 17, warm: true),
      Entry(seconds: 45),
    ]);
    await tap(t, repeat);
    final set = diary.draft!.moves.single.sets.single;
    expect((set.seconds, set.reps, set.g, set.warm), (17, 0, 0, true));
    expect(diary.draft!.restEnd, isNull);
    expect(find.byKey(const ValueKey('repeat-2')), findsOneWidget);
  });

  testWidgets(
    'A numbered plate keeps its equipment and assistance after restore',
    (t) async {
      await open(t, 'atlas168', [
        Entry(
          reps: 8,
          loadVariant: 'plateNumber',
          inputWeight: '7',
          equipment: 'Стек A',
          assisted: true,
        ),
      ]);
      await tap(t, repeat);
      final set = restore(backup(diary)).draft!.work.single;
      expect((set.g, set.reps, set.assisted), (0, 8, true));
      expect(
        (set.loadVariant, set.inputWeight, set.inputLb, set.equipment),
        ('plateNumber', '7', null, 'Стек A'),
      );
    },
  );

  testWidgets(
    'Repeating a cable set in pounds keeps grams but requires fresh confirmations',
    (t) async {
      final original = Entry(
        g: 12347,
        reps: 6,
        cable: Cable.handle,
        equipment: 'Блок 2',
        effort: Effort.high,
        bothSides: true,
        control: true,
        note: 'Ранее',
        at: nowMs() - millis,
      );
      final before = original.toJson();
      await open(t, 'cross', [original]);
      await tap(t, repeat);
      final saved = restore(backup(diary));
      final set = saved.draft!.work.single;
      expect(
        (set.g, set.reps, set.cable, set.equipment),
        (12347, 6, Cable.handle, 'Блок 2'),
      );
      expect(
        (set.control, set.bothSides, set.effort, set.note),
        (false, false, null, ''),
      );
      expect(set.at, greaterThan(original.at));
      expect(set.suggestionId, isNotNull);
      expect(saved.history.single.work.single.toJson(), before);
    },
  );

  testWidgets('A failed repeat rolls back the set and rest before retry', (
    t,
  ) async {
    await open(t, 'plank', [Entry(seconds: 47)]);
    final messenger = t.binding.defaultBinaryMessenger;
    var saves = 0;
    messenger.setMockMethodCallHandler(local, (call) async {
      if (call.method == 'save' && ++saves == 1) {
        throw PlatformException(code: 'disk-full');
      }
      return null;
    });
    store.persistent = true;
    addTearDown(() {
      store.persistent = false;
      messenger.setMockMethodCallHandler(local, null);
    });
    await tap(t, repeat);
    expect(saves, 1);
    expect(diary.draft!.work, isEmpty);
    expect(diary.draft!.restEnd, isNull);
    expect(repeat, findsOneWidget);
    await t.pump(const Duration(milliseconds: 400));
    await tap(t, repeat);
    expect(saves, 2);
    expect(diary.draft!.work.single.seconds, 47);
    expect(diary.draft!.restEnd, isNotNull);
    expect(repeat, findsNothing);
  });
}
