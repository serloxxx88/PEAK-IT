import '../ui.dart';
import 'statistics_screen.dart';

List<Exercise> get allExercises => [...catalog, ...diary.custom];
Future<Exercise?> chooseExercise(BuildContext c) =>
    push<Exercise>(c, const Library(pick: true));

class Library extends StatefulWidget {
  final bool pick;
  const Library({super.key, this.pick = false});
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  String query = '', muscle = '', gear = '';
  bool favorite = false, archive = false;
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> edit([Exercise? old]) async {
    final name = TextEditingController(text: old?.name),
        group = TextEditingController(text: old?.muscle),
        equipment = TextEditingController(text: old?.gear),
        note = TextEditingController(text: old?.info);
    var kind = old?.kind ?? Format.weight;
    String? error;
    final result = await sheet<Exercise>(
      context,
      old == null ? 'Новое упражнение' : 'Изменить упражнение',
      (c, update) => [
        field(name, 'Название'),
        gap(),
        field(group, 'Группа мышц'),
        gap(),
        field(equipment, 'Оборудование'),
        gap(),
        field(note, 'Описание'),
        gap(),
        if (old == null)
          choices({for (final f in Format.values) f: f.title}, kind, (v) {
            kind = v;
            update();
          })
        else
          label(kind.title),
        if (error != null) label(error!, color: red),
        gap(),
        action('Сохранить', () async {
          if (name.text.trim().isEmpty) {
            error = 'Введите название';
            update();
            return;
          }
          final e = Exercise(
            old?.id ?? uid(),
            name.text.trim(),
            group.text.trim().isEmpty ? 'Другое' : group.text.trim(),
            equipment.text.trim().isEmpty
                ? 'Без снаряда'
                : equipment.text.trim(),
            kind,
            note.text.trim(),
          );
          final ok = await store.change((j) {
            j.custom.removeWhere((x) => x.id == e.id);
            j.custom.add(e);
          });
          if (ok && c.mounted) close(c, e);
        }),
      ],
    );
    if (result != null && mounted && widget.pick) close(context, result);
  }

