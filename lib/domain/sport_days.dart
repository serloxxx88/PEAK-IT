import 'dart:collection';
import 'dart:math';

import 'journal.dart';
import 'training.dart';

class SportDayEvent {
  final Day day;
  final String reason;
  final int nominal, personalNominal;
  final int personalDelta, seasonDelta, personal, season;
  int get seasonNominal => credit == null ? nominal : 0;
  final EloCredit? credit;
  final TrainingDay? reward;

  const SportDayEvent._(
    this.day,
    this.reason,
    this.nominal,
    this.personalNominal,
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
  SportDays({this.v4 = false});

  final bool v4;
  final log = <SportDayEvent>[];
  final archives = <SeasonArchive>[];
  // Keep the final state of a date, including days split across categories.
  final Map<Day, TrainingDay> daily = {};
  final _covered = Queue<Day>();
  Day? _start;
  late Day _nextQuarter;
  int personal = 0, season = 0;
  int personalEarned = 0, personalLost = 0, seasonEarned = 0, seasonLost = 0;
  int get earned => seasonEarned;
  int get lost => v4 ? seasonLost : personalLost;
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
    if (reward != null) {
      personalEarned += dp;
      seasonEarned += ds;
    } else if (nominal < 0 && credit == null) {
      personalLost -= dp;
      seasonLost -= ds;
    }
    log.add(
      SportDayEvent._(
        day,
        reason,
        nominal,
        reward == null ? nominal : personalChange,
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
    SplitDecision? split,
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

    final previous = training;
    final result = TrainingDay.settle(
      day: day,
      previous: previous,
      streak: streak,
      sets: sets,
      planned: planned,
      passed: passed,
      missed: missed,
      split: v4 ? split : null,
    );
    training = result;
    if (v4 && (result.sets > 0 || result.planned)) daily[day] = result;
    if (!v4) {
      if (result.qualified) {
        seed(day);
      } else {
        _trim(day);
      }
    }
    final reward = result.reward;
    // A plan after a free workout can still pay the full personal amount,
    // even when a previous period already paid the entire seasonal reward.
    final personalReward = v4
        ? result.personalRewardV4 -
              (previous?.day == day ? previous!.personalRewardV4 : 0)
        : reward;
    if (reward > 0 || personalReward > 0) {
      final reason = switch ((result.consecutive, result.passed)) {
        (_, true) when result.split != null => 'План выполнен',
        (_, false) when result.split != null =>
          'Тренировка · ${workingSets(result.sets)}',
        (true, true) when v4 => 'План выполнен · дни подряд без бонуса',
        (true, _) => 'Дни подряд · бонусная серия сброшена',
        (_, true) => 'Выполнен $streak-й план в серии',
        _ => 'Тренировка · ${workingSets(result.sets)}',
      };
      _record(day, reason, reward, personalReward, reward, reward: result);
    }
    final penalty = result.penalty;
    if (penalty > 0) {
      _record(day, 'Пропуск №${-streak}', -penalty, -penalty, -penalty);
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
