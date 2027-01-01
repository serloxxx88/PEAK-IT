import 'dart:convert';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/screens/glass_settings.dart';
import 'package:peakit/screens/sport_discipline.dart';
import 'package:peakit/widgets/home_rating.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:peakit/screens/sport_rating.dart';
import 'package:peakit/ui.dart';

final d = today();

Journal filled() => Journal()
  ..body.add(Measure(d, 0, 68300))
  ..periods.add(
    Period(d, 1, 70, 'M', [d], credits: [EloCredit('m', d, 10, '')]),
  )
  ..history.addAll([
    for (final (i, id) in ['pull', 'squat', 'deadlift'].indexed)
      Session(
        d,
        [
          Move(
            knownExercises[id]!,
            sets: [Entry(g: i == 0 ? 0 : 100000, reps: 5)],
          ),
        ],
        start: 2000 + i * 90000,
        end: 62000 + i * 90000,
      ),
  ]);

Future<void> tap(WidgetTester t, String label) async {
  final f = find.text(label);
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      210,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(f.last);
  await t.pumpAndSettle();
  await t.tap(f.last);
  await t.pumpAndSettle();
}

void main() {
  setUp(() async {
    final old = diary;
    addTearDown(() async {
      store.persistent = false;
      await store.change((_) {}, replace: old);
    });
    expect(await store.change((_) {}, replace: filled()), isTrue);
  });
  testWidgets(
    '161 160 · Только предварительный расчёт до согласия и обратимая пауза',
    (t) async {
      final history = jsonEncode(diary.history);
      expect(store.sport!.collected, 3);
      expect(store.earned[7], d);
      await t.pumpWidget(
        MaterialApp(scaffoldMessengerKey: messages, home: const Settings()),
      );
      for (final agree in [false, true]) {
        await tap(t, 'Включить паузу');
        expect(
          find.textContaining('До какого дня включительно?'),
          findsOneWidget,
        );
        await tap(t, 'OK');
        expect(
          find.textContaining('Направления 3 из 4 → 0 из 4'),
          findsOneWidget,
        );
        expect(find.textContaining(awards[7]), findsOneWidget);
        expect(diary.breaks, isEmpty);
        await tap(t, agree ? 'Включить паузу' : 'Отмена');
        if (agree) {
          expect(store.sport!.collected, 0);
          expect(store.earned[7], isNull);
          await tap(t, 'Отменить');
        }
        expect(diary.breaks, isEmpty);
        expect(store.sport!.collected, 3);
        expect(store.earned[7], d);
        expect(jsonEncode(diary.history), history);
      }
    },
  );
  testWidgets(
    '212 048 · Раздельные ошибки и явное подтверждение потери периодов',
    (t) async {
      await t.pumpWidget(const MaterialApp(home: Measurements()));
      await tap(t, stamp(d));
      await t.enterText(find.byType(TextField), '0');
      await tap(t, 'Сохранить');
      expect(find.text('Проверьте значение'), findsOneWidget);
      await t.enterText(find.byType(TextField), '68,4');
      await t.pump();
      expect(find.text('Проверьте значение'), findsNothing);
      await tap(t, 'Сохранить');
      expect(find.textContaining('68,3 кг →'), findsOneWidget);
      await tap(t, 'Назад к замеру');
      expect(diary.body.single.value, 68300);
      expect(diary.current!.credits.length, 1);
      await tap(t, 'Сохранить');
      await tap(t, 'Изменить вес и сбросить периоды');
      expect(diary.periods, isEmpty);
      expect(restore(backup(diary)).body.single.value, 68400);
    },
  );
  for (final width in [320.0, 412.0]) {
    testWidgets('Жим · баллы между рубежами и полная шкала при ширине $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 800);
      addTearDown(t.view.reset);
      await store.change((j) {
        j.body[0] = Measure(d, 0, 87000);
        j.periods[0] = Period(d, 1, 90, 'M', [d]);
      });
      final score = store.sport!;
      final before = jsonEncode(diary);
      await t.pumpWidget(MaterialApp(home: sportScalePage(score, 'bench')));
      expect(
        find.textContaining('Баллы растут и между рубежами'),
        findsOneWidget,
      );
      void checkRow(int kg, String points) {
        expect(
          find.descendant(
            of: find.widgetWithText(Row, '$kg\u00a0кг'),
            matching: find.text(points),
          ),
          findsOneWidget,
        );
      }

      checkRow(45, '200');
      checkRow(50, '328');
      checkRow(55, '457');
      checkRow(115, '2\u00a0000');
      checkRow(40, '177');
      expect(find.text('Первая медаль'), findsOneWidget);
      expect(find.byIcon(Icons.military_tech_outlined), findsNWidgets(4));
      expect(find.text('80\u00a0кг'), findsNothing);
      await tap(t, 'Показать все шаги');
      checkRow(80, '1\u00a0100');
      checkRow(220, '5\u00a0023');
      expect(find.byIcon(Icons.military_tech_outlined), findsNWidgets(4));
      expect(find.text('20\u00a0кг'), findsOneWidget);
      expect(find.text('15\u00a0кг'), findsNothing);
      await tap(t, 'Свернуть шкалу');
      expect(find.text('80\u00a0кг'), findsNothing);
      expect(jsonEncode(diary), before);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Медаль сохраняется отдельно от текущего результата и ELO', (
    t,
  ) async {
    final score = store.sport!;
    expect(score.best['bench'], isNull);
    final next = score.marks('bench').grams[1];
    score.medals['bench'] = 200;
    await t.pumpWidget(MaterialApp(home: sportScalePage(score, 'bench')));
    expect(find.text('Получена'), findsOneWidget);
    expect(find.text('Следующая'), findsOneWidget);
    expect(find.text('Первая медаль'), findsNothing);
    expect(
      find.descendant(
        of: find.widgetWithText(Row, '${next ~/ 1000}\u00a0кг'),
        matching: find.text('Следующая'),
      ),
      findsOneWidget,
    );
    await t.scrollUntilVisible(find.text('Как меняется ELO'), 190);
    expect(find.textContaining('10 уровней'), findsOneWidget);
    expect(find.textContaining('Первый силовой порог'), findsOneWidget);
    await tap(t, '10 уровней профиля');
    expect(find.text('Уровень 10'), findsOneWidget);
    expect(find.text('от 2\u00a0000 ELO'), findsOneWidget);
    expect(find.text('от 800 ELO'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Высшая медаль не ограничивает баллы упражнения', (t) async {
    final score = store.sport!;
    score.medals['bench'] = 5000;
    await t.pumpWidget(MaterialApp(home: sportScalePage(score, 'bench')));
    expect(find.text('Получена'), findsOneWidget);
    expect(find.text('Следующая'), findsNothing);
    expect(find.textContaining('после 5\u00a0000'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Как меняется ELO'), 190);
    expect(find.textContaining('Высшая ступень получена'), findsOneWidget);
  });
  testWidgets('054 055 · Свой вес в шкале совпадает с реальной оценкой', (
    t,
  ) async {
    await store.change((j) {
      j.body[0] = Measure(d, 0, 110000);
      j.periods[0] = Period(d, 1, 110, 'F', [d]);
    });
    final score = store.sport!;
    expect(score.marks('pull').value(0), 1800);
    await t.pumpWidget(MaterialApp(home: sportScalePage(score, 'pull')));
    expect(find.text('Очки силы'), findsOneWidget);
    expect(find.text('1\u00a0800'), findsOneWidget);
    expect(find.text('200'), findsNothing);
    expect(find.text('Получена'), findsOneWidget);
    await store.change((j) => j.history.clear());
    await t.pumpWidget(
      MaterialApp(key: UniqueKey(), home: sportScalePage(store.sport!, 'pull')),
    );
    await t.scrollUntilVisible(find.text('Как меняется ELO'), 160);
    expect(
      find.textContaining('от 200\u00a0баллов силы.\nСвой вес → 1\u00a0800'),
      findsOneWidget,
    );
  });

  testWidgets(
    '209 235 · Опорный вес, три замера, отмена и повторная проверка суммы',
    (t) async {
      await store.change((j) {
        j.periods[0] = Period(
          d - 10,
          1,
          70,
          'M',
          [d - 10],
          credits: [EloCredit('m', d - 10, 10, '')],
        );
        j.body = [
          Measure(d - 10, 0, 68300),
          for (final day in [d - 7, d - 3, d]) Measure(day, 0, 71000),
        ];
      });
      final initial = store.sport!.days.personal;
      await t.pumpWidget(const MaterialApp(home: RatingPage()));
      await tap(t, 'Группа и категория');
      for (final day in [d - 7, d - 3, d]) {
        expect(find.text('${stamp(day)} · 71 кг'), findsOneWidget);
      }
      await tap(t, 'Сменить категорию');
      expect(find.textContaining('Сезон · 15 → 0'), findsOneWidget);
      expect(
        find.textContaining('Личный баланс · $initial сохранится'),
        findsOneWidget,
      );
      await tap(t, 'Остаться в текущей');
      expect(diary.periods, hasLength(1));
      await tap(t, 'Сменить категорию');
      await tap(t, 'Сменить категорию');
      expect(diary.periods, hasLength(2));
      final replayed = sportReplay(restore(backup(diary)), d)!;
      expect(
        (replayed.days.personal, replayed.days.season, replayed.collected),
        (initial, 0, 0),
      );
      expect(
        replayed.days.log.where((e) => e.seasonDelta == -15),
        hasLength(1),
      );
    },
  );
  testWidgets('058 139 065 · История и источники нескольких исключений', (
    t,
  ) async {
    await store.change((j) {
      for (var i = 0; i < 2; i++) {
        final w = j.history[i] = j.history[i].clone();
        w.moves.add(
          Move(knownExercises['latWide']!, sets: [Entry(g: 42000, reps: 5)]),
        );
      }
    });
    final score = store.sport!;
    expect(score.changes.first.reason, contains('Мужская'));
    expect(score.changes.last.scores, hasLength(3));
    expect(score.exclusionSources.values.single.keys, hasLength(2));
    await t.pumpWidget(const MaterialApp(home: RatingPage()));
    await tap(t, 'Без оценки силы');
    await tap(t, '2 подхода · неизвестная передача блока');
    expect(
      find.text('1 подход · неизвестная передача блока'),
      findsNWidgets(2),
    );
    await tap(t, '1 подход · неизвестная передача блока');
    expect(find.text('Итоги тренировки'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1400));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
  testWidgets('138 · У каждого направления свой сегмент', (t) async {
    final entries = filled().history
      ..add(
        Session(
          d,
          [
            Move(knownExercises['bench']!, sets: [Entry(g: 75000, reps: 1)]),
          ],
          start: 340000,
          end: 450000,
        ),
      );
    for (var skip = 0; skip < 4; skip++) {
      await store.change(
        (j) => j.history = [
          for (final w in entries)
            if (sportLifts[w.moves.first.ex.id]!.direction != skip) w,
        ],
      );
      final score = store.sport!;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeRating(sport: score, onOpen: () {}, onStats: () {}),
          ),
        ),
      );
      expect(score.leaders.indexOf(null), skip);
      expect(
        find.bySemanticsLabel(
          RegExp('Осталось направление · ${sportDirections[skip]}'),
        ),
        findsOneWidget,
      );
    }
  });
  testWidgets('158 159 · Подсказка о сигналах и мгновенная валидация отдыха', (
    t,
  ) async {
    for (final sound in [true, false]) {
      for (final vibration in [true, false]) {
        await store.change((j) {
          j.sound = sound;
          j.vibrate = vibration;
        });
        await t.pumpWidget(const MaterialApp(home: Settings(showRest: true)));
        await t.pumpAndSettle();
        final text = sound
            ? (vibration ? 'звук и вибрация' : '— звук.')
            : vibration
            ? '— вибрация.'
            : 'Без звука и вибрации';
        expect(find.textContaining(text), findsOneWidget);
      }
    }
    await tap(t, 'Длительность');
    await t.enterText(find.byType(TextField), '0');
    await tap(t, 'Сохранить');
    expect(find.textContaining('Чтобы отключить отдых'), findsOneWidget);
    await t.enterText(find.byType(TextField), '5');
    await t.pump();
    expect(find.textContaining('Чтобы отключить отдых'), findsNothing);
    expect(diary.rest, isNot(5));
    await tap(t, 'Сохранить');
    expect(diary.rest, 5);
  });
  testWidgets('153 154 155 · Независимые шкалы при нулевом размытии', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: BackgroundSettings()));
    expect(find.bySemanticsLabel('Предпросмотр главной'), findsNothing);
    await store.change(
      (j) => j.glass = (brightness: 100, blur: 0, transparency: 64),
    );
    await t.pumpWidget(
      MaterialApp(key: UniqueKey(), home: const GlassSettings()),
    );
    expect(find.text('Предпросмотр'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('Размытие')));
    await t.pumpAndSettle();
    for (final s in ['Яркость', 'Прозрачность', 'Размытие']) {
      final data = t.getSemantics(find.bySemanticsLabel(s)).getSemanticsData();
      expect(data.hasAction(SemanticsAction.increase), s != 'Яркость');
      expect(data.hasAction(SemanticsAction.decrease), s != 'Размытие');
    }
  });
  testWidgets(
    '165 167 168 179 · Создание копии из удаления не продолжает удаление',
    (t) async {
      final original = jsonEncode(diary);
      final archive = readBackup(backup(diary));
      expect(archive.created, isNotNull);
      expect(archive.journal.periods.single.credits.single.points, 10);
      await t.pumpWidget(const MaterialApp(home: Settings()));
      await tap(t, 'Очистить дневник');
      expect(find.text('Очистить дневник гостя?'), findsOneWidget);
      await tap(t, 'Создать резервную копию');
      await tap(t, 'Отмена');
      expect(find.text('Очистить'), findsNothing);
      await t.scrollUntilVisible(
        find.text('Выгрузить таблицы'),
        -160,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('Выгрузить таблицы'), findsOneWidget);
      expect(jsonEncode(diary), original);
      expect(find.text('Гостевой дневник'), findsOneWidget);
      expect(find.text('Выйти из аккаунта'), findsNothing);
      expect(find.text('Удалить аккаунт'), findsNothing);
      await tap(t, 'Очистить дневник');
      expect(find.byType(TextField), findsNothing);
      await tap(t, 'Очистить');
      expect(diary.history, isEmpty);
      expect(diary.body, isEmpty);
      expect(diary.periods, isEmpty);
      expect(store.profile?.id, 'guest');
    },
  );
  testWidgets(
    '056 211 · Недели с назначениями остаются видимы даже при 0 выполнений',
    (t) async {
      final plan = Plan('Тест', {
        for (var day = 1; day <= 7; day++)
          day: [Move(knownExercises['bench']!, target: 3, goal: 5)],
      });
      await store.change((j) => j.activate(plan, d));
      final ds = store.sport!.discipline;
      expect(ds.current.planned, greaterThan(0));
      for (final size in [
        const Size(320, 568),
        const Size(360, 780),
        const Size(402, 874),
      ]) {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        addTearDown(t.view.reset);
        for (final scale in [1.0, 1.3, 2.0]) {
          await t.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(child: disciplineCard(ds, 1000)),
                ),
              ),
            ),
          );
          expect(find.text('Без новых занятий'), findsOneWidget);
          expect(find.text('Выполнить оставшиеся'), findsOneWidget);
          expect(find.text('К программам'), findsNothing);
          expect(t.takeException(), isNull);
        }
      }
      await tap(t, 'Все 26 недель');
      expect(find.textContaining('· исключена'), findsNWidgets(2));
    },
  );
  testWidgets('047 059 060 057 · Правила и целые числовые группы', (t) async {
    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: ratingRules()));
    await tap(t, 'Как учитывается сила?');
    expect(find.textContaining('5\u00a0000'), findsOneWidget);
    expect(find.textContaining('жим ногами под 45°'), findsOneWidget);
    await tap(t, 'Как учитывается сила?');
    await tap(t, 'Что будет при пропуске?');
    expect(find.textContaining('Пропуск обнуляет бонус'), findsOneWidget);
    await tap(t, 'Что будет при пропуске?');
    await tap(t, 'Когда меняется сезон?');
    expect(find.text(quarterRule), findsOneWidget);
    await store.change((_) {}, replace: Journal());
    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const RatingPage()));
    expect(find.textContaining('Рейтинг по желанию'), findsOneWidget);
    for (final title in sportDirections) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.textContaining('70%'), findsNothing);
  });
  test('163 · Цель в фунтах не ниже точного порога', () {
    diary.lb = true;
    expect(overviewWeight(16000), '≈ 35,3\u00a0фунта');
    expect(overviewWeight(17000, target: true), 'от 37,5\u00a0фунта');
    expect(grams('37,5', true), greaterThanOrEqualTo(17000));
    expect(grams('37,4', true), lessThan(17000));
  });

  testWidgets('054 · Контрольные 500 и 363 без груза, нулевая опора и 2,5 кг', (
    t,
  ) async {
    await store.change((j) {
      j.body[0] = Measure(d, 0, 72500);
      j.periods[0] = Period(d, 1, 80, 'F', [d]);
    });
    final score = store.sport!;
    for (final (id, points) in [('pull', 500), ('dip', 363)]) {
      final marks = score.marks(id);
      expect(marks.value(0).floor(), points);
      expect(marks.value(2500), greaterThan(points));
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: sportScalePage(score, id)),
      );
      expect(find.text('$points'), findsOneWidget);
      expect(find.text('200'), findsNothing);
    }
    await store.change((j) {
      j.body[0] = Measure(d, 0, 60000);
      j.periods[0] = Period(d, 1, 60, 'F', [d]);
    });
    await t.pumpWidget(
      MaterialApp(key: UniqueKey(), home: sportScalePage(store.sport!, 'pull')),
    );
    expect(find.text('200'), findsOneWidget);
  });
  testWidgets(
    '053 200 202 203 204 · Различить ближайший шаг и порог жима ногами',
    (t) async {
      final w = Session(
        d,
        [
          Move(knownExercises['bench']!, sets: [Entry(g: 75000, reps: 2)]),
          Move(
            knownExercises['legpress']!,
            sets: [Entry(g: 120000, reps: 2, loadVariant: 'press45Plates')],
          ),
        ],
        start: 3000,
        end: 63000,
      );
      await store.change((j) => j.history = [w]);
      final score = store.sport!;
      await t.pumpWidget(MaterialApp(home: sportScalePage(score, 'bench')));
      expect(find.textContaining('Следующий шаг · 80\u00a0кг'), findsOneWidget);
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: sportScalePage(score, 'legpress')),
      );
      expect(find.textContaining('637\u00a0баллов силы'), findsOneWidget);
      expect(
        find.textContaining('При 140\u00a0кг ожидается 832'),
        findsOneWidget,
      );
      await tap(t, 'Подробности');
      expect(find.text('Расчётная оценка · 637,84'), findsOneWidget);
      expect(find.text('Прогноз при 140\u00a0кг · 832,43'), findsOneWidget);
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: sportScalePage(score, 'hack')),
      );
      expect(find.textContaining('Первый рубеж'), findsOneWidget);
      expect(find.textContaining('Обойти лидера'), findsNothing);
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: const RatingPage()),
      );
      await tap(t, 'Тяга верха');
      expect(find.textContaining('Запишите рабочий подход'), findsOneWidget);
      expect(score.collected, 2);
    },
  );
  testWidgets('049 · Два разных обхвата сохраняются в одной дате и копии', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: Measurements()));
    var current = 'Масса тела';
    for (final (name, unit, value) in [
      ('Обхват бёдер', 'Вокруг бёдер и ягодиц', '96,5'),
      ('Обхват одного бедра', 'Вокруг одной ноги', '54'),
    ]) {
      await tap(t, current);
      await tap(t, name);
      current = name;
      await tap(t, 'Записать замер');
      expect(find.text(unit), findsOneWidget);
      await t.enterText(find.byType(TextField), value);
      await tap(t, 'Сохранить');
    }
    final copy = restore(backup(diary));
    expect(copy.body.singleWhere((m) => m.type == 3).value, 965);
    expect(copy.body.singleWhere((m) => m.type == 5).value, 540);
  });

  testWidgets('061 · Свободные занятия не дают дисциплину или уровень', (
    t,
  ) async {
    for (final n in [0, 1, 6, 7]) {
      await store.change((j) {
        j.periods[0] = Period(d - 55, 1, 70, 'M', [d - 55]);
        j.body[0] = Measure(d - 55, 0, 68300);
        j.history = [
          for (var i = n - 1; i >= 0; i--)
            Session(
              d - i * 7,
              [
                Move(
                  knownExercises['bench']!,
                  sets: [for (var r = 0; r < 3; r++) Entry(g: 75000, reps: 5)],
                ),
              ],
              start: 3000 + (n - i) * 90000,
              end: 63000 + (n - i) * 90000,
            ),
        ];
      });
      expect(store.sport!.discipline.q, 0);
      expect(store.sport!.elo, isNull);
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: const RatingPage()),
      );
      await t.scrollUntilVisible(
        find.text('Для дисциплины нужен день программы от 3 подходов'),
        170,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('Регулярность'), findsNothing);
      expect(find.text('0 ELO'), findsNothing);
    }
  });
  testWidgets(
    '207 · Сначала подтверждённые медали, при отсутствии сразу раскрыты цели',
    (t) async {
      for (final empty in [false, true]) {
        if (empty) await store.change((j) => j.history = []);
        await t.pumpWidget(
          MaterialApp(key: UniqueKey(), home: const RatingPage()),
        );
        await tap(t, 'Личные медали');
        expect(find.text('Получено'), empty ? findsNothing : findsOneWidget);
        expect(
          find.textContaining('Первая медаль ·'),
          empty ? findsWidgets : findsNothing,
        );
        if (!empty) await tap(t, 'Цели для первой медали');
        expect(find.textContaining('Первая медаль ·'), findsWidgets);
      }
    },
  );
  testWidgets('212 · При отказе записи возврат периодов и сохранение ввода', (
    t,
  ) async {
    final before = jsonEncode(diary);
    store.persistent = true;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(local, (
      call,
    ) async {
      if (call.method == 'save') throw PlatformException(code: 'disk-full');
      return null;
    });
    await t.pumpWidget(const MaterialApp(home: Measurements()));
    await tap(t, stamp(d));
    await t.enterText(find.byType(TextField), '68,4');
    await tap(t, 'Сохранить');
    await tap(t, 'Изменить вес и сбросить периоды');
    expect(jsonEncode(diary), before);
    expect(diary.current!.credits.single.points, 10);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      '68,4',
    );
  });
  testWidgets(
    '167 179 · Сравнение обеих сторон, отмена и возврат предыдущего дневника',
    (t) async {
      final own = jsonEncode(diary);
      final copy = Journal()..lb = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(local, (
        call,
      ) async {
        if (call.method == 'previous') {
          return {'meta': jsonEncode(copy.meta()), 'sessions': <String>[]};
        }
        if (call.method == 'file') return backup(copy);
        return null;
      });
      await t.pumpWidget(const MaterialApp(home: Settings()));
      for (final previous in [false, true]) {
        await tap(
          t,
          previous ? 'Вернуть предыдущий дневник' : 'Восстановить из копии',
        );
        expect(find.text('Сейчас'), findsOneWidget);
        expect(find.text('В копии'), findsOneWidget);
        expect(find.text('Килограммы'), findsWidgets);
        expect(find.text('Фунты'), findsWidgets);
        expect(find.text('Аккаунт на этом телефоне · Гость'), findsOneWidget);
        expect(find.text('Логин не изменится'), findsNothing);
        expect(
          find.text('Дневник из копии · Предыдущий дневник'),
          previous ? findsOneWidget : findsNothing,
        );
        expect(jsonEncode(diary), own);
        await tap(t, previous ? 'Заменить дневник' : 'Отмена');
        if (!previous) expect(jsonEncode(diary), own);
      }
      expect(diary.history, isEmpty);
      expect(diary.lb, isTrue);
    },
  );
}
