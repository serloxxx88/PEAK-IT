import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

void main() {
  for (final width in [320.0, 402.0]) {
    testWidgets('Exercise menu, reorder and effort colors at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2.15);
      addTearDown(t.view.reset);
      final current = Move(
        catalog.first,
        sets: [
          Entry(g: 10000, reps: 12, warm: true),
          for (final e in Effort.values) Entry(g: 20000, reps: 5, effort: e),
        ],
      );
      store.data = Journal()
        ..draft = Session(today(), [current, Move(catalog.last)]);
      store.refresh();
      await t.pumpWidget(MaterialApp(home: const Workout()));
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      final handle = find.byTooltip('Действия · ${current.ex.name}');
      await tap(handle);
      expect(find.text('Настроить или заменить'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      // The second row can span several lines on narrow screens.
      final handles = find.byIcon(Icons.drag_indicator_rounded);
      await t.timedDrag(
        handles.first,
        t.getBottomLeft(handles.last) - t.getTopLeft(handles.first),
        const Duration(milliseconds: 500),
      );
      await t.pumpAndSettle();
      expect(diary.draft!.moves.last, same(current));
      await tap(find.text(current.ex.name));
      Finder row(int n) => find.byKey(ValueKey('entry-$n'));
      Color band(int n) {
        final container = t.widget<Container>(
          find.descendant(of: row(n), matching: find.byType(Container)).first,
        );
        return ((container.decoration! as BoxDecoration).border! as Border)
            .left
            .color;
      }

      expect(find.text('Повторения'), findsNothing);
      expect(
        find.text('Повт.').evaluate().isNotEmpty ||
            find.textContaining('×').evaluate().isNotEmpty,
        isTrue,
      );
      expect(find.text('Повторы'), findsNothing);
      expect(find.text('Разминка'), findsOneWidget);
      expect(band(1), warmUpColor);
      for (final (i, effort) in Effort.values.indexed) {
        expect(find.bySemanticsLabel(RegExp(effort.title)), findsWidgets);
        expect(band(i + 2), effortColor(effort));
      }
      expect({for (var i = 1; i <= 5; i++) band(i)}, hasLength(5));
      await tap(row(2));
      expect(find.text(Effort.low.title), findsOneWidget);
      await tap(find.byKey(const ValueKey('effort-high')));
      await tap(find.text('Сохранить'));
      expect(band(2), effortColor(Effort.high));
      expect(find.text('Высокое'), findsWidgets);
      expect(current.sets[1].effort, Effort.high);
      await t.pumpWidget(const SizedBox());
    });
  }
}
