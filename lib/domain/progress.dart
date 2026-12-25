import 'dart:math';
import 'journal.dart';

const prices = [40, 60, 80, 110, 140, 170];
const levels = [0, 200, 400, 600, 800, 1000, 1200, 1400, 1650, 1950];
const lifts = {
  'bench': 'Жим лёжа',
  'squat': 'Присед со штангой',
  'deadlift': 'Становая тяга',
};
int level(int r) => levels.lastIndexWhere((v) => v <= r) + 1;
int rating(int s, int d, [int manual = 0]) =>
    (max(0, s + d) + manual).clamp(0, maxElo);
int discipline(int d, int delta) => (d + delta).clamp(-300, 300);
String signed(int n) => n > 0 ? '+$n' : '$n';

class Threshold {
  final String lift;
  final int index, g;
  int? held, warning, grace, lost;
  bool stale = false;
  Threshold(this.lift, this.index, this.g);
  int get cost => prices[index];
}

class Change {
  final Day day;
  final String reason, source;
  final int nominal, delta, s, d, r, manual;
  final EloCredit? credit;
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
  ) : r = rating(s, d, manual);
}

class Score {
  final Period period;
  final List<Threshold> thresholds = [];
  final List<Change> log = [];
  int s = 0, d = 0, streak = 0, weekPlus = 0, weekMinus = 0, active = 0;
  int manual = 0;
  int get r => rating(s, d, manual);
  int get rank => level(r);
  int get lower => levels[rank - 1];
  int get upper => rank == levels.length ? maxElo : levels[rank];
  double get fraction => ((r - lower) / (upper - lower)).clamp(0, 1);
  String get caption => rank == levels.length
      ? 'Высший уровень'
      : 'До уровня ${rank + 1} ещё ${upper - r} ELO';

  Score(this.period, Json group) {
    for (final lift in lifts.keys) {
      final values = group[lift] as List;
      for (var i = 0; i < prices.length; i++) {
        thresholds.add(Threshold(lift, i, values[i]));
      }
    }
  }
  void record(
    Day day,
    String reason,
    String source,
    int amount, {
    EloCredit? credit,
  }) {
    final before = log.lastOrNull?.r ?? 0;
    log.add(
      Change(day, reason, source, amount, r - before, s, d, manual, credit),
    );
  }

