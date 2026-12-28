import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/sport_days.dart';

final jan = civil(DateTime.utc(2027));

// Diary codes used in ELO_STRENGTH_PILOT. X is free instead of scheduled.
void play(
  SportDays days,
  Day day,
  String code, {
  bool newPeriod = false,
  List<EloCredit> credits = const [],
}) {
  days.apply(
    day,
    sets: switch (code) {
      'F' || 'X' => 3,
      'P' || '1' => 1,
      '2' => 2,
      _ => 0,
    },
    planned: 'PMX'.contains(code),
    passed: code == 'P',
    missed: 'MX'.contains(code),
    credits: credits,
    newPeriod: newPeriod,
  );
}

void main() {
  test('Три рабочих подхода или короткий план, без двойного зачёта', () {
    final d = SportDays();
    play(d, jan, '1');
    expect(d.log, isEmpty);
    play(d, jan, '2');
    expect((d.personal, d.season), (0, 15));
    play(d, jan, 'P');
    expect((d.personal, d.season), (20, 20));
    play(d, jan, 'P');
    expect(d.log.map((e) => e.nominal), [15, 5]);
    play(d, jan + 1, 'P');
    expect((d.streak, d.seasonEarned), (0, 28));
    play(d, jan + 2, '-');
    play(d, jan + 3, 'P');
    expect((d.streak, d.seasonEarned), (1, 48));
  });

  test('Одиннадцатый план даёт +30, квартал не сбрасывает серию', () {
    final d = SportDays();
    final april = civil(DateTime.utc(2027, 4));
    for (var i = 0; i <= 22; i++) {
      play(d, april - 20 + i, i.isEven ? 'P' : '-');
    }
    expect((d.archives.single.season, d.streak), (245, 12));
    expect(
      (d.personal, d.season, d.seasonEarned, d.seasonLost),
      (182, 60, 305, 0),
    );
    expect(d.log.where((e) => e.nominal > 0).last.nominal, 30);
  });

  test(
    'На границе квартала в личный остаток не попадают очки свободных тренировок',
    () {
      final d = SportDays();
      final july = civil(DateTime.utc(2027, 7));
      final october = civil(DateTime.utc(2027, 10));
      for (var day = july; day < october; day++) {
        play(
          d,
          day,
          day >= october - 3
              ? 'M'
              : day < july + 80 && (day - july).isEven
              ? 'F'
              : '-',
        );
      }
      expect(
        (d.seasonEarned, d.seasonLost, d.personal, d.season),
        (600, 80, 0, 520),
      );
      play(d, october, '-');
      final q = d.archives.single;
      expect(
        (q.start, q.end, q.season, q.personal),
        (july, october - 1, 520, 0),
      );
      expect(
        (d.seasonEarned, d.seasonLost, d.personal, d.season),
        (600, 80, 0, 0),
      );
      expect((d.log.last.personalDelta, d.log.last.seasonDelta), (0, -520));
      play(d, october + 1, 'M');
      final penalty = d.log.last;
      expect(
        (penalty.nominal, penalty.personalDelta, penalty.seasonDelta),
        (-30, 0, 0),
      );
      expect((d.personal, d.season, d.seasonLost, d.streak), (0, 0, 80, -4));
    },
  );

  for (final m in [1, 4, 7, 10]) {
    test('Соседние даты и смена категории в начале квартала $m', () {
      final d = SportDays();
      final day = civil(DateTime.utc(2027, m));
      play(d, day - 1, 'F', newPeriod: true);
      play(d, day, '-');
      play(d, day, 'P', newPeriod: true);
      expect(d.archives.single.end, day - 1);
      expect(d.log.map((e) => e.personalDelta), [0, 0, 8]);
      expect((d.personal, d.season, d.streak), (8, 8, 0));
    });
  }

  test('При смене категории сезон начинается с доплаты за план', () {
    final d = SportDays();
    play(d, jan, 'P');
    play(d, jan + 1, '-');
    play(d, jan + 2, 'F');
    play(d, jan + 2, 'P', newPeriod: true);
    expect((d.archives.single.end, d.archives.single.season), (jan + 2, 35));
    expect((d.personal, d.season, d.seasonEarned, d.streak), (41, 6, 41, 2));
    expect(d.training!.totalReward, 21);
    play(d, jan + 2, 'F', newPeriod: true);
    expect((d.personal, d.season, d.seasonEarned, d.streak), (41, 0, 41, 2));
  });

  test('Личные операции сохраняют порядок и не влияют на карьеру и сезон', () {
    final d = SportDays();
    final add = EloCredit('1', jan, 4, 'заметка');
    play(d, jan, '-', credits: [EloCredit('0', jan, -5, ''), add]);
    expect(
      (d.log.last.credit, d.log.last.personal, d.log.last.season),
      (add, 4, 0),
    );
    expect(d.log.last.reason, contains('заметка'));
    play(d, jan + 1, 'M');
    play(d, jan + 2, 'M');
    expect(
      d.log.skip(2).map((e) => (e.nominal, e.personalDelta, e.seasonDelta)),
      [(-20, -4, 0), (-30, 0, 0)],
    );
    play(d, jan + 3, 'F');
    expect(
      (d.personal, d.season, d.seasonLost, d.seasonEarned),
      (0, 15, 0, 15),
    );
    play(d, jan + 4, 'M', credits: [EloCredit('2', jan + 4, 100, '')]);
    expect(
      (d.personal, d.season, d.seasonLost, d.seasonEarned),
      (100, 0, 15, 15),
    );
  });

  test('Штраф отдельно ограничивается каждым остатком', () {
    final d = SportDays();
    play(d, jan, 'P', credits: [EloCredit('1', jan, -100, '')]);
    play(d, jan + 1, 'M');
    expect((d.log.last.personalDelta, d.log.last.seasonDelta), (0, -20));
    play(d, jan + 2, 'X');
    expect(
      d.log.skip(3).map((e) => (e.nominal, e.personalDelta, e.seasonDelta)),
      [(15, 0, 15), (-20, 0, -15)],
    );
    expect((d.streak, d.seasonEarned, d.seasonLost), (-1, 35, 35));
  });

  test('Два периода с крупными ручными операциями не переполняют баланс', () {
    const limit = 0x7fffffffffffffff;
    final d = SportDays();
    play(d, jan, '-', credits: [EloCredit('a', jan, limit - 30000, '')]);
    play(
      d,
      jan + 1,
      '-',
      newPeriod: true,
      credits: [EloCredit('b', jan + 1, 40000, '')],
    );
    expect((d.personal, d.season, d.log.last.personalDelta), (limit, 0, 30000));
  });
}
