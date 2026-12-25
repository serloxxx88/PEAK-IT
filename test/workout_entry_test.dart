import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/workout_entry.dart';
import 'package:peakit/ui.dart';

void main() {
  const add = 'Добавить подход';
  final fields = find.byType(TextField);
  final bar = catalog.firstWhere((e) => e.id == 'bench');

  Future<void> open(
    WidgetTester t,
    WorkoutEntry screen, {
    bool compact = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = compact
        ? const Size(320, 640)
        : const Size(390, 1350);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => push(c, screen),
              child: const Text('Ввести'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Ввести'));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  setUp(() => store.data = Journal());
  testWidgets(
    'Invalid load and reps scroll into view above the submit button',
    (t) async {
      await open(
        t,
        WorkoutEntry(
          move: Move(bar),
          editing: false,
          onSave: (_) async => fail('invalid set saved'),
        ),
        compact: true,
      );
      await t.ensureVisible(fields.last);
      await t.pumpAndSettle();
      await tap(t, find.text(add));
      expect(
        find.textContaining('Проверьте вес').hitTestable(),
        findsOneWidget,
      );
      await t.enterText(fields.first, '65');
      await tap(t, find.text(add));
      expect(
        find.textContaining('Введите от 1 до 10 000').hitTestable(),
        findsOneWidget,
      );
      expect(t.widget<TextField>(fields.first).controller!.text, '65');
    },
  );

  testWidgets('Repeating an old control set records a new unrated set', (
    t,
  ) async {
    Entry? saved;
    await open(
      t,
      WorkoutEntry(
        move: Move(bar),
        initial: Entry(g: 75000, reps: 6, legacyStrength: true, control: true),
        editing: false,
        onSave: (entry) async {
          saved = entry;
          return true;
        },
      ),
    );
    expect(find.text('Контрольный подход'), findsNothing);
    await tap(t, find.text(add));
    expect(saved!.legacyStrength, isFalse);
    expect(saved!.control, isFalse);
    expect(saved!.g, 75000);
  });

  testWidgets(
    'Suggestions keep assisted status without copying notes. Save failure keeps fields',
    (t) async {
      final old = Entry(
        g: 40500,
        reps: 6,
        effort: Effort.high,
        assisted: true,
        note: 'Ранее',
        at: 4,
      );
      final move = Move(bar, target: 3, goal: 5);
      final attempts = <Entry>[];
      await open(
        t,
        WorkoutEntry(
          move: move,
          initial: old,
          editing: false,
          onSave: (entry) async {
            attempts.add(entry);
            return attempts.length == 2;
          },
        ),
      );
      expect(t.widget<TextField>(fields.at(0)).controller!.text, '40,5');
      expect(t.widget<TextField>(fields.at(1)).controller!.text, '6');
      expect(t.widget<TextField>(fields.at(2)).controller!.text, isEmpty);
      expect(find.text('243 кг'), findsOneWidget);
      expect(find.text('48,6 кг'), findsNothing);
      expect(
        t
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'С помощью или неполный'),
            )
            .value,
        isTrue,
      );
      await tap(t, find.text('С помощью или неполный'));
      expect(find.text('48,6 кг'), findsOneWidget);
      expect(find.text('6 / 5'), findsOneWidget);
      await tap(t, find.byTooltip('Увеличить · Повторения'));
      await tap(t, find.byTooltip('Уменьшить · Вес'));
      await t.enterText(fields.at(2), 'Сегодня');
      await tap(t, find.text(add));
      expect(find.byType(WorkoutEntry), findsOneWidget);
      expect(find.text('Сегодня'), findsOneWidget);
      await tap(t, find.byTooltip(add));
      expect(find.byType(WorkoutEntry), findsNothing);
      final result = attempts.last;
      expect((result.g, result.reps, result.effort), (39500, 7, Effort.high));
      expect(result.at, isNot(4));
      expect(result.assisted || result.control || result.warm, isFalse);
      expect(result.note, 'Сегодня');
      expect(move.sets, isEmpty);
    },
  );

  testWidgets(
    'Editing keeps original timestamp, control and load across units',
    (t) async {
      final old = Entry(
        g: 70550,
        reps: 7,
        at: 2,
        control: true,
        legacyStrength: true,
        effort: Effort.low,
      );
      final move = Move(
        bar,
        target: 3,
        goal: 6,
        settings: const SetPlan(step: 1),
        sets: [
          Entry(g: 30000, reps: 4, warm: true),
          old,
          Entry(g: 50000, reps: 7),
        ],
      );
      Entry? saved;
      await open(
        t,
        WorkoutEntry(
          move: move,
          initial: old,
          editing: true,
          onSave: (entry) async {
            saved = entry;
            return true;
          },
        ),
      );
      expect(find.text('7 / 6'), findsOneWidget);
      await tap(t, find.text('Вес, кг'));
      await tap(t, find.text('Фунты'));
      expect(find.text('Вес, фунт.'), findsOneWidget);
      await tap(t, find.text('Сохранить'));
      expect(saved!.toJson(), old.toJson());
      expect(diary.lb, isFalse);
    },
  );

  testWidgets(
    'All exercise formats validate the amount and use the correct unit',
    (t) async {
      for (final format in Format.values) {
        final move = Move(
          knownExercises.values.firstWhere((e) => e.kind == format),
          target: 2,
          goal: 9,
          settings: const SetPlan(step: 1),
          sets: [Entry(g: 4000, reps: 8, warm: true)],
        );
        Entry? saved;
        await open(
          t,
          WorkoutEntry(
            move: move,
            editing: false,
            onSave: (entry) async {
              saved = entry;
              return true;
            },
          ),
          compact: true,
        );
        final count = fields.at(format == Format.time ? 0 : 1);
        expect(t.widget<TextField>(count).controller!.text, '9');
        if (format != Format.body && format != Format.time) {
          await tap(t, find.text(add));
          expect(saved, isNull);
          await t.enterText(fields.first, '15,25');
        }
        await t.enterText(count, '0');
        await tap(t, find.text(add));
        expect(saved, isNull);
        await t.enterText(count, '7');
        await tap(t, find.text(add));
        expect(saved!.valid(format), isTrue);
        expect(saved!.seconds, format.timed ? 7 : 0);
        expect(saved!.reps, format.timed ? 0 : 7);
        expect(
          saved!.g,
          format == Format.body || format == Format.time ? 0 : 15250,
        );
      }
    },
  );

  testWidgets(
    'Warm-up clears effort and control. Pending writes cannot be repeated',
    (t) async {
      final result = Completer<bool>();
      final saves = <Entry>[];
      await open(
        t,
        WorkoutEntry(
          move: Move(bar),
          initial: Entry(
            g: 30000,
            reps: 4,
            control: true,
            legacyStrength: true,
          ),
          editing: true,
          onSave: (entry) {
            saves.add(entry);
            return result.future;
          },
        ),
      );
      await tap(t, find.text(Effort.medium.title));
      await tap(t, find.text('Разминка'));
      expect(find.text('Контрольный подход'), findsNothing);
      await t.tap(find.text('Сохранить'));
      await t.tap(find.text('Сохранить'));
      await t.pump();
      expect(saves.single.warm, isTrue);
      expect(saves.single.control, isFalse);
      expect(saves.single.effort, isNull);
      result.complete(true);
      await t.pumpAndSettle();
      expect(find.byType(WorkoutEntry), findsNothing);
    },
  );

  testWidgets('Delete needs confirmation and a successful callback', (t) async {
    var count = 0;
    await open(
      t,
      WorkoutEntry(
        move: Move(bar),
        initial: Entry(g: 30000, reps: 4),
        editing: true,
        onSave: (_) async => false,
        onDelete: () async => ++count == 2,
      ),
    );
    await tap(t, find.text('Удалить подход'));
    await tap(t, find.text('Отмена'));
    expect(count, 0);
    await tap(t, find.text('Удалить подход'));
    await tap(t, find.text('Удалить'));
    expect(find.byType(WorkoutEntry), findsOneWidget);
    await tap(t, find.text('Удалить подход'));
    await tap(t, find.text('Удалить'));
    expect(count, 2);
    expect(find.byType(WorkoutEntry), findsNothing);
  });
}
