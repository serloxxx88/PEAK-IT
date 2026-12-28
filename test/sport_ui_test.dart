import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/registration.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/home_screen.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/statistics_screen.dart';
import 'package:peakit/screens/sport_discipline.dart';
import 'package:peakit/screens/elo_details.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

final d = today();

Journal sample({int version = 3}) {
  final session = Session(
    d,
    [
      for (final (id, kg) in [
        ('bench', 100),
        ('barrow', 95),
        ('squat', 150),
        ('deadlift', 180),
      ])
        Move(knownExercises[id]!, sets: [Entry(g: kg * 1000, reps: 5)]),
      Move(knownExercises['latWide']!, sets: [Entry(g: 75000, reps: 5)]),
    ],
    start: 3000,
    end: 63000,
  );
  return Journal()
    ..sportVersion = version
    ..body.add(Measure(d, 0, 70000))
    ..periods.add(Period(d, 1, 70, 'M', [d]))
    ..history.add(session);
}

Future<void> reveal(WidgetTester t, String label, {double step = 180}) async {
  await t.scrollUntilVisible(
    find.text(label),
    step,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label).last);
  await t.pumpAndSettle();
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    final old = store.data;
    addTearDown(() async {
      store.persistent = false;
      await store.change((_) {}, replace: old);
    });
  });
  test(
    'Версия формулы и целостность архива, старый дневник открывается без конверсии',
    () {
      final j = sample(version: 2);
      expect(restore(backup(j)).sportVersion, 2);
      j.sportVersion = 3;
      final copy = restore(backup(restore(backup(j))));
      expect(copy.sportVersion, 3);
      expect(sportReplay(copy, d)!.elo, 1750);
      j.sportVersion = 4;
      final modern = restore(backup(j));
      expect(modern.sportVersion, 4);
      expect(sportReplay(modern, d)!.elo, 1400);
      j.sportVersion = 5;
      expect(() => backup(j), throwsFormatException);
      final first = const RegistrationLevel(
        70000,
        'M',
        adult: true,
      ).initialJournal();
      expect(first.sportVersion, 4);
      expect(sportReplay(first, today())!.elo, isNull);
    },
  );
  testWidgets(
    'Сравнение и возврат не меняют тренировку, ошибки записи не переключают расчёт',
    (t) async {
      final j = sample(version: 2);
      j.current!.credits.add(EloCredit('old', d, 2200, 'Архив'));
      expect(await store.change((_) {}, replace: j), isTrue);
      final original = jsonEncode(j.history);
      final legacy = store.score!.r;
      expect(store.earned[9], d);
      await t.pumpWidget(const MaterialApp(home: RatingPage()));
      await reveal(t, 'Сравнить расчёты');
      await tap(t, 'Сравнить расчёты');
      expect(store.sport, isNull);
      expect(find.text('1 400 ELO'), findsOneWidget);
      await tap(t, 'ELO 3.0');
      expect(find.text('1 750 ELO'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(diary.sportVersion, 2);
      await tap(t, 'Сравнить расчёты');
      await tap(t, 'ELO 3.0');
      var fail = true;
      store.persistent = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(local, (
        call,
      ) async {
        if (fail) throw PlatformException(code: 'disk-full');
        return true;
      });
      await tap(t, 'Включить ELO 3.0');
      expect(store.sport, isNull);
      expect(diary.sportVersion, 2);
      expect(jsonEncode(diary.history), original);
      fail = false;
      await tap(t, 'Включить ELO 3.0');
      expect(store.sport!.elo, 1750);
      expect(store.earned[9], d);
      expect(store.sport!.days.personal, 2215);
      expect(store.sport!.days.season, 15);
      expect(jsonEncode(diary.history), original);
      final copy = store.decode(
        jsonEncode(diary.meta()),
        diary.history.map(jsonEncode),
      );
      expect((copy.sportVersion, copy.priorAwards?[9]), (3, d));
      await reveal(t, 'Сравнить расчёты');
      await tap(t, 'Сравнить расчёты');
      await tap(t, 'ELO 2.0');
      await tap(t, 'Вернуть ELO 2.0');
      expect(store.sport, isNull);
      expect(store.score!.r, legacy);
      expect(jsonEncode(diary.history), original);
      expect(t.takeException(), isNull);
    },
  );
  test('Возврат к 2.0 не создаёт достижений из личных очков', () async {
    final j = sample();
    j.current!.credits.add(EloCredit('personal', d, 9000, ''));
    expect(await store.change((_) {}, replace: j), isTrue);
    expect(store.earned[9], isNull);
    await store.change((data) => data.switchRating(2, store.earned));
    expect(store.earned[9], d);
    final copy = restore(backup(diary));
    expect(copy.priorAwards, {7: d, 8: d});
    await store.change(
      (data) => data.switchRating(4, store.earned),
      replace: copy,
    );
    expect(store.sport!.elo, 1400);
    expect(store.earned[9], isNull);
  });
  test(
    'После смены версий удаление единственного занятия отзывает награды',
    () async {
      await store.change((_) {}, replace: sample(version: 4));
      for (final version in [3, 2, 4]) {
        await store.change((j) => j.switchRating(version, store.earned));
      }
      expect(diary.priorAwards, {7: d, 8: d});
      await store.change((j) => j.history.clear());
      expect(store.earned, isEmpty);
      expect(restore(backup(diary)).priorAwards, isEmpty);
    },
  );
  test(
    'После правки одного жима хватает для порога, но не для уровня',
    () async {
      await store.change((_) {}, replace: sample());
      await store.change((j) => j.switchRating(4, store.earned));
      expect(diary.priorAwards, {7: d, 8: d});
      final old = diary.history.single;
      await store.change((j) {
        j.history[0] = Session(
          d,
          [old.moves.first],
          id: old.id,
          start: old.start,
          end: old.end,
        );
      });
      expect(diary.priorAwards, {7: d});
      expect(store.earned[8], isNull);
    },
  );
  test('Удаление занятия сохраняет ранее заработанные уровни 2.0', () async {
    final j = sample(version: 2);
    j.current!.credits.add(EloCredit('old', d, 2200, 'Архив'));
    await store.change((_) {}, replace: j);
    await store.change((j) => j.switchRating(4, store.earned));
    await store.change((j) => j.history.clear());
    expect(diary.priorAwards, {8: d, 9: d});
    expect(store.earned, {8: d, 9: d});
  });
  test('У порога премии разные подписи до и после 80%', () {
    expect([8063, 8064, 8065].map(disciplineText), ['79,99%', '80%', '80,01%']);
  });
  test('Предпросмотр 4.0 · доплата отдельно по каждому счёту', () async {
    final j = sample(version: 4);
    final plan = Plan('Сегодня', {
      date(d).weekday: [Move(knownExercises['bench']!, target: 3, goal: 1)],
    });
    j.activate(plan, d);
    await store.change((_) {}, replace: j);
    final candidate = Session(
      d,
      [
        Move(
          knownExercises['bench']!,
          sets: [for (var i = 0; i < 2; i++) Entry(g: 90000, reps: 2)],
        ),
      ],
      start: 64000,
      plan: plan.id,
    );
    final preview = trainingNotice(candidate, 65000)!;
    expect((preview.season, preview.personal), (5, 20));
    expect(preview.message, contains('выполнено 2'));
    expect(store.sport!.days.personal, 0);
    expect(store.sport!.days.season, 15);
    final booking = Session(
      d,
      candidate.moves,
      plan: plan.id,
      booking: d,
      start: 64000,
    );
    final bookedPreview = trainingNotice(booking, 65000)!;
    expect(bookedPreview.message, contains('Свободное занятие'));
    expect((bookedPreview.season, bookedPreview.personal), (0, 0));
    final edited = Session(
      d,
      candidate.moves,
      id: j.history.single.id,
      start: 3000,
      end: 63000,
    );
    final revised = trainingNotice(edited, 65000)!;
    expect((revised.season, revised.personal), (-15, 0));
  });
  testWidgets(
    'Переход 3 → 4 → 3 · обновление устаревшего сравнения, отмена и повторная запись',
    (t) async {
      final j = sample();
      await store.change((_) {}, replace: j);
      final original = jsonEncode(j);
      await t.pumpWidget(const MaterialApp(home: RatingPage()));
      await reveal(t, 'Сравнить расчёты');
      await tap(t, 'Сравнить расчёты');
      expect(jsonEncode(diary), original);
      await store.change(
        (j) => j.current!.credits.add(EloCredit('m', d, 50, '')),
      );
      await t.pumpAndSettle();
      await tap(t, 'Включить ELO 4.0');
      expect(diary.sportVersion, 3);
      expect(find.text('65'), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      var fail = true;
      store.persistent = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(local, (
        call,
      ) async {
        if (fail) throw PlatformException(code: 'disk-full');
        return true;
      });
      await tap(t, 'Включить ELO 4.0');
      expect(diary.sportVersion, 3);
      expect(diary.priorAwards, isNull);
      fail = false;
      await tap(t, 'Включить ELO 4.0');
      expect(
        (diary.sportVersion, store.sport!.elo, store.sport!.days.personal),
        (4, 1400, 50),
      );
      await reveal(t, 'Сравнить расчёты');
      await tap(t, 'Сравнить расчёты');
      await tap(t, 'Включить ELO 3.0');
      expect(
        (diary.sportVersion, store.sport!.elo, store.sport!.days.personal),
        (3, 1750, 65),
      );
      expect(store.sport!.days.season, 15);
    },
  );
  for (final width in [320.0, 402.0]) {
    testWidgets('4.0 · единая оценка, прогноз, 26 недель и итог · $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final j = sample(version: 4);
      final session = j.history.single;
      await store.change((_) {}, replace: j);
      Future<void> open(Widget screen) async {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Builder(
              builder: (c) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                  textScaler: TextScaler.linear(width == 320 ? 1.3 : 1),
                ),
                child: Scaffold(body: screen),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      for (final screen in const [
        HomeScreen(),
        ProfileScreen(),
        StatisticsScreen(),
        RatingPage(),
      ]) {
        await open(screen);
        expect(
          find.text('1 400 ELO'),
          screen is StatisticsScreen ? findsNothing : findsOneWidget,
        );
        expect(store.sport!.elo, 1400);
        expect(find.text('1 750 ELO'), findsNothing);
        expect(t.takeException(), isNull);
      }
      await reveal(t, 'Как получились 1 400 ELO');
      await tap(t, 'Как получились 1 400 ELO');
      expect(find.text('База'), findsOneWidget);
      expect(find.text('1 400 + 0 + 0 = 1 400'), findsOneWidget);
      await reveal(t, 'Дисциплина');
      expect(find.text('Регулярность'), findsNothing);
      await reveal(t, 'К программам');
      expect(find.text('Все 26 недель'), findsNothing);
      expect(
        store.sport!.discipline!.weeks.where((w) => w.excluded),
        hasLength(2),
      );
      await reveal(t, 'Сравнить расчёты', step: 300);
      await tap(t, 'Сравнить расчёты');
      await tap(t, 'ELO 2.0');
      await tap(t, 'Вернуть ELO 2.0');
      expect(diary.sportVersion, 2);
      await open(const RatingPage());
      await reveal(t, 'Сравнить расчёты');
      await tap(t, 'Сравнить расчёты');
      await tap(t, 'Включить ELO 4.0');
      expect(diary.sportVersion, 4);
      expect(store.sport!.elo, 1400);
      await open(Summary(session.id));
      await reveal(t, 'Рейтинг');
      await tap(t, 'Рейтинг');
      await reveal(t, '1 400 ELO');
      await reveal(t, 'Свободное занятие не входит в дисциплину.');
      await reveal(t, 'За тренировку');
      expect(find.text('+15'), findsOneWidget);
      await reveal(t, 'Всего');
      expect(find.text('15'), findsOneWidget);
      expect(find.text('0'), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });
    testWidgets('Ступени, итоги тренировки и ручной баланс при ширине $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final j = sample();
      expect(await store.change((_) {}, replace: j), isTrue);
      await t.pumpWidget(const MaterialApp(home: RatingPage()));
      await t.pumpAndSettle();
      expect(find.text('1 750 ELO'), findsOneWidget);
      await tap(t, 'Жим');
      await tap(t, 'Жим штанги лёжа');
      expect(find.text('Силовые ориентиры'), findsOneWidget);
      expect(find.text('2\u00a0000'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await t.pageBack();
        await t.pumpAndSettle();
      }
      await reveal(t, 'Личный баланс');
      await tap(t, 'Личный баланс');
      await tap(t, 'Добавить очки');
      await t.enterText(find.byType(TextField).first, '9000');
      await t.pumpAndSettle();
      await tap(t, 'Начислить');
      expect(
        (
          store.sport!.elo,
          store.sport!.days.personal,
          store.sport!.days.season,
        ),
        (1750, 9015, 15),
      );
      expect(store.earned[9], isNull);
      await reveal(t, 'История рейтинга');
      await tap(t, 'История рейтинга');
      await reveal(t, 'Ручное начисление');
      await tap(t, 'Ручное начисление');
      expect(find.text('Оставить +9000'), findsOneWidget);
      await tap(t, 'Отменить начисление');
      expect(store.sport!.days.personal, 15);
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: Summary(j.history.single.id)),
      );
      await t.pumpAndSettle();
      await reveal(t, 'Рейтинг');
      await tap(t, 'Рейтинг');
      await reveal(t, '1 750 ELO');
      await reveal(t, 'За тренировку');
      final title = store.sport!.name('latWide');
      final insideRating = find.descendant(
        of: find.byType(WorkoutRating),
        matching: find.text(title),
      );
      await t.scrollUntilVisible(
        insideRating,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.ensureVisible(insideRating);
      await t.pumpAndSettle();
      await t.tap(insideRating);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.textContaining('Неизвестная передача блока'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(t.takeException(), isNull);
    });
  }
}
