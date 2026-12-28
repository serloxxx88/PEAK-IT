import 'dart:math';
import 'catalog.dart';
import 'elo_scale.dart';
import 'journal.dart';
import 'sport_days.dart';
import 'training.dart';

export 'training.dart';

const prices = [40, 60, 80, 110, 140, 170];
const levels = [0, 200, 400, 600, 800, 1000, 1200, 1400, 1650, 2000];
const lifts = {
  'bench': 'Жим лёжа',
  'squat': 'Присед со штангой',
  'deadlift': 'Становая тяга',
};
int level(int r) => levels.lastIndexWhere((v) => v <= r) + 1;
int rating(int s, int d, [int manual = 0]) => max(0, max(0, s + d) + manual);

/// Shared level boundaries for both versions of the rating.
extension EloMeter on int {
  int get lower => levels[level(this) - 1];
  int? get upper => levels.elementAtOrNull(level(this));
  double get fraction {
    final next = upper;
    return next == null ? 1 : (this - lower) / (next - lower);
  }

  String get caption {
    final next = upper;
    return next == null
        ? 'Высший уровень'
        : 'До уровня ${level(this) + 1} ещё ${next - this} ELO';
  }
}

const _maxInt = 0x7fffffffffffffff;

// Keep the original validation bound so previously accepted backups open.
bool creditsFit(Period period, [int extra = 0]) {
  var remaining = _maxInt - eloExercises.length * 600 - 300;
  for (final credit in period.credits) {
    if (credit.points <= 0) continue;
    if (credit.points > remaining) return false;
    remaining -= credit.points;
  }
  return extra <= remaining;
}

// Training can now grow past the old discipline limit. Guard additions
// before evaluating them so an extreme manual balance cannot wrap around.
int _add(int balance, int delta) =>
    delta > 0 && balance > _maxInt - delta ? _maxInt : balance + delta;

int discipline(int d, int delta) => (d + delta).clamp(-300, 300);
String signed(int n) => n > 0 ? '+$n' : '$n';
String pointUnit(int n) => plural(n.abs(), 'очко', 'очка', 'очков');
String trainingBreakdown(TrainingDay day) =>
    'База ${signed(day.base)} · план ${signed(day.planBonus)} · за серию ${signed(day.seriesBonus)}';

class Threshold {
  final String lift;
  final int index, g;
  int? held, warning, grace, lost;
  bool stale = false;
  Threshold(this.lift, this.index, this.g);
  int get cost => prices[index];

  bool expire(int active, Day day) {
    if (grace == null || active - grace! <= 28) return false;
    lost = day;
    held = grace = warning = null;
    return true;
  }

  // Both scales keep the same clock. A control signal is per exercise/day.
  String? update(int active, int? grams, bool controlled) {
    if (grams != null && grams >= g) {
      final reason = held == null
          ? (lost == null ? 'новый порог' : 'возврат')
          : grace != null
          ? 'подтверждён'
          : null;
      held = active;
      grace = warning = lost = null;
      return reason;
    }
    if (held == null || grace != null) return null;
    stale = active - held! >= 56;
    if (stale || (controlled && warning != null && active - warning! <= 28)) {
      grace = active;
      return stale
          ? '56 дней без подтверждения'
          : 'две контрольные ниже порога';
    }
    if (controlled) warning = active;
    return null;
  }
}

String eloWeight(EloExercise rule, int grams, {String Function(int)? format}) {
  final weight = format?.call(grams) ?? '${mass(grams, false)} кг';
  if (rule.body) return grams == 0 ? 'Свой вес' : '+$weight';
  if (rule.pair) return 'по $weight';
  if (rule.cable) return '$weight на рукояти';
  return weight;
}

/// Keep sub-gram fractions below the next threshold after dividing the load.
int? eloLoad(EloExercise rule, Entry entry) {
  if (!entry.eloV2 ||
      entry.assisted ||
      entry.warm ||
      entry.reps < 1 ||
      entry.seconds != 0 ||
      entry.g < 0 ||
      (rule.perSide && !entry.bothSides)) {
    return null;
  }
  if (!rule.body && entry.g == 0) return null;
  if (rule.cable) {
    final divisor = entry.cable.divisor;
    return divisor == null ? null : entry.g ~/ divisor;
  }
  return rule.pair ? entry.g ~/ 2 : entry.g;
}

