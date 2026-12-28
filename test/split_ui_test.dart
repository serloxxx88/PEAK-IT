import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/sport_rating.dart';
import 'package:peakit/ui.dart' hide split;

import 'sport_transition_v4_test.dart' show april, bench, split, workout;

// Sunday and Monday straddle a quarter. The optional second category opens
// at noon on Monday, between a free session and the scheduled one.
Journal _journal({int sets = 3, bool categoryChange = false}) {
  final j = split();
  if (!categoryChange) j.periods.removeLast();
  final plan = Plan('Верх и низ', {
    7: [bench()],
    1: [Move(knownExercises['squat']!, target: sets, goal: 5)],
  });
  j.activate(plan, april - 1);
  j.history.add(workout(april - 1, 12, plan: plan));
  return j;
}

Session _squats(int hour, {Plan? plan, int sets = 3}) {
  final session = workout(april, hour, plan: plan);
  session.moves[0] = Move(
    knownExercises['squat']!,
    sets: List.generate(sets, (_) => Entry(g: 80000, reps: 5)),
  );
  return session;
}

Future<void> _summary(WidgetTester t, Journal j, {bool narrow = false}) async {
  store.data = j;
  store.sport = sportReplay(j, april);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = narrow ? const Size(320, 690) : const Size(402, 874);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Builder(builder: (c) => sportSummary(c, j.history.last)),
        ),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(narrow ? 1.4 : 1)),
        child: child!,
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  setUp(() {
    final old = diary, score = store.sport;
    addTearDown(() {
      store.data = old;
      store.sport = score;
    });
  });

  testWidgets('Верх → низ · две даты, полная награда и вторая ступень серии', (
    t,
  ) async {
    final j = _journal();
    j.history.add(_squats(14, plan: j.plans.single));
    await _summary(t, j);
    expect(find.text('+21'), findsNWidgets(2));
    expect(
      find.textContaining('${stamp(april - 1)} → ${stamp(april)}'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Полная награда · +21 за день, серия 2'),
      findsOneWidget,
    );
    expect(find.textContaining('за серию +1'), findsOneWidget);
    expect(find.textContaining('сброшена'), findsNothing);
    expect(sportTrainingRules, contains('от 50%'));
    expect(sportTrainingRules, contains('1–2 рабочих подхода'));
  });

  testWidgets('Корректировка вечерней записью · −7 за занятие, +8 за дату', (
    t,
  ) async {
    final j = _journal();
    j.history.addAll([_squats(9), workout(april, 15)]);
    await _summary(t, j, narrow: true);
    expect(t.widget<Text>(find.text('-7')).style!.color, red);
    expect(find.textContaining('Пересчёт за день · +15 → +8'), findsOneWidget);
    expect(find.textContaining('100% · грудь'), findsOneWidget);
    expect(
      find.textContaining('Повтор групп · +8 за день, серия сброшена'),
      findsOneWidget,
    );
    expect(find.textContaining('Доплата за план'), findsNothing);
  });

  testWidgets('Короткий план · серия сохранена, без сообщения о сбросе', (
    t,
  ) async {
    final j = _journal(sets: 2);
    j.history.add(_squats(14, plan: j.plans.single, sets: 2));
    await _summary(t, j, narrow: true);
    expect(
      find.textContaining('Короткий план · +8 за день, серия сохранена'),
      findsOneWidget,
    );
    expect(find.textContaining('сброшена'), findsNothing);
  });

  testWidgets('Второе занятие дополняет короткий план до полной награды', (
    t,
  ) async {
    final j = _journal(sets: 2);
    j.history.addAll([
      _squats(9, plan: j.plans.single, sets: 2),
      _squats(14, sets: 1),
    ]);
    await _summary(t, j);
    expect(find.text('+13'), findsNWidgets(2));
    expect(find.textContaining('Пересчёт за день · +8 → +21'), findsOneWidget);
    expect(find.textContaining('Доплата за план'), findsNothing);
    expect(find.textContaining('серия 2'), findsOneWidget);
  });

  testWidgets('Две категории за дату · доплата и одно сравнение в истории', (
    t,
  ) async {
    final j = _journal(categoryChange: true);
    j.history.addAll([_squats(9), _squats(14, plan: j.plans.single)]);
    await _summary(t, j);
    expect(find.text('+6'), findsOneWidget);
    expect(find.text('+21'), findsOneWidget);
    expect(find.textContaining('Доплата за план'), findsOneWidget);
    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const RatingPage()));
    await t.pumpAndSettle();
    final history = find.text('История рейтинга');
    await t.scrollUntilVisible(
      history,
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(history);
    await t.pumpAndSettle();
    expect(
      find.textContaining('${stamp(april - 1)} → ${stamp(april)}'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Полная награда · +21 за день, серия 2'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('Версия 3.0 сохраняет старое правило соседних дней', (t) async {
    final j = _journal()..sportVersion = 3;
    j.history.add(_squats(14, plan: j.plans.single));
    await _summary(t, j);
    expect(find.text('+8'), findsNWidgets(2));
    expect(find.textContaining('бонусная серия сброшена'), findsOneWidget);
    expect(find.textContaining('Совпадение'), findsNothing);
    expect(sportTrainingRules, isNot(contains('50%')));
  });
}
