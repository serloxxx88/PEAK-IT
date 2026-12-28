import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/app_surface.dart';

void main() {
  testWidgets('Only the blur follows the dock, the curl stays at the bottom', (
    t,
  ) async {
    // Exercise the real asset even on test runners without Impeller filters.
    await t.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/scroll_edge.frag',
      );
      final shader = program.fragmentShader();
      const bounds = Rect.fromLTWH(0, 0, 160, 240);
      Future<ui.Image> draw(Rect area, Paint paint) async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRect(area, paint);
        final picture = recorder.endRecording();
        final image = await picture.toImage(160, 240);
        picture.dispose();
        return image;
      }

      final panel = await draw(
        const Rect.fromLTWH(16, 0, 128, 240),
        Paint()..color = Colors.white,
      );
      try {
        shader.setImageSampler(0, panel);
        for (final inset in [138.0, 58.0]) {
          for (final curl in [46.0, 0.0]) {
            for (final (i, v) in [
              160.0,
              240.0,
              inset,
              18.0,
              2.6,
              curl,
              0.0,
            ].indexed) {
              shader.setFloat(i, v);
            }
            final image = await draw(bounds, Paint()..shader = shader);
            final pixels = (await image.toByteData())!;
            image.dispose();
            int alpha(int x, int y) => pixels.getUint8(4 * (y * 160 + x) + 3);
            expect(alpha(15, 70), 0);
            expect(alpha(15, 130), inset == 138 ? greaterThan(0) : equals(0));
            expect(alpha(18, 188), greaterThan(100));
            expect(alpha(18, 224), curl == 0 ? greaterThan(100) : lessThan(25));
            expect(alpha(40, 224), greaterThan(150));
          }
        }
        // At zero blur, list rows fade independently of the wallpaper.
        // The edge stays sharp and the curl stays at the screen rim.
        shader
          ..setFloat(4, 0)
          ..setFloat(5, 46)
          ..setFloat(6, 1);
        final sharp = await draw(bounds, Paint()..shader = shader);
        final data = (await sharp.toByteData())!;
        sharp.dispose();
        int alpha(int x, int y) => data.getUint8(4 * (y * 160 + x) + 3);
        expect(alpha(15, 188), 0);
        expect(alpha(16, 188), inInclusiveRange(60, 75));
        expect(alpha(16, 188), alpha(36, 188));
        expect(alpha(18, 224), lessThan(25));
      } finally {
        shader.dispose();
        panel.dispose();
      }
    });
  });

  for (final photo in [false, true]) {
    testWidgets('One smooth edge and no tap-through, photo=$photo', (t) async {
      final key = GlobalKey();
      var taps = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: const Color(0xff001283),
                child: SizedBox(
                  width: 100,
                  height: 200,
                  child: ScrollEdge(
                    inset: 80,
                    background: photo ? null : Colors.black,
                    child: GestureDetector(
                      onTap: () => taps++,
                      child: const ColoredBox(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final edge = find.byKey(key);
      final origin = t.getTopLeft(edge);
      await t.tapAt(origin + const Offset(50, 150));
      expect(taps, 0);
      await t.tapAt(origin + const Offset(50, 70));
      expect(taps, 1);
      await t.runAsync(() async {
        final image = await captureImage(t.element(edge));
        try {
          final pixels = (await image.toByteData())!;
          int redAt(int y) => pixels.getUint8(4 * (y * image.width + 50));
          // Detail must survive behind the dock, including between capsules.
          expect(redAt(100), 255);
          expect(redAt(124), inInclusiveRange(190, 225));
          expect(redAt(150), inInclusiveRange(165, 210));
          final blue = pixels.getUint8(4 * (150 * image.width + 50) + 2);
          expect(blue - redAt(150), photo ? greaterThan(15) : equals(0));
          expect(redAt(199), lessThan(40));
          for (int y = 101; y <= 190; y++) {
            expect(redAt(y - 1) - redAt(y), inInclusiveRange(0, 15));
          }
        } finally {
          image.dispose();
        }
      });
    });
  }

  testWidgets(
    'Long footer, enlarged text and keyboard keep the last action reachable',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 720);
      t.view.padding = t.view.viewPadding = const FakeViewPadding(
        bottom: 34,
        top: 24,
      );
      addTearDown(t.view.reset);
      store.data = Journal();
      var taps = 0;
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: page(
            'Проверка',
            [
              for (int i = 0; i < 15; ++i)
                SizedBox(height: 65, child: Text('Строка $i')),
              actionRow('Последняя', () => taps++),
            ],
            bottom: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Выберите дату'),
                action('Записать за прошлую дату', () {}, accent: true),
              ],
            ),
          ),
        ),
      );
      final list = find.byType(ListView);
      final footer = find.text('Выберите дату');
      final last = find.text('Последняя');
      expect(t.getBottomLeft(list).dy, 720);
      expect(t.getTopLeft(footer).dy, lessThan(720 - 100));
      for (final keyboard in [0.0, 310.0, 0.0]) {
        t.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await t.pumpAndSettle();
        await t.timedDragFrom(
          t.getTopLeft(list) + const Offset(140, 180),
          const Offset(0, -1100),
          const Duration(milliseconds: 680),
        );
        await t.pumpAndSettle();
        expect(
          t.getBottomLeft(last).dy,
          lessThan(
            keyboard == 0 ? t.getTopLeft(footer).dy - 20 : 720 - keyboard,
          ),
        );
        await t.tap(last);
      }
      expect(taps, 3);
    },
  );
}
