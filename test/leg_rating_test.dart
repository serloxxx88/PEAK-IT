import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/plans.dart';
import 'package:peakit/screens/sport_rating.dart';
import 'package:peakit/screens/workout_entry.dart';
import 'package:peakit/ui.dart';

final _day = today();

Journal _journal({
  int version = 4,
  int weight = 90000,
  String group = 'M',
  List<Move> moves = const [],
}) {
  final j = Journal()
    ..sportVersion = version
    ..body.add(Measure(_day, 0, weight))
    ..periods.add(Period(_day, 1, category(weight), group, [_day]));
  if (moves.isNotEmpty) {
    j.history.add(Session(_day, moves, start: 3000, end: 63000));
  }
  return j;
}

Move _move(String id, int grams, {String? variant, int? limit}) => Move(
  knownExercises[id]!,
  sets: [Entry(g: grams, reps: 1, loadVariant: variant, stackMax: limit)],
);

Future<void> _open(WidgetTester t, Widget page, {bool narrow = false}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = narrow ? const Size(320, 690) : const Size(402, 874);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: page,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(narrow ? 1.4 : 1)),
        child: child!,
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _show(WidgetTester t, Finder match) async {
  await t.scrollUntilVisible(
    match,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String label, {bool tile = false}) async {
  final match = tile
      ? find.descendant(of: find.byType(ListTile), matching: find.text(label))
      : find.text(label);
  await _show(t, match);
  await t.tap(match);
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    final old = diary;
    addTearDown(() => store.change((_) {}, replace: old));
  });

  testWidgets(
    '135,136 · у моста исключён только первый подход, второй открывает свою запись',
    (t) async {
      final bridge = _move('bridge', 0, variant: 'floorExternal');
      bridge.sets.add(Entry(g: 35000, reps: 5, loadVariant: 'floorExternal'));
      final journal = _journal(moves: [bridge]);
      expect(await store.change((_) {}, replace: journal), isTrue);
      final w = diary.history.single;
      await _open(
        t,
        Scaffold(
          body: SingleChildScrollView(
            child: Builder(builder: (c) => sportSummary(c, w)),
          ),
        ),
      );
      await _tap(t, store.sport!.name('bridge'));
      expect(
        find.text('Подход 1 · без дополнительного веса, без оценки силы'),
        findsOneWidget,
      );
      final second = find.textContaining('Подход 2 ·');
      await _show(t, second);
      expect(t.widget<Text>(second).data, contains('35'));
      await t.tap(second);
      await t.pumpAndSettle();
      final editor = t.widget<WorkoutEntry>(find.byType(WorkoutEntry));
      expect(editor.initial!.g, 35000);
      expect(editor.initial!.reps, 5);
      expect(w.work.first.g, 0);
    },
  );

  testWidgets('План показывает возможный охват по выбранной версии', (t) async {
    final plan = Plan('Ноги', {
      1: [Move(knownExercises['legpress']!)],
      3: [Move(knownExercises['legcurl']!)],
    });
    for (final v in [3, 4]) {
      expect(await store.change((_) {}, replace: _journal(version: v)), isTrue);
      await _open(
        t,
        Scaffold(body: ListView(children: [planCoverage(plan)])),
        narrow: true,
      );
      expect(
        find.text('Направления ELO в программе · ${v == 4 ? 2 : 0} из 4'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Квадрицепсы · Задняя поверхность бедра и ягодицы'),
        v == 4 ? findsOneWidget : findsNothing,
      );
      expect(
        find.textContaining('подтвердите вариант'),
        v == 4 ? findsOneWidget : findsNothing,
      );
      expect(store.sport!.collected, 0);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('3.0 и 4.0 · сравнение показывает свой каталог без активации', (
    t,
  ) async {
    final j = _journal(
      version: 3,
      moves: [
        _move('legpress', 310000, variant: 'press45Plates'),
        _move('legcurl', 85000, variant: 'proneBilateralStack'),
      ],
    );
    expect(await store.change((_) {}, replace: j), isTrue);
    final original = jsonEncode(j);
    await _open(t, const RatingPage());
    await _tap(t, 'Сравнить расчёты');
    expect(find.text('Сила · 22 упражнения'), findsOneWidget);
    expect(find.text('Присед или выпад'), findsOneWidget);
    expect(find.text('Тазобедренная тяга'), findsOneWidget);
    await _show(t, find.text('Сила · 27 упражнений'));
    expect(find.text('Собрано 2 из 4'), findsOneWidget);
    expect(find.text('Квадрицепсы'), findsOneWidget);
    expect(find.text('Задняя поверхность бедра и ягодицы'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(jsonEncode(diary), original);
    expect(store.sport!.collected, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('Мост без результата · гриф меняет только доступные цели', (
    t,
  ) async {
    final j = _journal(group: 'F', weight: 60000);
    expect(await store.change((_) {}, replace: j), isTrue);
    final original = jsonEncode(j);
    await _open(t, sportScalePage(store.sport!, 'bridge'), narrow: true);
    expect(
      find.textContaining(
        'Первый рубеж. При 10\u00a0кг ожидается 200\u00a0баллов силы',
      ),
      findsOneWidget,
    );
    await _tap(t, 'Штанга 20 кг');
    expect(
      find.textContaining(
        'Первый рубеж. При 20\u00a0кг ожидается 400\u00a0баллов силы',
      ),
      findsOneWidget,
    );
    expect(find.text('10\u00a0кг'), findsNothing);
    await _show(t, find.text('5\u00a0000'));
    expect(find.text('155\u00a0кг'), findsOneWidget);
    expect(jsonEncode(diary), original);
    expect(t.takeException(), isNull);
  });

  testWidgets('Три направления · подсказка и медаль за жим ногами', (t) async {
    final j = _journal(
      moves: [
        _move('bench', 120000),
        _move('barrow', 110000),
        _move('legpress', 310000, variant: 'press45Plates'),
      ],
    );
    expect(await store.change((_) {}, replace: j), isTrue);
    await _open(t, const RatingPage(), narrow: true);
    expect(find.text('Собрано 3 из 4'), findsOneWidget);
    expect(
      find.text(
        'Осталось одно направление · Задняя поверхность бедра и ягодицы',
      ),
      findsOneWidget,
    );
    await _tap(t, 'Личные медали');
    await _show(t, find.text('Жим ногами под 45°'));
    await _show(t, find.textContaining('Эти 14 упражнений'));
    expect(t.takeException(), isNull);
  });

  for (final narrow in [true, false]) {
    testWidgets('Предел стека и переход к альтернативам · narrow=$narrow', (
      t,
    ) async {
      final j = _journal(
        moves: [
          _move(
            'atlas168',
            100000,
            variant: 'seatedBilateralStack',
            limit: 100000,
          ),
        ],
      );
      expect(await store.change((_) {}, replace: j), isTrue);
      await _open(t, const RatingPage(), narrow: narrow);
      await _tap(t, 'Задняя поверхность бедра и ягодицы');
      await _tap(t, 'Сгибание ног сидя', tile: true);
      expect(find.textContaining('Предел стека · 100\u00a0кг'), findsOneWidget);
      expect(find.textContaining('105\u00a0кг'), findsNothing);
      await _tap(t, 'Подробности');
      expect(find.textContaining('1\u00a0883,87'), findsOneWidget);
      await _tap(t, 'Посмотреть другие упражнения группы');
      expect(find.text('Сгибание ног лёжа'), findsOneWidget);
      expect(find.text('Ягодичный мост на полу'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'Итог занятия · лидер, неуточнённая запись и доступный вес стека',
    (t) async {
      final j = _journal(
        moves: [
          _move('legpress', 310000),
          _move('legcurl', 85000, variant: 'proneBilateralStack'),
          Move(
            knownExercises['atlas168']!,
            sets: [
              for (final g in [90000, 95000])
                Entry(
                  g: g,
                  reps: 1,
                  equipment: 'A',
                  loadVariant: 'seatedBilateralStack',
                  stackMax: g == 90000 ? 100000 : null,
                ),
            ],
          ),
        ],
      );
      // The best result was on B. Today's goal must respect A's limit.
      j.history.insert(
        0,
        Session(
          _day,
          [
            Move(
              knownExercises['atlas168']!,
              sets: [
                Entry(
                  g: 102500,
                  reps: 1,
                  equipment: 'B',
                  loadVariant: 'seatedBilateralStack',
                ),
              ],
            ),
          ],
          start: 1000,
          end: 2000,
        ),
      );
      expect(await store.change((_) {}, replace: j), isTrue);
      expect(store.sport!.best['atlas168']!.equipment, 'B');
      await _open(
        t,
        Scaffold(
          body: ListView(
            children: [
              Builder(builder: (c) => sportSummary(c, j.history.last)),
            ],
          ),
        ),
        narrow: true,
      );
      await _tap(t, 'Жим ногами под 45°');
      await _show(
        t,
        find.textContaining('Уточни вариант и способ записи веса'),
      );
      await _show(t, find.textContaining('Лидер · Сгибание ног лёжа'));
      await _tap(t, 'Сгибание ног сидя');
      final target = find.textContaining(
        '100\u00a0кг → 1\u00a0883\u00a0балла силы',
      );
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      await t.pumpAndSettle();
      await _tap(t, 'Посмотреть другие упражнения группы');
      expect(find.text('Задняя поверхность бедра и ягодицы'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
