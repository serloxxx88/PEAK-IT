import 'dart:collection';
import 'dart:math';

import 'journal.dart';
import 'training.dart';

class SportDayEvent {
  final Day day;
  final String reason;
  final int nominal, personalDelta, seasonDelta, personal, season;
  final EloCredit? credit;
  final TrainingDay? reward;

  const SportDayEvent._(
    this.day,
    this.reason,
    this.nominal,
    this.personalDelta,
    this.seasonDelta,
    this.personal,
    this.season,
    this.credit,
    this.reward,
  );
}

class SeasonArchive {
  final Day start, end;
  final int season, personal;

  const SeasonArchive._(this.start, this.end, this.season, this.personal);
}

/// Replay in diary order. A category change can split one day in two.
class SportDays {
  final log = <SportDayEvent>[];
  final archives = <SeasonArchive>[];
  final _covered = Queue<Day>();
  Day? _start;
  late Day _nextQuarter;
  int personal = 0, season = 0, earned = 0, lost = 0;
  TrainingDay? training;

  int get coverage => _covered.length;
  int get streak => training?.streak ?? 0;

  void _trim(Day day) {
    while (_covered.isNotEmpty && _covered.first <= day - 56) {
      _covered.removeFirst();
    }
  }

  /// Also accepts qualifying dates before the first period, oldest first.
  /// Their activity counts, but their points and streak do not.
  void seed(Day day) {
    _trim(day);
    final first = _covered.isEmpty ? day - 6 : max(day - 6, _covered.last + 1);
    for (var d = first; d <= day; d++) {
      _covered.addLast(d);
    }
  }

  void _record(
    Day day,
    String reason,
    int nominal,
    int personalChange,
    int seasonChange, {
    EloCredit? credit,
    TrainingDay? reward,
  }) {
    final dp = personalChange.clamp(-personal, 0x7fffffffffffffff - personal);
    final ds = max(-season, seasonChange);
    personal += dp;
    season += ds;
    log.add(
      SportDayEvent._(
        day,
        reason,
        nominal,
        dp,
        ds,
        personal,
        season,
        credit,
        reward,
      ),
    );
  }

  void _open(Day day) {
    final d = date(day);
    final nextMonth = ((d.month - 1) ~/ 3 + 1) * 3 + 1;
    _nextQuarter = civil(DateTime.utc(d.year, nextMonth));
    _start = day;
  }

  void apply(
    Day day, {
    required int sets,
    required bool planned,
    required bool passed,
    required bool missed,
    required List<EloCredit> credits,
    required bool newPeriod,
  }) {
    final start = _start;
    if (start == null) {
      _open(day);
    } else if (day >= _nextQuarter || newPeriod) {
      final quarter = day >= _nextQuarter;
      // Avoid an empty segment if a category opens at the start of a quarter.
      if (start != day || season != 0) {
        archives.add(SeasonArchive._(start, training!.day, season, personal));
        _record(
          day,
          quarter
              ? 'Новый квартал · перенесена половина остатка'
              : 'Смена категории или группы · новый сезонный зачёт',
          0,
          quarter ? personal ~/ 2 - personal : 0,
          -season,
        );
      }
      _open(day);
    }

    final result = TrainingDay.settle(
      day: day,
      previous: training,
      streak: streak,
      sets: sets,
      planned: planned,
      passed: passed,
      missed: missed,
    );
    training = result;
    if (result.qualified) {
      seed(day);
    } else {
      _trim(day);
    }
    final reward = result.reward;
    if (reward > 0) {
      final reason = result.consecutive
          ? 'Дни подряд · бонусная серия сброшена'
          : result.passed
          ? 'Выполнен $streak-й план в серии'
          : 'Тренировка · ${workingSets(result.sets)}';
      _record(day, reason, reward, reward, reward, reward: result);
      earned += reward;
    }
    final penalty = result.penalty;
    if (penalty > 0) {
      _record(day, 'Пропуск №${-streak}', -penalty, -penalty, -penalty);
      lost -= log.last.personalDelta;
    }
    for (final credit in credits) {
      final reason = credit.points < 0
          ? 'Ручное списание'
          : 'Ручное начисление';
      _record(
        day,
        credit.note.isEmpty ? reason : '$reason · ${credit.note}',
        credit.points,
        credit.points,
        0,
        credit: credit,
      );
    }
  }
}
