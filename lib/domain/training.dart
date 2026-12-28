import 'dart:math';

import 'journal.dart';
import 'split.dart';

// Fixed local diary date. Reopening or restoring a backup must not move it.
final trainingStart = civil(DateTime.utc(2026, 12, 27));

// The first 4.0 diary rules include split training. Earlier dates keep their
// original reward, even when they supply the previous day's workload.
final splitStart = civil(DateTime.utc(2026, 12, 27));

enum SplitReason { different, repeat, uncertain, short }

typedef SplitDecision = ({SplitComparison overlap, SplitReason reason});

SplitDecision compareTraining(SplitLoad yesterday, SplitLoad today) {
  final overlap = yesterday.compare(today);
  final reason = switch (overlap) {
    _ when overlap.total == 0 => SplitReason.uncertain,
    _ when 2 * overlap.common >= overlap.total => SplitReason.repeat,
    _ when 2 * overlap.possible >= overlap.total => SplitReason.uncertain,
    _ when today.sets < 3 => SplitReason.short,
    _ => SplitReason.different,
  };
  return (overlap: overlap, reason: reason);
}

/// The facts are cumulative for this calendar date. Points are only the
/// portion payable in this period, even if the category changed at midday.
class TrainingDay {
  final Day day;
  final int sets, base, planBonus, seriesBonus, penalty, streak;
  final int _paidEarlier;
  final bool planned, passed, trainedYesterday;
  final SplitDecision? split;

  const TrainingDay._(
    this.day,
    this.sets,
    this.planned,
    this.passed,
    this.trainedYesterday,
    this.split,
    this._paidEarlier,
    this.base,
    this.planBonus,
    this.seriesBonus,
    this.penalty,
    this.streak,
  );

  bool get qualified => sets >= 3 || passed;
  bool get consecutive => qualified && trainedYesterday;
  SplitReason? get splitReason => split?.reason;
  bool get reduced => consecutive && splitReason != SplitReason.different;
  int get reward => base + planBonus + seriesBonus;
  int get totalReward => _paidEarlier + reward;
  int get personalRewardV4 => passed ? totalReward : 0;

  String? get splitDescription {
    final decision = split;
    if (decision == null) return null;
    final (:overlap, :reason) = decision;
    final common = numText(overlap.common / 2);
    final total = overlap.total ~/ 2;
    final result = switch (reason) {
      SplitReason.different => 'Полная награда',
      SplitReason.repeat => 'Повтор групп',
      SplitReason.short => 'Короткий план',
      SplitReason.uncertain => 'Недостаточно данных о группах',
    };
    final series = switch (reason) {
      _ when penalty > 0 => 'серия сброшена за пропуск плана',
      SplitReason.repeat => 'серия сброшена',
      SplitReason.different when passed => 'серия $streak',
      _ => 'серия сохранена',
    };
    return [
      '${stamp(day - 1)} → ${stamp(day)}',
      if (total > 0)
        [
          if (overlap.possible > overlap.common)
            'Совпадение от $common до ${numText(overlap.possible / 2)} из $total'
          else
            'Совпадение $common из $total · ${numText(100 * overlap.common / overlap.total, 1)}%',
          if (overlap.groups.isNotEmpty) overlap.groups.join(', '),
        ].join(' · '),
      '$result · +$totalReward за день, $series.',
    ].join('\n');
  }

  factory TrainingDay.settle({
    required Day day,
    required TrainingDay? previous,
    required int streak,
    required int sets,
    required bool planned,
    required bool passed,
    required bool missed,
    SplitDecision? split,
  }) {
    final prior = previous?.day == day ? previous : null;
    final yesterday =
        prior?.trainedYesterday ??
        (previous?.day == day - 1 && previous!.qualified);
    sets += prior?.sets ?? 0;
    final newPlan = passed && !(prior?.passed ?? false);
    passed |= prior?.passed ?? false;
    final active = sets >= 3 || passed;
    final newBase = active && !(prior?.qualified ?? false);
    if (!active || !yesterday) split = null;
    final reduced = yesterday && split?.reason != SplitReason.different;
    final reset =
        yesterday && (split == null || split.reason == SplitReason.repeat);
    if (newBase && (reset || streak < 0)) streak = 0;
    final bonusPlan = newPlan && !reduced;
    if (bonusPlan) streak++;
    final base = newBase ? (reduced ? 8 : 15) : 0;
    final bonus = bonusPlan ? min(10, streak - 1) : 0;

    if (missed) streak = min(0, streak) - 1;
    return TrainingDay._(
      day,
      sets,
      planned,
      passed,
      yesterday,
      split,
      prior?.totalReward ?? 0,
      base,
      bonusPlan ? 5 : 0,
      bonus,
      missed ? (streak == -1 ? 20 : 30) : 0,
      streak,
    );
  }
}
