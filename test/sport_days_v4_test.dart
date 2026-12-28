import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/sport_days.dart';

final jan = civil(DateTime.utc(2027));

void settle(
  SportDays d,
  Day day, {
  int sets = 0,
  bool plan = false,
  bool miss = false,
  bool change = false,
  int manual = 0,
}) {
  d.apply(
    day,
    sets: plan ? 1 : sets,
    planned: plan || miss,
    passed: plan,
    missed: miss,
    credits: [if (manual != 0) EloCredit('$day', day, manual, '')],
    newPeriod: change,
  );
}

// Three non-adjacent plans at 20, five adjacent ones at 8.
void earn100(SportDays d, Day start) {
  for (var i = 0; i < 10; i++) {
    settle(d, start + i, plan: i != 2 && i != 5);
  }
}

void main() {
  late SportDays d;
  setUp(() => d = SportDays(v4: true));

  test('A01 · за 2 + 1 подход и ещё одну сессию начисляется 15/0', () {
    settle(d, jan, sets: 2);
    expect(d.log, isEmpty);
    settle(d, jan, sets: 1);
    settle(d, jan, sets: 3);
    final e = d.log.single;
    expect((e.seasonNominal, e.personalNominal), (15, 0));
    expect((d.seasonEarned, d.personalEarned), (15, 0));
    expect((d.season, d.personal), (15, 0));
  });

  test('A02 · первые 11 планов дают 275, дальше не больше 30 за план', () {
    for (var i = 0; i < 11; i++) {
      settle(d, jan + i * 2, plan: true);
      expect(
        (d.log.last.seasonDelta, d.log.last.personalDelta),
        (20 + i, 20 + i),
      );
      settle(d, jan + i * 2 + 1);
    }
    expect((d.season, d.personal), (275, 275));
    settle(d, jan + 22, sets: 3);
    expect(d.streak, 11);
    settle(d, jan + 23);
    settle(d, jan + 24, plan: true);
    expect((d.seasonEarned, d.personalEarned, d.streak), (320, 305, 12));
  });

  test('A03 · соседний день сбрасывает серию', () {
    settle(d, jan, plan: true);
    settle(d, jan + 1, plan: true);
    expect(d.streak, 0);
    settle(d, jan + 2);
    settle(d, jan + 3, plan: true);
    expect(d.log.map((e) => e.seasonDelta), [20, 8, 20]);
    expect(d.log.map((e) => e.personalDelta), [20, 8, 20]);
  });

  for (final yesterday in [false, true]) {
    for (final change in [false, true]) {
      test(
        'A04 · свободная и план, вчерашний зачёт $yesterday, смена категории $change',
        () {
          settle(d, jan, sets: yesterday ? 3 : 0);
          settle(d, jan + 1, sets: 3);
          final before = d.season;
          settle(d, jan + 1, plan: true, change: change);
          final extra = d.log.last;
          final full = yesterday ? 8 : 20;
          final diff = yesterday ? 0 : 5;
          expect((extra.seasonNominal, extra.personalNominal), (diff, full));
          expect((extra.seasonDelta, extra.personalDelta), (diff, full));
          expect(d.training!.personalRewardV4, full);
          expect(d.personal, full);
          if (change) expect(d.archives.single.season, before);
          expect(d.season, change ? diff : before + diff);
          settle(d, jan + 1, plan: true);
          expect(d.log.last, same(extra));
          expect((d.seasonEarned, d.personalEarned), (before + diff, full));
        },
      );
    }
  }

  test('A05 · отдых после пропуска сохраняет цепочку', () {
    earn100(d, jan);
    expect((d.season, d.personal), (100, 100));
    settle(d, jan + 10, miss: true);
    expect((d.season, d.personal), (80, 80));
    settle(d, jan + 11);
    settle(d, jan + 12, miss: true);
    expect((d.season, d.personal), (50, 50));
    expect((d.seasonLost, d.personalLost), (50, 50));
  });

  test('A06 · штраф после свободного занятия, затем ручная операция', () {
    earn100(d, jan);
    settle(d, jan + 10);
    settle(d, jan + 11, sets: 3, miss: true);
    final reward = d.log[d.log.length - 2];
    expect((reward.season, reward.personal), (115, 100));
    expect((d.season, d.personal), (95, 80));
    settle(d, jan + 12, sets: 3, miss: true, manual: 42);
    expect((d.streak, d.log[d.log.length - 2].nominal), (-1, -20));
    expect((d.season, d.personal), (83, 102));
  });

  test('A07 · фактические списания ограничены остатками отдельно', () {
    for (var i = 0; i < 6; i++) {
      settle(d, jan + i, sets: i == 1 ? 0 : 3);
    }
    settle(d, jan + 6, miss: true);
    settle(d, jan + 7, miss: true);
    expect((d.season, d.personal), (4, 0));
    settle(d, jan + 8, miss: true);
    expect((d.season, d.personal), (0, 0));
    expect((d.log.last.seasonDelta, d.log.last.personalDelta), (-4, 0));
    expect((d.seasonLost, d.personalLost), (54, 0));
    settle(d, jan + 9, plan: true);
    expect((d.season, d.personal), (20, 20));
  });

  test('A08 · 800/521 переходит в 0/260. Вчерашний зачёт сохраняется', () {
    for (var i = 8; i > 0; i--) {
      final start = jan - i * 11;
      settle(d, start);
      earn100(d, start + 1);
    }
    settle(d, jan - 1, manual: -279);
    expect((d.season, d.personal), (800, 521));
    settle(d, jan, plan: true);
    final archive = d.archives.single;
    expect((archive.season, archive.personal), (800, 521));
    final reset = d.log[d.log.length - 2];
    expect((reset.season, reset.personal), (0, 260));
    expect((d.season, d.personal), (8, 268));
    expect((d.seasonLost, d.personalLost), (0, 0));
    expect((d.seasonEarned, d.personalEarned), (808, 808));
  });

  test('A09 · после двух кварталов из 521 остаётся 130', () {
    settle(d, jan - 1, manual: 521);
    for (var day = jan; day <= civil(DateTime.utc(2027, 4)); day++) {
      settle(d, day);
    }
    expect(d.archives.map((a) => a.personal), [521, 260]);
    expect((d.season, d.personal), (0, 130));
  });

  test('A10 · понедельник, квартал и категория совпадают', () {
    final april = civil(DateTime.utc(2030, 4));
    settle(d, april - 1, plan: true, manual: 501);
    settle(d, april);
    settle(d, april, change: true, plan: true);
    expect(d.archives.single.end, april - 1);
    expect((d.season, d.personal), (8, 268));
    expect(d.log.where((e) => e.day == april).length, 2);
  });

  test('A10 · в утреннем периоде остаются его очки за свободное занятие', () {
    final april = civil(DateTime.utc(2030, 4));
    settle(d, april - 1, manual: 521);
    settle(d, april, sets: 3);
    settle(d, april, change: true, plan: true);
    expect(d.archives.map((a) => a.season), [0, 15]);
    expect((d.season, d.personal), (5, 280));
    expect((d.seasonEarned, d.personalEarned), (20, 20));
  });

  test('A11 · штраф в последний и первый день квартала', () {
    earn100(d, jan - 11);
    settle(d, jan - 1, miss: true);
    settle(d, jan, miss: true);
    expect((d.season, d.personal), (0, 10));
    expect((d.seasonLost, d.personalLost), (20, 50));
    expect((d.log.last.seasonNominal, d.log.last.personalNominal), (-30, -30));
  });

  test('A12 · предельный баланс не завышает фактические начисления', () {
    settle(d, jan, manual: 0x7fffffffffffffff - 2);
    settle(d, jan + 1, plan: true);
    expect((d.seasonEarned, d.personalEarned), (20, 2));
    expect((d.log.last.seasonNominal, d.log.last.personalNominal), (20, 20));
  });

  test('A12 · ручные поправки не входят в доходы и потери тренировок', () {
    settle(d, jan, sets: 3, manual: 4);
    settle(d, jan + 1, miss: true, manual: 10);
    expect((d.seasonLost, d.personalLost), (15, 4));
    expect((d.season, d.personal), (0, 10));
    settle(d, jan + 2, manual: -20);
    expect((d.log.last.seasonNominal, d.log.last.personalNominal), (0, -20));
    expect((d.log.last.seasonDelta, d.log.last.personalDelta), (0, -10));
    expect((d.seasonEarned, d.personalEarned), (15, 0));
    expect((d.seasonLost, d.personalLost), (15, 4));
  });
}
