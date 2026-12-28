import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/home_screen.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/screens/workout_setup.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/workout_marker.dart';

final day = today();
final future = day + 1;

Journal sampleDay() {
  final weekday = date(day).weekday;
  final plan = Plan('Верх тела', {
    weekday: [Move(knownExercises['bench']!, target: 10, goal: 5)],
  });
  final start = day * millis + (8 * 60 + 10) * 60000;
  return Journal()
    ..sportVersion = 4
    ..body.add(Measure(day, 0, 80000))
    ..periods.add(Period(day, 1, 80, 'M', [day]))
    ..activate(plan, day)
    ..history.add(
      Session(
        day,
        [
          Move(
            knownExercises['bench']!,
            sets: [for (var i = 0; i < 3; i++) Entry(g: 40000, reps: 5)],
          ),
        ],
        setup: WorkoutSeed(day: day, name: 'Руки'),
        start: start,
        offset: 0,
        end: start + 720000,
      ),
    )
    ..bookings[future] = WorkoutSeed(day: future, name: 'Плечи', minute: 660);
}

Finder cell(Day d) => find.byKey(ValueKey('calendar-day-$d'));
Finder markers(Day d) =>
    find.descendant(of: cell(d), matching: find.byType(WorkoutMarker));

Future<void> tap(WidgetTester t, Finder f) async {
  if (f.hitTestable().evaluate().isEmpty) {
    // Reveal the grid vertically without paging to the next month.
    final grid = find.byKey(const ValueKey('calendar-grid'));
    await t.ensureVisible(
      find.ancestor(of: f, matching: grid).evaluate().isEmpty ? f : grid,
    );
    await t.pumpAndSettle();
  }
  await t.tap(f);
  await t.pumpAndSettle();
}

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
    store.groups = jsonDecode(
      File('assets/rating_rules_v1.json').readAsStringSync(),
    )['groups'];
  });

  setUp(() {
    store.data = sampleDay();
    store.refresh();
  });

  Future<void> calendar(
    WidgetTester t, {
    double width = 360,
    double scale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(
      width,
      width == 402
          ? 874
          : width == 360
          ? 780
          : 700,
    );
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const HomeScreen(),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'UI-015 one date announces both types, opens the correct plan and updates after editing',
    (t) async {
      await calendar(t);
      expect(markers(day - 1), findsNothing);
      expect(
        t
            .widgetList<WorkoutMarker>(markers(day))
            .map((w) => (w.planned, w.filled)),
        [(true, false), (false, true)],
      );
      final semantics = t.getSemantics(cell(day));
      expect(
        semantics.label,
        contains('сегодня. По плану предстоит. Свободная завершена'),
      );
      expect(semantics.hasChildren, isFalse);
      await tap(t, cell(day));
      expect(find.text('08:10'), findsOneWidget);
      expect(find.text('1 тренировка из 2 завершена'), findsOneWidget);
      expect(find.text('+15'), findsOneWidget);
      expect(
        find.textContaining('Для плана и дисциплины · 6 из 10'),
        findsOneWidget,
      );
      await tap(t, find.text('Начать по плану').last);
      final setup = t.widget<WorkoutSetup>(find.byType(WorkoutSetup));
      expect(setup.planned, isTrue);
      expect(setup.initial, isNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      final bench = Move(
        knownExercises['bench']!,
        sets: [Entry(g: 40000, reps: 5)],
      );
      final linked = Session(
        day,
        [bench],
        plan: diary.plans.single.id,
        end: nowMs(),
      );
      diary.history.add(linked);
      store.refresh();
      await t.pumpAndSettle();
      expect(t.widget<WorkoutMarker>(markers(day).first).filled, isFalse);
      await tap(t, cell(day));
      expect(find.text('Начать по плану'), findsNothing);
      expect(find.textContaining('1 из 6'), findsOneWidget);
      await tap(t, find.text('Редактировать тренировку'));
      expect(t.widget<Workout>(find.byType(Workout)).history?.id, linked.id);
      await t.pumpWidget(const SizedBox.shrink());
      bench.sets.addAll([for (var i = 0; i < 5; i++) Entry(g: 40000, reps: 5)]);
      store.refresh();
      await t.pumpWidget(const MaterialApp(home: HomeScreen()));
      await t.pumpAndSettle();
      expect(t.widgetList<WorkoutMarker>(markers(day)).map((w) => w.filled), [
        true,
        true,
      ]);
      expect(
        t.getSemantics(cell(day)).label,
        contains('План зачтён. Свободная завершена'),
      );
      await tap(t, cell(day));
      expect(find.text('Завершено тренировок · 2 из 2'), findsOneWidget);
      await tap(t, find.text('Руки'));
      expect(
        t.widget<Summary>(find.byType(Summary)).id,
        diary.history.first.id,
      );
    },
  );

  testWidgets(
    'UI-015 an open plan can be completed after a free visit and reopened',
    (t) async {
      await calendar(t);
      await tap(t, cell(day));
      await tap(t, find.text('Начать по плану').last);
      await tap(t, find.text('Начать тренировку'));
      expect(diary.draft?.plan, diary.plans.single.id);
      expect(diary.draft?.booking, isNull);
      diary.draft!.moves.single.sets.addAll([
        for (int i = 0; i < 6; i++) Entry(g: 40000, reps: 5),
      ]);
      await tap(t, find.text(knownExercises['bench']!.name));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, find.text('Завершить тренировку'));
      expect(find.text('Прогноз после сохранения'), findsOneWidget);
      await tap(t, find.text('Сохранить'));
      expect(find.byType(Summary), findsOneWidget);
      expect(diary.history, hasLength(2));
      await t.pumpWidget(const SizedBox.shrink());
      store.data = Journal.read(jsonDecode(jsonEncode(diary)));
      store.refresh();
      await t.pumpWidget(const MaterialApp(home: HomeScreen()));
      await t.pumpAndSettle();
      expect(
        t
            .widgetList<WorkoutMarker>(markers(day))
            .map((w) => (w.planned, w.filled)),
        [(true, true), (false, true)],
      );
      await tap(t, cell(day));
      expect(find.text('Завершено тренировок · 2 из 2'), findsOneWidget);
      expect(find.text('Начать по плану'), findsNothing);
    },
  );

  testWidgets(
    'UI-015 a future free booking stays outlined until confirmed removal',
    (t) async {
      store.data = Journal()
        ..bookings[future] = WorkoutSeed(
          day: future,
          minute: 660,
          name: 'Плечи',
        );
      store.refresh();
      await calendar(t);
      final marker = t.widget<WorkoutMarker>(markers(future));
      expect((marker.planned, marker.filled), (false, false));
      expect(t.getSize(markers(future)), const Size(22, 4));
      expect(
        t.getCenter(markers(future)).dx,
        closeTo(t.getCenter(cell(future)).dx, .01),
      );
      await tap(t, cell(future));
      await tap(t, find.byTooltip('Свободная · Плечи 11:00 · Действия'));
      await tap(t, find.text('Изменить'));
      final setup = t.widget<WorkoutSetup>(find.byType(WorkoutSetup));
      expect(setup.initialMode, WorkoutMode.planned);
      expect(setup.initial?.minute, 660);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, cell(future));
      await tap(t, find.byTooltip('Свободная · Плечи 11:00 · Действия'));
      await tap(t, find.text('Убрать из календаря'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(diary.bookings[future]?.name, 'Плечи');
      await tap(t, find.byTooltip('Свободная · Плечи 11:00 · Действия'));
      await tap(t, find.text('Убрать из календаря'));
      await tap(t, find.text('Убрать'));
      expect(diary.bookings, isEmpty);
      expect(markers(future), findsNothing);
    },
  );

  testWidgets('UI-016 each type fills its share without moving the date', (
    t,
  ) async {
    final free = diary.history.single;
    await calendar(t);
    final digits = find.descendant(of: cell(day), matching: find.byType(Text));
    const states = [null, false, true]; // Absent, open, completed.
    for (final planDone in states) {
      for (final freeDone in states) {
        store.data = planDone == null ? Journal() : sampleDay();
        diary.history.clear();
        if (planDone == true) {
          final bench = Move(
            knownExercises['bench']!,
            sets: [for (var i = 0; i < 6; i++) Entry(g: 40000, reps: 5)],
          );
          diary.history.add(
            Session(day, [bench], plan: diary.plans.single.id, end: nowMs()),
          );
        }
        if (freeDone == true) diary.history.add(free);
        if (freeDone == false) diary.bookings[day] = WorkoutSeed(day: day);
        store.refresh();
        await t.pumpAndSettle();

        final expected = [
          if (planDone != null) (const Color(0xff63f0bb), planDone),
          if (freeDone != null) (const Color(0xffa48aff), freeDone),
        ];
        final center = t.getCenter(cell(day));
        expect(t.getCenter(digits).dy, closeTo(center.dy, .01));
        expect(markers(day), findsNWidgets(expected.length));
        for (final (i, (color, filled)) in expected.indexed) {
          final mark = markers(day).at(i);
          final rect = t.getRect(mark);
          expect(rect.size, Size(22 / expected.length, 4));
          expect(rect.left, closeTo(center.dx - 11 + i * 11, .01));
          expect(rect.center.dy, closeTo(center.dy + 13, .01));
          final segment = t.widget<Container>(
            find.descendant(of: mark, matching: find.byType(Container)),
          );
          final box = segment.decoration! as BoxDecoration;
          expect(box.color, filled ? color : null);
          expect(box.border, filled ? null : Border.all(color: color));
          const cap = Radius.circular(2);
          expect(
            box.borderRadius,
            BorderRadius.horizontal(
              left: i == 0 ? cap : Radius.zero,
              right: i == expected.length - 1 ? cap : Radius.zero,
            ),
          );
        }
      }
    }
  });

  for (final width in [320.0, 360.0, 402.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('UI-016 calendar & sheets at $width × $scale', (t) async {
        await calendar(t, width: width, scale: scale);
        final rect = t.getRect(cell(day));
        final left = t.getRect(markers(day).first);
        final right = t.getRect(markers(day).last);
        expect(left.size, const Size(11, 4));
        expect(right.size, left.size);
        expect(right.left, closeTo(left.right, .01));
        expect(right.top, closeTo(left.top, .01));
        expect(
          (left.center.dx + right.center.dx) / 2,
          closeTo(rect.center.dx, .01),
        );
        expect(left.bottom, lessThan(rect.bottom));
        final neighbour = date(day).weekday == 1 ? day + 1 : day - 1;
        Rect number(int d) => t.getRect(
          find.descendant(of: cell(d), matching: find.byType(Text)),
        );
        expect(
          number(day).center.dy,
          closeTo(number(neighbour).center.dy, .01),
        );
        expect(number(day).bottom, lessThan(left.top));
        // Even at 200% two adjacent double-digit dates must read separately.
        final tenth = day - date(day).day + 10;
        for (final d in [tenth, tenth + 1]) {
          expect(number(d).width, lessThanOrEqualTo(rect.width - 8));
        }
        if (scale == 1) {
          final disc = find.descendant(
            of: cell(day),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).gradient ==
                      AppColors.calendarToday,
            ),
          );
          expect(t.getSize(disc), const Size.square(40));
          expect(t.getCenter(disc), rect.center);
          expect(number(day).center.dy, closeTo(rect.center.dy, .01));
          expect(left.center.dy - rect.top, closeTo(37, .01));
          expect(rect.height, 48);
          if (width == 402) {
            final card = t.getRect(
              find.byKey(const ValueKey('calendar-glass')),
            );
            expect(card.size, const Size(370, 414));
            for (final label in ['По плану', 'Свободная', 'Сегодня']) {
              expect(
                card.bottom - t.getBottomLeft(find.text(label)).dy,
                closeTo(15, .01),
              );
            }
          }
        }
        await tap(t, cell(day));
        expect(find.text('Предстоит'), findsOneWidget);
        expect(find.text('Завершена'), findsOneWidget);
        final action = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Начать по плану'),
        );
        await t.ensureVisible(action);
        await t.pumpAndSettle();
        expect(action.hitTestable(), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await tap(t, cell(future));
        expect(find.text('11:00'), findsOneWidget);
        expect(find.text('Предстоит'), findsOneWidget);
        await tap(t, find.byTooltip('Свободная · Плечи 11:00 · Действия'));
        final remove = find.text('Убрать из календаря');
        await t.ensureVisible(remove);
        await t.pumpAndSettle();
        expect(remove.hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }
}
