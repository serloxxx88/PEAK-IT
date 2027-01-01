import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/legal.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/ui.dart';

import '../tool/legal_pages.dart' show renderDocument;

void main() {
  test(
    'Public documents contain the full offline text with only local assets',
    () {
      for (final doc in [privacyPolicy, termsOfUse]) {
        final html = renderDocument(doc);
        expect(html, contains('lang="ru"'));
        expect(html, contains('href="mailto:$supportEmail"'));
        expect(html, contains('>$supportEmail</a>'));
        expect(html, contains(revision));
        expect(html, contains('Яндекс Почт'));
        expect(
          RegExp(
            r'[\w.+-]+@[\w.-]+\.\w+',
          ).allMatches(html).map((m) => m[0]).toSet(),
          {supportEmail},
        );
        expect(html, contains('src="logo.svg"'));
        final other = doc == privacyPolicy ? termsOfUse : privacyPolicy;
        expect(html, contains('href="${other.fileName}"'));
        expect(
          html,
          isNot(contains(RegExp(r'https?:|<script|<iframe|@import'))),
        );
        for (final (title, body) in doc.sections) {
          for (final text in [title, ...body.split('\n\n')]) {
            expect(html, contains(const HtmlEscape().convert(text)));
          }
        }
      }
    },
  );

  for (final width in [320.0, 402.0]) {
    testWidgets('Documents open offline and contact requires a tap at $width', (
      t,
    ) async {
      final messenger = t.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(local, (call) async {
        calls.add(call);
        if (width == 320) throw PlatformException(code: call.method);
        return null;
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 720);
      final original = store.appVersion;
      store.appVersion = 'сборка QA-WIP';
      addTearDown(() {
        messenger.setMockMethodCallHandler(local, null);
        store.appVersion = original;
        t.view.reset();
      });

      await t.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: messages,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
            child: child!,
          ),
          home: const Settings(),
        ),
      );
      Future<void> reveal(String text) async {
        final target = find.text(text);
        await t.scrollUntilVisible(
          target,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget);
      }

      String? copied;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      Future<void> checkContact() async {
        await reveal('Связаться с разработчиком');
        await t.tap(find.text('Связаться с разработчиком'));
        await t.pumpAndSettle();
        expect(calls, isEmpty);
        expect(
          t.widget<SelectableText>(find.byType(SelectableText)).data,
          supportEmail,
        );
        await t.ensureVisible(find.text('Скопировать адрес'));
        await t.pumpAndSettle();
        await t.tap(find.text('Скопировать адрес'));
        await t.pumpAndSettle();
        expect(copied, supportEmail);
        copied = null;
        expect(find.text('Адрес скопирован'), findsOneWidget);
        await t.ensureVisible(find.text('Написать письмо'));
        await t.pumpAndSettle();
        await t.tap(find.text('Написать письмо'));
        await t.pumpAndSettle();
        expect(calls.single.method, 'openContact');
        expect(calls.single.arguments, supportEmail);
        if (width == 320) {
          expect(
            find.textContaining('Не удалось открыть почту'),
            findsOneWidget,
          );
          expect(find.text('Скопировать адрес'), findsOneWidget);
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
        } else {
          expect(find.text('Написать письмо'), findsNothing);
        }
        calls.clear();
      }

      await reveal('О приложении');
      await reveal('Версия приложения');
      expect(find.text('PEAK-IT сборка QA-WIP'), findsOneWidget);
      for (final doc in [privacyPolicy, termsOfUse]) {
        await reveal(doc.title);
        await t.tap(find.text(doc.title));
        await t.pumpAndSettle();
        expect(find.text(doc.summary), findsOneWidget);
        for (final (heading, _) in doc.sections) {
          await reveal(heading);
        }
        await reveal('Открыть в браузере');
        expect(calls, isEmpty);
        await t.tap(find.text('Открыть в браузере'));
        await t.pumpAndSettle();
        expect(calls.single.method, 'openDocument');
        final file = doc == privacyPolicy ? 'index.html' : 'terms.html';
        expect(
          calls.single.arguments,
          'https://serloxxx.gitverse.site/peakit-privacy/$file',
        );
        calls.clear();
        if (width == 320) {
          expect(
            find.textContaining('Не удалось открыть браузер'),
            findsOneWidget,
          );
          await t.pump(const Duration(seconds: 3));
          await t.pumpAndSettle();
        }
        await checkContact();
        await t.pageBack();
        await t.pumpAndSettle();
      }
      await reveal('Лицензии компонентов');
      await checkContact();
    });
  }
}
