import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/screens/workout_options.dart';
import 'package:peakit/ui.dart';

void main() {
  final timed = catalog.firstWhere((e) => e.kind == Format.time);

  Future<void> open(
    WidgetTester t,
    Move move,
    Future<bool> Function(Move) save, {
    double width = 402,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, width * 2.15);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  push<bool>(context, WorkoutOptions(move: move, onSave: save)),
              child: const Text('Настроить'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Настроить'));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  final save = find.text('Сохранить изменения');
  setUp(() {
    store.data = Journal();
    store.refresh();
  });

  testWidgets(
    'Free exercise retains sets and notes when changing rest and marker',
    (t) async {
      final m = Move(
        catalog.first,
        sets: [Entry(g: 40000, reps: 6)],
        note: 'Пауза',
        finished: true,
      );
      Move? result;
      await open(t, m, (edited) async {
        result = edited;
        return true;
      }, width: 320);
      await t.drag(find.byType(ListView).first, const Offset(0, -450));
      await t.pumpAndSettle();
      await tap(t, find.text('Рабочий подход'));
      await tap(t, find.text('Без отдыха'));
      await t.drag(find.byType(ListView).first, const Offset(0, -600));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Жёлтая'));
      await tap(t, save);
      expect(find.byType(WorkoutOptions), findsNothing);
      expect(result!.target, 0);
      expect(result!.goal, 0);
      expect(result!.settings.work, 0);
      expect(result!.settings.marker, Marker.yellow);
      expect(result!.note, m.note);
      expect(result!.finished, isTrue);
      expect(result!.sets.single, m.sets.single);
      expect(identical(result!.sets, m.sets), isFalse);
      expect(m.settings.work, isNull);
      expect(m.settings.marker, Marker.none);
    },
  );

  testWidgets(
    'Timed prescription validates every set and survives a rejected save',
    (t) async {
      final attempts = <Move>[];
      await open(t, Move(timed), (edited) async {
        attempts.add(edited);
        return attempts.length == 2;
      });
      expect(find.text('Секунды'), findsOneWidget);
      await tap(t, find.text('Стратегия выполнения'));
      await tap(t, find.text('По убыванию'));
      await t.enterText(find.byType(TextField).first, '3');
      await t.enterText(find.byType(TextField).last, '2');
      await tap(t, save);
      expect(attempts, isEmpty);
      expect(
        find.textContaining('В каждом подходе от 1 до 86 400 секунд'),
        findsOneWidget,
      );
      await t.enterText(find.byType(TextField).last, '30');
      await tap(t, save);
      expect(find.byType(WorkoutOptions), findsOneWidget);
      await tap(t, save);
      expect(attempts, hasLength(2));
      expect(attempts.last.goalAt(2), 28);
      expect(find.byType(WorkoutOptions), findsNothing);
    },
  );

  testWidgets('Replacement requires confirmation and keeps the original slot', (
    t,
  ) async {
    final m = Move(
      catalog.first,
      target: 3,
      goal: 5,
      original: catalog[1].id,
      note: 'Запись',
      finished: true,
      sets: [Entry(g: 50000, reps: 4)],
    );
    Move? result;
    await open(t, m, (edited) async {
      result = edited;
      return true;
    });
    await tap(t, find.byTooltip('Заменить упражнение'));
    await t.enterText(find.byType(TextField), timed.name);
    await t.pumpAndSettle();
    await tap(t, find.text(timed.name).last);
    expect(find.text('Секунды'), findsOneWidget);
    await tap(t, save);
    await tap(t, find.text('Отмена'));
    expect(result, isNull);
    await tap(t, save);
    await tap(t, find.text('Заменить'));
    expect(result!.ex, timed);
    expect(result!.original, m.original);
    expect(result!.target, m.target);
    expect(result!.goal, 0);
    expect(result!.finished, isFalse);
    expect(result!.note, isEmpty);
    expect(result!.sets, isEmpty);
    expect(m.sets, hasLength(1));
  });

  testWidgets(
    'Header opens the catalog record, favorites and filtered history',
    (t) async {
      final e = catalog.first;
      final now = nowMs();
      diary.history.add(
        Session(
          today(),
          [
            Move(e, sets: [Entry(g: 64000, reps: 5)]),
            Move(timed, sets: [Entry(seconds: 45)]),
          ],
          start: now - 90000,
          end: now,
        ),
      );
      await open(t, Move(e), (_) async => true);
      await tap(t, find.text(e.name));
      expect(find.byType(WorkoutExerciseDetails), findsOneWidget);
      expect(find.text(e.info), findsOneWidget);
      expect(find.text('64 кг × 5'), findsOneWidget);
      expect(find.text('45 с'), findsNothing);
      await tap(t, find.byTooltip('Добавить в избранное'));
      expect(diary.favorites, contains(e.id));
      await tap(t, find.text('Динамика упражнения'));
      final graph = t.widget<StatisticsScreen>(find.byType(StatisticsScreen));
      expect(graph.exercise, e);
      expect(graph.standalone, isTrue);
    },
  );

  testWidgets(
    '115, 116 · ошибка отдыха исчезает при вводе, клавиатура не возвращается к цели',
    (t) async {
      Move? result;
      await open(t, Move(catalog.first, target: 2, goal: 5), (edited) async {
        result = edited;
        return true;
      });
      final count = find.byType(TextField).last;
      await t.enterText(count, '5');
      final stage = find.text('Рабочий подход');
      await tap(t, stage);
      final input = find.widgetWithText(TextField, 'Отдых, с');
      Future<void> invalid(String text, String warning) async {
        await t.enterText(input, text);
        await tap(t, find.text('Применить'));
        expect(find.text(warning), findsOneWidget);
        expect(t.widget<TextField>(input).focusNode!.hasFocus, isTrue);
        await t.enterText(input, '60');
        await t.pumpAndSettle();
        expect(find.text(warning), findsNothing);
      }

      await invalid('0', 'Чтобы отключить таймер, выберите „Без отдыха“');
      await invalid('', 'Укажите время в секундах');
      await invalid('4', 'Введите от 5 до 3 600 секунд');
      await invalid('3601', 'Введите от 5 до 3 600 секунд');
      await tap(t, find.text('Применить'));
      expect(t.testTextInput.isVisible, isFalse);
      expect(
        t
            .widget<ListTile>(find.widgetWithText(ListTile, 'Рабочий подход'))
            .focusNode!
            .hasFocus,
        isTrue,
      );
      await tap(t, stage);
      expect(t.widget<TextField>(input).controller!.text, '60');
      await t.enterText(input, '89');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isFalse);
      await tap(t, save);
      expect((result!.goal, result!.settings.work), (5, 60));
    },
  );
}
