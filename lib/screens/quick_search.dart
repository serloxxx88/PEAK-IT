import '../ui.dart';
import '../widgets/app_surface.dart';
import '../widgets/exercise_photo.dart';
import 'athlete.dart';
import 'calculators.dart';
import 'glass_settings.dart';
import 'plans.dart';
import 'profile_screen.dart';
import 'statistics_screen.dart';
import 'workout.dart';
import 'workout_options.dart';

String _normalize(String text) =>
    text.trim().toLowerCase().replaceAll('ё', 'е');

class _Result {
  _Result(
    this.title,
    this.destination, {
    this.group = 'Разделы',
    this.subtitle,
    this.exercise,
    String keywords = '',
  }) : searchable = _normalize('$title ${subtitle ?? ''} $keywords');

  final Widget destination;
  final String group, title, searchable;
  final String? subtitle;
  final Exercise? exercise;
}

final _sections = [
  _Result(
    'Программы',
    const Programs(),
    keywords: 'программа план расписание шаблоны',
  ),
  _Result(
    'Каталог упражнений',
    const Library(),
    keywords: 'каталог избранное оборудование',
  ),
  _Result(
    'История',
    const History(),
    keywords: 'тренировки тренировок дневник занятия',
  ),
  _Result(
    'Статистика',
    const StatisticsScreen(standalone: true),
    keywords: 'динамика графики тоннаж',
  ),
  _Result(
    'Калькуляторы',
    const Calculators(),
    keywords:
        '1пм 1rm одноповторный максимум тип телосложения пропорции тела '
        'процент жира длина шага пульс базовый метаболизм расход калорий '
        'подбор дисков блины килограммы фунты',
  ),
  _Result(
    'Рейтинг',
    const RatingPage(),
    keywords: 'elo эло уровень очки добавить убрать',
  ),
  _Result(
    'Рекорды и достижения',
    const Achievements(),
    keywords: 'максимальный вес',
  ),
  _Result('Замеры', const Measurements(), keywords: 'масса тела обхваты вес'),
  _Result('Справочник', const Guide(), keywords: 'помощь как начать'),
  _Result(
    'Фон',
    const BackgroundSettings(),
    keywords: 'настройки оформление обои графит чёрный скала гора',
  ),
  _Result(
    'Liquid Glass',
    const GlassSettings(),
    keywords:
        'настройки оформление яркость прозрачность размытие блюр стекло ликвид гласс',
  ),
  _Result(
    'Настройки',
    const Settings(),
    keywords:
        'звук вибрация таймер отдых пауза единицы массы резервная копия восстановление экспорт csv',
  ),
];

Iterable<_Result> _journalResults() sync* {
  for (final (plans, kind, draft) in [
    (diary.planDrafts.reversed, 'Черновик', true),
    (diary.visiblePlans.reversed, 'Моя программа', false),
    (templates, 'Шаблон', false),
  ]) {
    for (final p in plans) {
      yield _Result(
        p.name,
        PlanEditor(p, draft: draft),
        group: 'Планы тренировок',
        subtitle: [kind, ?p.goal?.title].join(' · '),
        keywords: 'программа',
      );
    }
  }
  for (final e in allExercises) {
    if (diary.archived.contains(e.id)) continue;
    yield _Result(
      e.name,
      WorkoutExerciseDetails(e),
      group: 'Каталог упражнений',
      subtitle: '${e.muscle} · ${e.gear}',
      exercise: e,
      keywords: e.searchAliases,
    );
  }
  for (final w in diary.history.reversed) {
    yield _Result(
      workoutName(w),
      Summary(w.id),
      group: 'Тренировки',
      subtitle: '${stamp(w.day)} · ${clock(w.seconds(0))}',
      keywords:
          '${w.note} ${w.setup?.goal ?? ''} ${w.moves.map((m) => '${m.ex.name} ${m.note}').join(' ')}',
    );
  }
}

class QuickSearch extends StatelessWidget {
  const QuickSearch({
    super.key,
    required this.controller,
    required this.onClose,
  });
  final TextEditingController controller;
  final VoidCallback onClose;