class Change {
  final Day day;
  final String reason, source;
  final int nominal, delta, s, d, r, manual;
  final EloCredit? credit;
  final TrainingDay? training;
  Change(
    this.day,
    this.reason,
    this.source,
    this.nominal,
    this.delta,
    this.s,
    this.d,
    this.manual,
    this.credit,
    this.r,
    this.training,
  );
}

class Score {
  final Period period;
  final int bodyGrams;
  final List<Threshold> thresholds = [];
  final _targets = <String, List<Threshold>>{};
  final _steps = <String, List<EloStep>>{};
  final best = <String, EloStep>{};
  final _legacy = <String, int>{};
  final List<Change> log = [];
  int s = 0, d = 0, streak = 0, weekPlus = 0, weekMinus = 0, active = 0;
  int manual = 0;
  int _openingManual = 0;
  List<EloCredit> _creditsToday = const [];
  // Before the switch, the old score is derived from the components.
  // From the switch onward only changes affect the visible balance.
  int? _balance;
  int _afterStrength = 0;
  TrainingDay? training;
  int get r => _balance ?? rating(s, d, manual);
  int get rank => level(r);
  int get lower => r.lower;
  bool canAdd(int points) =>
      points > 0 && points <= _maxInt - r && creditsFit(period, points);
  int? get upper => r.upper;
  double get fraction => r.fraction;
  String get caption => r.caption;

  Score(this.period, Json group, {this.bodyGrams = 0}) {
    for (final lift in lifts.keys) {
      final values = group[lift] as List?;
      if (values == null) continue;
      for (var i = 0; i < prices.length; i++) {
        thresholds.add(Threshold(lift, i, values[i]));
      }
    }
  }

  List<EloStep> steps(String id) => _steps.putIfAbsent(
    id,
    () => eloExercises[id]!.steps(period.group, bodyGrams),
  );

  int legacyFor(String id) => _legacy[id] ?? 0;

  int contribution(String id) => max(legacyFor(id), best[id]?.points ?? 0);

  Map<String, int> get directionTotals {
    final totals = <String, int>{};
    for (final exercise in eloExercises.values) {
      totals[exercise.direction] =
          (totals[exercise.direction] ?? 0) + contribution(exercise.id);
    }
    return totals;
  }

  int? daysLeft(String id) {
    final mark = _targets[id]?.where((t) => t.held != null).lastOrNull;
    return mark?.grace == null ? null : 28 - (active - mark!.grace!);
  }

  ({EloStep step, int delta})? nextGoal(String id) {
    for (final step in steps(id)) {
      if (step.grams <= (best[id]?.grams ?? -1)) continue;
      if (step.points <= contribution(id)) continue;
      final strength = s - contribution(id) + step.points;
      if (training case final day?) {
        final afterStrength = max(0, _add(_afterStrength, strength - s));
        final trial = _creditsToday.fold(
          max(0, _add(afterStrength, day.reward) - day.penalty),
          (balance, credit) => max(0, _add(balance, credit.points)),
        );
        if (trial > r) return (step: step, delta: trial - r);
        continue;
      }
      final adjustment = _creditsToday.fold(
        _openingManual,
        (value, credit) => _adjusted(strength, value, credit.points),
      );
      final delta = rating(strength, d, adjustment) - r;
      if (delta > 0) return (step: step, delta: delta);
    }
    return null;
  }

  void record(
    Day day,
    String reason,
    String source,
    int amount, {
    EloCredit? credit,
    TrainingDay? training,
  }) {
    final before = log.lastOrNull?.r ?? 0;
    log.add(
      Change(
        day,
        reason,
        source,
        amount,
        r - before,
        s,
        d,
        manual,
        credit,
        r,
        training,
      ),
    );
  }

  int _adjusted(int strength, int adjustment, int points) {
    // Apply each operation to the visible balance, even after a workout
    // recalculation moved the raw total below zero.
    final base = max(0, strength + d);
    return points < 0
        ? max(0, rating(strength, d, adjustment) + points) - base
        : max(-base, adjustment) + points;
  }

  void applyCredits(List<EloCredit> credits) {
    _openingManual = manual;
    _creditsToday = credits;
    for (final credit in credits) {
      if (_balance == null) {
        manual = _adjusted(s, manual, credit.points);
      } else {
        final next = max(0, _add(r, credit.points));
        manual += next - r;
        _balance = next;
      }
      final note = credit.note.isEmpty ? '' : ' · ${credit.note}';
      record(
        credit.day,
        credit.points < 0 ? 'Ручное списание$note' : 'Ручное начисление$note',
        credit.id,
        credit.points,
        credit: credit,
      );
    }
  }

