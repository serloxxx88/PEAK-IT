import 'dart:math';

import 'catalog.dart';
import 'discipline.dart';
import 'elo_scale.dart';
import 'journal.dart';
import 'progress.dart';
import 'split.dart';
import 'sport_days.dart';
import 'sport_scale.dart';

export 'sport_days.dart';
export 'sport_scale.dart';
export 'discipline.dart';

/// Actual load in grams, according to the exercise and the confirmed setup.
({num? grams, String? reason}) sportLoad(
  Move move,
  Entry set, {
  int version = 4,
}) {
  final id = move.ex.id;
  final rule = eloExercises[id];
  final lift = sportLiftsFor(version)[id];
  ({num? grams, String? reason}) skip(String reason) =>
      (grams: null, reason: reason);
  if (set.warm) return skip('Разминка');
  if (set.assisted) return skip('С помощью или неполный повтор');
  if (lift == null) {
    return skip(
      rule?.accessory == true
          ? 'Вспомогательное упражнение'
          : 'Вне силовой шкалы',
    );
  }
  if (move.ex.kind != knownExercises[id]?.kind ||
      set.seconds != 0 ||
      set.reps <= 0 ||
      set.g < 0) {
    return skip('Недостаточно данных о нагрузке');
  }
  if (legVariants[id] case final variants?) {
    final variant = set.loadVariant;
    if (variant == 'plateNumber') {
      return skip('Укажи вес плиты по таблице тренажёра');
    }
    if (variant == 'other') return skip('Другой вариант · вне силовой шкалы');
    if (!variants.contains(variant)) {
      return skip('Уточни вариант и способ записи веса');
    }
    if (set.g == 0) {
      return skip(
        id == 'bridge'
            ? 'Для зачёта в силе укажи внешнее отягощение'
            : 'Укажи вес отягощения',
      );
    }
    if (variant == 'floorBar20') {
      if (set.g < 20000) return skip('Штанга легче грифа 20 кг');
      return (grams: set.g ~/ 5000 * 5000, reason: null);
    }
    return (grams: set.g, reason: null);
  }
  if (rule == null || (set.g == 0 && !rule.body)) {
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
  final String? loadVariant;
  final String equipment;
  int? stackMax;
  final Day day;
  final num grams;
  final double points;
  final int active;
  int? warning, grace;
  SportResult(
    this.id,
    this.day,
    this.grams,
    this.points,
    this.active, {
    this.loadVariant,
    this.equipment = '',
    this.stackMax,
  });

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

/// Textual events and exercise scores are separate so a long translated
/// exercise name can wrap without moving the value into the next row.
class SportChange {
  final Day day;
  final int? elo;
  final int collected;
  final String reason;
  final List<({String name, int points})> scores;
  const SportChange({
    required this.day,
    required this.elo,
    required this.collected,
    required this.reason,
    this.scores = const [],
  });

  @override
  bool operator ==(Object other) =>
      other is SportChange &&
      day == other.day &&
      elo == other.elo &&
      collected == other.collected &&
      reason == other.reason &&
      scores.length == other.scores.length &&
      scores.indexed.every((entry) => entry.$2 == other.scores[entry.$1]);
  @override
  int get hashCode =>
      Object.hash(day, elo, collected, reason, Object.hashAll(scores));
}

typedef SportExclusion = ({Day day, String exercise, String reason});
typedef _LoadKey = ({
  String id,
  String? variant,
  String equipment,
  Cable cable,
});

/// One replay per journal. The training ledger spans all rating periods,
/// while marks, confirmations and the four best results restart together.
class SportScore {
  SportScore({required bool v4}) : days = SportDays(v4: v4);
  final SportDays days;
  int get version => days.v4 ? 4 : 3;
  Map<String, SportLift> get lifts => sportLiftsFor(version);
  List<String> get directions => sportDirectionsFor(version);
  String name(String id) =>
      (days.v4 ? legNames[id] : null) ?? knownExercises[id]!.name;
  Discipline? discipline;
  final changes = <SportChange>[];
  final excluded = <SportExclusion, int>{};
  final exclusionSources =
      <SportExclusion, Map<({String session, String exercise}), int>>{};
  final awards = <int, Day>{};
  // Career medals survive expiry and are evaluated using the mass on that date.
  final medals = <String, int>{}, accessoryMedals = <String, int>{};
  final best = <String, SportResult>{};
  final leaders = List<SportResult?>.filled(4, null);
  final _marks = <String, SportMarks>{};
  // Keep the lighter, more recent results as fallbacks after expiry.
  final _live = <_LoadKey, List<SportResult>>{};
  late Period period;
  int bodyGrams = 0, active = 0;
  SportTotal? total;
  int? get elo => total?.elo;
  int? get rank => elo == null ? null : level(elo!);
  int get collected => leaders.whereType<SportResult>().length;
  SportMarks marks(String id) =>
      _marks.putIfAbsent(id, () => lifts[id]!.marks(period.group, bodyGrams));

  int? stackLimit(String id, Entry? set) {
    if (set == null) return best[id]?.stackMax;
    final equipment = set.equipment.trim();
    if (equipment.isEmpty || !isLegStack(id)) return set.stackMax;
    final held =
        _live[(
          id: id,
          variant: set.loadVariant,
          equipment: equipment,
          cable: Cable.unknown,
        )];
    return held == null ? set.stackMax : held.first.stackMax;
  }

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
    if (count == 0) return;
    final exercise = days.v4 ? legNames[m.ex.id] ?? m.ex.name : m.ex.name;
    final key = (day: w.day, exercise: exercise, reason: reason);
    excluded[key] = (excluded[key] ?? 0) + count;
    if (reason == 'До включения рейтинга' ||
        reason == 'Пауза' ||
        !lifts.containsKey(m.ex.id)) {
      return;
    }
    final sources = exclusionSources.putIfAbsent(key, () => {});
    final source = (session: w.id, exercise: m.ex.id);
    sources[source] = (sources[source] ?? 0) + count;
  }

  void _strength(Day day, List<Session> sessions) {
    active++;
    final loads = <_LoadKey, ({num grams, int? stackMax})>{};
    final controls = <_LoadKey>{};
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
          final (:grams, :reason) = sportLoad(m, set, version: version);
          if (grams == null || bodyGrams <= 0) {
            _skip(w, m, reason ?? 'Нет массы периода', 1);
            continue;
          }
          final variant = legVariants.containsKey(id) ? set.loadVariant : null;
          final key = (
            id: id,
            variant: variant,
            equipment: variant == null ? set.equipment : set.equipment.trim(),
            cable: variant == null ? set.cable : Cable.unknown,
          );
          final prior = loads[key];
          if (prior == null || grams >= prior.grams) {
            loads[key] = (
              grams: grams,
              stackMax:
                  set.stackMax ??
                  (key.equipment.isEmpty ? null : prior?.stackMax),
            );
          } else if (key.equipment.isNotEmpty && set.stackMax != null) {
            loads[key] = (grams: prior.grams, stackMax: set.stackMax);
          }
          if (set.control && (variant == null || key.equipment.isNotEmpty)) {
            controls.add(key);
          }
        }
      }
    }
    for (final entry in loads.entries) {
      final id = entry.key.id;
      final grams = entry.value.grams;
      final scale = marks(id);
      final held = _live.putIfAbsent(entry.key, () => []);
      var limit = entry.value.stackMax;
      if (isLegStack(id) && entry.key.equipment.isNotEmpty) {
        limit ??= held.firstOrNull?.stackMax;
        if (limit != null && limit < max(grams, held.firstOrNull?.grams ?? 0)) {
          limit = null;
        }
        for (final old in held) {
          old.stackMax = limit;
        }
      }
      final result = SportResult(
        id,
        day,
        grams,
        scale.value(grams),
        active,
        loadVariant: entry.key.variant,
        equipment: entry.key.equipment,
        stackMax: limit,
      );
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
      final index = lifts[id]!.direction;
      bool stronger(SportResult? than) =>
          than == null ||
          mark.points > than.points ||
          mark.points == than.points && mark.day > than.day;
      if (stronger(best[id])) best[id] = mark;
      if (stronger(leaders[index])) leaders[index] = mark;
      return false;
    });
  }

  SportTotal? _total(int? q) => sportTotal(
    [for (final result in leaders) result?.points],
    days.coverage,
    q: q,
  );

  void _closeWeek(Day day, DisciplineTracker tracker, int oldQ) {
    final week = tracker.lastClosed;
    if (week.planned == 0 && oldQ == tracker.q) return;
    total = _total(tracker.q);
    String percent(int units) => '${numText(disciplinePercent(units), 2)}%';
    changes.add(
      SportChange(
        day: day,
        elo: elo,
        collected: collected,
        reason: [
          'Неделя закрыта · ${week.done} из ${week.planned} плановых дней',
          if (week.excluded) 'Неделя исключена из расчёта',
          'Дисциплина · ${percent(oldQ)} → ${percent(tracker.q)}',
        ].join('\n'),
      ),
    );
  }

  void _day(Day day, List<Session> sessions, bool paused, bool start, int? q) {
    final previous = elo;
    final before = leaders.toList();
    if (!paused) _strength(day, sessions);
    total = _total(q);
    if ((rank ?? 0) >= 5) awards[8] ??= day;
    if (rank == 10) awards[9] ??= day;
    final scores = <({String name, int points})>[];
    final reasons = <String>[
      if (start)
        '${period.group == 'M' ? 'Мужская' : 'Женская'} · ${categoryText(period.kg)} · с ${stamp(period.day)}',
    ];
    for (var i = 0; i < leaders.length; i++) {
      final now = leaders[i], old = before[i];
      if (old?.id == now?.id && old?.points == now?.points) continue;
      if (now == null) {
        reasons.add('${directions[i]} · истёк срок');
      } else {
        if (q != null && old != null && now.points < old.points) {
          reasons.add(
            '${directions[i]} · истёк срок, учтён запасной результат',
          );
        }
        scores.add((name: name(now.id), points: now.points.floor()));
      }
    }
    if (reasons.isEmpty && scores.isEmpty && previous == elo) return;
    changes.add(
      SportChange(
        day: day,
        elo: elo,
        collected: collected,
        scores: scores,
        reason: reasons.isEmpty && scores.isEmpty
            ? 'Изменилась регулярность'
            : reasons.join('\n'),
      ),
    );
  }
}

