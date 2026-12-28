import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/glass_settings.dart';
import 'package:peakit/ui.dart';

void main() {
  testWidgets('Solid glass keeps a distinct selection and skips all filters', (
    t,
  ) async {
    for (final (highContrast, values) in [
      (true, defaultGlass),
      (true, (brightness: 100, transparency: 100, blur: 0)),
      (false, (brightness: 50, transparency: 0, blur: 50)),
      (false, (brightness: 50, transparency: 0, blur: 0)),
    ]) {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(highContrast: highContrast),
            child: GlassStyle(
              values: values,
              child: const GlassPanel(
                frosted: true,
                child: GlassPanel(
                  selection: true,
                  tint: Color(0x30FFFFFF),
                  child: Text('Главная'),
                ),
              ),
            ),
          ),
        ),
      );
      final fills = t
          .widgetList<Material>(find.byType(Material))
          .map((m) => m.color!)
          .toList();
      expect(fills, hasLength(2));
      expect(fills.first.a, 1);
      expect(fills.last.a, 1);
      expect(fills.first, isNot(fills.last));
      for (final fill in fills) {
        expect(
          1.05 / (fill.computeLuminance() + .05),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(find.byType(BackdropFilter), findsNothing);
    }
  });

  testWidgets('Diary panels ignore glass brightness, blur and transparency', (
    t,
  ) async {
    const key = ValueKey('diary-panel');
    Future<List<int>?> sample(GlassPreferences values) async {
      await t.pumpWidget(
        MaterialApp(
          home: GlassStyle(
            values: values,
            child: Center(
              child: RepaintBoundary(
                key: key,
                child: contentPanel(
                  child: const SizedBox(width: 120, height: 48),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(GlassPanel), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);
      return t.runAsync(() async {
        final image = await captureImage(t.element(find.byKey(key)));
        try {
          return (await image.toByteData())!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      });
    }

    final pixels = await sample(defaultGlass);
    expect(pixels, isNotEmpty);
    expect(pixels![4 * (24 * 120 + 60) + 3], 255);
    expect(await sample((brightness: 100, transparency: 100, blur: 0)), pixels);
  });

  test(
    'Old profiles use the original glass and preferences survive storage and ZIP',
    () {
      final old = Journal().toJson()..remove('glass');
      final profile = Journal.read(old);
      expect(profile.glass, defaultGlass);
      profile.glass = (brightness: 100, transparency: 31, blur: 0);
      expect(store.decode(jsonEncode(profile.meta()), []).glass, profile.glass);
      expect(restore(backup(profile)).glass, profile.glass);
      profile.glass = (brightness: 50, transparency: 101, blur: 50);
      expect(() => validate(profile), throwsFormatException);
    },
  );

  test('Light, opacity and blur can be controlled independently', () {
    const base = Color(0x4053575D);
    Color color(GlassPreferences p) => p.surface(base, selected: false);
    expect(color(defaultGlass), base);
    expect(
      color((brightness: 0, transparency: 75, blur: 50)).r,
      lessThan(base.r),
    );
    expect(
      color((brightness: 100, transparency: 75, blur: 50)).r,
      greaterThan(base.r),
    );
    expect(color((brightness: 50, transparency: 0, blur: 50)).a, 1);
    expect(color((brightness: 50, transparency: 100, blur: 50)).a, 0);
    expect(color((brightness: 50, transparency: 75, blur: 0)), base);
  });

  testWidgets(
    '154 · прозрачность при нулевом размытии, отмена, сохранение и сброс',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 866);
      addTearDown(t.view.reset);
      store.data = Journal();
      store.refresh();
      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      final dock = find.byKey(const ValueKey('dock-backdrop'));
      expect(dock, findsOneWidget);
      await t.tap(find.byKey(const ValueKey('profile-navigation-button')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Настройки'));
      await t.pumpAndSettle();
      await t.tap(find.text('Настройки'));
      await t.pumpAndSettle();
      Future<void> edit() async {
        await t.tap(find.text('Liquid Glass'));
        await t.pumpAndSettle();
        expect(find.byType(Slider), findsNWidgets(3));
      }

      await edit();
      final blur = find.byKey(const ValueKey('Размытие'));
      final opacity = find.byKey(const ValueKey('Прозрачность'));
      void checkFill(double alpha) {
        for (final key in ['navigation-glass', 'dock-search']) {
          final panel = find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Material),
          );
          expect(t.widget<Material>(panel.first).color!.a, alpha, reason: key);
        }
      }

      final original = t.widget<BackdropFilter>(dock).filter;
      await t.drag(blur, const Offset(80, 0));
      await t.pumpAndSettle();
      expect(t.widget<BackdropFilter>(dock).filter, isNot(original));
      await t.drag(blur, const Offset(-400, 0));
      await t.pumpAndSettle();
      checkFill(GlassPanel.rail.a);
      await t.drag(opacity, const Offset(-400, 0));
      await t.pumpAndSettle();
      checkFill(1);
      expect(t.widget<Slider>(opacity).value, 0);
      expect(t.widget<Slider>(blur).value, 0);
      expect(dock, findsNothing);
      expect(diary.glass, defaultGlass);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(diary.glass, defaultGlass);
      await edit();
      await t.drag(blur, const Offset(-400, 0));
      await t.pumpAndSettle();
      await t.drag(find.byKey(const ValueKey('Яркость')), const Offset(400, 0));
      await t.pumpAndSettle();
      await t.drag(opacity, const Offset(400, 0));
      await t.pumpAndSettle();
      expect(t.widget<Slider>(opacity).value, 100);
      checkFill(0);
      expect(diary.glass, defaultGlass);
      await t.tap(find.text('Готово'));
      await t.pumpAndSettle();
      expect(diary.glass, (brightness: 100, transparency: 100, blur: 0));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      checkFill(0);
      await t.ensureVisible(find.text('Настройки'));
      await t.pumpAndSettle();
      await t.tap(find.text('Настройки'));
      await t.pumpAndSettle();
      await edit();
      expect(t.widget<Slider>(blur).value, 0);
      expect(t.widget<Slider>(opacity).onChanged, isNotNull);
      expect(find.text('Выкл.'), findsNothing);
      final blurControl = find.semantics.byLabel('Размытие');
      for (final value in [1, 0, 1, 0]) {
        if (value == 1) {
          t.semantics.increase(blurControl);
        } else {
          t.semantics.decrease(blurControl);
        }
        await t.pumpAndSettle();
        expect(t.widget<Slider>(blur).value, value);
        expect(t.widget<Slider>(opacity).value, 100);
        checkFill(0);
      }
      t.semantics.decrease(find.semantics.byLabel('Прозрачность'));
      await t.pumpAndSettle();
      expect(t.widget<Slider>(opacity).value, 99);
      expect(diary.glass.transparency, 100);
      await t.ensureVisible(find.text('По умолчанию'));
      await t.pumpAndSettle();
      await t.tap(find.text('По умолчанию'));
      await t.pumpAndSettle();
      expect(dock, findsOneWidget);
      await t.tap(find.text('Готово'));
      await t.pumpAndSettle();
      expect(diary.glass, defaultGlass);
    },
  );

  testWidgets('Compact preview respects high contrast and large text', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            highContrast: true,
            textScaler: TextScaler.linear(1.3),
          ),
          child: const GlassSettings(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    expect(t.takeException(), isNull);
  });
}
