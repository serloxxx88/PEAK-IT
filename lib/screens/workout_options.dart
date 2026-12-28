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

Widget exerciseTraits(Exercise exercise) => Wrap(
  spacing: 12,
  runSpacing: Space.small,
  children: [
    label(exercise.muscle),
    label(exercise.gear),
    label(exercise.kind.title.replaceAll(' ', '\u00a0')),
  ],
);

class WorkoutExerciseDetails extends StatelessWidget {
  const WorkoutExerciseDetails(
    this.exercise, {
    this.edit,
    this.onArchive,
    super.key,
  });
  final Future<bool> Function()? onArchive;
  final VoidCallback? edit;
  final Exercise exercise;

  @override
  Widget build(BuildContext context) => live(() {
    // User exercises may have been renamed since a program was saved.
    final e =
        allExercises.where((x) => x.id == exercise.id).firstOrNull ?? exercise;
    final favorite = diary.favorites.contains(e.id);
    final compact = MediaQuery.sizeOf(context).height < 820;
    final recent = diary.history.reversed
        .where((w) => w.moves.any((m) => m.ex.id == e.id && m.sets.isNotEmpty))
        .take(3)
        .toList();
    return page(
      'Техника упражнения',
      [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: metric(e.name, size: 25),
        ),
        gap(compact ? 12 : 16),
        ExerciseHero(e),
        section('Техника', top: compact ? 18 : 26),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            e.info.isEmpty ? 'Описание пока не добавлено.' : e.info,
            style: const TextStyle(fontSize: 16),
          ),
        ),
        gap(compact ? 8 : 13),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: exerciseTraits(e),
        ),
        gap(compact ? 20 : 36),
        action(
          'Динамика упражнения',
          () => push(context, StatisticsScreen(exercise: e, standalone: true)),
          primary: false,
          background: AppColors.panel,
          icon: Icons.trending_up_rounded,
          height: 52,
        ),
        gap(compact ? 7 : 21),
        if (recent.isEmpty) ...[
          section('Последняя тренировка'),
          label('Здесь появятся подходы из завершённых тренировок.'),
        ] else
          for (final (index, session) in recent.indexed) ...[
            heading(
              index == 0 ? 'Последняя тренировка' : 'Ранее',
              date(session.day).year == date(today()).year
                  ? MaterialLocalizations.of(
                      context,
                    ).formatShortMonthDay(date(session.day))
                  : stamp(session.day),
            ),
            for (final m in session.moves.where((x) => x.ex.id == e.id)) ...[
              if (m.note.isNotEmpty) label(m.note),
              groupRows([
                for (final block in setRanges(m.sets))
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: compact ? 15 : 22,
                    ),
                    child: Row(
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 30),
                          child: label(block.numbers),
                        ),
                        gap(14),
                        Expanded(
                          child: metric(setText(m.ex, block.entry), size: 16),
                        ),
                        gap(6),
                        Expanded(
                          child: label(
                            [
                              if (block.entry.warm) 'Разминка',
                              if (block.entry.effort != null)
                                '${block.entry.effort!.title} усилие',
                              if (block.entry.assisted) 'С помощью',
                              if (block.entry.control) 'Контроль',
                              ...block.entry.conditions,
                              if (block.entry.note.isNotEmpty) block.entry.note,
                            ].join(' · '),
                            align: TextAlign.end,
                          ),
                        ),
                      ],
                    ),
                  ),
              ], colors: AppColors.calendarGradient),
            ],
          ],
        if (edit != null) ...[
          item('Изменить', () {
            close(context);
            edit!();
          }),
          if (onArchive != null)
            item(
              diary.archived.contains(e.id) ? 'Вернуть в каталог' : 'В архив',
              () async {
                if (await onArchive!() && context.mounted) close(context);
              },
              sub: diary.archived.contains(e.id)
                  ? null
                  : 'В готовых планах останется',
            ),
        ],
      ],
      topPadding: Space.field,
      actions: [
        toolbarButton(
          favorite ? 'Убрать из избранного' : 'Добавить в избранное',
          favorite ? Icons.star_rounded : Icons.star_outline_rounded,
          () => store.change((j) {
            if (favorite) {
              j.favorites.remove(e.id);
            } else {
              j.favorites.add(e.id);
            }
          }),
          color: favorite ? AppColors.yellow : Colors.white,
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
    s.eloV2,
    s.cable,
    s.bothSides,
    s.equipment,
    s.loadVariant,
    s.stackMax,
    s.inputWeight,
    s.inputLb,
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
