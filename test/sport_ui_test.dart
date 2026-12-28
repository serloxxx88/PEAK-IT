import 'dart:convert';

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

Journal sample() {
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
  testWidgets('Старый дневник после обновления сразу показывает калибровку', (
    t,
  ) async {
    final fresh = const RegistrationLevel(
      70000,
      'M',
      adult: true,
    ).initialJournal();
    for (final version in [null, 2, 3, 4]) {
      final meta = fresh.meta()..remove('sportVersion');
      if (version != null) meta['sportVersion'] = version;
      final decoded = store.decode(jsonEncode(meta), const []);
      await store.change((_) {}, replace: decoded);
      for (final screen in const [
        HomeScreen(),
        ProfileScreen(),
        RatingPage(),
      ]) {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Scaffold(body: screen),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.text('Собрано 0 из 4'),
          screen is ProfileScreen ? findsNothing : findsOneWidget,
        );
        expect(find.text('0 ELO'), findsNothing);
        expect(find.text('Уровень 1'), findsNothing);
      }
      await reveal(t, 'Правила PEAK-IT');
      expect(find.text('Сравнить расчёты'), findsNothing);
      final reopened = restore(backup(diary));
      expect(reopened.meta()['sportVersion'], 4);
      expect(sportReplay(reopened, d)!.elo, isNull);
    }
  });

  testWidgets(
    'Сохранённые подходы после обновления видны в калибровке и истории',
    (t) async {
      final old = sample();
      old.history.single.moves.removeWhere((move) => move.ex.id == 'deadlift');
      final meta = old.meta()..['sportVersion'] = 3;
      final decoded = store.decode(
        jsonEncode(meta),
        old.history.map(jsonEncode),
      );
      expect(await store.change((_) {}, replace: decoded), isTrue);
      await t.pumpWidget(const MaterialApp(home: RatingPage()));
      await t.pumpAndSettle();
      expect(find.text('Собрано 3 из 4'), findsOneWidget);
      expect(find.textContaining('Осталось одно направление'), findsOneWidget);
      await reveal(t, 'История рейтинга');
      await tap(t, 'История рейтинга');
      expect(find.text('Собрано 3 из 4'), findsOneWidget);
      expect(find.text('0 ELO'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  test('Неизвестная версия дневника отклоняется при обновлении', () {
    final meta = sample().meta()..['sportVersion'] = 5;
    expect(
      () => store.decode(jsonEncode(meta), const []),
      throwsFormatException,
    );
  });

  test(
    'После правки одного жима хватает для порога, но не для уровня',
    () async {
      await store.change((_) {}, replace: sample());
      expect(store.sport!.elo, 1400);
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
      expect(store.sport!.elo, isNull);
      expect(store.sport!.collected, 1);
      expect(store.earned[8], isNull);
    },
  );
  test('У порога премии разные подписи до и после 80%', () {
    expect([8063, 8064, 8065].map(disciplineText), ['79,99%', '80%', '80,01%']);
  });
  test('Предпросмотр 4.0 · доплата отдельно по каждому счёту', () async {
    final j = sample();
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
  for (final width in [320.0, 402.0]) {
    testWidgets('4.0 · единая оценка, прогноз, 26 недель и итог · $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final j = sample();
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
          screen is StatisticsScreen || screen is ProfileScreen
              ? findsNothing
              : findsOneWidget,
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
        store.sport!.discipline.weeks.where((w) => w.excluded),
        hasLength(2),
      );
      await reveal(t, 'Правила PEAK-IT', step: 300);
      expect(find.text('Сравнить расчёты'), findsNothing);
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
      expect(find.text('1 400 ELO'), findsOneWidget);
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
        (1400, 9000, 15),
      );
      expect(store.earned[9], isNull);
      await reveal(t, 'История рейтинга');
      await tap(t, 'История рейтинга');
      await reveal(t, 'Ручное начисление');
      await tap(t, 'Ручное начисление');
      expect(find.text('Оставить +9000'), findsOneWidget);
      await tap(t, 'Отменить начисление');
      expect(store.sport!.days.personal, 0);
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: Summary(j.history.single.id)),
      );
      await t.pumpAndSettle();
      await reveal(t, 'Рейтинг');
      await tap(t, 'Рейтинг');
      await reveal(t, '1 400 ELO');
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
