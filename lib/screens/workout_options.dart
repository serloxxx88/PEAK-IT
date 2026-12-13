import '../ui.dart';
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
  const WorkoutExerciseDetails(this.exercise, {super.key});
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
        gap(8),
        title(e.name),
        gap(),
        box(
          Column(
            children: [
              stat('Группа мышц', e.muscle),
              stat('Оборудование', e.gear),
              stat('Формат записи', e.kind.title),
            ],
          ),
        ),
        if (e.info.isNotEmpty) ...[section('Описание'), Text(e.info)],
        if (e.rated) ...[
          gap(),
          label('Участвует в силовом рейтинге', color: orange),
        ],
        gap(18),
        action(
          'Динамика упражнения',
          () => push(context, StatisticsScreen(exercise: e, standalone: true)),
          primary: false,
          icon: Icons.show_chart_rounded,
        ),
        section('Последние тренировки'),
        if (recent.isEmpty)
          label('Здесь появятся подходы из завершённых тренировок.'),
        for (final session in recent) ...[
          box(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(stamp(session.day), bold: true),
                for (final m in session.moves.where(
                  (x) => x.ex.id == e.id,
                )) ...[
                  if (m.note.isNotEmpty) ...[gap(6), label(m.note)],
                  for (final entry in m.sets) ...[
                    gap(6),
                    Text(
                      [
                        setText(m.ex, entry),
                        if (entry.warm) 'Разминка',
                        if (entry.effort != null)
                          '${entry.effort!.title} усилие',
                        if (entry.assisted) 'С помощью',
                        if (entry.control) 'Контроль',
                        if (entry.note.isNotEmpty) entry.note,
                      ].join(' · '),
                    ),
                  ],
                ],
              ],
            ),
          ),
          gap(8),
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
