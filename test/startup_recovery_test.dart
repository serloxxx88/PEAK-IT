import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/access.dart';
import 'package:peakit/screens/navigation_shell.dart';
import 'package:peakit/ui.dart';

void main() {
  testWidgets(
    'A damaged guest diary can be recovered after switching profiles',
    (t) async {
      var active = false;
      var meta = 'broken';
      var attempts = 0;
      final copy = backup(Journal()..name = 'Мой дневник');
      rootBundle.evict('assets/rating_rules_v1.json');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(local, (
        call,
      ) async {
        switch (call.method) {
          case 'currentProfile':
            return null;
          case 'open':
            expect(call.arguments, 'guest');
            return {'meta': meta, 'sessions': []};
          case 'file':
            return copy;
          case 'activateProfile':
            expect(call.arguments['id'], 'guest');
            active = true;
            return true;
          case 'save':
            expect(active, isTrue);
            expect(call.arguments['owner'], 'guest');
            expect(call.arguments['replace'], true);
            if (++attempts == 1) throw PlatformException(code: 'disk-full');
            meta = call.arguments['meta'];
            return true;
          case 'signOut':
            expect(call.arguments, 'guest');
            active = false;
            return true;
          default:
            fail(call.method);
        }
      });
      await store.open();
      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      Future<void> tap(String text) async {
        final button = find.text(text);
        await t.ensureVisible(button);
        await t.tap(button);
        // The login button keeps spinning under both recovery dialogs.
        await t.pump();
        await t.pump(const Duration(milliseconds: 450));
        await t.pump();
      }

      await tap('Продолжить без аккаунта');
      await tap('Отмена');
      expect(active, isFalse);
      expect(attempts, 0);
      for (final retry in [false, true]) {
        await tap('Продолжить без аккаунта');
        await tap('Выбрать копию');
        expect(active, isFalse);
        await tap('Заменить дневник');
        expect(active, retry);
        if (!retry) {
          expect(meta, 'broken');
          expect(store.profile, isNull);
        }
      }
      expect(find.byType(NavigationShell), findsOneWidget);
      expect(diary.name, 'Мой дневник');
      await t.pumpWidget(const SizedBox.shrink());
      store.pulse?.cancel();
    },
  );

  for (final switchAccount in [true, false]) {
    testWidgets('Unreadable active journal, switch account=$switchAccount', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = switchAccount
          ? const Size(390, 844)
          : const Size(320, 640);
      addTearDown(t.view.reset);
      addTearDown(() => store.pulse?.cancel());
      const owner = 'broken';
      var signedOut = false;
      var meta = '{broken';
      var attempts = 0;
      final copy = Journal()..name = 'Из копии';
      var bytes = Uint8List(200);
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(local, (
        call,
      ) async {
        switch (call.method) {
          case 'currentProfile':
            return signedOut ? null : {'id': owner, 'login': 'Runner'};
          case 'open':
            if (call.arguments == 'guest') {
              return {
                'meta': jsonEncode((Journal()..name = 'Гость').meta()),
                'sessions': [],
              };
            }
            expect(call.arguments, owner);
            return {'meta': meta, 'sessions': []};
          case 'signOut':
            expect(call.arguments, owner);
            signedOut = true;
            return true;
          case 'activateProfile':
            expect(call.arguments['id'], 'guest');
            return true;
          case 'file':
            return bytes;
          case 'previous':
            expect(call.arguments, owner);
            return {'meta': jsonEncode(copy.meta()), 'sessions': []};
          case 'save':
            attempts++;
            expect(call.arguments['owner'], owner);
            expect(call.arguments['replace'], true);
            expect(call.arguments['reset'], false);
            if (attempts == 1) throw PlatformException(code: 'disk-full');
            meta = call.arguments['meta'];
            return true;
          default:
            fail(call.method);
        }
      });
      rootBundle.evict('assets/rating_rules_v1.json');
      await store.open();
      expect(store.error, isNotNull);
      await t.pumpWidget(const PeakItApp());
      Future<void> tap(String text) async {
        final button = find.text(text);
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pumpAndSettle();
      }

      await tap('Повторить');
      expect(store.error, isNotNull);
      expect(attempts, 0);
      if (switchAccount) {
        await tap('Выбрать другой профиль');
        expect(signedOut, isTrue);
        expect(find.byType(AccessScreen), findsOneWidget);
        expect(store.error, isNull);
        await tap('Продолжить без аккаунта');
        expect(diary.name, 'Гость');
        expect(attempts, 0);
        expect(meta, '{broken');
      } else {
        await tap('Восстановить из копии');
        expect(find.text('Заменить дневник'), findsNothing);
        bytes = backup(copy);
        await tap('Восстановить из копии');
        expect(find.textContaining('Из копии'), findsOneWidget);
        expect(find.text('Текущий дневник не читается'), findsOneWidget);
        expect(find.text('Аккаунт на этом телефоне · Runner'), findsOneWidget);
        expect(find.text('Логин не изменится'), findsOneWidget);
        await tap('Отмена');
        expect(attempts, 0);
        await tap('Восстановить из копии');
        await tap('Заменить дневник');
        expect(meta, '{broken');
        expect(store.error, isNotNull);
        await tap('Вернуть предыдущий дневник');
        await tap('Заменить дневник');
        expect(attempts, 2);
        expect(store.error, isNull);
        expect(diary.name, copy.name);
        expect(store.profile!.id, owner);
        expect(signedOut, isFalse);
      }
      expect(find.byType(NavigationShell), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      store.pulse?.cancel();
    });
  }
}
