import 'dart:math';

import 'journal.dart';

// Fixed local diary date. Reopening or restoring a backup must not move it.
final trainingStart = civil(DateTime.utc(2026, 12, 27));

/// The facts are cumulative for this calendar date. Points are only the
/// portion payable in this period, even if the category changed at midday.
class TrainingDay {
  final Day day;
  final int sets, base, planBonus, seriesBonus, penalty, streak;
  final int _paidEarlier;
  final bool planned, passed, trainedYesterday;

  const TrainingDay._(
    this.day,
    this.sets,
    this.planned,
    this.passed,
    this.trainedYesterday,
    this._paidEarlier,
    this.base,
    this.planBonus,
    this.seriesBonus,
    this.penalty,
    this.streak,
  );

  bool get qualified => sets >= 3 || passed;
  bool get consecutive => qualified && trainedYesterday;
  int get reward => base + planBonus + seriesBonus;
  int get totalReward => _paidEarlier + reward;

  factory TrainingDay.settle({
    required Day day,
    required TrainingDay? previous,
    required int streak,
    required int sets,
    required bool planned,
    required bool passed,
    required bool missed,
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
    if (newBase && (yesterday || streak < 0)) streak = 0;
    final bonusPlan = newPlan && !yesterday;
    if (bonusPlan) streak++;
    final base = newBase ? (yesterday ? 8 : 15) : 0;
    final bonus = bonusPlan ? min(10, streak - 1) : 0;

    if (missed) streak = min(0, streak) - 1;
    return TrainingDay._(
      day,
      sets,
      planned,
      passed,
      yesterday,
      prior?.totalReward ?? 0,
      base,
      bonusPlan ? 5 : 0,
      bonus,
      missed ? (streak == -1 ? 20 : 30) : 0,
      streak,
    );
  }
}
