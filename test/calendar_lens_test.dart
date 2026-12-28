import 'dart:ui' show PictureRecorder;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/core/app_colors.dart';
import 'package:peakit/main.dart';
import 'package:peakit/store.dart';
import 'package:peakit/domain/journal.dart';

void main() {
  for (final width in [320.0, 402.0]) {
    testWidgets('Card outlines and high-contrast calendar at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 874);
      addTearDown(t.view.reset);
      store.data = Journal();
      await t.pumpWidget(const PeakItApp());
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      final card = find.byKey(const ValueKey('calendar-glass'));
      final grid = find.byKey(const ValueKey('calendar-grid'));
      expect(
        find.descendant(of: card, matching: find.byType(ImageFiltered)),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      expect(t.getSize(grid).height, 288);
      expect(t.getTopLeft(grid).dx - t.getTopLeft(card).dx, 3);

      BoxDecoration surface(Finder panel, DecorationPosition position) =>
          t
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: panel,
                          matching: find.byWidgetPredicate(
                            (w) => w is DecoratedBox && w.position == position,
                          ),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      final rating = find.byKey(const ValueKey('rating-glass'));
      expect(
        surface(rating, DecorationPosition.background).gradient,
        AppColors.softLight,
      );
      expect(
        surface(card, DecorationPosition.background).color,
        AppColors.card,
      );
      final rectBefore = t.getRect(grid);
      void checkFrames(Color? color) {
        expect(t.getRect(grid), rectBefore);
        for (final panel in [card, rating]) {
          final edge = surface(panel, DecorationPosition.foreground).border;
          if (color == null) {
            expect(edge, isNull);
          } else {
            expect(edge, Border.all(color: color, width: .7));
          }
        }
      }

      checkFrames(null);
      for (final enabled in [true, false]) {
        store.data.cardOutlines = enabled;
        store.refresh();
        await t.pumpAndSettle();
        checkFrames(enabled ? AppColors.cardOutline : null);
      }
      t.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(highContrast: true);
      addTearDown(
        t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await t.pumpAndSettle();
      checkFrames(Colors.white70);
      expect(surface(rating, DecorationPosition.background).gradient, isNull);

      // Paint the actual table border on a transparent surface. A separator
      // starts at x=12 on the card and must keep the same y until its end.
      final border = t
          .widget<Table>(
            find.descendant(of: grid, matching: find.byType(Table)),
          )
          .border!;
      expect(border.borderRadius, BorderRadius.zero);
      expect(border.horizontalInside.style, BorderStyle.solid);
      expect(border.horizontalInside.color, Colors.white70);
      expect(border.verticalInside, BorderSide.none);
      final rect = Offset.zero & t.getSize(grid);
      final recorder = PictureRecorder();
      border.paint(
        Canvas(recorder),
        rect,
        columns: const [],
        rows: const [48, 96, 144, 192, 240],
      );
      final pic = recorder.endRecording();
      addTearDown(pic.dispose);
      await t.runAsync(() async {
        final image = await pic.toImage(rect.width.toInt(), 288);
        try {
          final pixels = (await image.toByteData())!;
          int alpha(int x, int y) =>
              pixels.getUint8(4 * (image.width * y + x) + 3);
          for (int y = 48; y <= 240; y += 48) {
            for (final x in [0, 8, image.width - 9, image.width - 1]) {
              expect(alpha(x, y), 0);
            }
            for (final x in [9, image.width ~/ 2, image.width - 10]) {
              expect(alpha(x, y - 2), 0);
              // The 1 dp white70 stroke straddles the two rows at 1x.
              expect(alpha(x, y - 1), closeTo(90, 1));
              expect(alpha(x, y), closeTo(90, 1));
              expect(alpha(x, y + 2), 0);
            }
          }
        } finally {
          image.dispose();
        }
      });
    });
  }
}
