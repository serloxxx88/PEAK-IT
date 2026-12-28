import 'dart:io';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/catalog.dart';
import 'package:peakit/domain/progress.dart';
import 'package:peakit/domain/sport.dart';
import 'package:peakit/domain/backup.dart';

final start = civil(DateTime(2027, 1, 4));
const loads = {
  'bench': 100000,
  'barrow': 95000,
  'squat': 145000,
  'deadlift': 175000,
};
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
  final exercises = (single ? loads.keys.take(1) : loads.keys).map(
    (id) => knownExercises[id]!,
  );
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
                  g: (loads[e.id]! * coefficient).round(),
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
    final result = [30, 90, 365, 1095].map((days) {
      final score = sportReplay(entry.value, start + days - 1)!;
      if ((score.elo == null) != (score.collected < 4)) {
        throw StateError(entry.key);
      }
      return score.elo == null ? '${score.collected}/4' : '${score.elo} ELO';
    });
    stdout.writeln('${entry.key} ${result.join(" ")}');
  }
  final current = scenarios['Regular']!;
  validate(current);
  final empty = sportReplay(current, start, history: const [])!;
  if (empty.elo != null || empty.collected != 0) {
    throw StateError('Calibration');
  }
  final modern = sportReplay(current, start + 29)!;
  if (modern.days.season != 335 ||
      modern.days.personal != 335 ||
      modern.discipline.q != 4 * 420 ||
      modern.elo == null) {
    throw StateError(
      'Unexpected season ${modern.days.season}, Q ${modern.discipline.q}',
    );
  }
  current.current!.credits.add(EloCredit('m', start + 29, 1000, ''));
  final credited = sportReplay(current, start + 29)!;
  if (credited.elo != modern.elo ||
      credited.days.personal != 1335 ||
      credited.days.season != modern.days.season) {
    throw StateError('Personal balance');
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
          for (final id in ['bench', 'barrow', 'squat', 'deadlift'])
            Move(
              knownExercises[id]!,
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
  badges(large);
  final original = sportReplay(large, start + 1000)!;
  final replayMs = timer.elapsedMilliseconds;
  timer.reset();
  final stats = Totals(large.history);
  final statsMs = timer.elapsedMilliseconds;
  final archive = backup(large);
  final restored = restore(archive);
  final replayed = sportReplay(restored, start + 1000)!;
  if (restored.history.length != 1000 ||
      restored.meta()['sportVersion'] != 4 ||
      original.elo == null ||
      original.discipline.q != replayed.discipline.q ||
      original.days.season != replayed.days.season ||
      original.days.personal != replayed.days.personal ||
      original.collected != replayed.collected ||
      original.elo != replayed.elo) {
    throw StateError('backup');
  }
  stdout.writeln(
    '${stats.workouts} workouts; ${stats.sets} sets; validate+replay+badges ${replayMs}ms; totals ${statsMs}ms; ${archive.length} bytes',
  );
}