  void attend(Day day, bool done, String id) {
    streak = done ? max(streak, 0) + 1 : min(0, streak) - 1;
    final n = min(streak.abs() - 1, 10);
    final amount = done ? 10 + n : -10 - 2 * n;
    final limited = done
        ? min(amount, 60 - weekPlus)
        : max(amount, weekMinus - 60);
    final before = d;
    d = discipline(d, limited);
    if (done) {
      weekPlus += d - before;
    } else {
      weekMinus += before - d;
    }
    record(
      day,
      '${done ? "План выполнен" : "Пропуск"} · серия ${streak.abs()} · D ${signed(d - before)}${amount != d - before ? " (лимит)" : ""}',
      id,
      amount,
    );
  }

  void settle(TrainingDay result, List<Session> sessions, bool paused) {
    if (_balance == null) {
      _balance = r;
      // Old discipline could have an uncollectable negative remainder.
      d = max(-s, d);
    }
    training = result;
    streak = result.streak;
    _afterStrength = r;
    if (paused) return;
    strength(result.day, sessions);
    if (result.reward > 0) {
      final next = _add(r, result.reward);
      d += next - r;
      _balance = next;
      final reason = result.consecutive
          ? 'Дни подряд · бонусная серия сброшена'
          : result.passed
          ? 'Выполнен $streak-й план в серии'
          : 'Тренировка · ${workingSets(result.sets)}';
      record(
        result.day,
        reason,
        'training:${result.day}',
        result.reward,
        training: result,
      );
    }
    if (result.penalty > 0) {
      final paid = min(r, result.penalty);
      _balance = r - paid;
      d -= paid;
      record(
        result.day,
        'Пропуск №${-streak}',
        'miss:${result.day}',
        -result.penalty,
        training: result,
      );
    }
  }

  void strength(Day day, List<Session> sessions) {
    final opening = s;
    final changes = <String>[];
    final old = <String, int>{}, loads = <String, int>{};
    final controls = <String>{}, oldControls = <String>{};
    for (final w in sessions) {
      for (final m in w.moves) {
        final id = m.ex.id;
        final exercise = eloExercises[id];
        if (exercise == null || m.ex.kind != knownExercises[id]?.kind) continue;
        for (final a in m.work) {
          if (a.legacyStrength && lifts.containsKey(id)) {
            final value = a.best;
            if (value == null) continue;
            old[id] = max(old[id] ?? 0, value);
            if (a.control) oldControls.add(id);
            continue;
          }
          final value = eloLoad(exercise, a);
          if (value == null) continue;
          loads[id] = max(loads[id] ?? 0, value);
          if (a.control) controls.add(id);
        }
      }
    }

    // Both scales may cover the same lift. Protect its better result without
    // hiding points earned on any other exercise.
    for (final t in thresholds) {
      final key = '${t.lift}-${t.index}';
      final label = '${lifts[t.lift]} · T${t.index + 1}';
      void change(String reason, int amount) {
        final before = contribution(t.lift);
        _legacy[t.lift] = legacyFor(t.lift) + amount;
        s += contribution(t.lift) - before;
        if (_balance == null) {
          record(day, '$label · $reason', key, amount);
        } else {
          changes.add('$label · $reason');
        }
      }

      if (t.expire(active, day)) change('истёк срок', -t.cost);
      final held = t.held != null;
      final reason = t.update(
        active,
        old[t.lift],
        oldControls.contains(t.lift),
      );
      if (reason != null) change(reason, held ? 0 : t.cost);
    }

    for (final id in loads.keys) {
      _targets.putIfAbsent(
        id,
        () => [
          for (final (i, step) in steps(id).indexed)
            Threshold(id, i, step.grams),
        ],
      );
    }
    for (final entry in _targets.entries) {
      final id = entry.key;
      final prior = best[id];
      final previousGrace = daysLeft(id);
      EloStep? reached;
      String? warning;
      for (final t in entry.value) {
        t.expire(active, day);
        final reason = t.update(active, loads[id], controls.contains(id));
        if (t.held != null) {
          reached = steps(id)[t.index];
          warning = t.grace == null ? null : reason;
        }
      }
      if (reached == null) {
        best.remove(id);
      } else {
        best[id] = reached;
      }
      final name = knownExercises[id]!.name;
      if (prior != reached) {
        final lower = (prior?.grams ?? -1) > (reached?.grams ?? -1);
        final rule = eloExercises[id]!;
        final mark = reached == null
            ? ''
            : ' · ступень ${eloWeight(rule, reached.grams)}';
        changes.add('$name${lower ? " · истёк срок" : ""}$mark');
      } else if (warning != null) {
        changes.add('$name · $warning');
      } else if (previousGrace != null && daysLeft(id) == null) {
        changes.add('$name · подтверждён');
      }
    }
    if (changes.isEmpty) return;
    s = directionTotals.values.fold(0, (sum, points) => sum + points);
    final delta = _balance == null ? s - (log.lastOrNull?.s ?? 0) : s - opening;
    if (_balance != null) {
      _afterStrength = _add(r, delta);
      _balance = max(0, _afterStrength);
    }
    record(day, changes.join('\n'), 'elo2:$day', delta);
  }
}

