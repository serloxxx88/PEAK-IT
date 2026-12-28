import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/screens/workout_entry.dart';
import 'package:peakit/screens/workout_options.dart';
import 'package:peakit/ui.dart';

void main() {
  final fields = find.byType(TextField);
  final weight = fields.first;
  final input = find.byType(WorkoutEntry);
  late List<Entry> saves;
  setUp(() {
    final before = store.data;
    addTearDown(() {
      store.data = before;
      store.refresh();
    });
    final d = today();
    store.data = Journal()
      ..sportVersion = 4
      ..body.add(Measure(d, 0, 90000))
      ..periods.add(Period(d, 1, 90, 'M', [d]));
    store.refresh();
    saves = [];
  });

  Future<void> open(
    WidgetTester t,
    String id, {
    Entry? old,
    Entry? previous,
    bool narrow = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = narrow ? const Size(320, 640) : const Size(402, 874);
    addTearDown(t.view.reset);
    final move = Move(knownExercises[id]!, goal: 8, sets: [?old, ?previous]);
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 1.45 : 1)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              child: const Text('Ввести'),
              onPressed: () => push(
                c,
                WorkoutEntry(
                  move: move,
                  initial: old,
                  editing: old != null,
                  onSave: (a) async {
                    final j = Journal()..sportVersion = diary.sportVersion;
                    j.history.add(
                      Session(
                        today(),
                        [
                          Move(move.ex, sets: [a]),
                        ],
                        start: 1000,
                        end: 5000,
                      ),
                    );
                    validate(j);
                    saves.add(a);
                    return true;
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Ввести'));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String title) async {
    final target = find.text(title).last;
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  String variantName(String? code, {bool chosen = false}) => switch (code) {
    'press45Plates' when chosen => '45° · Блины с двух сторон, без каретки',
    'floorBar20' => 'Штанга · гриф 20 кг',
    _ => legVariantLabels[code] ?? code ?? 'Уточнить вариант',
  };
  Future<void> choose(WidgetTester t, String code, {String? from}) async {
    await tap(t, variantName(from, chosen: true));
    await tap(t, variantName(code));
  }

  testWidgets(
    'Платформы · формат подтверждается явно, контроль привязан к установке',
    (t) async {
      for (final (id, variant, kg) in [
        ('legpress', 'press45Plates', '310'),
        ('hack', 'hackSledPlates', '210'),
      ]) {
        await open(t, id, narrow: true);
        expect(
          find.text('Без подтверждения подход сохранится без оценки силы.'),
          findsOneWidget,
        );
        await t.enterText(weight, kg);
        await choose(t, variant);
        expect(find.text('Контрольный подход'), findsOneWidget);
        expect(find.text('Название тренажёра'), findsNothing);
        await tap(t, 'Контрольный подход');
        expect(find.text('Назовите тренажёр для сравнения'), findsOneWidget);
        await tap(t, 'Добавить подход');
        expect(saves.length, id == 'hack' ? 2 : 0);
        final machine = find.widgetWithText(TextField, 'Название тренажёра');
        await t.ensureVisible(machine);
        await t.enterText(machine, 'A1');
        await t.pumpAndSettle();
        expect(
          t
              .widget<CheckboxListTile>(
                find.widgetWithText(CheckboxListTile, 'Контрольный подход'),
              )
              .value,
          isTrue,
        );
        await tap(t, 'Добавить подход');
        final result = saves.last;
        expect(
          (result.loadVariant, result.g, result.control, result.equipment),
          (variant, int.parse(kg) * 1000, true, 'A1'),
        );
        await open(t, id, previous: result);
        expect(find.text(variantName(variant, chosen: true)), findsOneWidget);
        await choose(t, 'other', from: variant);
        await tap(t, 'Добавить подход');
        expect(saves.last.loadVariant, 'other');
        expect(saves.last.control, isFalse);
        expect(result.loadVariant, variant);
      }
    },
  );

  testWidgets(
    'Мост · вес можно пропустить, штанга округляется только при зачёте',
    (t) async {
      await open(t, 'bridge');
      await choose(t, 'floorExternal');
      expect(find.text('Без груза запишем только повторы'), findsOneWidget);
      await tap(t, 'Добавить подход');
      expect(saves.last.g, 0);
      await open(t, 'bridge');
      await t.enterText(weight, '182,5');
      await choose(t, 'floorBar20');
      expect(find.text('В зачёт силы · 180 кг'), findsOneWidget);
      await tap(t, 'Добавить подход');
      expect((saves.last.g, saves.last.inputWeight), (182500, '182,5'));
      await open(t, 'bridge', old: saves.last);
      await t.enterText(weight, '17,5');
      await t.pumpAndSettle();
      expect(
        find.text('Для рейтинга нужен общий вес от 20 кг'),
        findsOneWidget,
      );
      await choose(t, 'floorExternal', from: 'floorBar20');
      await tap(t, 'Сохранить');
      expect((saves.last.g, saves.last.loadVariant), (17500, 'floorExternal'));

      diary.sportVersion = 3;
      store.refresh();
      await open(
        t,
        'bridge',
        old: Entry(
          g: 180000,
          reps: 8,
          loadVariant: 'floorBar20',
          equipment: 'Гриф',
          control: true,
        ),
      );
      await t.enterText(weight, '17,5');
      await tap(t, 'Сохранить');
      expect(
        (saves.last.g, saves.last.loadVariant, saves.last.control),
        (17500, 'floorBar20', false),
      );
    },
  );

  testWidgets(
    'Стек · единица, предел и исходный ввод переживают правки и смену версии',
    (t) async {
      await open(t, 'atlas168', narrow: true);
      await choose(t, 'seatedBilateralStack');
      expect(find.text('Маркировка блока'), findsNothing);
      await tap(t, 'Вес, кг');
      await tap(t, 'Фунты');
      await t.enterText(weight, '100');
      final limit = find.widgetWithText(TextField, 'Предел стека, фунт.');
      await t.ensureVisible(limit);
      await t.enterText(limit, '99');
      await tap(t, 'Добавить подход');
      expect(saves, isEmpty);
      expect(find.textContaining('не меньше рабочего веса'), findsOneWidget);
      await t.enterText(limit, '200');
      await t.pumpAndSettle();
      await tap(t, 'Вес, фунт.');
      await tap(t, 'Килограммы');
      expect(find.text('45,359'), findsOneWidget);
      await tap(t, 'Добавить подход');
      final a = saves.single;
      expect(
        (a.g, a.inputWeight, a.inputLb, a.stackMax),
        (45359, '100', true, 90718),
      );
      await open(t, 'atlas168', old: a);
      await tap(t, 'Вес, фунт.');
      await tap(t, 'Килограммы');
      expect(find.text('90,718'), findsOneWidget);
      await tap(t, 'Сохранить');
      expect(saves.last.toJson(), a.toJson());
      for (final v in [2, 3]) {
        diary.sportVersion = v;
        store.refresh();
        await open(t, 'atlas168', old: a);
        expect(find.text('Сидя · общий стек'), findsNothing);
        await t.enterText(weight, '101');
        await tap(t, 'Сохранить');
        final edit = saves.last;
        expect(
          (
            edit.inputWeight,
            edit.inputLb,
            edit.g,
            edit.stackMax,
            edit.loadVariant,
          ),
          ('101', true, 45813, 90718, 'seatedBilateralStack'),
        );
      }
    },
  );

  testWidgets('Номер плиты без массы не превращается в кг при смене варианта', (
    t,
  ) async {
    await open(t, 'legcurl');
    await t.enterText(weight, '85');
    await choose(t, 'plateNumber');
    expect(t.widget<TextField>(weight).controller!.text, isEmpty);
    expect(find.byTooltip('Единица веса'), findsNothing);
    await t.enterText(weight, '7,5');
    await tap(t, 'Добавить подход');
    expect(saves, isEmpty);
    await t.enterText(weight, '7');
    await tap(t, 'Добавить подход');
    final a = saves.single;
    expect(
      (a.inputWeight, a.inputLb, a.g, a.loadVariant),
      ('7', null, 0, 'plateNumber'),
    );
    diary.sportVersion = 3;
    store.refresh();
    await open(t, 'legcurl', old: a);
    await tap(t, 'Сохранить');
    expect(saves.last.toJson(), a.toJson());
    diary.sportVersion = 4;
    store.refresh();
    await open(t, 'legcurl', old: a);
    await choose(t, 'proneBilateralStack', from: 'plateNumber');
    expect(t.widget<TextField>(weight).controller!.text, isEmpty);
    await t.enterText(weight, '85');
    await tap(t, 'Сохранить');
    expect(
      (saves.last.g, saves.last.loadVariant),
      (85000, 'proneBilateralStack'),
    );
  });

  testWidgets(
    'Старые и неизвестные варианты сохраняются. Снять подтверждение можно отдельно',
    (t) async {
      final old = Entry(g: 310000, reps: 8, at: 4000, eloV2: false);
      await open(t, 'legpress', old: old);
      expect(
        find.text('Уточните вариант и способ записи веса'),
        findsOneWidget,
      );
      expect(find.textContaining('исправьте его вручную'), findsOneWidget);
      await tap(t, 'Сохранить');
      expect(saves.single.toJson(), old.toJson());
      await open(t, 'legpress', old: old);
      await choose(t, 'press45Plates');
      await t.pageBack();
      await t.pumpAndSettle();
      expect(input, findsNothing);
      expect(saves.length, 1);
      expect(old.loadVariant, isNull);
      await open(t, 'legpress', old: old);
      await choose(t, 'press45Plates');
      await tap(t, 'Сохранить');
      final confirmed = saves.last;
      expect(
        (confirmed.at, confirmed.eloV2, confirmed.loadVariant),
        (4000, false, 'press45Plates'),
      );
      await open(t, 'legpress', old: confirmed);
      await choose(t, 'Снять подтверждение', from: 'press45Plates');
      await tap(t, 'Сохранить');
      expect(saves.last.toJson(), old.toJson());
      final future = Entry(
        g: 310000,
        reps: 8,
        loadVariant: 'futureMachine',
        control: true,
      );
      await open(t, 'legpress', old: future);
      await tap(t, 'Сохранить');
      expect(saves.last.toJson(), future.toJson());
      expect(setRanges([old, confirmed, old, future]), hasLength(4));
    },
  );

  testWidgets(
    '127, 114, 122 · из номера плиты в массу без подмены значения или отмены подхода',
    (t) async {
      await open(t, 'legcurl');
      await choose(t, 'plateNumber');
      await t.enterText(weight, '6');
      await t.enterText(fields.at(1), '12');
      final high = find.byKey(const ValueKey('effort-high'));
      await t.ensureVisible(high);
      await t.pumpAndSettle();
      await t.tap(high);
      await t.pumpAndSettle();
      expect(find.text('Плита №6 · без оценки силы'), findsOneWidget);
      await tap(t, 'Указать вес в кг');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.widget<TextField>(weight).controller!.text, '6');
      await tap(t, 'Указать вес в кг');
      await tap(t, legVariantLabels['proneBilateralStack']!);
      expect(t.widget<TextField>(weight).controller!.text, isEmpty);
      expect(t.widget<TextField>(weight).focusNode!.hasFocus, isTrue);
      expect(t.widget<TextField>(fields.at(1)).controller!.text, '12');
      await t.enterText(weight, '42,5');
      await tap(t, 'Добавить подход');
      expect(
        (saves.single.g, saves.single.effort, saves.single.reps),
        (42500, Effort.high, 12),
      );
    },
  );
}
