import 'dart:async';
import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/workout_entry.dart';
import 'package:peakit/screens/workout_options.dart';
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
    'Warm-ups do not advance targets and extra sets keep the last goal',
    (t) async {
      final move = Move(
        bar,
        target: 3,
        goal: 8,
        settings: const SetPlan(step: 1),
        sets: [
          Entry(g: 20000, reps: 12, warm: true),
          Entry(g: 40000, reps: 8),
          Entry(g: 40000, reps: 9),
        ],
      );
      WorkoutEntry screen([Entry? row]) => WorkoutEntry(
        move: move,
        editing: row != null,
        initial: row,
        onSave: (_) async => true,
      );
      await open(t, screen());
      expect(find.textContaining('Подход 3 из 3  ·  Цель 10'), findsOneWidget);
      move.sets.add(Entry(g: 40000, reps: 6));
      await open(t, screen());
      expect(find.textContaining('Подход 4 из 3'), findsNothing);
      expect(find.textContaining('Цель 10'), findsOneWidget);
      expect(t.widget<TextField>(fields.at(1)).controller!.text, '10');
      await open(t, screen(move.sets[2]));
      expect(find.textContaining('Подход 2 из 3  ·  Цель 9'), findsOneWidget);
    },
  );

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
      expect(find.textContaining('Укажите вес').hitTestable(), findsOneWidget);
      await t.enterText(fields.first, '65');
      await tap(t, find.text(add));
      expect(
        find.textContaining('Укажите число повторений').hitTestable(),
        findsOneWidget,
      );
      expect(t.widget<TextField>(fields.first).controller!.text, '65');
    },
  );

  testWidgets('Repeating a legacy control set starts a fresh ELO 2.0 set', (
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
    final control = find.widgetWithText(CheckboxListTile, 'Контрольный подход');
    expect(t.widget<CheckboxListTile>(control).value, isFalse);
    await tap(t, find.text(add));
    expect(saved!.legacyStrength, isFalse);
    expect(saved!.eloV2, isTrue);
    expect(saved!.control, isFalse);
    expect(saved!.g, 75000);
  });

  testWidgets(
    'Block settings stay with each set and survive editing on a narrow phone',
    (t) async {
      final move = Move(knownExercises['latWide']!, goal: 15);
      final entry = WorkoutEntry(
        move: move,
        editing: false,
        onSave: (a) async {
          move.sets.add(a);
          return true;
        },
      );
      await open(t, entry, compact: true);
      await t.enterText(fields.first, '60');
      expect(find.textContaining('Запишем в дневник'), findsOneWidget);
      expect(find.text('Контрольный подход'), findsNothing);
      await tap(t, find.text(add));
      expect(move.sets.single.cable, Cable.unknown);

      await open(t, entry, compact: true);
      await tap(t, find.text('Плиты 2:1'));
      expect(find.text('На рукояти · 30 кг'), findsOneWidget);
      await tap(t, find.text('Контрольный подход'));
      await tap(t, find.text('Техника и инвентарь'));
      await t.ensureVisible(fields.last);
      await t.enterText(fields.last, 'Верхний блок B');
      await tap(t, find.text(add));
      expect(move.sets.first.cable, Cable.unknown);
      final last = move.sets.last;
      expect(last.cable, Cable.two);
      expect(last.equipment, 'Верхний блок B');
      expect((last.g, last.reps, last.control), (60000, 15, true));

      Entry? edited;
      await open(
        t,
        WorkoutEntry(
          move: move,
          initial: last,
          editing: true,
          onSave: (a) async {
            edited = a;
            return true;
          },
        ),
      );
      expect(find.text('На рукояти · 30 кг'), findsOneWidget);
      await tap(t, find.text('Плиты 4:1'));
      expect(find.text('На рукояти · 15 кг'), findsOneWidget);
      await tap(t, find.text('Не знаю'));
      await tap(t, find.text('Сохранить'));
      expect(edited!.control, isFalse);
      expect(edited!.equipment, last.equipment);
      expect(edited!.g, last.g);
      expect(last.cable, Cable.two);
    },
  );

  testWidgets('A suggested weight and its pulley use the same working set', (
    t,
  ) async {
    final move = Move(
      knownExercises['latWide']!,
      sets: [
        Entry(g: 60000, reps: 12, cable: Cable.two, equipment: 'Блок A'),
        Entry(
          g: 40000,
          reps: 3,
          cable: Cable.four,
          equipment: 'Блок B',
          warm: true,
        ),
        Entry(g: 80000, reps: 2, cable: Cable.one, assisted: true),
      ],
    );
    Entry? saved;
    await open(
      t,
      WorkoutEntry(
        move: move,
        editing: false,
        onSave: (a) async {
          saved = a;
          return true;
        },
      ),
    );
    expect(find.text('На рукояти · 30 кг'), findsOneWidget);
    await tap(t, find.text(add));
    expect(
      (saved!.g, saved!.reps, saved!.cable, saved!.equipment),
      (60000, 12, Cable.two, 'Блок A'),
    );
  });

  testWidgets(
    'One-sided suggestions require fresh confirmation and preserve the original load',
    (t) async {
      final previous = Entry(
        g: 10000,
        reps: 2,
        bothSides: true,
        cable: Cable.handle,
        control: true,
      );
      Entry? saved;
      await open(
        t,
        WorkoutEntry(
          move: Move(knownExercises['cross']!),
          initial: previous,
          editing: false,
          onSave: (a) async {
            saved = a;
            return true;
          },
        ),
      );
      expect(
        find.textContaining('меньший вес на одну сторону'),
        findsOneWidget,
      );
      expect(find.textContaining('более слабой стороны'), findsOneWidget);
      expect(find.text('Контрольный подход'), findsNothing);
      await tap(t, find.text('Выполнено с обеих сторон'));
      await tap(t, find.text('Контрольный подход'));
      await tap(t, find.text(add));
      expect(saved!.bothSides && saved!.control, isTrue);
      expect(saved!.cable, Cable.handle);
      expect(saved!.g, 10000);
    },
  );

  testWidgets('A pair is entered as one total and displayed per dumbbell', (
    t,
  ) async {
    Entry? saved;
    await open(
      t,
      WorkoutEntry(
        move: Move(knownExercises['dbpress']!, goal: 1),
        editing: false,
        onSave: (a) async {
          saved = a;
          return true;
        },
      ),
    );
    expect(find.textContaining('суммарный вес'), findsOneWidget);
    await t.enterText(fields.first, '25,599');
    await t.pumpAndSettle();
    expect(find.text('Вес пары · по 12,7995 кг на гантель'), findsOneWidget);
    await tap(t, find.text(add));
    expect(saved!.g, 25599);
  });

  test(
    'Rating metadata is optional on import, never merges unlike sets and survives backup and CSV',
    () {
      final old = Entry.read(
        Entry(g: 12000, reps: 1).toJson()..remove('eloV2'),
      );
      expect(old.eloV2, isFalse);
      expect(old.cable, Cable.unknown);
      final move = Move(
        knownExercises['cross']!,
        sets: [
          old,
          Entry(g: 12000, reps: 1),
          Entry(g: 12000, reps: 1, cable: Cable.two),
          Entry(g: 12000, reps: 1, cable: Cable.two, bothSides: true),
          Entry(
            g: 12000,
            reps: 1,
            cable: Cable.two,
            bothSides: true,
            equipment: '=test',
          ),
        ],
      );
      final j = Journal()
        ..history.add(Session(today(), [move], start: 5, end: 10005));
      expect(setRanges(move.sets), hasLength(5));
      final restored = restore(backup(j));
      expect(jsonEncode(restored), jsonEncode(j));
      final sets = ZipDecoder().decodeBytes(exportCsv(j)).findFile('sets.csv')!;
      final csv = utf8.decode(sets.content).split('\r\n');
      expect(csv.first.split(';').length, 22);
      expect(csv.last.split(';').skip(14), [
        '"Плиты 2:1"',
        '"true"',
        '"\'=test"',
        '"true"',
        '""',
        '""',
        '""',
        '""',
      ]);
      for (final invalid in [
        Entry(g: 30000, reps: 1, control: true, bothSides: true),
        Entry(g: 30000, reps: 1, control: true, cable: Cable.one),
      ]) {
        move.sets[0] = invalid;
        expect(() => validate(j), throwsFormatException);
      }
    },
  );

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
      expect(find.text('≈ 48,6 кг'), findsNothing);
      expect(
        t
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'С помощью или неполный'),
            )
            .value,
        isTrue,
      );
      await tap(t, find.text('С помощью или неполный'));
      expect(find.text('≈ 48,6 кг'), findsOneWidget);
      expect(find.text('6 из 5'), findsOneWidget);
      await tap(t, find.byTooltip('Увеличить · Повторения'));
      await tap(t, find.byTooltip('Уменьшить · Вес'));
      await t.enterText(fields.at(2), 'Сегодня');
      await tap(t, find.text(add));
      expect(find.byType(WorkoutEntry), findsOneWidget);
      expect(find.text('Сегодня'), findsOneWidget);
      await tap(t, find.byTooltip(add));
      expect(find.byType(WorkoutEntry), findsNothing);
      final result = attempts.last;
      expect((result.g, result.reps, result.effort), (39500, 7, null));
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
      expect(find.text('7 из 6'), findsOneWidget);
      expect(find.textContaining('прежние правила рейтинга'), findsOneWidget);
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

  testWidgets('Effort scale announces, colors and clears a single level', (
    t,
  ) async {
    Entry? saved;
    await open(
      t,
      WorkoutEntry(
        move: Move(bar),
        initial: Entry(g: 40000, reps: 6, assisted: true),
        editing: false,
        onSave: (entry) async {
          saved = entry;
          return true;
        },
      ),
    );
    final warm = find.byKey(const ValueKey('effort-warm'));
    expect(find.text('Не выбрано'), findsOneWidget);
    await tap(t, warm);
    expect(
      t.getSemantics(warm),
      isSemantics(label: 'Разминка', isSelected: true),
    );
    for (final level in Effort.values) {
      final button = find.byKey(ValueKey('effort-${level.name}'));
      await tap(t, button);
      expect(t.getSemantics(warm), isSemantics(isSelected: false));
      expect(
        t.getSemantics(button),
        isSemantics(
          label: level.title,
          isSelected: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      final color = effortColor(level);
      expect(
        t.widget<Text>(find.text(level.title)).style!.color,
        level == Effort.maximum ? const Color(0xFFFF6767) : color,
      );
      final lit = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == color,
      );
      expect(
        find.descendant(of: button, matching: lit),
        findsNWidgets(level.index + 1),
      );
    }
    await tap(t, find.byKey(const ValueKey('effort-maximum')));
    expect(find.text('Не выбрано'), findsOneWidget);
    await tap(t, find.text(add));
    expect(saved!.effort, isNull);
    expect(saved!.warm, isFalse);
    expect(saved!.assisted, isTrue);
  });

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
      await tap(t, find.byKey(const ValueKey('effort-medium')));
      await tap(t, find.byKey(const ValueKey('effort-warm')));
      expect(find.text('Разминка не участвует в контроле'), findsOneWidget);
      expect(
        t
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'Контрольный подход'),
            )
            .onChanged,
        isNull,
      );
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

  testWidgets(
    '010, 013, 113 · допустимые границы, точный вес, сопоставимый максимум',
    (t) async {
      Entry? saved;
      await open(
        t,
        WorkoutEntry(
          move: Move(bar, goal: 8),
          editing: false,
          onSave: (a) async {
            saved = a;
            return true;
          },
        ),
      );
      expect(find.text('8 из 8'), findsNothing);
      await t.enterText(fields.first, '0');
      await tap(t, find.byTooltip(add));
      expect(find.text('Вес должен быть больше 0'), findsOneWidget);
      await t.enterText(fields.first, '42,5');
      await t.pumpAndSettle();
      expect(find.text('≈ 53,8 кг'), findsOneWidget);
      expect(find.text('8 из 8'), findsOneWidget);
      await tap(t, find.text('Вес, кг'));
      await tap(t, find.text('Фунты'));
      expect(find.text('≈ 118,7 фунт.'), findsOneWidget);
      await tap(t, find.text('Вес, фунт.'));
      await tap(t, find.text('Килограммы'));
      expect(find.text('42,5'), findsOneWidget);
      await t.enterText(fields.first, '2001');
      await tap(t, find.text(add));
      expect(find.textContaining('Максимальный вес'), findsOneWidget);
      expect(find.text('8 из 8'), findsNothing);
      await t.enterText(fields.first, '2000');
      await t.enterText(fields.at(1), '2,5');
      await tap(t, find.text(add));
      expect(find.text('Укажите целое число повторений'), findsOneWidget);
      await t.enterText(fields.at(1), '10001');
      await tap(t, find.text(add));
      expect(find.text('Максимум 10 000 повторений'), findsOneWidget);
      await t.enterText(fields.at(1), '10000');
      await t.pumpAndSettle();
      expect(find.text('Максимум 10 000 повторений'), findsNothing);
      await tap(t, find.text(add));
      expect((saved!.g, saved!.reps), (2000000, 10000));
    },
  );
  testWidgets(
    '124, 126 · время следует за секундами, некорректное значение не повторяется',
    (t) async {
      for (final format in [Format.time, Format.carry]) {
        final move = Move(
          knownExercises.values.firstWhere((e) => e.kind == format),
        );
        await open(
          t,
          WorkoutEntry(
            move: move,
            editing: false,
            onSave: (a) async {
              expect(a.seconds, 86400);
              return true;
            },
          ),
          compact: true,
        );
        if (format == Format.carry) await t.enterText(fields.first, '60');
        final seconds = fields.at(format == Format.time ? 0 : 1);
        await tap(t, find.text(add));
        expect(find.text('Укажите время в секундах'), findsOneWidget);
        await t.enterText(seconds, '75');
        await t.pumpAndSettle();
        expect(find.text('01:15'), findsOneWidget);
        expect(
          t.getTopLeft(find.text('Усилие')).dy,
          greaterThan(t.getBottomLeft(find.text('01:15')).dy),
        );
        await t.enterText(seconds, '3605');
        await t.pumpAndSettle();
        expect(find.text('1:00:05'), findsOneWidget);
        await t.enterText(seconds, '86401');
        await tap(t, find.text(add));
        expect(find.text('Максимум 86 400 секунд'), findsOneWidget);
        expect(find.text('Время'), findsNothing);
        await t.enterText(seconds, '86400');
        await tap(t, find.text(add));
        expect(find.byType(WorkoutEntry), findsNothing);
      }
    },
  );
  testWidgets(
    '021, 022, 112 · контроль сравнивает только подходящий инвентарь, помощь снимает отметку',
    (t) async {
      final d = today();
      final prior = Entry(g: 60000, reps: 5, control: true, equipment: 'А');
      final other = Entry(g: 65000, reps: 6, control: true, equipment: 'Б');
      final old = Session(
        d - 2,
        [
          Move(bar, sets: [prior]),
        ],
        start: 10,
        end: 100,
      );
      diary.history.addAll([
        old,
        Session(
          d - 1,
          [
            Move(bar, sets: [other]),
          ],
          start: 110,
          end: 210,
        ),
      ]);
      final input = Move(bar, sets: [Entry(g: 70000, reps: 5)]);
      await open(
        t,
        WorkoutEntry(move: input, editing: false, onSave: (_) async => true),
        compact: true,
      );
      await tap(t, find.text('Контрольный подход'));
      expect(find.text('С этим подходом сравним следующий'), findsOneWidget);
      await tap(t, find.text('Техника и инвентарь'));
      expect(t.testTextInput.isVisible, isFalse);
      expect(
        t.getBottomLeft(fields.last).dy,
        lessThan(t.getTopLeft(find.text(add)).dy),
      );
      await t.enterText(fields.last, 'А');
      await t.pumpAndSettle();
      expect(find.textContaining('60 кг × 5'), findsOneWidget);
      await tap(t, find.text('С помощью или неполный'));
      expect(find.text('С помощью контроль недоступен'), findsOneWidget);
      await tap(t, find.text('С помощью или неполный'));
      final tile = t.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, 'Контрольный подход'),
      );
      expect(tile.value, isFalse);
      expect(tile.onChanged, isNotNull);
      expect(t.widget<TextField>(fields.last).controller!.text, 'А');
      await open(
        t,
        WorkoutEntry(
          move: old.moves.single,
          session: old,
          editing: true,
          initial: prior,
          onSave: (_) async => true,
        ),
      );
      expect(find.text('С этим подходом сравним следующий'), findsOneWidget);
    },
  );
}