List<Score> replay(
  Journal j,
  Json groups,
  Day until, {
  Iterable<Session>? history,
}) {
  final scores = <Score>[];
  if (j.periods.isEmpty) return scores;
  final byDay = <Day, List<Session>>{};
  final latest = {for (final w in history ?? j.history) w.id: w};
  for (final w in latest.values) {
    if (w.end == null || w.day > until) continue;
    (byDay[w.day] ??= []).add(w);
  }
  TrainingDay? previous;
  for (var i = 0; i < j.periods.length; i++) {
    final p = j.periods[i];
    final next = j.periods.elementAtOrNull(i + 1);
    if (p.day > until) break;
    // The confirmed measurement that opened this period defines its scale.
    // Later weigh-ins alone must not recalculate already earned strength.
    final massDay = p.evidence.reduce(max);
    final measurement = j.body
        .where((m) => m.type == 0 && m.day == massDay)
        .firstOrNull;
    final score = Score(
      p,
      groups[p.key] ?? const <String, dynamic>{},
      bodyGrams: measurement?.value ?? 0,
    );
    final creditsByDay = <Day, List<EloCredit>>{};
    for (final credit in p.credits) {
      (creditsByDay[credit.day] ??= []).add(credit);
    }
    scores.add(score);
    score.record(
      p.day,
      i == 0 ? 'Старт рейтинга' : 'Смена категории или группы · старт с нуля',
      p.key,
      0,
    );
    var misses = 0;
    for (var day = p.day; day <= min(until, next?.day ?? until); day++) {
      final paused = j.stopped(day);
      if (!paused) score.active++;
      final all = byDay[day] ?? const <Session>[];
      final workouts = paused
          ? const <Session>[]
          : all
                .where(
                  (w) =>
                      (day != p.day || (w.completedAt ?? w.start) >= p.at) &&
                      (day != next?.day ||
                          (w.completedAt ?? w.start) < next!.at),
                )
                .toList();
      final slot = paused ? null : j.slot(day);
      final done = slot != null && workouts.any(j.passed);
      final closed = day < until && day != next?.day;
      // Only the final period can close the day. A plan already completed
      // before a category change or rating activation still counts.
      final missed =
          closed &&
          slot != null &&
          !done &&
          (day != p.day || !all.any(j.passed));
      final sets = workouts.fold<int>(0, (n, w) => n + w.work.length);
      if (day < trainingStart) {
        if (date(day).weekday == 1) score.weekPlus = score.weekMinus = 0;
        if (!paused) score.strength(day, workouts);
        if (slot != null && (done || missed)) {
          score.attend(day, done, '${slot.plan.id}:$day');
        }
        // Free workouts did not earn points under the old rules, but they
        // break a run of misses and can make the switch day consecutive.
        if (sets >= 3 || done) misses = 0;
        if (missed) misses++;
      }
      if (day >= trainingStart - 1) {
        if (day == trainingStart && score.streak < 0) score.streak = -misses;
        previous = TrainingDay.settle(
          day: day,
          previous: previous,
          streak: score.streak,
          sets: sets,
          planned: slot != null,
          passed: done,
          missed: missed,
        );
        if (day >= trainingStart) score.settle(previous, workouts, paused);
      }
      score.applyCredits(creditsByDay[day] ?? const []);
    }
  }
  return scores;
}