  void details(Exercise e) {
    final mine = diary.custom.contains(e);
    sheet<void>(
      context,
      e.name,
      (c, _) => [
        label('${e.muscle} · ${e.gear} · ${e.kind.title}'),
        gap(),
        Text(e.info),
        if (e.rated) ...[
          gap(),
          label('Участвует в силовом рейтинге', color: orange),
        ],
        gap(),
        if (widget.pick)
          action('Добавить', () {
            close(c);
            close(context, e);
          }),
        item(
          'Динамика упражнения',
          () => push(c, StatisticsScreen(exercise: e, standalone: true)),
          icon: Icons.show_chart,
        ),
        if (mine) ...[
          item('Изменить', () {
            close(c);
            edit(e);
          }),
          item(archive ? 'Вернуть в каталог' : 'В архив', () async {
            if (await store.change((j) {
                  if (archive) {
                    j.archived.remove(e.id);
                  } else {
                    j.archived.add(e.id);
                  }
                }) &&
                c.mounted) {
              close(c);
            }
          }),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => live(() {
    final list = allExercises;
    const alias = {
      'bench': 'жим лежа bench press',
      'squat': 'приседания squat',
      'deadlift': 'становая deadlift',
      'ohp': 'жим стоя',
      'lat': 'вертикальная тяга',
      'bridge': 'мостик',
    };
    final results = list
        .where(
          (e) =>
              diary.archived.contains(e.id) == archive &&
              (!favorite || diary.favorites.contains(e.id)) &&
              (muscle.isEmpty || e.muscle == muscle) &&
              (gear.isEmpty || e.gear == gear) &&
              '${e.name} ${e.id} ${alias[e.id] ?? ""} ${e.muscle} ${e.gear}'
                  .toLowerCase()
                  .replaceAll('ё', 'е')
                  .contains(query),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pick ? 'Выбрать упражнение' : 'Упражнения'),
        actions: [
          IconButton(
            onPressed: () => edit(),
            icon: const Icon(Icons.add),
            tooltip: 'Новое упражнение',
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              field(
                search,
                'Поиск по названию или мышце',
                onChange: (s) => setState(
                  () => query = s.trim().toLowerCase().replaceAll('ё', 'е'),
                ),
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Избранное',
                    onPressed: () => setState(() => favorite = !favorite),
                    icon: Icon(
                      favorite ? Icons.star : Icons.star_border,
                      color: orange,
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () => sheet<void>(
                        context,
                        'Фильтры',
                        (c, update) => [
                          label('Мышцы'),
                          choices(
                            {
                              '': 'Все',
                              for (final e in list) e.muscle: e.muscle,
                            },
                            muscle,
                            (s) {
                              setState(() => muscle = s);
                              update();
                            },
                          ),
                          gap(),
                          label('Оборудование'),
                          choices(
                            {'': 'Все', for (final e in list) e.gear: e.gear},
                            gear,
                            (s) {
                              setState(() => gear = s);
                              update();
                            },
                          ),
                          gap(),
                          action('Показать', () => close(c)),
                        ],
                      ),
                      child: Text(
                        [muscle, gear].every((v) => v.isEmpty)
                            ? 'Фильтры · ${results.length}'
                            : '${muscle.isEmpty ? gear : muscle} · ${results.length}',
                      ),
                    ),
                  ),
                  if (!widget.pick)
                    TextButton(
                      onPressed: () => setState(() => archive = !archive),
                      child: Text(archive ? 'Каталог' : 'Архив'),
                    ),
                ],
              ),
              if (results.isEmpty)
                label(
                  'Ничего не найдено. Измените фильтры или добавьте упражнение.',
                ),
              Expanded(
                child: ListView.builder(
                  itemCount: results.length,
                  itemBuilder: (c, i) {
                    final e = results[i];
                    final liked = diary.favorites.contains(e.id);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.name),
                      subtitle: label('${e.muscle} · ${e.gear}', size: 12),
                      onTap: () => widget.pick ? close(context, e) : details(e),
                      leading: IconButton(
                        tooltip: 'Избранное',
                        icon: Icon(
                          liked ? Icons.star : Icons.star_outline,
                          color: liked ? orange : muted,
                        ),
                        onPressed: () => store.change((j) {
                          if (liked) {
                            j.favorites.remove(e.id);
                          } else {
                            j.favorites.add(e.id);
                          }
                        }),
                      ),
                      trailing: IconButton(
                        tooltip: 'Описание',
                        onPressed: () => details(e),
                        icon: const Icon(Icons.info_outline),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  });
}

class Programs extends StatelessWidget {
  const Programs({super.key});
  @override
  Widget build(BuildContext context) => live(() {
    final active = diary.active(today()), future = diary.active(today() + 1);
    Widget card(Plan plan) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: box(
        item(
          plan.name,
          () => push(context, PlanEditor(plan)),
          sub: [
            if (diary.plans.contains(plan)) '№${diary.plans.indexOf(plan) + 1}',
            ...(plan.days.keys.toList()..sort()).map((i) => week[i - 1]),
          ].join('   '),
          tail: plan == active
              ? const Icon(Icons.check_circle, color: green)
              : const Icon(Icons.chevron_right),
        ),
        padding: 5,
      ),
    );
    return page('Программы', [
      action(
        'Своя программа',
        () => push(context, const PlanEditor(null)),
        icon: Icons.add,
      ),
      if (active != future) ...[
        gap(),
        label(
          'С завтрашнего дня · ${future?.name ?? "Свободный режим"}',
          color: orange,
        ),
      ],
      if (active != null || future != null)
        item('Отключить план с завтрашнего дня', () async {
          if (await confirm(
            context,
            'История и сегодняшний план сохранятся. Отключить будущие занятия?',
          )) {
            await store.change((j) => j.activate(null, today()));
          }
        }),
      if (diary.plans.isNotEmpty) ...[
        section('Мои версии'),
        ...diary.plans.reversed.map(card),
      ],
      section('Готовые программы'),
      label(
        'Откройте шаблон, чтобы изменить дни и цели под себя. Дни без упражнений — отдых.',
      ),
      gap(),
      ...templates.map(card),
    ]);
  });
}

class PlanEditor extends StatefulWidget {
  final Plan? original;
  const PlanEditor(this.original, {super.key});
  @override
  State<PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<PlanEditor> {
  late final plan = widget.original?.version() ?? Plan('', {});
  late final name = TextEditingController(text: plan.name);
  int selected = 1;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> target(Move m, bool add) async {
    final count = TextEditingController(text: '${m.target}'),
        goal = TextEditingController(text: '${m.goal}');
    String? error;
    await sheet<void>(
      context,
      m.ex.name,
      (c, update) => [
        field(count, 'Рабочие подходы', number: true),
        gap(),
        field(goal, m.ex.kind.timed ? 'Секунды' : 'Повторения', number: true),
        if (error != null) label(error!, color: red),
        gap(),
        action('Готово', () {
          final n = int.tryParse(count.text) ?? 0,
              v = int.tryParse(goal.text) ?? 0;
          if (n < 1 || n > 100 || v < 1 || v > 86400) {
            error = 'Введите 1–100 подходов и положительную цель до 86 400';
            update();
            return;
          }
          setState(() {
            m.target = n;
            m.goal = v;
            if (add) (plan.days[selected] ??= []).add(m);
          });
          close(c);
        }),
      ],
    );
  }

  Future<void> save(bool activate) async {
    plan.name = name.text.trim();
    plan.days.removeWhere((_, list) => list.isEmpty);
    if (plan.name.isEmpty || plan.days.isEmpty) {
      hint('Укажите название и добавьте упражнения');
      return;
    }
    final day = today();
    if (activate &&
        diary.transfers.keys.any((d) => d > day) &&
        !await confirm(
          context,
          'Новый план заменит будущие переносы. Продолжить?',
        )) {
      return;
    }
    final ok = await store.change((j) {
      if (activate) {
        j.activate(plan, day);
      } else {
        j.plans.add(plan);
      }
    });
    if (ok && mounted) {
      close(context);
      hint(
        activate
            ? (diary.active(day) == plan
                  ? 'Программа активна'
                  : 'Новая программа начнётся завтра')
            : 'Версия сохранена',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = plan.days[selected] ?? [];
    return page('Расписание', [
      field(name, 'Название программы'),
      gap(),
      label('Выберите день недели. Точка отмечает тренировочный день.'),
      gap(),
      Row(
        children: [
          for (var d = 1; d <= 7; d++)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => selected = d),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: d == selected ? orange : panel,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Column(
                    children: [
                      label(
                        week[d - 1],
                        color: d == selected ? Colors.black : Colors.white,
                      ),
                      Text(
                        (plan.days[d]?.isNotEmpty ?? false) ? '•' : ' ',
                        style: TextStyle(
                          height: .8,
                          color: d == selected ? Colors.black : green,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      gap(),
      if (current.isEmpty)
        label('Отдых. Добавьте упражнение, чтобы запланировать занятие.'),
      for (final (i, m) in current.indexed)
        item(
          m.ex.name,
          () => target(m, false),
          sub: '${m.target} × ${m.goal}${m.ex.kind.timed ? " с" : ""}',
          tail: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (i > 0)
                IconButton(
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: () => setState(
                    () => current.insert(i - 1, current.removeAt(i)),
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => current.removeAt(i)),
              ),
            ],
          ),
        ),
      gap(),
      action(
        'Добавить упражнение',
        () async {
          final e = await chooseExercise(context);
          if (e != null && mounted) {
            target(Move(e, target: 3, goal: e.kind.timed ? 30 : 8), true);
          }
        },
        icon: Icons.add,
        primary: false,
      ),
      for (final MapEntry(key: d, value: list) in plan.days.entries)
        if (d != selected && list.isNotEmpty)
          item(
            week[d - 1],
            () => setState(() => selected = d),
            sub: list.map((m) => m.ex.name).join(' · '),
          ),
      gap(20),
      action('Сохранить без активации', () => save(false), primary: false),
    ], bottom: action('Сохранить и выбрать', () => save(true)));
  }
}
