part of 'workout.dart';

Plan? _program(String? id) {
  if (id == null) return null;
  return diary.plans.where((p) => p.id == id).firstOrNull ??
      templates.where((p) => p.id == id).firstOrNull;
}

String seedName(WorkoutSeed seed) {
  if (seed.name.isNotEmpty) return seed.name;
  final program = _program(seed.source);
  if (program == null) return 'Свободная тренировка';
  return '${program.name} · ${program.dayName(seed.weekday!)}';
}

String workoutName(Session w) => w.setup != null
    ? seedName(w.setup!)
    : _program(w.source)?.name ?? 'Свободная тренировка';

// A failed write reloads the same booking into another instance.
bool bookingMatches(Day day, WorkoutSeed? expected) =>
    mapEquals(diary.bookings[day]?.toJson(), expected?.toJson());

/// Setup is deliberately transient. No clock or draft exists before confirmation.
Future<void> start(
  BuildContext c,
  Day day, {
  bool planned = false,
  WorkoutSeed? initial,
  bool schedule = false,
  bool logged = false,
}) async {
  if (store.saving) return;
  if (diary.draft != null && !schedule) {
    await push(c, const Workout());
    return;
  }
  await push<void>(
    c,
    Builder(
      builder: (context) => WorkoutSetup(
        day: day,
        planned: planned,
        initial: initial,
        initialMode: schedule
            ? WorkoutMode.planned
            : logged
            ? WorkoutMode.logged
            : null,
        onConfirm: (mode, seed) async {
          if (store.saving) return false;
          if (initial != null && !bookingMatches(initial.day, initial)) {
            hint('Запись изменилась. Откройте день заново.');
            return false;
          }
          if (mode == WorkoutMode.planned) {
            final old = diary.bookings[seed.day];
            if (diary.draft?.booking == seed.day ||
                (initial != null && diary.draft?.booking == initial.day)) {
              hint('Сначала завершите начатую тренировку');
              return false;
            }
            if (old != null && old.day != initial?.day) {
              if (!await confirm(
                context,
                'На ${stamp(seed.day)} уже назначена тренировка «${seedName(old)}». Заменить её?',
                yes: 'Заменить',
              )) {
                return false;
              }
            }
            if (!context.mounted) return false;
            if (!bookingMatches(seed.day, old) ||
                (initial != null && !bookingMatches(initial.day, initial))) {
              hint('Запись изменилась. Откройте день заново.');
              return false;
            }
            final ok = await store.change((j) {
              if (initial != null) j.bookings.remove(initial.day);
              j.bookings[seed.day] = seed;
            });
            if (ok && context.mounted) {
              close(context);
              hint('Тренировка запланирована на ${stamp(seed.day)}');
            }
            return ok;
          }
          final ok = await store.change((j) {
            j.draft = seed.begin(
              j,
              _program(seed.source),
              logged: mode == WorkoutMode.logged,
              booking: initial?.day == seed.day ? initial?.day : null,
            );
          });
          if (ok && context.mounted) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(builder: (_) => const Workout()),
            );
          }
          return ok;
        },
      ),
    ),
  );
}
