import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Calendar lens rolls dividers and fills together only at the rim',
    () async {
      // Sample the real shader directly, including on the test renderer where
      // Impeller image filters are unavailable.
      const bounds = ui.Rect.fromLTWH(0, 0, 356, 324);
      Future<ui.Image> draw(void Function(ui.Canvas) paint) async {
        final recorder = ui.PictureRecorder();
        paint(ui.Canvas(recorder));
        final picture = recorder.endRecording();
        try {
          return await picture.toImage(356, 324);
        } finally {
          picture.dispose();
        }
      }

      final grid = await draw((canvas) {
        final paint = ui.Paint()..color = const ui.Color(0xff202020);
        canvas.drawRect(bounds, paint);
        paint.color = const ui.Color(0xff606060);
        canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 356, 54), paint);
        paint.color = const ui.Color(0xffffffff);
        canvas.drawRect(const ui.Rect.fromLTWH(0, 54, 356, 1), paint);
        canvas.drawRect(const ui.Rect.fromLTWH(51, 0, 1, 324), paint);
      });
      addTearDown(grid.dispose);
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/calendar_lens.frag',
      );
      final shader = program.fragmentShader()
        ..setFloat(0, bounds.width)
        ..setFloat(1, bounds.height)
        ..setImageSampler(0, grid);
      addTearDown(shader.dispose);
      final result = await draw(
        (c) => c.drawRect(bounds, ui.Paint()..shader = shader),
      );
      addTearDown(result.dispose);
      final pixels = (await result.toByteData())!;
      int red(int x, int y) => pixels.getUint8(4 * (y * result.width + x));

      for (final x in [1, 354]) {
        expect(red(x, 54), 0x60);
        expect(red(x, 56), greaterThan(150));
        expect(red(x, 58), 0x20);
      }
      for (final y in [1, 322]) {
        expect(red(53, y), greaterThan(150));
      }
      for (final x in [15, 178, 341]) {
        expect(red(x, 53), 0x60);
        expect(red(x, 54), 255);
        expect(red(x, 55), 0x20);
      }
      expect(red(51, 162), 255);
    },
  );
}
