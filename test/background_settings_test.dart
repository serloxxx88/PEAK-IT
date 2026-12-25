import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/glass_settings.dart';
import 'package:peakit/ui.dart';

void main() {
  const glass = (brightness: 69, transparency: 51, blur: 0);
  final wallpaper = find.byKey(const ValueKey('mountain-wallpaper'));

  test(
    'Existing profiles stay black. Storage and ZIP preserve the wallpaper',
    () {
      final old = Journal().meta()..remove('background');
      final profile = DiaryStore().decode(jsonEncode(old), []);
      expect(profile.background, AppBackground.black);
      profile.glass = glass;
      profile.background = AppBackground.mountain;
      final reopened = DiaryStore().decode(jsonEncode(profile.meta()), []);
      expect(reopened.background, AppBackground.mountain);
      final imported = restore(backup(reopened));
      expect(imported.background, AppBackground.mountain);
      expect(imported.glass, glass);
      final newer = imported.meta()..['background'] = 'future';
      expect(
        DiaryStore().decode(jsonEncode(newer), []).background,
        AppBackground.black,
      );
    },
  );

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  for (final size in [const Size(320, 640), const Size(402, 874)]) {
    testWidgets(
      'Wallpaper stays in place above the keyboard at ${size.width}',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        t.view.padding = const FakeViewPadding(top: 24, bottom: 15);
        t.view.viewPadding = t.view.padding;
        addTearDown(t.view.reset);
        store.data = Journal()..background = AppBackground.mountain;
        store.refresh();
        await t.pumpWidget(const PeakItApp());
        await t.pump(const Duration(seconds: 2));
        await t.pumpAndSettle();

        Future<void> checkKeyboard(Finder field) async {
          expect(wallpaper, findsOneWidget);
          final backdrop = t.getRect(wallpaper);
          await t.tap(field);
          t.view.viewInsets = const FakeViewPadding(bottom: 220);
          t.view.padding = const FakeViewPadding(top: 24);
          await t.pumpAndSettle();
          expect(t.getRect(wallpaper), backdrop);
          expect(t.getBottomLeft(field).dy, lessThan(size.height - 220));
          expect(field.hitTestable(), findsOneWidget);
          await t.enterText(field, 'тест');
          await t.pumpAndSettle();
          expect(t.getRect(wallpaper), backdrop);
          FocusManager.instance.primaryFocus?.unfocus();
          t.view.resetViewInsets();
          t.view.padding = t.view.viewPadding;
          await t.pumpAndSettle();
          expect(t.getRect(wallpaper), backdrop);
          expect(field.hitTestable(), findsOneWidget);
        }

        final backdrop = t.getRect(wallpaper);
        await tap(t, find.byTooltip('Поиск'));
        expect(t.getRect(wallpaper), backdrop);
        await checkKeyboard(find.byKey(const ValueKey('quick-search-input')));
        await back(t);
        await tap(t, find.text('Начать тренировку'));
        final name = find.widgetWithText(TextField, 'Название тренировки');
        await t.ensureVisible(name);
        await t.pumpAndSettle();
        await checkKeyboard(name);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      'Wallpaper preview, cancel, save, scroll and reset at ${size.width}',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        t.view.padding = const FakeViewPadding(top: 24, bottom: 15);
        t.view.viewPadding = t.view.padding;
        addTearDown(t.view.reset);
        store.data = Journal()..glass = glass;
        store.refresh();
        await t.pumpWidget(const PeakItApp());
        await t.pump(const Duration(seconds: 2));
        await t.pumpAndSettle();
        expect(wallpaper, findsNothing);
        await tap(t, find.byKey(const ValueKey('profile-navigation-button')));
        await t.drag(
          find.byType(ListView).hitTestable().first,
          const Offset(0, -900),
        );
        await t.pumpAndSettle();
        await tap(t, find.text('Настройки'));
        expect(find.text('Чёрный'), findsOneWidget);
        await tap(t, find.text('Фон'));
        await tap(t, find.text('Скала'));
        expect(wallpaper, findsOneWidget);
        expect(diary.background, AppBackground.black);
        await back(t);
        expect(wallpaper, findsNothing);
        await tap(t, find.text('Фон'));
        await tap(t, find.text('Скала'));
        await tap(t, find.text('Готово'));
        expect(diary.background, AppBackground.mountain);
        expect(diary.glass, glass);
        expect(wallpaper, findsOneWidget);
        await back(t);
        expect(wallpaper, findsOneWidget);
        await t.drag(
          find.byKey(const ValueKey('navigation-pages')),
          Offset(size.width * .84, 0),
        );
        await t.pumpAndSettle();
        expect(find.byTooltip('Следующий месяц').hitTestable(), findsOneWidget);
        final rect = t.getRect(wallpaper);
        await t.drag(
          find.byKey(const PageStorageKey('home-scroll-view')),
          const Offset(0, -320),
        );
        await t.pumpAndSettle();
        expect(t.getRect(wallpaper), rect);
        expect(find.byType(BackdropFilter), findsNothing);
        await tap(t, find.byTooltip('Поиск'));
        await t.enterText(
          find.byKey(const ValueKey('quick-search-input')),
          'скала',
        );
        await t.pumpAndSettle();
        await tap(t, find.text('Фон'));
        await tap(t, find.text('Чёрный'));
        expect(wallpaper, findsNothing);
        expect(diary.background, AppBackground.mountain);
        await tap(t, find.text('Готово'));
        expect(diary.background, AppBackground.black);
        expect(diary.glass, glass);
        expect(wallpaper, findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'A failed save rolls back the profile but allows retry with the same preview',
    (t) async {
      store.persistent = false;
      await store.change((_) {}, replace: Journal()..glass = glass);
      final messenger = t.binding.defaultBinaryMessenger;
      var writes = 0;
      messenger.setMockMethodCallHandler(local, (call) async {
        expect(call.method, 'save');
        if (++writes == 1) throw PlatformException(code: 'disk-full');
        return null;
      });
      store.persistent = true;
      addTearDown(() {
        store.persistent = false;
        messenger.setMockMethodCallHandler(local, null);
      });
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => push(context, const BackgroundSettings()),
              child: const Text('Выбрать'),
            ),
          ),
        ),
      );
      await tap(t, find.text('Выбрать'));
      await tap(t, find.text('Скала'));
      await tap(t, find.text('Готово'));
      expect(diary.background, AppBackground.black);
      expect(wallpaper, findsOneWidget);
      await tap(t, find.text('Готово'));
      expect(diary.background, AppBackground.mountain);
      expect(diary.glass, glass);
      expect(writes, 2);
      expect(find.text('Выбрать'), findsOneWidget);
    },
  );
}