SportScore? sportReplay(
  Journal j,
  Day until, {
  Iterable<Session>? history,
  int? throughPeriod,
  int? version,
}) {
  if (j.periods.isEmpty || j.periods.first.day > until) return null;
  final v4 = (version ?? j.sportVersion) == 4;
  final score = SportScore(v4: v4);
  final first = j.periods.first.day;
  final from = v4 ? first - (date(first).weekday - 1) - 26 * 7 : first - 55;
  final tracker = v4 ? DisciplineTracker(j) : null;
  final cutoff = throughPeriod == null
      ? null
      : j.periods.elementAtOrNull(throughPeriod + 1);
  final byDay = <Day, List<Session>>{};
  final latest = {for (final w in history ?? j.history) w.id: w};
  for (final w in latest.values) {
    if (w.end == null || w.day > until) continue;
    if (cutoff != null &&
        (w.day > cutoff.day ||
            w.day == cutoff.day && (w.completedAt ?? w.start) >= cutoff.at)) {
      continue;
    }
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
    if (w.day >= from) (byDay[w.day] ??= []).add(w);
  }
  int sets(List<Session> sessions) =>
      sessions.fold<int>(0, (n, w) => n + w.work.length);
  bool passedPlan(Session w) => (!v4 || w.booking == null) && j.passed(w);
  // Only attendance (3.0) or weekly plan facts (4.0) predate activation.
  for (var day = from; day < first || !v4 && day == first; day++) {
    final list = byDay[day];
    if (tracker != null) {
      tracker.add(day, list ?? const []);
    } else if (list != null &&
        !j.stopped(day) &&
        (sets(list) >= 3 || list.any(j.passed))) {
      score.days.seed(day);
    }
  }
  Day? counted;
  SplitLoad? yesterday;
  SplitDecision? split;
  final credits = <Day, List<EloCredit>>{};
  for (final (index, period) in j.periods.indexed) {
    if (period.day > until || throughPeriod != null && index > throughPeriod) {
      break;
    }
    final next = j.periods.elementAtOrNull(index + 1);
    score._start(j, period);
    if (!v4) credits.clear();
    for (final c in period.credits) {
      (credits[c.day] ??= []).add(c);
    }
    for (var day = period.day; day <= min(next?.day ?? until, until); day++) {
      final paused = j.stopped(day);
      final all = byDay[day] ?? const <Session>[];
      if (tracker != null && day != counted) {
        // A category can cut a date into several periods. Use the complete
        // visible day for overlap, but pay each part in its own period.
        split = null;
        if (day >= splitStart - 1) {
          final eligible = day == first
              ? all.where((s) => (s.completedAt ?? s.start) >= period.at)
              : all;
          final load = paused || all.isEmpty ? null : SplitLoad(eligible);
          final qualified =
              load != null &&
              (load.sets >= 3 ||
                  (j.slot(day) != null && eligible.any(passedPlan)));
          if (day >= splitStart && qualified && yesterday != null) {
            split = compareTraining(yesterday, load);
          }
          yesterday = qualified ? load : null;
        }
        final monday = day > first && date(day).weekday == DateTime.monday;
        final previousQ = monday ? tracker.q : 0;
        tracker.add(day, all);
        if (monday) score._closeWeek(day, tracker, previousQ);
        counted = day;
      }
      final sessions = paused
          ? const <Session>[]
          : all.where((w) {
              final at = w.completedAt ?? w.start;
              return (day != period.day || at >= period.at) &&
                  (day != next?.day || at < next!.at);
            }).toList();
      final planned = !paused && j.slot(day) != null;
      final passed = planned && sessions.any(passedPlan);
      score.days.apply(
        day,
        split: split,
        sets: sets(sessions),
        planned: planned,
        passed: passed,
        missed:
            planned &&
            day < until &&
            day != next?.day &&
            !passed &&
            !all.any(passedPlan),
        newPeriod: day == period.day,
        // On a split date, process manual adjustments once, after the
        // final segment's reward and any penalty for a missed plan.
        credits: v4 && next?.day == day && index != throughPeriod
            ? const []
            : credits.remove(day) ?? const [],
      );
      score._day(day, sessions, paused, day == period.day, tracker?.q);
    }
  }
  score.discipline = tracker?.snapshot();
  return score;
}

({SportScore before, SportScore after})? sportReceipt(
  Journal j,
  Session w, {
  int? version,
}) {
  final prefix = workoutPrefix(j, w);
  if (prefix == null) return null;
  final (:period, :earlier) = prefix;
  SportScore through(List<Session> list) => sportReplay(
    j,
    w.day,
    history: list,
    throughPeriod: period,
    version: version,
  )!;
  return (before: through(earlier), after: through([...earlier, w]));
}