  void _open(BuildContext context, Widget destination) {
    final navigator = Navigator.of(context, rootNavigator: true);
    onClose();
    navigator.push(MaterialPageRoute<void>(builder: (_) => destination));
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      LayoutBuilder(
        builder: (context, bounds) {
          const name = 'Быстрый поиск';
          const exit = 'Закрыть';
          const exitStyle = TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
          );
          final titleWidth = textWidth(
            context,
            name,
            const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          );
          final exitWidth = textWidth(context, exit, exitStyle);
          final close = Padding(
            padding: const EdgeInsets.only(right: Space.small),
            child: TextButton(
              onPressed: onClose,
              child: const Text(exit, style: exitStyle),
            ),
          );
          final title = metric(name, size: 20, align: TextAlign.center);
          if (titleWidth + exitWidth + 56 > bounds.maxWidth) {
            return Column(
              children: [
                Align(alignment: Alignment.centerRight, child: close),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: title,
                ),
              ],
            );
          }
          return SizedBox(
            height: 58,
            child: NavigationToolbar(middle: title, trailing: close),
          );
        },
      ),
      Expanded(
        child: AppSurface(
          rounded: true,
          dockInset: MediaQuery.paddingOf(context).bottom + 68,
          child: live(() {
            // Build the local index only on the first query and reuse it while typing.
            late final index = [..._sections, ..._journalResults()];
            return ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final query = _normalize(value.text);
                final words = query.split(RegExp(r'\s+'));
                final results = query.isEmpty
                    ? _sections
                    : index
                          .where((r) => words.every(r.searchable.contains))
                          .toList();
                if (results.isEmpty) {
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      24,
                      0,
                      24,
                      MediaQuery.paddingOf(context).bottom + 72,
                    ),
                    child: Center(
                      child: SingleChildScrollView(
                        child: label(
                          'Ничего не найдено',
                          size: 16,
                          align: TextAlign.center,
                        ),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  key: ValueKey(query),
                  primary: false,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    MediaQuery.paddingOf(context).bottom + 100,
                  ),
                  itemCount: results.length,
                  itemBuilder: (context, i) {
                    final result = results[i];
                    final first =
                        i == 0 || results[i - 1].group != result.group;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (first)
                          Semantics(
                            header: true,
                            child: Padding(
                              padding: i == 0
                                  ? const EdgeInsets.fromLTRB(
                                      Space.inset,
                                      Space.page,
                                      Space.inset,
                                      Space.section,
                                    )
                                  : const EdgeInsets.fromLTRB(
                                      Space.inset,
                                      Space.section,
                                      Space.inset,
                                      Space.field,
                                    ),
                              child: title(result.group),
                            ),
                          ),
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.field,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(first ? 15 : 0),
                              bottom: Radius.circular(
                                i == results.length - 1 ||
                                        results[i + 1].group != result.group
                                    ? 15
                                    : 0,
                              ),
                            ),
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: Column(
                              children: [
                                if (!first)
                                  Divider(
                                    indent: result.exercise == null
                                        ? Space.page
                                        : 76,
                                    endIndent: 16,
                                  ),
                                ListTile(
                                  minVerticalPadding: 9,
                                  horizontalTitleGap: 14,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: result.exercise == null
                                        ? Space.page
                                        : 14,
                                  ),
                                  onTap: () =>
                                      _open(context, result.destination),
                                  leading: result.exercise == null
                                      ? null
                                      : ExercisePhoto(
                                          result.exercise!,
                                          size: 48,
                                        ),
                                  title: _match(result.title, words),
                                  subtitle: result.subtitle == null
                                      ? null
                                      : Padding(
                                          padding: const EdgeInsets.only(
                                            top: 4,
                                          ),
                                          child: label(result.subtitle!),
                                        ),
                                  trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 19,
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          }),
        ),
      ),
    ],
  );
  Widget _match(String name, List<String> words) {
    final value = _normalize(name);
    final pattern = words
        .where((s) => s.isNotEmpty)
        .map(RegExp.escape)
        .join('|');
    if (pattern.isEmpty) return Text(name);
    final parts = <InlineSpan>[];
    int at = 0;
    for (final m in RegExp(pattern).allMatches(value)) {
      if (m.start > at) parts.add(TextSpan(text: name.substring(at, m.start)));
      parts.add(
        TextSpan(
          text: name.substring(m.start, m.end),
          style: const TextStyle(color: orange, fontWeight: FontWeight.bold),
        ),
      );
      at = m.end;
    }
    return Text.rich(
      TextSpan(
        children: [
          ...parts,
          TextSpan(text: name.substring(at)),
        ],
      ),
      style: const TextStyle(
        fontSize: 16,
        height: 1.35,
        letterSpacing: 0,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}
