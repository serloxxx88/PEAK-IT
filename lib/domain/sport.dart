import 'dart:math';

import 'catalog.dart';
import 'elo_scale.dart';
import 'journal.dart';
import 'progress.dart';
import 'sport_days.dart';
import 'sport_scale.dart';

export 'sport_days.dart';
export 'sport_scale.dart';

/// Exact load in grams on one dumbbell / handle. Never use estimated 1RM.
({num? grams, String? reason}) sportLoad(Move move, Entry set) {
  final id = move.ex.id;
  final rule = eloExercises[id];
  final lift = sportLifts[id];
  ({num? grams, String? reason}) skip(String reason) =>
      (grams: null, reason: reason);
  if (set.warm) return skip('Разминка');
  if (set.assisted) return skip('С помощью или неполный повтор');
  if (lift == null || rule == null) {
    return skip(
      rule?.accessory == true
          ? 'Вспомогательное упражнение'
          : 'Вне силовой шкалы',
    );
  }
  if (move.ex.kind != knownExercises[id]?.kind ||
      set.seconds != 0 ||
      set.reps <= 0 ||
      set.g < 0 ||
      (set.g == 0 && !rule.body)) {
    return skip('Недостаточно данных о нагрузке');
  }
  if (rule.perSide && !set.bothSides) {
    return skip('Не подтверждены обе стороны');
  }
  final divisor = rule.cable ? set.cable.divisor : (rule.pair ? 2 : 1);
  if (divisor == null) return skip('Неизвестная передача блока');
  if (lift.bar && set.g < 20000) return skip('Штанга легче грифа 20 кг');
  return (
    grams: lift.bar ? set.g ~/ 5000 * 5000 : set.g / divisor,
    reason: null,
  );
}

class SportResult {
  final String id;
  final Day day;
  final num grams;
  final double points;
  final int active;
  int? warning, grace;
  SportResult(this.id, this.day, this.grams, this.points, this.active);

  // Only a comparable control day can start the early recovery countdown.
  bool expired(int now, bool controlled) {
    if (grace == null) {
      if (now - active >= 56 ||
          controlled && warning != null && now - warning! <= 28) {
        grace = now;
      } else if (controlled) {
        warning = now;
      }
    }
    return grace != null && now - grace! > 28;
  }
}

typedef SportChange = ({Day day, int? elo, int collected, String reason});
typedef SportExclusion = ({Day day, String exercise, String reason});

/// One replay per journal. The training ledger spans all rating periods,
/// while marks, confirmations and the four best results restart together.
class SportScore {
  final days = SportDays();
  final changes = <SportChange>[];
  final excluded = <SportExclusion, int>{};
  final awards = <int, Day>{};
  // Career medals survive expiry and are evaluated using the mass on that date.
  final medals = <String, int>{}, accessoryMedals = <String, int>{};
  final best = <String, SportResult>{};
  final leaders = List<SportResult?>.filled(4, null);
  final _marks = <String, SportMarks>{};
  // Keep the lighter, more recent results as fallbacks after expiry.
  final _live = <(String, String, Cable), List<SportResult>>{};
  late Period period;
  int bodyGrams = 0, active = 0;
  SportTotal? total;
  int? get elo => total?.elo;
  int? get rank => elo == null ? null : level(elo!);
  int get collected => leaders.whereType<SportResult>().length;
  SportMarks marks(String id) => _marks.putIfAbsent(
    id,
    () => sportLifts[id]!.marks(period.group, bodyGrams),
  );

  void _start(Journal j, Period p) {
    period = p;
    final measured = p.evidence.reduce(max);
    bodyGrams =
        j.body
            .where((m) => m.type == 0 && m.day == measured)
            .firstOrNull
            ?.value ??
        0;
    active = 0;
    _live.clear();
    _marks.clear();
    best.clear();
    leaders.fillRange(0, 4, null);
    total = null;
  }

  void _skip(Session w, Move m, String reason, int count) {
    final key = (day: w.day, exercise: m.ex.name, reason: reason);
    excluded[key] = (excluded[key] ?? 0) + count;
  }

  void _strength(Day day, List<Session> sessions) {
    active++;
    final loads = <(String, String, Cable), num>{};
    final controls = <(String, String, Cable)>{};
    for (final w in sessions) {
      for (final m in w.moves) {
        final id = m.ex.id;
        final rule = eloExercises[id];
        if (rule != null &&
            rule.accessory &&
            m.ex.kind == knownExercises[id]?.kind) {
          final loads = m.work
              .map((set) => eloLoad(rule, set))
              .whereType<int>();
          if (loads.isNotEmpty) {
            final reached = rule.reached(
              period.group,
              bodyGrams,
              loads.reduce(max),
            );
            if (reached != null) {
              accessoryMedals[id] = max(
                reached.grams,
                accessoryMedals[id] ?? 0,
              );
            }
          }
        }
        for (final set in m.sets) {
          final (:grams, :reason) = sportLoad(m, set);
          if (grams == null || bodyGrams <= 0) {
            _skip(w, m, reason ?? 'Нет массы периода', 1);
            continue;
          }
          final key = (id, set.equipment, set.cable);
          loads[key] = max(grams, loads[key] ?? 0);
          if (set.control) controls.add(key);
        }
      }
    }
    for (final entry in loads.entries) {
      final id = entry.key.$1;
      final grams = entry.value;
      final scale = marks(id);
      final result = SportResult(id, day, grams, scale.value(grams), active);
      final held = _live.putIfAbsent(entry.key, () => []);
      held.removeWhere((old) => old.grams <= grams);
      held.add(result);
      if (grams >= scale.grams.first) {
        awards[7] ??= day;
        final tier = scale.grams.lastIndexWhere((g) => grams >= g);
        medals[id] = max(medals[id] ?? 0, [200, 2000, 3500, 5000][tier]);
      }
    }
    best.clear();
    leaders.fillRange(0, 4, null);
    _live.removeWhere((key, held) {
      held.removeWhere(
        (mark) => mark.expired(
          active,
          controls.contains(key) && mark.active < active,
        ),
      );
      if (held.isEmpty) return true;
      final mark = held.first;
      final id = mark.id;
      final index = sportLifts[id]!.direction;
      bool stronger(SportResult? than) =>
          than == null ||
          mark.points > than.points ||
          mark.points == than.points && mark.day > than.day;
      if (stronger(best[id])) best[id] = mark;
      if (stronger(leaders[index])) leaders[index] = mark;
      return false;
    });
  }

