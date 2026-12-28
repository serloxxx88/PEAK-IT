import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/screens/quick_search.dart';
import 'package:peakit/screens/record_history.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

void main() {
  test('016,017,032 · граничные длительности', () {
    expect(durationError('', ''), 'Укажите длительность');
    expect(durationError('0', ''), 'Длительность должна быть больше 0');
    expect(durationError('', '60'), 'Секунды от 0 до 59');
    expect(durationError('10079', '59'), isNull);
    expect(durationError('10080', '00'), isNotNull);
    expect(durationError('', '42'), isNull);
    expect([0, 59, 60, 3599, 3600, 3723, 90000, -62].map(elapsedText), [
      '0 с',
      '59 с',
      '1 мин',
      '59 мин 59 с',
      '1 ч',
      '1 ч 2 мин 3 с',
      '25 ч',
      '−1 мин 2 с',
    ]);
  });
  test(
    '015,052,140,141,230,233 · источники, первая запись и отзыв без записи',
    () {
      final bench = knownExercises['bench']!;
      final w = Session(
        today(),
        [
          Move(bench, sets: [Entry(g: 42500, reps: 8)]),
        ],
        start: 10000,
        end: 70000,
      );
      final first = records([w]);
      expect(first, hasLength(4));
      expect(recordGroups(first), hasLength(1));
      expect(recordHeadline(first), 'Лучшая попытка · 42,5 кг × 8');
      expect(
        peakValue(first.firstWhere((p) => p.metric == 'Расчётный 1ПМ')),
        '≈ 53,8 кг',
      );
      final repeated = w.clone()
        ..moves.add(
          Move(
            bench,
            sets: [Entry(g: 60000, reps: 5), Entry(g: 65000, reps: 5)],
          ),
        );
      final j = Journal()..history.add(repeated);
      store.data = j;
      store.refresh();
      final volume = records(j.history).singleWhere((p) => p.aggregate);
      expect(repeated.work.where(volume.includes), hasLength(3));
      expect(heaviestLift(j.history)?.entry, same(repeated.work.last));
      expect(earnedTitle(6), 'Личный рекорд улучшен');
      expect(store.lostForWorkout(w), contains(6));
      expect(store.lostForWorkout(w, deleting: true), containsAll([0, 6]));
      expect(store.earned, contains(6));
      expect(diary.history.single.work, hasLength(3));
      final pull = Session(today(), [
        Move(knownExercises['pull']!, sets: [Entry(reps: 5)]),
      ]);
      expect(recordHeadline(records([pull])), 'Свой вес · 5 повторений');
    },
  );
  test('216 · дата ищется по числам, словам и сокращениям', () {
    for (final q in [
      '3.9.2026',
      '03.09.2026',
      '3 сентября 2026',
      '3 сентябрь 2026',
      '3 сент. 2026',
    ]) {
      expect(normalizeSearchDate('жим $q'), 'жим 03.09.2026');
    }
    expect(normalizeSearchDate('3 сен'), '03.09.');
    expect(normalizeSearchDate('31.02'), '31.02');
    expect(normalizeSearchDate('29 февраля 2024'), '29.02.2024');
    expect(normalizeSearchDate('29 февраля 2025'), '29 февраля 2025');
    expect(normalizeSearchDate('1 июн.'), '01.06.');
    expect(normalizeSearchDate('42,5 кг'), '42,5 кг');
  });
  testWidgets(
    '035,191 · график выбирает позднюю точку при равенстве, повтор снимает выбор',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Trend('Вес · кг', [
              (day: 1, value: 20.0),
              (day: 3, value: 40.0),
              (day: 5, value: 60.0),
            ], green),
          ),
        ),
      );
      final chart = find
          .descendant(
            of: find.byType(Trend),
            matching: find.byType(CustomPaint),
          )
          .last;
      final rect = t.getRect(chart);
      await t.tapAt(
        Offset(rect.left + 2 + (rect.width - 4) / 4, rect.center.dy),
      );
      await t.pump();
      expect(find.text('40 кг'), findsOneWidget);
      await t.tapAt(rect.center);
      await t.pump();
      expect(find.text('60 кг'), findsOneWidget);
    },
  );
  testWidgets('041,042,141 · возврат к поиску из конкретного подхода', (
    t,
  ) async {
    final e = knownExercises['bench']!;
    final w = Session(
      today(),
      [
        for (int i = 1; i <= 9; i++)
          Move(
            e,
            sets: [Entry(g: 50000, reps: 3, note: i == 9 ? 'с паузой' : '')],
          ),
      ],
      start: 10000,
      end: 90000,
    );
    store.data = Journal()..history.add(w);
    store.refresh();
    final query = TextEditingController(text: 'с паузой');
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickSearch(
            controller: query,
            onClose: () => fail('Поиск закрылся'),
          ),
        ),
      ),
    );
    await t.tap(find.textContaining('подход 1 · с паузой'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('Рабочий · с паузой').hitTestable(),
      findsOneWidget,
    );
    await t.pump(const Duration(seconds: 2));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(query.text, 'с паузой');
    expect(find.textContaining('подход 1 · с паузой'), findsOneWidget);
  });
  testWidgets('225 и 194 · время удержания и всего занятия различаются', (
    t,
  ) async {
    final plank = knownExercises['plank']!;
    final w = Session(
      today(),
      [
        Move(plank, sets: [Entry(seconds: 45), Entry(seconds: 9, warm: true)]),
        Move(plank, sets: [Entry(seconds: 42)]),
      ],
      start: 10000,
      end: 248000,
    );
    store.data = Journal()..history.add(w);
    await t.pumpWidget(MaterialApp(home: Summary(w.id)));
    expect(find.text('1 мин 27 с'), findsOneWidget);
    expect(find.text('3 мин 58 с'), findsOneWidget);
    expect(find.text('Повторения'), findsNothing);
    await t.pumpWidget(
      MaterialApp(home: StatisticsScreen(standalone: true, exercise: plank)),
    );
    expect(find.text('Время удержания'), findsWidgets);
    expect(find.text('1 мин 27 с'), findsWidgets);
    expect(find.text('3 мин 58 с'), findsOneWidget);
  });
}
