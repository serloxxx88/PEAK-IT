import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  setUpAll(() async {
    final loader = FontLoader('Roboto');
    for (final face in ['regular', 'medium']) {
      loader.addFont(
        File(
          'test/fonts/roboto-$face.ttf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
  });

  Future<void> show(
    WidgetTester t,
    Widget child, {
    double width = 328,
    double scale = 1,
  }) => t.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );

  testWidgets(
    'a 360 dp schedule keeps all choices in one row with a single check',
    (t) async {
      var selected = 0;
      await show(
        t,
        StatefulBuilder(
          builder: (context, update) => GlassSegments<int>(
            options: const {0: 'Дни недели', 1: 'Цикл', 2: 'Интервал'},
            value: selected,
            onChanged: (next) => update(() => selected = next),
          ),
        ),
      );
      for (final label in ['Дни недели', 'Цикл', 'Интервал']) {
        await t.tap(find.text(label));
        await t.pumpAndSettle();
        expect(t.getSize(find.byType(GlassSegments<int>)).height, 52);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        final check = find.descendant(
          of: find.widgetWithText(TextButton, label),
          matching: find.byIcon(Icons.check_rounded),
        );
        expect(t.widget<Icon>(check).color, const Color(0xffff883a));
        final style = t.widget<DecoratedBox>(lens).decoration as BoxDecoration;
        expect(style.color, const Color(0xff2d2e32));
        expect(style.border, isNull);
        expect(style.borderRadius, BorderRadius.circular(10));
        expect(t.getSize(lens).height, 44);
      }
    },
  );

  testWidgets(
    'five formats share two rows and long filters span the odd last cell',
    (t) async {
      const formats = {
        0: 'Вес × повторы',
        1: 'Свой вес + груз',
        2: 'Противовес',
        3: 'Время',
        4: 'Вес × время',
      };
      var selected = 2;
      await show(
        t,
        StatefulBuilder(
          builder: (context, update) => choices(
            formats,
            selected,
            (next) => update(() => selected = next),
          ),
        ),
        width: 312,
      );
      final size = t.getSize(find.byType(GlassSegments<int>));
      expect(size.height, 100);
      final destination = t.getCenter(find.text('Вес × время'));
      final drag = await t.startGesture(t.getCenter(lens));
      await drag.moveTo(destination);
      await drag.up();
      await t.pumpAndSettle();
      expect(selected, 4);
      expect(t.getSize(find.byType(GlassSegments<int>)), size);
      expect(t.getCenter(lens).dx, closeTo(destination.dx, .1));

      final customFilters = {...formats, 5: 'Гири', 6: 'Дополнительная стойка'};
      await show(t, choices(customFilters, 6, (_) {}));
      expect(t.getSize(lens).width, 320);
      expect(find.byType(TextButton), findsNWidgets(7));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await show(t, choices(customFilters, 6, (_) {}), width: 272, scale: 2);
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(TextButton).first).width, 268);
    },
  );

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
    final chosen = find.widgetWithText(TextButton, 'Ср');
    expect(t.getCenter(lens).dx, closeTo(t.getCenter(chosen).dx, .1));
    final drag = await t.startGesture(t.getCenter(lens));
    await drag.moveTo(t.getCenter(find.text('Пт')));
    await t.pump();
    expect(t.getSize(lens).width, closeTo(original.width, .1));
    await drag.up();
    await t.pumpAndSettle();
    expect(changes, [3, 5]);
  });
}