typedef RewardChange = ({
  Day day,
  int before,
  int after,
  int oldPenalty,
  int penalty,
  int oldStreak,
  int streak,
});

class TrainingPreview {
  const TrainingPreview(
    this.day,
    this.delta,
    this.personalDelta, {
    this.resetNext = false,
    this.changes = const [],
  });

  final TrainingDay? day;
  final int delta, personalDelta;
  final bool resetNext;
  final List<RewardChange> changes;
}

// Compare the two complete timelines, including the old date of a move.
// Empty dates carry the preceding streak. The balance deltas also reflect
// capped penalties, manual credits, period boundaries and quarter carry.
TrainingPreview _previewSplit(SportDays before, SportDays after, Day day) {
  final dates = {...before.daily.keys, ...after.daily.keys}.toList()..sort();
  final changes = <RewardChange>[];
  var oldStreak = 0, streak = 0;
  for (final d in dates) {
    final old = before.daily[d], next = after.daily[d];
    oldStreak = old?.streak ?? oldStreak;
    streak = next?.streak ?? streak;
    final a = old?.totalReward ?? 0, b = next?.totalReward ?? 0;
    if (a == b &&
        (old?.penalty ?? 0) == (next?.penalty ?? 0) &&
        oldStreak == streak &&
        old?.splitReason == next?.splitReason &&
        (old?.passed ?? false) == (next?.passed ?? false)) {
      continue;
    }
    changes.add((
      day: d,
      before: a,
      after: b,
      oldPenalty: old?.penalty ?? 0,
      penalty: next?.penalty ?? 0,
      oldStreak: oldStreak,
      streak: streak,
    ));
  }
  return TrainingPreview(
    after.daily[day],
    after.season - before.season,
    after.personal - before.personal,
    changes: changes,
  );
}

/// Preview replacement by ID without changing the saved session or schedule.
TrainingPreview? previewTraining(
  Journal j,
  Json groups,
  Session session,
  int now, {
  SportDays Function(Day, Iterable<Session>?)? sportDays,
  Day? until,
  bool deleting = false,
}) {
  final day = session.day;
  final at = session.completedAt ?? (session.end == null ? now : session.start);
  final eligible =
      !j.stopped(day) &&
      j.periods.any((p) => p.day < day || (p.day == day && p.at <= at));
  final v4 = j.usesV4 && sportDays != null;
  if ((sportDays == null && day < trainingStart - 1) ||
      (!eligible && !(v4 && j.history.any((w) => w.id == session.id)))) {
    return null;
  }
  final candidate = Session(
    day,
    session.moves,
    id: session.id,
    plan: session.plan,
    booking: session.booking,
    start: session.start,
    completedAt: at,
    end: session.end ?? now,
  );
  final history = [
    for (final w in j.history)
      if (w.id != session.id) w,
    if (!deleting) candidate,
  ];
  if (v4) {
    final end = until ?? max(today(), day);
    final result = _previewSplit(
      sportDays(end, null),
      sportDays(end, history),
      day,
    );
    return !eligible && result.changes.isEmpty ? null : result;
  }
  if (sportDays == null && day < trainingStart) {
    // The last legacy date still changes the first modern day's reward.
    final next = replay(
      j,
      groups,
      trainingStart,
      history: history,
    ).last.training!;
    if (!next.consecutive ||
        replay(j, groups, trainingStart).last.training!.consecutive) {
      return null;
    }
    return const TrainingPreview(null, 0, 0, resetNext: true);
  }
  TrainingDay through(Day d, [Iterable<Session>? list]) =>
      sportDays?.call(d, list).training ??
      replay(j, groups, d, history: list).last.training!;
  final before = through(day);
  final after = through(day, history);
  final next = day + 1;
  final resetNext =
      !before.qualified &&
      after.qualified &&
      j.history.any((w) => w.day == next && w.id != session.id) &&
      through(next, history).qualified;
  return TrainingPreview(
    after,
    after.totalReward - before.totalReward,
    after.personalRewardV4 - before.personalRewardV4,
    resetNext: resetNext,
  );
}

/// A later workout on the same day must not take credit for the first one.
({int period, List<Session> earlier})? workoutPrefix(Journal j, Session w) {
  if (j.periods.isEmpty || j.stopped(w.day) || w.end == null) return null;
  final at = w.completedAt ?? w.start;
  final period = j.periods.lastIndexWhere(
    (p) => p.day < w.day || (p.day == w.day && p.at <= at),
  );
  if (period < 0 || !j.history.contains(w)) return null;
  final earlier = j.history.where((entry) {
    if (entry.day != w.day) return entry.day < w.day;
    final time = entry.completedAt ?? entry.start;
    return time < at || (time == at && entry.id.compareTo(w.id) < 0);
  }).toList();
  return (period: period, earlier: earlier);
}

