import 'dart:convert';
import 'dart:io';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/progress.dart';
import 'package:peakit/domain/backup.dart';

final groups =
    jsonDecode(File('assets/rating_rules_v1.json').readAsStringSync())['groups']
        as Json;
final start = civil(DateTime(2023, 1, 2));
final trio = lifts.keys
    .map((id) => catalog.firstWhere((e) => e.id == id))
    .toList();
Journal simulate(
  int frequency,
  double coefficient, {
  bool single = false,
  bool rest = false,
  bool change = false,
  bool decline = false,
}) {
  final history = Journal()
    ..body.add(Measure(start, 0, 77000))
    ..periods.add(Period(start, 1, 80, 'M', [start]));
  final exercises = single ? trio.take(1) : trio;
  final plan = Plan('Simulation', {
    for (final i in [1, 3, 5, 6, 7].take(frequency))
      i: [for (final e in exercises) Move(e, target: 1, goal: 1)],
  });
  history.activate(plan, start);
  if (rest) history.breaks[start + 40] = start + 180;
  if (change) {
    final evidence = [start + 190, start + 194, start + 197];
    for (final day in evidence) {
      history.body.add(Measure(day, 0, 83000));
    }
    history.periods.add(
      Period(start + 197, (start + 197) * millis, 90, 'M', evidence),
    );
  }
  for (int i = 0; i < 1095; i++) {
    final d = start + i;
    if (history.slot(d) == null ||
        history.stopped(d) ||
        decline && i >= 100 && i < 220) {
      continue;
    }
    final time = d * millis + 3600000;
    history.history.add(
      Session(
        d,
        [
          for (final e in exercises)
            Move(
              e,
              sets: [
                Entry(
                  g: (groups['M80'][e.id][3] * coefficient).round(),
                  reps: 1,
                  at: time,
                ),
              ],
            ),
        ],
        start: time,
        end: time + 3600000,
        plan: plan.id,
      ),
    );
  }
  return history;
}

void main() {
  final variant = jsonDecode(jsonEncode(groups)) as Json;
  for (final group in variant.values) {
    for (final id in lifts.keys) {
      final v = group[id];
      for (int i = 0; i < 3; i++) {
        v[i] = (v[3] * [.45, .60, .75][i]).round();
      }
    }
  }
  final scenarios = {
    'Starting': simulate(2, .50),
    'Regular': simulate(3, .8),
    'Single': simulate(3, 1.5, single: true),
    'High': simulate(3, 1.8),
    'Break': simulate(3, 1, rest: true),
    'New category': simulate(3, 1, change: true),
    'Expired': simulate(2, 1, decline: true),
  };
  for (final entry in scenarios.entries) {
    for (final rules in [groups, variant]) {
      final result = [30, 90, 365, 1095].map((days) {
        final s = replay(entry.value, rules, start + days - 1).last;
        return '${s.r}/${s.rank}';
      });
      stdout.writeln(
        '${entry.key} ${identical(groups, rules) ? "A" : "B"} ${result.join(" ")}',
      );
    }
  }
  final large = Journal()
    ..body.add(Measure(start, 0, 77000))
    ..periods.add(Period(start, 1, 80, 'M', [start]));
  for (int i = 0; i < 1000; i++) {
    final time = (start + i) * millis;
    large.history.add(
      Session(
        start + i,
        [
          for (final ex in catalog.take(4))
            Move(
              ex,
              sets: [
                for (int j = 0; j < 5; j++)
                  Entry(g: 50000 + i, reps: 5, at: time),
              ],
            ),
        ],
        start: time,
        end: time + 3600000,
      ),
    );
  }
  final timer = Stopwatch()..start();
  validate(large);
  final scores = replay(large, groups, start + 1000);
  badges(large, scores);
  final replayMs = timer.elapsedMilliseconds;
  timer.reset();
  final stats = Totals(large.history);
  final statsMs = timer.elapsedMilliseconds;
  final archive = backup(large);
  if (restore(archive).history.length != 1000) throw StateError('backup');
  stdout.writeln(
    '${stats.workouts} workouts; ${stats.sets} sets; validate+replay+badges ${replayMs}ms; totals ${statsMs}ms; ${archive.length} bytes',
  );
}
