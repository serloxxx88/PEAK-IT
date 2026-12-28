import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/ui.dart';

final april = civil(DateTime.utc(2030, 4, 1));
final first = april - 10;
Move bench() => Move(knownExercises['bench']!, target: 3, goal: 5);
Session workout(int day, int hour, {Plan? plan}) {
  final at = day * millis + hour * 3600000;
  return Session(
    day,
    [bench()..sets.addAll(List.generate(3, (_) => Entry(g: 100000, reps: 1)))],
    start: at - 60000,
    end: at,
    completedAt: at,
    plan: plan?.id,
  );
}

Journal split() {
  final evidence = [first + 1, first + 4, april];
  return Journal()
    ..sportVersion = 4
    ..body.add(Measure(first, 0, 70000))
    ..body.addAll([for (final day in evidence) Measure(day, 0, 80000)])
    ..periods.add(Period(first, first * millis, 70, 'M', [first]))
    ..periods.add(
      Period(april, april * millis + 12 * 3600000, 80, 'M', evidence),
    );
}

void main() {
  test(
    'Два перехода за дату · промежуточный период не видит позднее выполнение',
    () {
      final j = split();
      j.periods.add(
        Period(april, april * millis + 18 * 3600000, 80, 'F', [april]),
      );
      final plan = Plan('Жим', {
        1: [bench()],
      });
      j.activate(plan, april);
      j.history.add(workout(april, 20, plan: plan));
      expect(
        sportReplay(j, april, throughPeriod: 1)!.discipline!.current.done,
        0,
      );
      expect(sportReplay(j, april)!.discipline!.current.done, 1);
    },
  );
  test('ZIP · принимаются только согласованные пары правил и дневника', () {
    final j = split();
    for (final version in [2, 3, 4]) {
      j.sportVersion = version;
      final content = utf8.encode(jsonEncode(j));
      for (final rules in [1, 2, 3, 4, 5, 4.0]) {
        final bytes = pack({
          'manifest.json': utf8.encode(
            jsonEncode({
              'format': 1,
              'schema': 1,
              'rules': rules,
              'files': {'journal.json': sha256.convert(content).toString()},
            }),
          ),
          'journal.json': content,
        });
        if (rules is int && (rules == 1 ? 2 : rules) == version) {
          expect(restore(bytes).sportVersion, version);
        } else {
          expect(() => restore(bytes), throwsFormatException);
        }
      }
    }
    for (final invalid in [null, 1, 5, 3.0, '4']) {
      expect(
        () => Journal.read({...j.toJson(), 'sportVersion': invalid}),
        throwsFormatException,
      );
    }
    expect(() => j.switchRating(5, {}), throwsFormatException);
    j.switchRating(4, {9: first});
    expect(j.priorAwards, isNull);
    j.switchRating(2, {});
    expect(restore(backup(j)).priorAwards, isEmpty);
  });

  for (final yesterday in [true, false]) {
    test('A04 · срезы до и после плана в день перехода, вчера $yesterday', () {
      final j = split();
      final plan = Plan('Жим', {
        1: [bench()],
      });
      j.activate(plan, april);
      if (yesterday) j.history.add(workout(april - 1, 12));
      final am = workout(april, 9);
      final pm = workout(april, 14, plan: plan);
      j.history.addAll([am, pm]);
      final receipt = sportReceipt(j, pm)!;
      final before = receipt.before, after = receipt.after;
      expect(
        (before.discipline!.current.done, after.discipline!.current.done),
        (0, 1),
      );
      expect((before.days.season, before.days.personal), (0, 0));
      expect((
        after.days.season,
        after.days.personal,
      ), yesterday ? (0, 8) : (5, 20));
      expect(after.days.archives.last.season, yesterday ? 8 : 15);
      expect(after.days.training!.totalReward, yesterday ? 8 : 20);
      expect(sportReceipt(j, am)!.after.discipline!.current.done, 0);
      expect(
        sportReplay(j, april, throughPeriod: 0)!.discipline!.current.done,
        0,
      );
      final copy = restore(backup(j));
      final repeated = sportReplay(
        copy,
        april,
        history: [...copy.history, ...j.history],
      )!;
      expect(repeated.discipline!.current.done, 1);
      expect(repeated.days.personal, after.days.personal);
    });
  }

  test(
    'A10 · понедельник, квартал, категория, один сдвиг окна и один перенос',
    () {
      final j = split();
      final plan = Plan('Жим', {
        7: [bench()],
        1: [bench()],
      });
      j.activate(plan, april - 1);
      j.history.add(workout(april - 1, 10, plan: plan));
      j.periods.first.credits.add(EloCredit('m', april - 1, 501, ''));
      final s = sportReplay(restore(backup(j)), april)!;
      expect(s.days.archives.single.personal, 521);
      expect((s.days.season, s.days.personal), (0, 260));
      expect(
        s.changes.where((c) => c.reason.contains('Неделя закрыта')),
        hasLength(1),
      );
      expect(s.discipline!.q, 210);
      // Monday counts once. Sunday is still ahead in the same week.
      expect(s.discipline!.current.planned, 2);
      expect(s.discipline!.available, 2);
      expect(s.collected, 0);
      j.periods.first.credits.add(EloCredit('m2', april, 50, ''));
      j.current!.credits.add(EloCredit('m3', april, -25, ''));
      final closed = sportReplay(j, april + 1)!;
      expect(
        closed.days.log
            .where((e) => e.day == april)
            .map((e) => e.personalDelta),
        [-261, -20, 50, -25],
      );
      expect(closed.days.personal, 265);
    },
  );

  test('Пересчёт 2/3 → 4 → исходная версия не меняет ни один факт', () {
    for (final v in [2, 3]) {
      final j = split()..sportVersion = v;
      final p = Plan('Жим', {
        1: [bench()],
      });
      j.activate(p, april);
      j.transfers[april + 7] = april + 8;
      j.breaks[first + 1] = first + 2;
      j.history.add(workout(april, 17, plan: p));
      j.current!.credits.add(EloCredit('gift', april, 50, 'тест'));
      final old = jsonEncode(j);
      j.switchRating(4, {7: april});
      final copy = restore(backup(j));
      final reopened = store.decode(
        jsonEncode(copy.meta()),
        copy.history.map(jsonEncode),
      );
      expect(reopened.sportVersion, 4);
      expect(sportReplay(reopened, april)!.days.personal, 70);
      reopened.switchRating(v, {});
      expect(reopened.priorAwards, {7: april});
      expect(jsonEncode(reopened.toJson()..remove('priorAwards')), old);
    }
  });
}