({Score before, Score after})? workoutElo(Journal j, Json groups, Session w) {
  final prefix = workoutPrefix(j, w);
  if (prefix == null) return null;
  final (:period, :earlier) = prefix;
  Score through(Iterable<Session> entries) =>
      replay(j, groups, w.day, history: entries)[period];
  return (before: through(earlier), after: through([...earlier, w]));
}

int? effortPercent(Iterable<Entry> entries) {
  int count = 0, points = 0;
  for (final entry in entries) {
    if (entry.warm || entry.effort == null) continue;
    points += entry.effort!.index + 1;
    count++;
  }
  return count == 0
      ? null
      : (100 * points / (Effort.values.length * count)).round();
}

/// Exercise detail includes added load, never body mass or counterweight.
/// The journal-wide training volume and record rules stay independent.
extension ExerciseStats on Move {
  ({int sets, int amount, int grams, int? effort}) get exerciseStats {
    int count = 0, amount = 0, grams = 0;
    for (final entry in work) {
      count++;
      amount += ex.kind.timed ? entry.seconds : entry.reps;
      if (ex.kind == Format.weight || ex.kind == Format.body) {
        grams += entry.g * entry.reps;
      }
    }
    return (
      sets: count,
      amount: amount,
      grams: grams,
      effort: effortPercent(work),
    );
  }
}

class Totals {
  int workouts = 0,
      moves = 0,
      sets = 0,
      reps = 0,
      elapsed = 0,
      workSeconds = 0,
      volume = 0,
      weighted = 0,
      weightTime = 0;
  int? strength, heaviest;
  final unique = <String>{};
  Totals(Iterable<Session> sessions, {String? filter}) {
    for (final w in sessions) {
      final list = w.moves.where(
        (m) => (filter == null || m.ex.id == filter) && m.work.isNotEmpty,
      );
      if (list.isEmpty) continue;
      workouts++;
      elapsed += w.seconds(0);
      var hasWeight = false;
      for (final m in list) {
        moves++;
        unique.add(m.ex.id);
        for (final a in m.work) {
          sets++;
          reps += a.reps;
          if (m.ex.kind.timed) workSeconds += a.seconds;
          if (m.ex.kind != Format.weight || a.g <= 0) continue;
          hasWeight = true;
          volume += a.g * a.reps;
          heaviest = max(heaviest ?? 0, a.g);
          if (a.best != null) strength = max(strength ?? 0, a.best!);
        }
      }
      if (hasWeight) {
        weighted++;
        weightTime += w.seconds(0);
      }
    }
  }
  double? get density =>
      weightTime == 0 ? null : volume * 60 / weightTime / 1000;
}

Iterable<Entry> _recordSets(Move move) => move.work.where((a) => !a.assisted);

typedef WeightRecord = ({
  Exercise exercise,
  int grams,
  Session session,
  Entry entry,
});

/// Journal history is chronological. Prefer the latest lift on a tie.
WeightRecord? heaviestLift(Iterable<Session> history) {
  WeightRecord? best;
  for (final session in history) {
    if (session.end == null) continue;
    for (final move in session.moves) {
      if (move.ex.kind != Format.weight) continue;
      for (final entry in _recordSets(move)) {
        if (entry.g > 0 && entry.g >= (best?.grams ?? 0)) {
          best = (
            exercise: move.ex,
            grams: entry.g,
            session: session,
            entry: entry,
          );
        }
      }
    }
  }
  return best;
}

class Peak {
  final Session session;
  final Exercise ex;
  final String type, unit;
  final int value;
  final int? previous, reps;
  final Entry entry;
  final String metric;
  final int load;
  bool get aggregate => metric == 'Тоннаж';
  bool includes(Entry set) =>
      identical(set, entry) ||
      (aggregate &&
          !set.warm &&
          !set.assisted &&
          _variant(ex, set) == _variant(ex, entry));
  Object get comparisonKey => (_variant(ex, entry), metric, load, reps);
  Object get group => (session.id, _variant(ex, entry));
  final bool improved;
  String get label => reps == null ? type : '$type × $reps';
  Peak(
    this.session,
    this.ex,
    this.type,
    this.unit,
    this.value,
    this.previous,
    this.reps,
    this.entry,
    this.metric,
    this.load,
  ) : improved = previous != null;
}

