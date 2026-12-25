import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/app_surface.dart';

void main() {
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
          expect(redAt(76), 255);
          expect(redAt(124), 0);
          expect(redAt(150), 0);
          expect(
            pixels.getUint8(4 * (150 * image.width + 50) + 2),
            photo ? 131 : 0,
          );
          for (int y = 81; y <= 125; y++) {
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
