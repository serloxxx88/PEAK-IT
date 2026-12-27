import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/registration.dart';
import 'package:peakit/screens/athlete.dart';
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
      expect(() => backup(j), throwsFormatException);
      final first = const RegistrationLevel(
        70000,
        'M',
        adult: true,
      ).initialJournal();
      expect(first.sportVersion, 3);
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
      expect(find.text('1 750 ELO'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(diary.sportVersion, 2);
      await tap(t, 'Сравнить расчёты');
      var fail = true;
      store.persistent = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(local, (
        call,
      ) async {
        if (fail) throw PlatformException(code: 'disk-full');
        return true;
      });
      await tap(t, 'Включить спортивный ELO');
      expect(store.sport, isNull);
      expect(diary.sportVersion, 2);
      expect(jsonEncode(diary.history), original);
      fail = false;
      await tap(t, 'Включить спортивный ELO');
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
    await store.change((data) => data.switchRating(store.earned));
    expect(store.earned[9], d);
    final copy = restore(backup(diary));
    expect(copy.priorAwards, isEmpty);
    await store.change(
      (data) => data.switchRating(store.earned),
      replace: copy,
    );
    expect(store.sport!.elo, 1750);
    expect(store.earned[9], isNull);
  });
  for (final width in [320.0, 402.0]) {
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
      expect(find.text('2 000'), findsOneWidget);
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
      await tap(t, 'История рейтинга');
      await reveal(t, 'Ручное начисление');
      await tap(t, 'Ручное начисление');
      await tap(t, 'Отменить начисление');
      expect(store.sport!.days.personal, 15);
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: Summary(j.history.single.id)),
      );
      await t.pumpAndSettle();
      await reveal(t, '1 750 ELO');
      expect(find.text('За тренировку'), findsOneWidget);
      await reveal(t, 'Неизвестная передача блока');
      expect(t.takeException(), isNull);
    });
  }
}
