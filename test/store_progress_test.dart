import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    '4.0 · открытый дневник в понедельник совпадает с повторным открытием',
    () {
      // Use the store's protected local date without changing the phone clock.
      final sunday = today() + 14 - date(today()).weekday;
      int noon(Day day) {
        final d = date(day);
        return DateTime(d.year, d.month, d.day, 12).millisecondsSinceEpoch;
      }

      final friday = sunday - 2;
      final plan = Plan('Зачёт', {
        for (final i in [5, 7])
          i: [Move(knownExercises['bench']!, target: 3, goal: 1)],
      });
      final j = Journal()
        ..lastClock = noon(sunday)
        ..body.add(Measure(friday, 0, 70000))
        ..periods.add(Period(friday, noon(friday) - 60000, 70, 'M', [friday]))
        ..activate(plan, friday);
      for (final d in [friday, sunday]) {
        j.history.add(
          Session(
            d,
            [
              Move(
                knownExercises['bench']!,
                sets: List.generate(3, (_) => Entry(g: 100000, reps: 1)),
              ),
            ],
            start: noon(d),
            end: noon(d) + 60000,
            plan: plan.id,
          ),
        );
      }
      final live = DiaryStore()
        ..data = j
        ..refresh();
      expect(live.sport!.discipline.q, 0);
      expect(live.sport!.discipline.lowQ, 420);
      j.lastClock = noon(sunday + 1);
      live.tick();
      final monday = live.sport!;
      expect(monday.discipline.q, 420);
      live.tick();
      expect(live.sport, same(monday));
      final reopened = DiaryStore();
      reopened.data = reopened.decode(
        jsonEncode(j.meta()),
        j.history.map(jsonEncode),
      );
      reopened.refresh();
      expect(reopened.sport!.changes, monday.changes);
      expect(
        monday.changes.where((e) => e.reason.contains('Неделя закрыта')),
        hasLength(1),
      );
    },
  );
  test(
    'Settings and drafts keep progress, schedule, credits and completed edits refresh it',
    () async {
      final db = DiaryStore();
      final d = today();
      final period = Period(d - 1, 1, 80, 'M', [d - 1]);
      final j = Journal()
        ..body.add(Measure(d - 1, 0, 72000))
        ..periods.add(period);
      final move = Move(catalog.first);
      expect(await db.change((_) {}, replace: j), isTrue);
      final original = db.sport, awards = db.earned;
      var notifications = 0;
      db.addListener(() => notifications++);
      expect(await db.change((j) => j.sound = false), isTrue);
      expect(
        await db.change((j) => j.background = AppBackground.mountain),
        isTrue,
      );
      expect(await db.change((j) => j.draft = Session(d, [move])), isTrue);
      expect(
        await db.change((j) => move.sets.add(Entry(g: 40000, reps: 8))),
        isTrue,
      );
      expect(
        await db.change((j) => j.draft!.restEnd = nowMs() + 30000),
        isTrue,
      );
      expect(notifications, 5);
      expect(db.sport, same(original));
      expect(db.earned, same(awards));
      expect(await db.change((j) => j.finish(j.draft!, 60, nowMs())), isTrue);
      expect(db.earned[0], d);
      final edited = j.history.single.clone();
      edited.moves.first.sets.add(Entry(g: 50000, reps: 1));
      expect(await db.change((j) => j.history[0] = edited), isTrue);
      expect(db.sport!.best['bench']!.grams, 50000);
      expect(
        await db.change(
          (j) => j.current!.credits.add(EloCredit('a', d, 150, '')),
        ),
        isTrue,
      );
      expect(db.sport!.days.personal, 150);
      final plan = Plan('Вчера', {
        date(d - 1).weekday: [Move(catalog.first)],
      });
      expect(await db.change((j) => j.activate(plan, d - 1)), isTrue);
      bool missed() => db.sport!.days.daily[d - 1]?.planned ?? false;
      expect(missed(), isTrue);
      expect(db.sport!.days.personal, 150);
      expect(await db.change((j) => j.transfers[d - 1] = d), isTrue);
      expect(missed(), isFalse);
      expect(await db.change((j) => j.transfers.clear()), isTrue);
      expect(missed(), isTrue);
      expect(await db.change((j) => j.breaks[d - 1] = d - 1), isTrue);
      expect(missed(), isFalse);
      expect(await db.change((j) => j.history.clear()), isTrue);
      expect(db.earned[0], isNull);
      expect(db.sport!.collected, 0);
      expect(
        await db.change(
          (j) => j.draft = Session(d, [
            Move(catalog.first, sets: [Entry(reps: -1)]),
          ]),
        ),
        isFalse,
      );
      expect(db.data.draft, isNull);
      expect(db.sport!.days.personal, 150);
    },
  );
}
