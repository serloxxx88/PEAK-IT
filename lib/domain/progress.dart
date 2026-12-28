import 'dart:math';
import 'sport.dart' show sportReplay;
import 'journal.dart';
import 'sport_days.dart';
import 'training.dart';

export 'training.dart';

const levels = [0, 200, 400, 600, 800, 1000, 1200, 1400, 1650, 2000];
int level(int r) => levels.lastIndexWhere((v) => v <= r) + 1;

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
  var remaining = _maxInt - 21900;
  for (final credit in period.credits) {
    if (credit.points <= 0) continue;
    if (credit.points > remaining) return false;
    remaining -= credit.points;
  }
  return extra <= remaining;
}

String signed(int n) => n > 0 ? '+$n' : '$n';
String pointUnit(int n) => plural(n.abs(), 'очко', 'очка', 'очков');
String trainingBreakdown(TrainingDay day) =>
    'База ${signed(day.base)} · план ${signed(day.planBonus)} · за серию ${signed(day.seriesBonus)}';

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
    this.changes = const [],
  });

  final TrainingDay? day;
  final int delta, personalDelta;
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
  Session session,
  int now, {
  SportDays? before,
  Day? until,
  bool deleting = false,
}) {
  final day = session.day;
  final at = session.completedAt ?? (session.end == null ? now : session.start);
  final eligible =
      !j.stopped(day) &&
      j.periods.any((p) => p.day < day || (p.day == day && p.at <= at));
  if (!eligible && !j.history.any((w) => w.id == session.id)) return null;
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
  final end = until ?? max(today(), day);
  final after = sportReplay(j, end, history: history);
  if (after == null) return null;
  final result = _previewSplit(
    before ?? sportReplay(j, end)!.days,
    after.days,
    day,
  );
  return !eligible && result.changes.isEmpty ? null : result;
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
Map<int, Day> badges(Journal j) {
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
        if (j.passed(w)) w.day,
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
  return earned;
}