  void applyCredit(EloCredit credit) {
    // Apply each operation to the visible balance, even after a workout
    // recalculation moved the raw total beyond the top or bottom of the scale.
    final base = max(0, s + d);
    manual = credit.points < 0
        ? max(0, r + credit.points) - base
        : max(-base, manual) + credit.points;
    final note = credit.note.isEmpty ? '' : ' · ${credit.note}';
    record(
      credit.day,
      credit.points < 0 ? 'Ручное списание$note' : 'Ручное начисление$note',
      credit.id,
      credit.points,
      credit: credit,
    );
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

  void strength(Day day, List<Session> sessions) {
    final results = <String, int>{}, controls = <String, int>{};
    for (final w in sessions) {
      for (final m in w.moves.where((m) => lifts.containsKey(m.ex.id))) {
        for (final set in m.work) {
          if (!set.legacyStrength) continue;
          final value = set.best;
          if (value == null) continue;
          results[m.ex.id] = max(results[m.ex.id] ?? 0, value);
          if (set.control) {
            controls[m.ex.id] = max(controls[m.ex.id] ?? 0, value);
          }
        }
      }
    }
    for (final t in thresholds) {
      final key = '${t.lift}-${t.index}';
      final label = '${lifts[t.lift]} · T${t.index + 1}';
      if (t.held != null && t.grace != null && active - t.grace! > 28) {
        t.lost = day;
        t.held = t.grace = t.warning = null;
        s -= t.cost;
        record(day, '$label · истёк срок', key, -t.cost);
      }
      if ((results[t.lift] ?? 0) >= t.g) {
        if (t.held == null) {
          s += t.cost;
          record(
            day,
            '$label · ${t.lost == null ? "новый порог" : "возврат"}',
            key,
            t.cost,
          );
        } else if (t.grace != null) {
          record(day, '$label · подтверждён', key, 0);
        }
        t.held = active;
        t.grace = t.warning = t.lost = null;
        continue;
      }
      if (t.held == null || t.grace != null) continue;
      t.stale = active - t.held! >= 56;
      if (t.stale ||
          (controls.containsKey(t.lift) &&
              t.warning != null &&
              active - t.warning! <= 28)) {
        t.grace = active;
        record(
          day,
          '$label · ${t.stale ? "56 дней без подтверждения" : "две контрольные ниже порога"}',
          key,
          0,
        );
      } else if (controls.containsKey(t.lift)) {
        t.warning = active;
      }
    }
  }
}

List<Score> replay(Journal j, Json groups, Day until) {
  final scores = <Score>[];
  if (j.periods.isEmpty) return scores;
  final byDay = <Day, List<Session>>{};
  for (final w in j.history) {
    (byDay[w.day] ??= []).add(w);
  }
  for (var i = 0; i < j.periods.length; i++) {
    final p = j.periods[i];
    final next = j.periods.elementAtOrNull(i + 1);
    if (p.day > until) break;
    final score = Score(p, groups[p.key]);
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
    for (var day = p.day; day <= min(until, next?.day ?? until); day++) {
      if (date(day).weekday == 1) {
        score.weekPlus = 0;
        score.weekMinus = 0;
      }
      if (!j.stopped(day)) {
        score.active++;
        final workouts = (byDay[day] ?? <Session>[])
            .where(
              (w) =>
                  (day != p.day || (w.completedAt ?? w.start) >= p.at) &&
                  (day != next?.day || (w.completedAt ?? w.start) < next!.at),
            )
            .toList();
        score.strength(day, workouts);
        final slot = j.slot(day);
        if (slot != null) {
          final done = workouts.any(j.passed);
          if (done ||
              day < until &&
                  day != next?.day &&
                  !((byDay[day] ?? <Session>[]).any(j.passed))) {
            score.attend(day, done, '${slot.plan.id}:$day');
          }
        }
      }
      for (final credit in creditsByDay[day] ?? const <EloCredit>[]) {
        score.applyCredit(credit);
      }
    }
  }
  return scores;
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
          if (m.ex.kind != Format.weight) continue;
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

typedef WeightRecord = ({Exercise exercise, int grams});

/// Journal history is chronological. Prefer the latest lift on a tie.
WeightRecord? heaviestLift(Iterable<Session> history) {
  WeightRecord? best;
  for (final session in history) {
    if (session.end == null) continue;
    for (final move in session.moves) {
      if (move.ex.kind != Format.weight) continue;
      for (final entry in _recordSets(move)) {
        if (entry.g > 0 && entry.g >= (best?.grams ?? 0)) {
          best = (exercise: move.ex, grams: entry.g);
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
  final bool improved;
  Peak(this.session, this.ex, this.type, this.unit, this.value, this.improved);
}

List<Peak> records(List<Session> history) {
  final best = <String, int>{};
  final result = <Peak>[];
  for (final w in history) {
    final volumes = <String, int>{};
    final exercises = <String, Exercise>{};
    void submit(Exercise ex, String title, int value, String unit) {
      final k = '${ex.id}:$title';
      if (value <= (best[k] ?? 0)) return;
      result.add(Peak(w, ex, title, unit, value, best.containsKey(k)));
      best[k] = value;
    }

    for (final m in w.moves) {
      final ex = m.ex;
      exercises[ex.id] = ex;
      for (final a in _recordSets(m)) {
        if (ex.kind == Format.weight) {
          submit(ex, 'Вес', a.g, 'g');
          if (a.best != null) submit(ex, 'Расчётный 1ПМ', a.best!, 'g');
          volumes[ex.id] = (volumes[ex.id] ?? 0) + a.g * a.reps;
        }
        final condition = a.g == 0
            ? ''
            : ' · ${ex.kind == Format.assist ? "помощь " : ""}${mass(a.g, false)} кг';
        if (ex.kind.timed) {
          submit(ex, 'Время$condition', a.seconds, 'с');
        } else {
          submit(ex, 'Повторы$condition', a.reps, 'раз');
        }
      }
    }
    volumes.forEach((id, v) => submit(exercises[id]!, 'Объём', v, 'g'));
  }
  return result;
}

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
  for (final score in scores) {
    for (final c in score.log) {
      if (c.s > 0) earned[7] ??= c.day;
      if (level(c.r) >= 5) earned[8] ??= c.day;
      if (level(c.r) >= 10) earned[9] ??= c.day;
    }
  }
  return earned;
}
