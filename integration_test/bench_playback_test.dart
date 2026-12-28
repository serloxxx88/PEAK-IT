import 'package:peakit/ui.dart';
import 'package:peakit/widgets/home_rating.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:peakit/widgets/bench/bench_sequence.dart';

// Exercises the real Android player without creating a diary or changing
// device settings. Run on a device with an AVC decoder and animations enabled.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final sound in [true, false]) {
    testWidgets('Bench on Android, sound=$sound, vibration=${!sound}', (
      t,
    ) async {
      final rating = GlobalKey();
      final badge = GlobalKey();
      final score = Score(Period(today(), nowMs(), 80, 'M', [today()]), {
        for (final id in lifts.keys)
          id: [50000, 65000, 80000, 100000, 120000, 140000],
      });
      await t.pumpWidget(
        MaterialApp(
          home: BenchSequence(
            dawn: kAlwaysCompleteAnimation,
            success: const ColoredBox(color: Colors.black),
            home: Material(
              child: Center(
                child: SizedBox(
                  width: sound ? 402 : 320,
                  child: HomeRating(
                    panelKey: rating,
                    score: score,
                    onOpen: () {},
                    onStats: () {},
                  ),
                ),
              ),
            ),
            ratingKey: rating,
            badge: (_) => SizedBox.expand(key: badge),
            vibrate: !sound,
            sound: sound,
          ),
        ),
      );

      final press = find.byKey(const ValueKey('bench-press'));
      final start = find.byKey(const ValueKey('bench-start'));
      bool enabled(Finder finder) =>
          finder.evaluate().isNotEmpty && t.widget<TextButton>(finder).enabled;
      Future<void> waitFor(Finder finder) async {
        final clock = Stopwatch()..start();
        while (!enabled(finder)) {
          if (clock.elapsed > const Duration(seconds: 30)) {
            fail('Timed out waiting for $finder');
          }
          if (finder == press && enabled(start)) {
            fail('Playback unexpectedly fell back to Start');
          }
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      final video = find.byType(Texture);
      late Element scene;
      for (var rep = 1; rep <= 6; rep++) {
        await waitFor(press);
        if (rep == 1) scene = t.element(video);
        await t.pump(const Duration(milliseconds: 750));
        expect(identical(t.element(video), scene), isTrue);
        expect(find.byType(Image), findsOneWidget); // Only the level glow.
        expect(enabled(press), isTrue);
        await t.tap(press);
        await t.pump();
        expect(identical(t.element(video), scene), isTrue);
        expect(enabled(press), isFalse);
        await t.tap(press, warnIfMissed: false);
      }
      final elapsed = Stopwatch()..start();
      // The drop lasts 9 s. Follow the actual texture through the slide,
      // until the rating panel starts to replace the complete scene.
      final startX = t.getTopLeft(video).dx;
      while (video.evaluate().isNotEmpty &&
          t.getTopLeft(video).dx >= startX - 10) {
        expect(identical(t.element(video), scene), isTrue);
        if (elapsed.elapsed > const Duration(seconds: 18)) {
          fail('The final video frame never started moving');
        }
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(identical(t.element(video), scene), isTrue);
      expect(find.byType(Image), findsOneWidget); // Only the level glow.
      final target = find.byKey(const ValueKey('plate-1'));
      while (find.byKey(badge).evaluate().isEmpty) {
        if (elapsed.elapsed > const Duration(seconds: 18)) {
          fail('The level disc did not appear');
        }
        await t.pump(const Duration(milliseconds: 60));
      }
      final frame = t.getRect(video);
      final plateCenter =
          frame.topLeft + const Offset(641, 784) * (frame.width / 804);
      expect(
        (t.getCenter(target) - plateCenter).distance,
        lessThanOrEqualTo(1),
      );
      await waitFor(start);
      expect(elapsed.elapsed, greaterThan(const Duration(seconds: 16)));
      expect(find.text('Майк Ментцер'), findsNothing);
      expect(find.textContaining('Больше не значит лучше'), findsNothing);
      expect(find.text('решением начать'), findsOneWidget);
      await t.tap(start);
      await t.pumpAndSettle();
      expect(find.text('Майк Ментцер'), findsNothing);
      expect(start, findsNothing);
      expect(press, findsNothing);
      expect(find.byType(Texture), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
