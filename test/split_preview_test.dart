import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/screens/elo_details.dart';
import 'package:peakit/ui.dart';

import 'sport_replay_v4_test.dart' show journal, lift, monday, workout;

Session free(Day day, String id, {int hour = 12}) =>
    workout(day, [lift(id, 50, sets: 3)], hour: hour);

TrainingPreview preview(
  Journal j,
  Session w,
  Day through, {
  bool deleting = false,
}) => previewTraining(
  j,
  {},
  w,
  through * millis,
  until: through,
  deleting: deleting,
  sportDays: (day, history) => sportReplay(j, day, history: history)!.days,
)!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Зачёт между пропусками меняет следующий штраф даже без новой награды за четверг',
    () {
      final j = journal();
      j.current!.credits.add(EloCredit('m', monday, 100, ''));
      j.activate(
        Plan('Два дня', {
          for (final wd in [2, 4])
            wd: [Move(knownExercises['bench']!, target: 3, goal: 1)],
        }),
        monday,
      );
      final p = preview(j, free(monday + 2, 'barrow'), monday + 4);
      final next = p.changes.last;
      expect((next.day, next.oldPenalty, next.penalty), (monday + 3, 30, 20));
      expect(p.personalDelta, 10);
      expect(
        p.delta,
        0,
      ); // No debt: the second miss consumes the available +15.
    },
  );

  test(
    'Вечернее добавление и удаление меняют вторник и все последующие бонусы',
    () {
      final j = journal();
      const planId = 'alternating';
      j.activate(
        Plan('Сплит', {
          for (final (weekday, id) in [
            (1, 'bench'),
            (3, 'squat'),
            (4, 'bench'),
          ])
            weekday: [Move(knownExercises[id]!, target: 3, goal: 1)],
        }, id: planId),
        monday,
      );
      j.history.addAll([
        workout(monday, [lift('bench', 50, sets: 3)], plan: planId),
        free(monday + 1, 'barrow'),
        workout(monday + 2, [lift('squat', 50, sets: 3)], plan: planId),
        workout(monday + 3, [lift('bench', 50, sets: 3)], plan: planId),
      ]);
      final data = jsonEncode(j);
      final pm = free(monday + 1, 'bench', hour: 18);
      final p = preview(j, pm, monday + 3);
      expect(jsonEncode(j), data);
      expect((p.delta, p.personalDelta), (-9, -2));
      expect(p.changes.map((c) => (c.before, c.after, c.oldStreak, c.streak)), [
        (15, 8, 1, 0),
        (21, 20, 2, 1),
        (22, 21, 3, 2),
      ]);
      expect(p.day!.splitReason, SplitReason.repeat);
      j.history.add(pm);
      final r = preview(j, pm, monday + 3, deleting: true);
      expect((r.delta, r.personalDelta), (9, 2));
      expect(r.day!.splitReason, SplitReason.different);
      expect(r.changes.last.streak, 3);
      expect(j.history.last, same(pm));
    },
  );

  test(
    'Перенос сохраняет зачёт и меняет четыре даты, даже если итог равен нулю',
    () {
      final pm = free(monday + 1, 'bench', hour: 18);
      final j = journal()
        ..history.addAll([
          free(monday, 'bench'),
          free(monday + 1, 'barrow'),
          pm,
          free(monday + 2, 'bench'),
          free(monday + 3, 'bench'),
          free(monday + 4, 'barrow'),
          free(monday + 5, 'bench'),
        ]);
      final moved = workout(monday + 4, pm.moves, id: pm.id, hour: 18);
      final p = preview(j, moved, monday + 5);
      expect((p.delta, p.personalDelta), (0, 0));
      expect(p.changes.map((c) => (c.day - monday, c.before, c.after)), [
        (1, 8, 15),
        (2, 8, 15),
        (4, 15, 8),
        (5, 15, 8),
      ]);
      expect(pm.day, monday + 1);
      j.breaks[monday + 4] = monday + 4;
      final paused = preview(j, moved, monday + 5);
      expect(paused.day, isNull);
      expect(paused.delta, 14);
      final early = workout(monday - 1, pm.moves, id: pm.id);
      expect(preview(j, early, monday + 5).delta, 14);
    },
  );

  test(
    'Ввод вчерашнего занятия учитывает начисления до начала квартала и закрытый пропуск',
    () {
      final d = civil(DateTime.utc(2027, 4, 1));
      final j = journal();
      j.activate(
        Plan('День', {
          date(d - 1).weekday: [
            Move(knownExercises['bench']!, target: 3, goal: 1),
          ],
        }),
        d - 1,
      );
      final slot = j.slot(d - 1)!;
      final w = workout(d - 1, [
        lift('bench', 60, sets: 3),
      ], plan: slot.plan.id);
      final p = preview(j, w, d);
      expect(p.day!.totalReward, 20);
      expect((p.delta, p.personalDelta), (0, 10));
      expect(p.changes.single.streak, 1);
    },
  );

  test('Подпись и суммы совпадают с итогом дня, без записи в базу', () async {
    final d = today();
    final j = Journal()
      ..sportVersion = 4
      ..body.add(Measure(d - 1, 0, 70000))
      ..periods.add(Period(d - 1, 1, 70, 'M', [d - 1]))
      ..history.addAll([free(d - 1, 'bench'), free(d, 'barrow')]);
    final saved = store.data;
    addTearDown(() async {
      await store.change((_) {}, replace: saved);
    });
    expect(await store.change((_) {}, replace: j), isTrue);
    final evening = free(d, 'bench', hour: 18);
    final note = trainingNotice(evening, nowMs())!;
    expect((note.season, note.personal), (-7, 0));
    expect(note.message, contains(stamp(d - 1)));
    expect(note.message, contains(stamp(d)));
    expect(note.message, contains('серия сброшена'));
    expect(store.sport!.days.seasonEarned, 30);
    expect(j.history.length, 2);
    j.history.add(evening);
    store.refresh();
    final deletion = trainingNotice(evening, nowMs(), deleting: true)!;
    expect((deletion.season, deletion.personal), (7, 0));
    expect(deletion.message, contains('+8 → +15'));
    expect(deletion.message, contains('серия сохранена'));
  });
}
