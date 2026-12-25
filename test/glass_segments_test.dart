import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/widgets/glass_segments.dart';

Future<List<int>> _mount(WidgetTester t, {bool reduced = false}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(320, 680);
  addTearDown(t.view.reset);
  final changes = <int>[];
  var day = 1;
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            disableAnimations: reduced,
            textScaler: const TextScaler.linear(1.3),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: StatefulBuilder(
                builder: (_, update) => GlassSegments<int>(
                  options: const {
                    1: 'Пн',
                    2: 'Вт',
                    3: 'Ср',
                    4: 'Чт',
                    5: 'Пт',
                    6: 'Сб',
                    7: 'Вс',
                  },
                  value: day,
                  disabled: const {2},
                  onChanged: (next) {
                    changes.add(next);
                    update(() => day = next);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return changes;
}

void main() {
  final lens = find.byKey(const ValueKey('segment-lens'));

  testWidgets('lens tracks the finger and commits only on release', (t) async {
    final changes = await _mount(t);
    final original = t.getRect(lens);
    final target = t.getCenter(find.text('Чт'));
    final drag = await t.startGesture(original.center);
    final between = Offset.lerp(original.center, target, .8)!;
    await drag.moveTo(between);
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(changes, isEmpty);
    expect(t.getCenter(lens).dx, closeTo(between.dx, .1));
    expect(t.getSize(lens).width, greaterThan(original.width));
    await drag.moveTo(target);
    await drag.up();
    await t.pumpAndSettle();
    expect(changes, [4]);
    expect(t.getCenter(lens).dx, closeTo(target.dx, .1));
    expect(t.getSize(lens).width, closeTo(original.width, .1));
  });

  testWidgets('cancel and disabled targets restore the current day', (t) async {
    final changes = await _mount(t);
    final original = t.getRect(lens);
    final cancelled = await t.startGesture(original.center);
    await cancelled.moveTo(t.getCenter(find.text('Вс')));
    await t.pumpAndSettle();
    expect(t.getCenter(lens).dx, greaterThan(original.center.dx));
    await cancelled.cancel();
    await t.pumpAndSettle();
    expect(t.getRect(lens), rectMoreOrLessEquals(original));
    await t.tapAt(t.getCenter(find.text('Вт')));
    final blocked = await t.startGesture(original.center);
    await blocked.moveTo(t.getCenter(find.text('Вт')));
    await blocked.up();
    await t.pumpAndSettle();
    expect(t.getRect(lens), rectMoreOrLessEquals(original));
    expect(changes, isEmpty);
  });

  testWidgets('reduced motion keeps taps and dragging without expansion', (
    t,
  ) async {
    final changes = await _mount(t, reduced: true);
    final original = t.getSize(lens);
    await t.tap(find.text('Ср'));
    await t.pump();
    expect(t.getCenter(lens).dx, closeTo(t.getCenter(find.text('Ср')).dx, .1));
    final drag = await t.startGesture(t.getCenter(lens));
    await drag.moveTo(t.getCenter(find.text('Пт')));
    await t.pump();
    expect(t.getSize(lens).width, closeTo(original.width, .1));
    await drag.up();
    await t.pumpAndSettle();
    expect(changes, [3, 5]);
  });
}
