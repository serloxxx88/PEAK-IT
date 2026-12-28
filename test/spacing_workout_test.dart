import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/main.dart';
import 'package:peakit/screens/workout_entry.dart';
import 'package:peakit/ui.dart';

void main() {
  setUpAll(() async {
    final fonts = Directory('test/fonts').uri;
    final loader = FontLoader('Roboto');
    for (final weight in ['regular', 'medium', 'bold']) {
      loader.addFont(
        File.fromUri(
          fonts.resolve('roboto-$weight.ttf'),
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
  });

  for (final (width, height, scale) in [
    (320.0, 720.0, 1.0),
    (360.0, 780.0, 1.0),
    (402.0, 874.0, 1.0),
    (320.0, 720.0, 1.3),
    (320.0, 720.0, 2.0),
  ]) {
    testWidgets(
      'B4 number rows, weight menu and comment at $width × $height, scale $scale',
      (t) async {
        final old = store.data;
        store.data = Journal();
        addTearDown(() => store.data = old);
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, height);
        t.view.padding = const FakeViewPadding(top: 24, bottom: 16);
        t.view.viewPadding = t.view.padding;
        addTearDown(t.view.reset);
        final app =
            const PeakItApp().build(t.element(find.byType(View).first))
                as MaterialApp;
        await t.pumpWidget(
          MaterialApp(
            theme: app.theme,
            locale: app.locale,
            supportedLocales: app.supportedLocales,
            localizationsDelegates: app.localizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: WorkoutEntry(
              move: Move(catalog.first, sets: [Entry(g: 65000, reps: 8)]),
              editing: false,
              onSave: (_) async => false,
            ),
          ),
        );
        await t.pumpAndSettle();
        final fields = find.byType(TextField);
        String value(int index) =>
            t.widget<TextField>(fields.at(index)).controller!.text;
        final comment = fields.last;
        final add = find.widgetWithText(FilledButton, 'Добавить подход');
        final selector = find.byKey(const ValueKey('effort-selector'));
        final warm = find.byKey(const ValueKey('effort-warm'));
        for (final name in ['warm', ...Effort.values.map((e) => e.name)]) {
          final button = find.byKey(ValueKey('effort-$name'));
          expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(48));
          if (scale == 1) {
            expect(t.getCenter(button).dy, t.getCenter(warm).dy);
          }
        }
        if (scale == 1) {
          // Two 80 dp rows with a single 1 dp separator.
          final top = width == 402 ? 163.0 : 138.0;
          for (final (i, name) in ['Вес', 'Повторения'].indexed) {
            final label = find.text(i == 0 ? 'Вес, кг' : name);
            final minus = find.byTooltip('Уменьшить · $name');
            final plus = find.byTooltip('Увеличить · $name');
            final field = fields.at(i);
            final digits = find.descendant(
              of: field,
              matching: find.byType(EditableText),
            );
            for (final target in [label, minus, field, digits, plus]) {
              expect(t.getCenter(target).dy, closeTo(top + 40 + i * 81, 1));
            }
            final left = t.getCenter(minus);
            final right = t.getCenter(plus);
            expect(t.getTopRight(label).dx, lessThanOrEqualTo(left.dx - 24));
            expect(t.getCenter(field).dx, closeTo((left.dx + right.dx) / 2, 1));
            expect(t.getSize(field).shortestSide, greaterThanOrEqualTo(48));
            if (i == 1) {
              expect(
                left.dx,
                t.getCenter(find.byTooltip('Уменьшить · Вес')).dx,
              );
              expect(
                right.dx,
                t.getCenter(find.byTooltip('Увеличить · Вес')).dx,
              );
            }
            // Tap the outer edge of the 48 dp target, outside the small circle.
            await t.tapAt(left - const Offset(23, 0));
            await t.pumpAndSettle();
            expect(value(i), i == 0 ? '64' : '7');
            await t.tapAt(right + const Offset(23, 0));
            await t.pumpAndSettle();
            expect(value(i), i == 0 ? '65' : '8');
          }
          expect(
            t.getBottomLeft(comment).dy,
            lessThanOrEqualTo(t.getTopLeft(add).dy - 8),
          );
          expect(comment.hitTestable(), findsOneWidget);
          expect(t.getSize(selector).height, closeTo(96, 1));
          // Header with its gaps, then four dp inside the rail.
          expect(t.getTopLeft(warm).dy - 4, closeTo(top + 161 + 40, 1));
          if (width == 402) {
            expect(t.getTopLeft(find.text('Тоннаж')).dx, 32);
            expect(
              t.getBottomLeft(find.text('Тоннаж')).dy,
              lessThan(t.getTopLeft(comment).dy),
            );
          }
        }

        final longValues = width == 320 && scale == 1;
        if (longValues) {
          await t.enterText(fields.first, '1999,875');
          await t.pumpAndSettle();
          expect(t.testTextInput.isVisible, isTrue);
          await t.enterText(fields.at(1), '10000');
          await t.pumpAndSettle();
          expect(t.getCenter(fields.first).dy, closeTo(178, 1));
          expect(t.getCenter(fields.at(1)).dy, closeTo(259, 1));
        }
        final unit = find.byTooltip('Единица веса');
        for (final option in ['Фунты', 'Килограммы']) {
          final bounds = t.getRect(unit);
          expect(bounds.width, greaterThanOrEqualTo(48));
          expect(bounds.height, greaterThanOrEqualTo(48));
          const inset = Offset(2, 2);
          await t.tapAt(
            option == 'Фунты'
                ? bounds.topLeft + inset
                : bounds.bottomRight - inset,
          );
          await t.pumpAndSettle();
          await t.tap(find.text(option));
          await t.pumpAndSettle();
          for (final caption in [
            option == 'Фунты' ? 'Вес, фунт.' : 'Вес, кг',
            'Повторения',
          ]) {
            final text = t.renderObject<RenderParagraph>(find.text(caption));
            expect(text.didExceedMaxLines, isFalse, reason: caption);
            final boxes = text.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: caption.length),
            );
            expect(
              boxes.map((box) => box.top).toSet(),
              hasLength(1),
              reason: caption,
            );
          }
          expect(
            grams(value(0), option == 'Фунты'),
            longValues ? 1999875 : 65000,
          );
          expect(value(1), longValues ? '10000' : '8');
        }
        if (scale > 1) {
          final maximum = find.byKey(const ValueKey('effort-maximum'));
          await t.ensureVisible(maximum);
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('effort-high')));
          await t.pumpAndSettle();
          final target = t.getRect(maximum);
          await t.tap(maximum);
          await t.pumpAndSettle();
          expect(t.getRect(maximum), target);
          final title = t.renderObject<RenderParagraph>(
            find.text(Effort.maximum.title),
          );
          expect(title.didExceedMaxLines, isFalse);
        }
        await t.ensureVisible(comment);
        await t.pumpAndSettle();
        await t.showKeyboard(comment);
        t.view.viewInsets = const FakeViewPadding(bottom: 280);
        t.view.padding = const FakeViewPadding(top: 24);
        await t.pumpAndSettle();
        await t.enterText(comment, 'Контроль');
        await t.pumpAndSettle();
        expect(
          t.getBottomLeft(comment).dy,
          lessThanOrEqualTo(height - 280 - 8),
        );
        expect(comment.hitTestable(), findsOneWidget);
      },
    );
  }
}
