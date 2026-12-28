import 'dart:math';

import 'journal.dart';

int weekUnits(int planned, int done) {
  if (planned < 0 || planned > 7 || done < 0 || done > planned) {
    throw ArgumentError('Некорректное число дней программы');
  }
  return (420 * done) ~/ max(2, planned);
}

double disciplinePercent(int q) => 100 * q / 10080;

// Compare the exact fractions first, discard older weeks first on ties.
({int q, Set<int> excluded}) _select(List<int> weeks) {
  if (weeks.length != 26 || weeks.any((w) => w < 0 || w > 420)) {
    throw ArgumentError('Требуются 26 недель со значениями 0…420');
  }
  final order = List.generate(26, (i) => i)
    ..sort((a, b) {
      final byScore = weeks[a].compareTo(weeks[b]);
      return byScore != 0 ? byScore : a.compareTo(b);
    });
  return (
    q: order.skip(2).fold<int>(0, (sum, i) => sum + weeks[i]),
    excluded: {order[0], order[1]},
  );
}

int disciplineUnits(List<int> weeks) => _select(weeks).q;

class WeekScore {
  final Day start;
  final int planned, done;
  final bool excluded;

  const WeekScore(this.start, this.planned, this.done, {this.excluded = false});
  int get units => weekUnits(planned, done);
}

class Discipline {
  final List<WeekScore> weeks;
  final WeekScore current;
  final int closedCount, q, available, lowQ, highQ;
  Day get nextMonday => current.start + 7;

  const Discipline._(
    this.weeks,
    this.current,
    this.closedCount,
    this.q,
    this.available,
    this.lowQ,
    this.highQ,
  );
}

/// Consume dates in diary order, once per date irrespective of period changes.
/// Feed the 26 preceding full weeks too, including days before activation.
class DisciplineTracker {
  final Journal _journal;
  final List<WeekScore> _weeks = [];
  Set<int> _excluded = {};
  Day? _first;
  late Day _through;
  int _planned = 0, _done = 0, _q = 0;
  bool _todayAvailable = false;

  DisciplineTracker(this._journal) {
    final starts = [
      if (_journal.periods.isNotEmpty) _journal.periods.first.day,
      ..._journal.schedule.keys,
    ];
    if (starts.isNotEmpty) _first = starts.reduce(min);
  }

  int get q => _q;
  WeekScore get lastClosed => _week(25);

  WeekScore _week(int index) {
    final week = _weeks[index];
    return _excluded.contains(index)
        ? WeekScore(week.start, week.planned, week.done, excluded: true)
        : week;
  }

  Slot? _assignment(Day day) {
    if (_journal.stopped(day)) return null;
    final slot = _journal.slot(day);
    return slot != null && slot.totalSets >= 3 ? slot : null;
  }

  void add(Day day, List<Session> sessions) {
    if (date(day).weekday == DateTime.monday) {
      // Close the previous week before considering Monday's workout.
      if (_weeks.isEmpty) {
        for (var start = day - 182; start < day; start += 7) {
          _weeks.add(WeekScore(start, 0, 0));
        }
      } else {
        _weeks.removeAt(0);
        _weeks.add(WeekScore(day - 7, _planned, _done));
      }
      final selection = _select([for (final week in _weeks) week.units]);
      _q = selection.q;
      _excluded = selection.excluded;
      _planned = _done = 0;
    }
    _through = day;
    _todayAvailable = false;
    final slot = _assignment(day);
    if (slot == null) return;
    _planned++;
    _todayAvailable = true;
    for (final w in sessions) {
      if (w.end == null || w.plan != slot.plan.id) continue;
      // A linked result occupies the slot even if it missed the minimum.
      _todayAvailable = false;
      if (w.booking == null && _journal.passed(w) && slot.count(w) >= 3) {
        _done++;
        break;
      }
    }
  }

  Discipline snapshot() {
    final monday = _weeks.last.start + 7;
    var planned = _planned;
    var available = _todayAvailable ? 1 : 0;
    for (var day = _through + 1; day < monday + 7; day++) {
      if (_assignment(day) != null) {
        planned++;
        available++;
      }
    }
    int forecast(int done) => disciplineUnits([
      for (final week in _weeks.skip(1)) week.units,
      weekUnits(planned, done),
    ]);
    final first = _first;
    final closed = first == null
        ? 0
        : _weeks.where((w) => w.start + 7 > first).length;
    return Discipline._(
      List.unmodifiable(List.generate(26, _week)),
      WeekScore(monday, planned, _done),
      closed,
      q,
      available,
      forecast(_done),
      forecast(_done + available),
    );
  }
}
