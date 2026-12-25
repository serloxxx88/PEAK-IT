import '../ui.dart';
import '../widgets/exercise_photo.dart';
import 'plans.dart';
import 'statistics_screen.dart';
import 'workout.dart' show setText;

/// Reuse the program form, but apply the result only to this session.
class WorkoutOptions extends StatelessWidget {
  const WorkoutOptions({required this.move, required this.onSave, super.key});

  final Move move;
  final Future<bool> Function(Move) onSave;

  @override
  Widget build(BuildContext context) => workoutExerciseForm(
    initial: move,
    onDetails: (exercise) => push(context, WorkoutExerciseDetails(exercise)),
    onSave: (form) async {
      final replacing = form.ex.id != move.ex.id;
      if (replacing && (move.sets.isNotEmpty || move.note.isNotEmpty)) {
        final approved = await confirm(
          context,
          'Заменить «${move.ex.name}» на «${form.ex.name}»? Подходы и комментарий этого упражнения будут удалены из тренировки.',
          yes: 'Заменить',
        );
        if (!approved || !context.mounted) return false;
      }

      // Repeated substitutions still count against the original plan slot.
      final source = move.original ?? move.ex.id;
      return onSave(
        Move(
          form.ex,
          target: form.target,
          goal: form.goal,
          settings: form.settings,
          original: source == form.ex.id ? null : source,
          sets: replacing ? [] : [...move.sets],
          note: replacing ? '' : move.note,
          finished: !replacing && move.finished,
        ),
      );
    },
  );
}

class WorkoutExerciseDetails extends StatelessWidget {
  const WorkoutExerciseDetails(this.exercise, {this.edit, super.key});
  final VoidCallback? edit;
  final Exercise exercise;

  @override
  Widget build(BuildContext context) => live(() {
    // User exercises may have been renamed since a program was saved.
    final e =
        allExercises.where((x) => x.id == exercise.id).firstOrNull ?? exercise;
    final favorite = diary.favorites.contains(e.id);
    final recent = diary.history.reversed
        .where((w) => w.moves.any((m) => m.ex.id == e.id && m.sets.isNotEmpty))
        .take(3)
        .toList();
    return page(
      'Упражнение',
      [
        metric(e.name, size: 25),
        gap(16),
        ExerciseHero(e),
        gap(8),
        section('Техника'),
        Text(
          e.info.isEmpty ? 'Описание пока не добавлено.' : e.info,
          style: const TextStyle(fontSize: 16),
        ),
        gap(13),
        label('${e.muscle}   ·   ${e.gear}   ·   ${e.kind.title}'),
        gap(28),
        action(
          'Динамика упражнения',
          () => push(context, StatisticsScreen(exercise: e, standalone: true)),
          primary: false,
          icon: Icons.trending_up_rounded,
          height: 52,
        ),
        gap(13),
        if (recent.isEmpty) ...[
          section('Последняя тренировка'),
          label('Здесь появятся подходы из завершённых тренировок.'),
        ] else
          for (final (index, session) in recent.indexed) ...[
            heading(
              index == 0 ? 'Последняя тренировка' : 'Ранее',
              stamp(session.day),
            ),
            for (final m in session.moves.where((x) => x.ex.id == e.id)) ...[
              if (m.note.isNotEmpty) label(m.note),
              groupRows([
                for (final block in setRanges(m.sets))
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 18,
                    ),
                    child: Row(
                      children: [
                        label(block.numbers),
                        gap(14),
                        Expanded(
                          child: metric(setText(m.ex, block.entry), size: 16),
                        ),
                        gap(6),
                        Flexible(
                          child: label(
                            [
                              if (block.entry.warm) 'Разминка',
                              if (block.entry.effort != null)
                                '${block.entry.effort!.title} усилие',
                              if (block.entry.assisted) 'С помощью',
                              if (block.entry.control) 'Контроль',
                              if (block.entry.note.isNotEmpty) block.entry.note,
                            ].join(' · '),
                            align: TextAlign.end,
                          ),
                        ),
                      ],
                    ),
                  ),
              ]),
            ],
          ],
        if (edit != null) ...[
          item('Изменить', () {
            close(context);
            edit!();
          }),
          item(
            diary.archived.contains(e.id) ? 'Вернуть в каталог' : 'В архив',
            () async {
              if (await store.change((j) {
                    if (!j.archived.remove(e.id)) j.archived.add(e.id);
                  }) &&
                  context.mounted) {
                close(context);
              }
            },
          ),
        ],
      ],
      actions: [
        IconButton(
          tooltip: favorite ? 'Убрать из избранного' : 'Добавить в избранное',
          icon: Icon(
            favorite ? Icons.star_rounded : Icons.star_outline_rounded,
            color: favorite ? orange : Colors.white,
          ),
          onPressed: () => store.change((j) {
            if (favorite) {
              j.favorites.remove(e.id);
            } else {
              j.favorites.add(e.id);
            }
          }),
        ),
      ],
    );
  });
}

/// Range labels are presentation only. Every stored set remains individually
/// addressable in the workout and the history suggestions.
Iterable<({String numbers, Entry entry})> setRanges(List<Entry> sets) sync* {
  Object attributes(Entry s) => (
    s.g,
    s.reps,
    s.seconds,
    s.warm,
    s.effort,
    s.control,
    s.assisted,
    s.note,
    s.legacyStrength,
  );
  for (int first = 0; first < sets.length;) {
    int end = first + 1;
    while (end < sets.length &&
        attributes(sets[first]) == attributes(sets[end])) {
      end++;
    }
    yield (
      numbers: end == first + 1 ? '$end' : '${first + 1}–$end',
      entry: sets[first],
    );
    first = end;
  }
}
