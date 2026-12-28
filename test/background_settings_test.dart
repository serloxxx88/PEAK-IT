import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/glass_settings.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/liquid_dock.dart';

void main() {
  const glass = (brightness: 69, transparency: 51, blur: 0);
  final wallpaper = find.byKey(const ValueKey('mountain-wallpaper'));

  test('Card outlines default to off and survive storage and ZIP restore', () {
    final journal = Journal();
    expect(journal.cardOutlines, isFalse);
    final old = journal.meta()..remove('cardOutlines');
    expect(store.decode(jsonEncode(old), []).cardOutlines, isFalse);
    for (final enabled in [true, false]) {
      journal.cardOutlines = enabled;
      final reopened = store.decode(jsonEncode(journal.meta()), []);
      expect(reopened.cardOutlines, enabled);
      expect(restore(backup(reopened)).cardOutlines, enabled);
    }
  });

  test(
    'Graphite keeps the legacy black key. Storage and ZIP preserve the wallpaper',
    () {
      final old = Journal().meta()..remove('background');
      final profile = DiaryStore().decode(jsonEncode(old), []);
      expect(profile.background, AppBackground.black);
      expect(profile.meta()['background'], 'black');
      expect(restore(backup(profile)).background.title, 'Графит');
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

  testWidgets(
    'High contrast overrides outlines without changing the preference',
    (t) async {
      store.data = Journal();
      store.refresh();
      await t.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(highContrast: true),
            child: Settings(),
          ),
        ),
      );
      final toggle = t.widget<Switch>(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Обводка карточек'),
          matching: find.byType(Switch),
        ),
      );
      expect(toggle.value, isTrue);
      expect(toggle.onChanged, isNull);
      expect(diary.cardOutlines, isFalse);
    },
  );

  testWidgets(
    'Graphite continues under status, header and content across routes',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(402, 874);
      t.view.padding = t.view.viewPadding = const FakeViewPadding(
        top: 24,
        bottom: 16,
      );
      addTearDown(t.view.reset);
      store.data = Journal();
      store.refresh();
      final frame = GlobalKey();
      await t.pumpWidget(RepaintBoundary(key: frame, child: const PeakItApp()));
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();

      Future<void> checkBackground(String screen) async {
        await t.runAsync(() async {
          final image = await captureImage(t.element(find.byKey(frame)));
          try {
            final pixels = (await image.toByteData())!;
            // The left margin stays clear of text, cards and floating buttons.
            for (final y in [10, 52, 220, 650]) {
              expect(
                pixels.getUint32(4 * (y * image.width + 3)),
                0x090A0DFF,
                reason: '$screen at y=$y',
              );
            }
          } finally {
            image.dispose();
          }
        });
      }

      await checkBackground('home');
      await tap(t, find.byTooltip('Поиск'));
      await checkBackground('search');
      final query = find.byKey(const ValueKey('quick-search-input'));
      for (final name in ['чёрный', 'графит']) {
        await t.enterText(query, name);
        await t.pumpAndSettle();
        expect(find.text('Фон'), findsOneWidget);
      }
      await tap(t, find.text('Фон'));
      expect(find.text('Графит'), findsOneWidget);
      await checkBackground('settings');
      final theme = Theme.of(t.element(find.text('Графит')));
      expect(theme.inputDecorationTheme.fillColor, const Color(0xFF17181D));
      expect(theme.dialogTheme.backgroundColor, const Color(0xFF202126));
      expect(theme.popupMenuTheme.color, const Color(0xFF202126));
    },
  );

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
          expect(t.widget<TextField>(field).controller!.text, 'тест');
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
        expect(find.text('Название тренировки'), findsOneWidget);
        expect(find.bySemanticsLabel('Название тренировки'), findsOneWidget);
        final name = find.byKey(const ValueKey('workout-name-input'));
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
        expect(find.text('Графит'), findsOneWidget);
        final outlines = find.text('Обводка карточек');
        await tap(t, outlines);
        expect(diary.cardOutlines, isTrue);
        await tap(t, find.text('Фон'));
        expect(find.text('Предпросмотр'), findsNothing);
        expect(find.byType(LiquidDock), findsNothing);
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
        expect(diary.cardOutlines, isTrue);
        await tap(t, outlines);
        expect(diary.cardOutlines, isFalse);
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
        await tap(t, find.text('Графит'));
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
