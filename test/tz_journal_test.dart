import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/screens/workout_options.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/record_history.dart';
import 'package:peakit/screens/quick_search.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

void main() {
  setUp(() {
    store.data = Journal();
    for (final y in [2024, 2025, 2026]) {
      final day = civil(DateTime(y, 6, 1));
      diary.history.add(
        Session(
          day,
          [
            Move(knownExercises['bench']!, sets: [Entry(g: 42500, reps: 8)]),
            Move(
              knownExercises['plank']!,
              sets: [Entry(seconds: 42), Entry(seconds: 45)],
            ),
          ],
          start: day * millis,
          end: day * millis + 238000,
        ),
      );
    }
    store.refresh();
  });
  testWidgets('041, 216, 217 · год, цель запланированного и словоформы', (
    t,
  ) async {
    diary.bookings[today()] = WorkoutSeed(
      day: today(),
      minute: 1110,
      goal: 'После перерыва',
    );
    final q = TextEditingController(text: 'жим 1 июня');
    addTearDown(q.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickSearch(controller: q, onClose: () {}),
        ),
      ),
    );
    for (final year in [2024, 2025, 2026]) {
      expect(find.textContaining('01.06.$year'), findsOneWidget);
    }
    q.text = 'жим 1.6.2025';
    await t.pump();
    expect(find.textContaining('01.06.2025'), findsOneWidget);
    expect(find.textContaining('01.06.2024'), findsNothing);
    q.text = 'перерыва';
    await t.pump();
    final booked = find.textContaining('18:30');
    expect(booked, findsOneWidget);
    await t.tap(booked);
    await t.pumpAndSettle();
    expect(diary.draft, isNull);
    expect(diary.bookings, hasLength(1));
    Navigator.of(t.element(find.byType(QuickSearch))).pop();
    await t.pumpAndSettle();
    expect(q.text, 'перерыва');
    for (final word in [
      'тренировка',
      'тренировки',
      'тренировку',
      'тренировок',
    ]) {
      q.text = word;
      await t.pump();
      expect(
        find.text('История тренировок', findRichText: true),
        findsOneWidget,
      );
    }
  });
  testWidgets('105 · пять форматов в карточке без иллюстрации', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 780);
    addTearDown(t.view.reset);
    for (final kind in Format.values) {
      final exercise = Exercise(
        'user-1',
        kind == Format.weight ? 'Тяга верхнего блока обратным хватом' : 'Тяга',
        'Спина',
        'Верхний блок',
        kind,
        '',
      );
      await t.pumpWidget(MaterialApp(home: WorkoutExerciseDetails(exercise)));
      await t.pumpAndSettle();
      final text = find.text(kind.title.replaceAll(' ', '\u00a0'));
      await t.scrollUntilVisible(text, 180);
      expect(t.getSize(text).height, lessThan(32));
      expect(find.text(exercise.gear), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });
  testWidgets('215 · быстрый поиск открывает отобранные рекорды жима', (
    t,
  ) async {
    final q = TextEditingController(text: 'рекорд жим');
    addTearDown(q.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickSearch(controller: q, onClose: () {}),
        ),
      ),
    );
    await t.tap(find.textContaining('Рекорды · Жим', findRichText: true).first);
    await t.pumpAndSettle();
    expect(
      t.widget<RecordHistory>(find.byType(RecordHistory)).initial,
      'bench',
    );
    expect(find.text('Лучшие за период'), findsOneWidget);
    expect(find.text('Планка на предплечьях'), findsNothing);
    await t.tap(find.text('Период'));
    await t.pumpAndSettle();
    await t.tap(find.text('7 дней'));
    await t.pumpAndSettle();
    expect(find.text('Нет рекордов за выбранный период.'), findsOneWidget);
    await t.tap(find.text('Сбросить фильтры'));
    await t.pumpAndSettle();
    expect(find.text('Все упражнения'), findsOneWidget);
  });
  testWidgets('142,143 · из справочника в правила, отдых и паузу', (t) async {
    await t.pumpWidget(const MaterialApp(home: Guide()));
    for (final link in [
      'Таймер отдыха',
      'Пауза в тренировках',
      'Как устроен рейтинг',
    ]) {
      await t.tap(find.text(link));
      await t.pumpAndSettle();
      if (link == 'Как устроен рейтинг') {
        expect(find.text('Правила PEAK-IT'), findsOneWidget);
      } else {
        final page = t.widget<Settings>(find.byType(Settings));
        expect(page.showRest, link == 'Таймер отдыха');
        expect(page.showPause, link == 'Пауза в тренировках');
      }
      await t.pageBack();
      await t.pumpAndSettle();
    }
  });
  for (final size in [
    const Size(320, 568),
    const Size(360, 780),
    const Size(402, 874),
  ]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets(
        '186, 194, 197, 225 · история и смешанный итог $size × $scale',
        (t) async {
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = size;
          addTearDown(t.view.reset);
          Future<void> check(Widget page) async {
            await t.pumpWidget(
              MaterialApp(
                key: UniqueKey(),
                builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(
                    c,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: page,
              ),
            );
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
          }

          await check(const History());
          expect(find.textContaining('2026'), findsWidgets);
          await check(Summary(diary.history.last.id));
          for (final text in ['Повторения', '1 мин 27 с', '3 мин 58 с']) {
            expect(find.text(text), findsOneWidget);
          }
          await check(
            StatisticsScreen(
              standalone: true,
              exercise: knownExercises['plank'],
            ),
          );
          expect(find.text('Время удержания'), findsWidgets);
          await t.scrollUntilVisible(find.text('4 мин 21 с'), 240);
          expect(find.text('4 мин 21 с'), findsOneWidget);
          for (final year in [2026, 2025, 2024]) {
            final date = find.text('01.06.$year · 3 мин 58 с');
            await t.scrollUntilVisible(date, 220);
            final tile = find
                .ancestor(of: date, matching: find.byType(InkWell))
                .first;
            expect(
              find.descendant(
                of: tile,
                matching: find.textContaining('2 из 3'),
              ),
              findsOneWidget,
            );
          }
        },
      );
    }
  }
}
