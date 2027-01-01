import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/screens/workout_entry.dart';
import 'package:peakit/ui.dart';

final bench = knownExercises['bench']!;
final fields = find.byType(TextField);
String value(WidgetTester t, int index) =>
    t.widget<TextField>(fields.at(index)).controller!.text;

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> show(
  WidgetTester t,
  Session workout, {
  List<Session> history = const [],
  Size size = const Size(360, 780),
  double scale = 1,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  store.data = Journal()
    ..history.addAll(history)
    ..draft = workout;
  store.refresh();
  await t.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const Workout(),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('004, 006 · один вход вместо завершения пустого занятия', (
    t,
  ) async {
    await show(t, Session(today(), []));
    expect(find.text('Добавить упражнение'), findsOneWidget);
    expect(find.text('Завершить тренировку'), findsNothing);
    await tap(t, find.text('Добавить упражнение'));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(diary.draft!.moves, isEmpty);
  });
  testWidgets(
    '118, 113 · ноль доступен обеим командам, пустота после очистки не сохраняется',
    (t) async {
      for (final top in [true, false]) {
        final m = Move(
          knownExercises.values.firstWhere((e) => e.kind == Format.body),
          goal: 5,
        );
        await show(t, Session(today(), [m]));
        await tap(t, find.text(m.ex.name));
        await tap(t, find.text('Добавить подход'));
        expect(value(t, 0), '0');
        expect(find.text('5 из 5'), findsOneWidget);
        await t.enterText(fields.first, '');
        await tap(t, find.byTooltip('Добавить подход'));
        expect(find.text('Введите 0 или дополнительный вес'), findsOneWidget);
        expect(find.text('5 из 5'), findsNothing);
        await t.enterText(fields.first, '0');
        await t.pumpAndSettle();
        await tap(
          t,
          top
              ? find.byTooltip('Добавить подход')
              : find.text('Добавить подход'),
        );
        expect(diary.draft!.work.single.g, 0);
        expect(diary.draft!.work.single.reps, 5);
        expect(find.byType(WorkoutEntry), findsNothing);
      }
    },
  );
  testWidgets(
    '218, 221 · выбор истории независим от добавления, разминку можно повторить явно',
    (t) async {
      final old = Session(
        today() - 1,
        [
          Move(
            bench,
            sets: [
              Entry(g: 20000, reps: 10, warm: true),
              Entry(g: 45000, reps: 8),
              Entry(g: 47500, reps: 6),
              Entry(g: 50000, reps: 4, effort: Effort.high),
            ],
          ),
        ],
        start: nowMs() - millis,
        end: nowMs() - millis + 300000,
      );
      final move = Move(bench, sets: [Entry(g: 95000, reps: 5)]);
      await show(t, Session(today(), [move]), history: [old]);
      await tap(t, find.text(bench.name));
      await tap(t, find.text('Добавить подход'));
      expect((value(t, 0), value(t, 1)), ('95', '5'));
      await t.enterText(fields.first, '96');
      await tap(t, find.text('Добавить подход'));
      expect(move.work.last.suggestionId, isNull);
      await t.pump(const Duration(milliseconds: 350));
      await tap(t, find.text('Добавить подход'));
      expect(value(t, 0), '96');
      await t.pageBack();
      await t.pumpAndSettle();
      final warm = find.byKey(const ValueKey('suggest-1'));
      await tap(t, warm);
      expect((value(t, 0), value(t, 1)), ('20', '10'));
      expect(find.text('Разминочный подход'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(warm, findsOneWidget);
      expect(find.byKey(const ValueKey('suggest-2')), findsNothing);
      expect(find.byKey(const ValueKey('suggest-3')), findsNothing);
      await tap(t, find.byKey(const ValueKey('suggest-4')));
      await tap(t, find.text('Добавить подход'));
      expect(move.work.last.effort, isNull);
      expect(move.work.last.suggestionId, isNotNull);
      expect(warm, findsOneWidget);
    },
  );

  for (final size in [const Size(320, 692), const Size(402, 874)]) {
    testWidgets(
      'Прошлые подходы в общей таблице, одно касание галочки при $size',
      (t) async {
        final press = knownExercises['dbpress']!;
        final start = nowMs() - 7 * millis;
        final prior = Session(
          today() - 7,
          [
            Move(
              press,
              sets: [
                Entry(g: 28000, reps: 8),
                Entry(g: 32000, reps: 6),
                Entry(g: 28000, reps: 5),
              ],
            ),
          ],
          start: start,
          end: start + 300000,
        );
        final current = Move(press);
        await show(
          t,
          Session(today(), [current]),
          history: [prior],
          size: size,
        );
        await tap(t, find.text(press.name));
        final previousFirst = find.byKey(const ValueKey('suggest-1'));
        expect(previousFirst, findsOneWidget);
        await tap(t, find.text('Добавить подход'));
        await t.enterText(fields.first, '28');
        await t.enterText(fields.at(1), '8');
        await tap(t, find.text('Добавить подход'));
        await t.pump(const Duration(milliseconds: 350));
        final first = find.byKey(const ValueKey('entry-1'));
        final second = find.byKey(const ValueKey('suggest-2'));
        final third = find.byKey(const ValueKey('suggest-3'));
        expect(previousFirst, findsNothing);
        expect(find.text('2*'), findsOneWidget);
        expect(find.text('3*'), findsOneWidget);
        Element table(Finder row) => t.element(
          find.ancestor(of: row, matching: find.byType(Column)).first,
        );
        expect(table(second), same(table(first)));
        expect(table(third), same(table(first)));
        expect(t.getTopLeft(second).dy, greaterThan(t.getBottomLeft(first).dy));
        expect(t.getTopLeft(third).dy, greaterThan(t.getBottomLeft(second).dy));
        expect(current.sets, hasLength(1));
        final check = find.byKey(const ValueKey('repeat-2'));
        expect(
          find.descendant(
            of: check,
            matching: find.byIcon(Icons.check_circle_outline_rounded),
          ),
          findsOneWidget,
        );
        await t.ensureVisible(check);
        await t.pumpAndSettle();
        final point = t.getCenter(check);
        expect(point.dx, greaterThan(size.width * .75));
        await t.tapAt(point);
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        await t.tapAt(point);
        await t.pumpAndSettle();
        expect(find.byType(WorkoutEntry), findsNothing);
        expect(current.sets, hasLength(2));
        expect((current.sets.last.g, current.sets.last.reps), (32000, 6));
        expect(current.sets.last.suggestionId, isNotNull);
        expect(diary.draft!.restEnd, isNotNull);
        expect(second, findsNothing);
        expect(find.byKey(const ValueKey('entry-2')), findsOneWidget);
        expect(third, findsOneWidget);
        expect(find.text('3*'), findsOneWidget);
        await t.pump(const Duration(milliseconds: 350));
        for (final number in [2, 1]) {
          final row = find.byKey(ValueKey('entry-$number'));
          await tap(
            t,
            find.descendant(
              of: row,
              matching: find.byIcon(Icons.edit_outlined),
            ),
          );
          await tap(t, find.text('Удалить подход'));
          await tap(t, find.text('Удалить'));
          expect(find.byKey(ValueKey('suggest-$number')), findsOneWidget);
        }
        expect(current.sets, isEmpty);
        expect(second, findsOneWidget);
        expect(third, findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    '171 · повтор в зоне галочки и нижней кнопки не открывает меню или новый подход',
    (t) async {
      final m = Move(
        bench,
        sets: [Entry(g: 42500, reps: 8), Entry(g: 42500, reps: 8)],
      );
      await show(t, Session(today(), [m]));
      await tap(t, find.text(bench.name));
      for (final top in [false, true]) {
        for (final ms in [40, 70, 110, 190]) {
          for (int pass = 0; pass < 3; pass++) {
            await tap(t, find.byKey(const ValueKey('entry-2')));
            final point = t.getCenter(
              top ? find.byTooltip('Сохранить') : find.text('Сохранить'),
            );
            await t.tapAt(point);
            await t.pump();
            await t.pump(Duration(milliseconds: ms));
            await t.tapAt(point);
            await t.pumpAndSettle();
            expect(m.sets.length, 2);
            expect(
              find.byType(WorkoutEntry),
              findsNothing,
              reason:
                  'top $top delay $ms pass $pass, isEditing ${t.widgetList<WorkoutEntry>(find.byType(WorkoutEntry)).map((s) => s.editing)}',
            );
            expect(find.text('Настройки упражнения'), findsNothing);
          }
        }
        await tap(t, find.text('Добавить подход'));
        final point = t.getCenter(
          top
              ? find.byTooltip('Добавить подход')
              : find.text('Добавить подход'),
        );
        await t.tapAt(point);
        await t.pump();
        await t.pump(const Duration(milliseconds: 110));
        await t.tapAt(point);
        await t.pumpAndSettle();
        expect(m.sets.length, 3);
        expect(find.byType(WorkoutEntry), findsNothing);
        expect(find.text('Настройки упражнения'), findsNothing);
        await tap(t, find.byKey(const ValueKey('entry-3')));
        await tap(t, find.text('Удалить подход'));
        await tap(t, find.text('Удалить'));
        expect(m.sets.length, 2);
      }
    },
  );
  testWidgets(
    '004, 188, 222, 223 · отмена пропуска, серый минус, возврат через разминку',
    (t) async {
      final m = Move(bench, goal: 5);
      await show(t, Session(today(), [m]));
      await tap(t, find.text('Записать подход'));
      await tap(t, find.text('Пропустить упражнение'));
      await tap(t, find.text('Отмена'));
      expect(m.finished, isFalse);
      await tap(t, find.text('Пропустить упражнение'));
      await tap(t, find.text('Пропустить'));
      expect(m.finished, isTrue);
      expect(find.text('Пропущено'), findsOneWidget);
      expect(find.text('Добавить упражнение'), findsOneWidget);
      expect(diary.draft!.restEnd, isNull);
      await tap(t, find.text(m.ex.name));
      expect(find.text('Пропущено'), findsOneWidget);
      expect(find.byIcon(Icons.remove_circle_outline), findsOneWidget);
      await tap(t, find.text('Добавить подход'));
      await t.enterText(fields.first, '20');
      await tap(t, find.byKey(const ValueKey('effort-warm')));
      await tap(t, find.text('Добавить подход'));
      expect(m.finished, isFalse);
      expect(find.text('Пропущено'), findsNothing);
      expect(find.text('Завершить упражнение'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Записать подход'), findsOneWidget);
      expect(diary.draft!.work, isEmpty);
    },
  );
  testWidgets(
    '128, 121 · сумма нагрузок берётся по записи, мост и разминка отдельно',
    (t) async {
      final w = Session(today(), [
        Move(
          bench,
          sets: [
            Entry(g: 20000, reps: 10, warm: true),
            Entry(g: 90000, reps: 10),
            Entry(g: 90000, reps: 9),
          ],
        ),
        Move(
          knownExercises['latWide']!,
          sets: [
            Entry(g: 40000, reps: 10, cable: Cable.two),
            Entry(g: 20000, reps: 10, cable: Cable.handle),
          ],
        ),
        Move(
          knownExercises['bridge']!,
          sets: [Entry(g: 30000, reps: 10, loadVariant: 'floorBar20')],
        ),
      ], logged: true);
      await show(t, w);
      expect(find.text('30 кг всего · гриф 20 кг'), findsOneWidget);
      final volume = find.text('Тоннаж тренировки');
      await t.scrollUntilVisible(
        volume,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(t, volume);
      expect(
        find.text('Сумма рабочих подходов с весом и повторами'),
        findsOneWidget,
      );
      expect(find.text('1710 кг'), findsOneWidget);
      expect(find.text('600 кг'), findsOneWidget);
      expect(find.text('2310 кг'), findsWidgets);
      expect(find.text('300 кг'), findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, find.text(knownExercises['latWide']!.name));
      expect(find.text('Плиты 2:1 · 40 кг × 10'), findsOneWidget);
      expect(find.text('Рукоять · 20 кг × 10'), findsOneWidget);
    },
  );
  testWidgets('224 · 6, 7 и 11 подходов, замены учитываются один раз', (
    t,
  ) async {
    final day = today(),
        plan = Plan('Тест', {
          date(today()).weekday: [Move(bench, target: 11, goal: 5)],
        });
    for (final done in [6, 7, 11]) {
      final replaced = Move(
        knownExercises['dbpress']!,
        original: bench.id,
        sets: [
          Entry(g: 20000, reps: 8, warm: true),
          for (int i = 0; i < done; i++) Entry(g: 30000, reps: 6),
        ],
      );
      final w = Session(
        day,
        [
          replaced,
          Move(knownExercises['latWide']!, sets: [Entry(g: 50000, reps: 9)]),
        ],
        plan: plan.id,
        logged: true,
      );
      store.data = Journal()
        ..activate(plan, day)
        ..draft = w;
      store.refresh();
      await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const Workout()));
      expect(find.text('По плану · $done из 11'), findsOneWidget);
      expect(
        find.text(
          done == 6
              ? 'Для зачёта нужно 7 подходов'
              : done == 7
              ? 'Порог зачёта достигнут'
              : 'Выполнено полностью',
        ),
        findsOneWidget,
      );
      await tap(t, find.text('Сохранить запись'));
      expect(
        find.text(
          'После сохранения план ${done == 6 ? 'останется незачтённым' : 'будет зачтён'}.',
        ),
        findsOneWidget,
      );
    }
  });
  for (final size in [
    const Size(320, 568),
    const Size(360, 780),
    const Size(402, 874),
  ]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('014, 119, 125 · B2 → B3 → B4 $size × $scale', (t) async {
        final m = Move(
          knownExercises['bridge']!,
          original: 'bench',
          target: 3,
          goal: 10,
          sets: [
            Entry(reps: 4, effort: Effort.maximum),
            Entry(g: 42500, reps: 8, effort: Effort.high),
          ],
        );
        await show(t, Session(today(), [m]), size: size, scale: scale);
        await t.scrollUntilVisible(
          find.textContaining('Замена'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(find.textContaining('Замена'), findsWidgets);
        expect(find.textContaining('42,5\u00a0кг'), findsOneWidget);
        final name = find.text(m.ex.name);
        await t.ensureVisible(name);
        await t.pumpAndSettle();
        if (name.hitTestable().evaluate().isEmpty) {
          await t.drag(
            find.byType(CustomScrollView).first,
            const Offset(0, -140),
          );
          await t.pumpAndSettle();
        }
        await t.tap(name);
        await t.pumpAndSettle();
        final first = find.byKey(const ValueKey('entry-1'));
        for (int i = 0; i < 18 && first.hitTestable().evaluate().isEmpty; i++) {
          await t.dragFrom(const Offset(155, 132), const Offset(0, -82));
          await t.pumpAndSettle();
        }
        expect(find.byKey(const ValueKey('entry-1')), findsOneWidget);
        await tap(t, find.text('Добавить подход'));
        expect(value(t, 0), '42,5');
        await t.enterText(fields.first, '30');
        await t.pumpAndSettle();
        expect(find.text('Дополнительный вес × повторы'), findsOneWidget);
        expect(find.text('300 кг'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets(
    '170, 219, 218 · дата сравнения, редактирование строки и быстрый повтор',
    (t) async {
      final day = today();
      final start = nowMs();
      Session previous(int days, int g) => Session(
        day - days,
        [
          Move(
            bench,
            sets: [
              Entry(g: 45000, reps: 8),
              if (days == 7) Entry(g: 65000, reps: 6),
              Entry(g: g, reps: 5),
            ],
          ),
        ],
        start: start - days * millis,
        end: start - days * millis + 300000,
      );
      final m = Move(bench, goal: 8, sets: [Entry(g: 95000, reps: 5)]);
      await show(
        t,
        Session(day, [m]),
        history: [previous(14, 60000), previous(7, 70000)],
      );
      await tap(t, find.text(m.ex.name));
      expect(find.text('Повторить из истории'), findsNothing);
      await tap(t, find.text(stamp(day - 7)));
      await tap(t, find.textContaining(stamp(day - 14)).first);
      expect(
        find.bySemanticsLabel('Повторить 60 килограммов, 5 раз'),
        findsOneWidget,
      );
      await tap(t, find.byKey(const ValueKey('suggest-2')));
      expect((value(t, 0), value(t, 1)), ('60', '5'));
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, find.text('Добавить подход'));
      expect((value(t, 0), value(t, 1)), ('95', '8'));
      await t.pageBack();
      await t.pumpAndSettle();
      expect(m.sets.length, 1);
      await tap(t, find.byKey(const ValueKey('repeat-2')));
      expect(m.sets.length, 2);
      expect((m.sets.last.g, m.sets.last.reps), (60000, 5));
      expect(diary.draft!.restEnd, isNotNull);
      expect(find.byType(WorkoutEntry), findsNothing);
      expect(find.byKey(const ValueKey('suggest-2')), findsNothing);
      await tap(t, find.text(stamp(day - 14)));
      await tap(t, find.textContaining(stamp(day - 7)).first);
      await t.ensureVisible(find.byKey(const ValueKey('suggest-3')));
      await t.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Повторить 70 килограммов, 5 раз'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    '026 · заметка занятия не заменяет комментарий упражнения и подхода',
    (t) async {
      final move = Move(
        bench,
        note: 'Темп',
        sets: [Entry(g: 50000, reps: 8, note: 'Пауза')],
      );
      final w = Session(today(), [move]);
      await show(t, w);
      Future<void> openNote() async {
        await tap(t, find.byTooltip('Действия с тренировкой'));
        await tap(t, find.text('Заметка о тренировке'));
        expect(find.text('Заметка о тренировке'), findsOneWidget);
      }

      await openNote();
      await t.enterText(fields, 'Утро');
      await tap(t, find.text('Сохранить'));
      expect(w.note, 'Утро');
      await openNote();
      await t.enterText(fields, 'Вечер');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        (w.note, move.note, move.sets.first.note),
        ('Утро', 'Темп', 'Пауза'),
      );
    },
  );
}
