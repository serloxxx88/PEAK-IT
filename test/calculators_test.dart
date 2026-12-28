import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/calculators.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/calculators.dart';
import 'package:peakit/ui.dart';

void main() {
  test('One rep estimates and the original diary formula are independent', () {
    final values = oneRepMax(70, 3);
    expect(numText(values.mean, 1), '75,4');
    expect(numText(values.brzycki, 1), '74,1');
    expect(numText(values.epley, 1), '76,9');
    expect(numText(values.lander, 1), '75');
    expect(estimate(70000, 3), 77000);
    expect(oneRepMax(70, 1).mean, 70);
    expect(() => oneRepMax(70, 11), throwsFormatException);
  });
  test(
    'Frame boundaries, eight measurements and sex-specific step lengths',
    () {
      expect(bodyFrame(17.9, Sex.male), 'Астенический');
      expect(bodyFrame(18, Sex.male), 'Нормостенический');
      expect(bodyFrame(20, Sex.male), 'Нормостенический');
      expect(bodyFrame(15, Sex.female), 'Нормостенический');
      expect(bodyFrame(17, Sex.female), 'Нормостенический');
      expect(bodyFrame(18, Sex.female), 'Гиперстенический');
      expect(proportions(18).values.map((n) => numText(n)), [
        '117',
        '99,45',
        '81,9',
        '62,01',
        '43,29',
        '42,12',
        '39,78',
        '33,93',
      ]);
      expect(walkingStep(187, Sex.male).stepsPerKm, 1290);
      expect(walkingStep(187, Sex.female).cm, closeTo(77.231, .001));
    },
  );
  test('Four skinfolds, pulse reserve and energy use', () {
    double fat(Sex sex) => bodyFat(
      age: 30,
      sex: sex,
      abdomen: 20,
      triceps: 10,
      thigh: 15,
      suprailiac: 15,
    );
    expect(fat(Sex.male), closeTo(14.76253, .0001));
    expect(fat(Sex.female), closeTo(18.5495, .0001));
    expect(pulseZone(30, 60), (low: 138, high: 151));
    expect(() => pulseZone(70, 150), throwsFormatException);
    final energy = metabolism(
      kg: 64,
      height: 187,
      age: 18,
      activity: Activity.sedentary,
      sex: Sex.male,
    );
    expect(energy.basal, closeTo(1755.4, .001));
    expect(energy.daily.round(), 2106);
    expect(
      metabolism(
        kg: 60,
        height: 170,
        age: 30,
        activity: Activity.moderate,
        sex: Sex.female,
      ).daily,
      closeTo(2163.8, .001),
    );
    expect(trainingCalories(64, 60, 120).round(), 398);
    expect(() => trainingCalories(64, 60, 58), throwsFormatException);
  });

  for (final width in [320.0, 402.0]) {
    testWidgets('Calculator list and all results at $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      if (width == 320) {
        t.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      }
      store.data = Journal();
      store.refresh();
      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('profile-navigation-button')));
      await t.pumpAndSettle();
      Future<void> tap(String title) async {
        final target = find.text(title);
        if (target.evaluate().isEmpty) {
          await t.scrollUntilVisible(
            target,
            title == "Подбор дисков" || title == "Килограммы и фунты"
                ? -230
                : 230,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await t.ensureVisible(target.last);
        await t.pumpAndSettle();
        await t.tap(target.last);
        await t.pumpAndSettle();
      }

      await tap('Калькуляторы');
      expect(find.byType(Calculators), findsOneWidget);
      for (final (title, inputs, expected) in [
        (
          'Одноповторный максимум',
          ['70', '3'],
          ['74,1 кг', '76,9 кг', '75 кг', '75,4 кг'],
        ),
        ('Тип телосложения', ['18'], ['Нормостенический · Условная шкала']),
        ('Пропорции тела', ['18'], ['Грудь · 117 см', '99,5 см', '33,9 см']),
        ('Процент жира в теле', ['30', '20', '10', '15', '15'], ['14,8 %']),
        ('Длина шага', ['187'], ['77,6 см', '≈ 1290']),
        ('Диапазон пульса', ['30', '60'], ['138–151 уд/мин']),
        (
          'Базовый метаболизм',
          ['64', '187', '18'],
          ['2106 ккал/сутки', '1755 ккал/сутки'],
        ),
        ('Расход калорий', ['64', '60', '120'], ['398 ккал']),
        ('Подбор дисков', ['100', '20'], ['100 кг', '25 кг', '15 кг']),
        ('Килограммы и фунты', ['1,5'], ['3,307 фунт.', '0,68 кг']),
      ]) {
        await tap(title);
        await tap('Читать дальше');
        await tap('Свернуть');
        if (title == 'Килограммы и фунты') {
          final f = find.byType(TextFormField);
          expect(f, findsNWidgets(2));
          await t.enterText(f.first, '1,5');
          await t.pump();
          expect(find.text('3,307'), findsOneWidget);
          await t.enterText(f.last, '1,5');
          await t.pump();
          expect(find.text('0,68'), findsOneWidget);
          await t.enterText(f.first, '1000001');
          await t.pump();
          expect(find.text('Максимум — 1 000 000 кг'), findsOneWidget);
          expect(t.widget<TextFormField>(f.last).controller!.text, isEmpty);
          await t.enterText(f.first, '1000000');
          await t.pump();
          expect(find.text('2 204 622,622'), findsOneWidget);
          await t.tap(find.byType(BackButton));
          await t.pumpAndSettle();
          continue;
        }
        expect(find.byType(TextFormField), findsNWidgets(inputs.length));
        for (final (i, n) in inputs.indexed) {
          await t.enterText(find.byType(TextFormField).at(i), n);
        }
        await tap('Рассчитать');
        for (final value in expected) {
          expect(find.text(value), findsOneWidget, reason: title);
        }
        if (title == 'Тип телосложения') {
          await tap('Женский');
          expect(find.textContaining('Нормостенический'), findsNothing);
          await tap('Рассчитать');
          expect(
            find.text('Гиперстенический · Условная шкала'),
            findsOneWidget,
          );
        }
        if (title == 'Базовый метаболизм') {
          await tap('Физическая активность');
          await tap('Средняя');
          await tap('Рассчитать');
          expect(find.text('2721 ккал/сутки'), findsOneWidget);
        }
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: title);
      }
      expect(diary.history, isEmpty);
      expect(diary.body, isEmpty);
    });
  }

  testWidgets('Reject empty fields, invalid reps and clear stale results', (
    t,
  ) async {
    store.data = Journal()..lb = true;
    await t.pumpWidget(const MaterialApp(home: Calculators()));
    await t.tap(find.text('Одноповторный максимум'));
    await t.pumpAndSettle();
    Future<void> calculate() async {
      await t.ensureVisible(find.text('Рассчитать'));
      await t.tap(find.text('Рассчитать'));
      await t.pumpAndSettle();
    }

    await calculate();
    expect(find.text('Заполните поле'), findsNWidgets(2));
    await t.enterText(find.byType(TextFormField).first, '70');
    await t.enterText(find.byType(TextFormField).last, '3');
    await calculate();
    expect(find.text('75,4 фунт.'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).last, '3,5');
    await calculate();
    expect(find.text('75,4 фунт.'), findsNothing);
    expect(find.text('Нужно целое число'), findsOneWidget);
  });
}