  void _day(Day day, List<Session> sessions, bool paused, bool start) {
    final previous = elo;
    final before = leaders.toList();
    if (!paused) _strength(day, sessions);
    total = sportTotal([
      for (final result in leaders) result?.points,
    ], days.coverage);
    if ((rank ?? 0) >= 5) awards[8] ??= day;
    if (rank == 10) awards[9] ??= day;
    final reasons = <String>[
      if (start)
        '${period.group == 'M' ? 'М' : 'Ж'} · ${categoryText(period.kg)} · новый период',
    ];
    for (var i = 0; i < leaders.length; i++) {
      final now = leaders[i], old = before[i];
      if (old?.id == now?.id && old?.points == now?.points) continue;
      if (now == null) {
        reasons.add('${sportDirections[i]} · истёк срок');
      } else {
        reasons.add('${knownExercises[now.id]!.name} · ${now.points.floor()}');
      }
    }
    if (reasons.isEmpty && previous == elo) return;
    changes.add((
      day: day,
      elo: elo,
      collected: collected,
      reason: reasons.isEmpty ? 'Изменилась регулярность' : reasons.join('\n'),
    ));
  }
}

SportScore? sportReplay(
  Journal j,
  Day until, {
  Iterable<Session>? history,
  int? throughPeriod,
}) {
  if (j.periods.isEmpty || j.periods.first.day > until) return null;
  final score = SportScore();
  final first = j.periods.first.day;
  final byDay = <Day, List<Session>>{};
  final latest = {for (final w in history ?? j.history) w.id: w};
  for (final w in latest.values) {
    if (w.end == null || w.day > until) continue;
    if (w.day < first ||
        j.stopped(w.day) ||
        w.day == first && (w.completedAt ?? w.start) < j.periods.first.at) {
      for (final m in w.moves) {
        score._skip(
          w,
          m,
          j.stopped(w.day) ? 'Пауза' : 'До включения рейтинга',
          m.sets.length,
        );
      }
    }
    if (w.day >= first - 55) (byDay[w.day] ??= []).add(w);
  }
  int sets(List<Session> sessions) =>
      sessions.fold<int>(0, (n, w) => n + w.work.length);
  // Activity covers whole calendar dates, including the morning before
  // activation. Only strength and rewards use the exact start time below.
  for (var day = first - 55; day <= first; day++) {
    final list = byDay[day];
    if (list != null &&
        !j.stopped(day) &&
        (sets(list) >= 3 || list.any(j.passed))) {
      score.days.seed(day);
    }
  }
  for (final (index, period) in j.periods.indexed) {
    if (period.day > until || throughPeriod != null && index > throughPeriod) {
      break;
    }
    final next = j.periods.elementAtOrNull(index + 1);
    score._start(j, period);
    final credits = <Day, List<EloCredit>>{};
    for (final c in period.credits) {
      (credits[c.day] ??= []).add(c);
    }
    for (var day = period.day; day <= min(next?.day ?? until, until); day++) {
      final paused = j.stopped(day);
      final all = byDay[day] ?? const <Session>[];
      final sessions = paused
          ? const <Session>[]
          : all.where((w) {
              final at = w.completedAt ?? w.start;
              return (day != period.day || at >= period.at) &&
                  (day != next?.day || at < next!.at);
            }).toList();
      final planned = !paused && j.slot(day) != null;
      final passed = planned && sessions.any(j.passed);
      score.days.apply(
        day,
        sets: sets(sessions),
        planned: planned,
        passed: passed,
        missed:
            planned &&
            day < until &&
            day != next?.day &&
            !passed &&
            !all.any(j.passed),
        newPeriod: day == period.day,
        credits: credits[day] ?? const [],
      );
      score._day(day, sessions, paused, day == period.day);
    }
  }
  return score;
}

({SportScore before, SportScore after})? sportReceipt(Journal j, Session w) {
  final prefix = workoutPrefix(j, w);
  if (prefix == null) return null;
  final (:period, :earlier) = prefix;
  SportScore through(List<Session> list) =>
      sportReplay(j, w.day, history: list, throughPeriod: period)!;
  return (before: through(earlier), after: through([...earlier, w]));
}
