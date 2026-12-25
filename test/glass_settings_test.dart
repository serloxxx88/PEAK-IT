import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/glass_settings.dart';
import 'package:peakit/ui.dart';

void main() {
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
    Color color(GlassPreferences p) =>
        p.surface(base, frosted: false, selected: false);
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
    'Preview only changes the draft until Done. Back cancels and Reset restores the dock',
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
      final original = t.widget<BackdropFilter>(dock).filter;
      await t.drag(blur, const Offset(80, 0));
      await t.pumpAndSettle();
      expect(t.widget<BackdropFilter>(dock).filter, isNot(original));
      await t.drag(blur, const Offset(-400, 0));
      await t.pumpAndSettle();
      expect(dock, findsNothing);
      expect(diary.glass, defaultGlass);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(diary.glass, defaultGlass);
      await edit();
      await t.drag(blur, const Offset(-400, 0));
      await t.pumpAndSettle();
      await t.drag(find.byKey(const ValueKey('Яркость')), const Offset(65, 0));
      await t.pumpAndSettle();
      await t.drag(
        find.byKey(const ValueKey('Прозрачность')),
        const Offset(-45, 0),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Готово'));
      await t.pumpAndSettle();
      expect(diary.glass.blur, 0);
      expect(diary.glass.brightness, greaterThan(50));
      expect(diary.glass.transparency, lessThan(75));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(dock, findsNothing);
      await t.ensureVisible(find.text('Настройки'));
      await t.pumpAndSettle();
      await t.tap(find.text('Настройки'));
      await t.pumpAndSettle();
      await edit();
      expect(t.widget<Slider>(blur).value, 0);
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
