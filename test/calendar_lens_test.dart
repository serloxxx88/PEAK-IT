import 'dart:ui' show PictureRecorder;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/main.dart';
import 'package:peakit/store.dart';
import 'package:peakit/domain/journal.dart';

void main() {
  for (final width in [320.0, 402.0]) {
    testWidgets('Flat calendar at $width keeps straight inset separators', (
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

      // Paint the actual table border on a transparent surface. A separator
      // starts at x=12 on the card and must keep the same y until its end.
      final border = t
          .widget<Table>(
            find.descendant(of: grid, matching: find.byType(Table)),
          )
          .border!;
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
              expect(alpha(x, y), greaterThan(100));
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
