import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/athlete.dart';
import 'package:peakit/screens/workout.dart';
import 'package:peakit/ui.dart';

void main() {
  testWidgets('План после свободной тренировки доплачивает только разницу', (
    t,
  ) async {
    final d = today();
    final leg = knownExercises['legpress']!;
    final plan = Plan('Короткий план', {
      date(d).weekday: [Move(leg)],
    });
    Move work(int count) =>
        Move(leg, sets: List.generate(count, (_) => Entry(g: 40000, reps: 6)));
    final j = Journal()
      ..body.add(Measure(d, 0, 52000))
      ..periods.add(Period(d, 1, 60, 'M', [d]))
      ..activate(plan, d)
      ..history.add(Session(d, [work(3)], start: 10000, end: 70000))
      ..draft = Session(d, [work(1)], plan: plan.id, logged: true);
    expect(await store.change((_) {}, replace: j), isTrue);
    await t.pumpWidget(const MaterialApp(home: Workout()));
    await t.tap(find.text('Сохранить запись'));
    await t.pumpAndSettle();
    expect(find.textContaining('награда +15 → +20'), findsOneWidget);
    expect(store.sport!.days.season, 15);
    expect(store.sport!.days.personal, 0);
    expect(store.sport!.elo, isNull);
    await t.enterText(find.byType(TextField).first, '00:01:30');
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    final days = store.sport!.days;
    expect((days.season, days.personal, days.streak), (20, 20, 1));
    expect(store.sport!.elo, isNull);
    await t.scrollUntilVisible(
      find.text('Рейтинг').first,
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Рейтинг').first);
    await t.pumpAndSettle();
    expect(days.log.last.reason, 'Выполнен 1-й план в серии');
    await t.scrollUntilVisible(
      find.text('Доплата за план. За день +20.'),
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(find.text('+5'), findsOneWidget);
    expect(find.text('+20'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Дни подряд · предупреждение, итог и история, $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 2);
      addTearDown(t.view.reset);
      final d = today();
      Move work() => Move(
        knownExercises['legpress']!,
        sets: List.generate(3, (_) => Entry(g: 40000, reps: 6)),
      );
      final j = Journal()
        ..body.add(Measure(d - 1, 0, 52000))
        ..periods.add(Period(d - 1, 1, 60, 'M', [d - 1]))
        ..history.add(Session(d - 1, [work()], start: 10000, end: 70000))
        ..draft = Session(d, [work()], logged: true);
      expect(await store.change((_) {}, replace: j), isTrue);
      final opening = store.sport!.days.seasonEarned;
      await t.pumpWidget(const MaterialApp(home: Workout()));
      await t.tap(find.text('Сохранить запись'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Повтор групп · +8 за день, серия сброшена'),
        findsOneWidget,
      );
      expect(store.sport!.days.seasonEarned, opening);
      await t.enterText(find.byType(TextField).first, '00:12:30');
      await t.ensureVisible(find.text('Сохранить'));
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(store.sport!.days.seasonEarned, opening + 8);
      expect(store.sport!.days.personal, 0);
      Future<void> reveal(Finder f) async {
        await t.scrollUntilVisible(
          f,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
      }

      await t.scrollUntilVisible(
        find.text('Рейтинг').first,
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Рейтинг').first);
      await t.pumpAndSettle();
      await reveal(
        find.textContaining('Повтор групп · +8 за день, серия сброшена'),
      );
      expect(find.text('+8'), findsOneWidget);
      await t.pumpWidget(
        MaterialApp(key: UniqueKey(), home: const RatingPage()),
      );
      await t.pumpAndSettle();
      final history = find.text('История рейтинга');
      await reveal(history);
      await t.tap(history);
      await t.pumpAndSettle();
      final detail = find.textContaining('Сезон +8 · итог');
      await reveal(detail);
      expect(detail, findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  for (final retry in [false, true]) {
    testWidgets('Finishing blocks double taps and Back, retry=$retry', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = retry ? const Size(320, 640) : const Size(390, 844);
      addTearDown(t.view.reset);
      final draft = Session(today(), [
        Move(
          knownExercises['bench']!,
          sets: List.generate(3, (_) => Entry(g: 60000, reps: 6)),
        ),
      ], logged: true);
      final journal = Journal()
        ..body.add(Measure(today(), 0, 80000))
        ..periods.add(Period(today(), 1, 80, 'M', [today()]))
        ..draft = draft;
      await store.change((_) {}, replace: journal);
      expect(store.sport!.collected, 0);
      final pending = Completer<void>();
      var attempts = 0;
      store.persistent = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(local, (
        call,
      ) async {
        expect(call.method, 'save');
        attempts++;
        await pending.future;
        if (retry && attempts == 1) throw PlatformException(code: 'disk-full');
        return true;
      });
      addTearDown(() => store.persistent = false);
      await t.pumpWidget(const MaterialApp(home: Workout()));
      await t.tap(find.text('Сохранить запись'));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Сохранить'), findsNothing);
      expect(diary.draft, same(draft));
      await t.tap(find.text('Сохранить запись'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, '00:20:30');
      final save = find.text('Сохранить');
      await t.ensureVisible(save);
      await t.pumpAndSettle();
      await t.tap(save);
      await t.tap(save);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.tapAt(const Offset(10, 10));
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(save, findsOneWidget);
      expect(attempts, 1);
      pending.complete();
      await t.pumpAndSettle();
      if (retry) {
        expect(diary.draft!.id, draft.id);
        expect(store.sport!.collected, 0);
        expect(store.sport!.elo, isNull);
        expect(store.sport!.days.season, 0);
        expect(diary.history, isEmpty);
        expect(
          t.widget<TextField>(find.byType(TextField).first).controller!.text,
          '20',
        );
        expect(
          t.widget<TextField>(find.byType(TextField).last).controller!.text,
          '30',
        );
        await t.ensureVisible(save);
        await t.pumpAndSettle();
        await t.tap(save);
        await t.pumpAndSettle();
      }
      expect(find.byType(Summary), findsOneWidget);
      expect(diary.history.single.seconds(0), 1230);
      expect(diary.draft, isNull);
      expect(store.sport!.collected, 1);
      expect(store.sport!.elo, isNull);
      expect(store.sport!.days.season, 15);
      expect(store.sport!.days.personal, 0);
      expect(store.earned[7], today());
      expect(attempts, retry ? 2 : 1);
    });
  }
}