typedef _Variant = (String, Cable, String, bool, String?);

_Variant _variant(Exercise ex, Entry a) => (
  ex.id,
  a.cable,
  a.equipment,
  a.bothSides,
  a.loadVariant == 'plateNumber' ? 'plate:${a.inputWeight}' : a.loadVariant,
);

List<Peak> records(List<Session> history, {String Function(int)? weight}) {
  final best = <(_Variant, String, int, int?), int>{};
  final result = <Peak>[];
  for (final w in history) {
    final volumes = <_Variant, (Exercise, Entry, int)>{};
    void submit(
      Exercise ex,
      String title,
      int value,
      String unit, {
      int load = 0,
      int? reps,
      required Entry entry,
    }) {
      // Compare exact loads independently of the unit and display precision.
      final k = (_variant(ex, entry), title, load, reps);
      final initial = ex.kind == Format.body && reps != null ? -1 : 0;
      if (value <= (best[k] ?? initial)) return;
      var label = title;
      if (load != 0) {
        final amount = weight?.call(load) ?? '${mass(load, false)} кг';
        label = ex.kind == Format.assist
            ? '$title · помощь $amount'
            : '$title с $amount';
      }
      label = [label, ?entry.plateLabel, ...entry.conditions].join(' · ');
      result.add(
        Peak(w, ex, label, unit, value, best[k], reps, entry, title, load),
      );
      best[k] = value;
    }

    for (final m in w.moves) {
      final ex = m.ex;
      for (final a in _recordSets(m)) {
        if (ex.kind == Format.weight || ex.kind == Format.body) {
          submit(
            ex,
            ex.kind == Format.body ? 'Груз' : 'Вес',
            a.g,
            'g',
            reps: a.reps,
            entry: a,
          );
        }
        if (ex.kind == Format.weight) {
          if (a.best != null) {
            submit(ex, 'Расчётный 1ПМ', a.best!, 'g', entry: a);
          }
          final key = _variant(ex, a);
          volumes[key] = (ex, a, (volumes[key]?.$3 ?? 0) + a.g * a.reps);
        }
        if (ex.kind.timed) {
          submit(ex, 'Время', a.seconds, 'с', load: a.g, entry: a);
        } else {
          submit(ex, 'Повторы', a.reps, 'раз', load: a.g, entry: a);
        }
      }
    }
    for (final (ex, a, value) in volumes.values) {
      submit(ex, 'Тоннаж', value, 'g', entry: a);
    }
  }
  return result;
}

String earnedTitle(int id) => id == 6 ? 'Личный рекорд улучшен' : awards[id];

const awards = [
  'Первая тренировка',
  '10 тренировок',
  '50 тренировок',
  '100 тренировок',
  '3 занятия по плану подряд',
  '10 занятий по плану подряд',
  'Улучшить свой рекорд',
  'Первый силовой порог',
  'Достичь уровня 5',
  'Достичь уровня 10',
];
Map<int, Day> badges(Journal j, List<Score> scores) {
  final earned = <int, Day>{};
  for (final n in [1, 10, 50, 100].asMap().entries) {
    if (j.history.length >= n.value) earned[n.key] = j.history[n.value - 1].day;
  }
  for (final p in records(j.history)) {
    if (p.improved) {
      earned[6] = p.session.day;
      break;
    }
  }
  int streak = 0;
  if (j.schedule.isNotEmpty && j.history.isNotEmpty) {
    final completed = {
      for (final w in j.history)
        if (j.passedForRating(w)) w.day,
    };
    for (
      int day = j.schedule.keys.reduce(min);
      day <= j.history.last.day;
      day++
    ) {
      if (j.stopped(day) || j.slot(day) == null) continue;
      streak = completed.contains(day) ? streak + 1 : 0;
      if (streak >= 3) earned[4] ??= day;
      if (streak >= 10) earned[5] ??= day;
    }
  }
  for (final score in scores) {
    for (final c in score.log) {
      if (c.s > 0) earned[7] ??= c.day;
      if (level(c.r) >= 5) earned[8] ??= c.day;
      if (level(c.r) >= 10) earned[9] ??= c.day;
    }
  }
  return earned;
}
