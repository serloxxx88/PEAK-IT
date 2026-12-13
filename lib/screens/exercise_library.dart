import '../ui.dart';
import 'statistics_screen.dart';

List<Exercise> get allExercises => [...catalog, ...diary.custom];
Future<Exercise?> chooseExercise(BuildContext c, {bool grouped = false}) =>
    push<Exercise>(c, Library(pick: true, grouped: grouped));

class Library extends StatefulWidget {
  final bool pick, grouped;
  final Future<bool> Function(Exercise)? configure;
  const Library({
    super.key,
    this.pick = false,
    this.grouped = false,
    this.configure,
  });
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

  Future<void> select(Exercise e) async {
    if (!widget.pick) {
      details(e);
    } else if (widget.configure == null) {
      close(context, e);
    } else if (await widget.configure!(e) && mounted) {
      close(context);
    }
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
    if (result != null && mounted && widget.pick) await select(result);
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
            select(e);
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

  Widget exerciseTile(Exercise e) {
    final liked = diary.favorites.contains(e.id);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      horizontalTitleGap: 6,
      title: Text(e.name),
      subtitle: label('${e.muscle} · ${e.gear}', size: 12),
      onTap: () => select(e),
      leading: IconButton(
        tooltip: 'Избранное',
        icon: Icon(
          liked ? Icons.star_rounded : Icons.star_outline_rounded,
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
        icon: const Icon(Icons.info_outline_rounded, color: muted, size: 21),
      ),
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
    final groups = <String, List<Exercise>>{};
    final grouped =
        widget.grouped && query.isEmpty && muscle.isEmpty && !favorite;
    if (grouped) {
      for (final e in results) {
        (groups[e.muscle] ??= []).add(e);
      }
    }
    final filtered = muscle.isNotEmpty || gear.isNotEmpty;
    return PeakScaffold(
      appBar: AppBar(
        title: Text(
          widget.grouped
              ? 'Упражнения'
              : widget.pick
              ? 'Выбрать упражнение'
              : 'Упражнения',
        ),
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
              gap(8),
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
                    isSelected: favorite,
                    onPressed: () => setState(() => favorite = !favorite),
                    icon: Icon(
                      favorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: favorite ? orange : muted,
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: filtered ? orange : Colors.white,
                      ),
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
                      label: Text(
                        !filtered
                            ? 'Фильтры · ${results.length}'
                            : '${muscle.isEmpty ? gear : muscle} · ${results.length}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
              gap(4),
              if (results.isEmpty)
                Flexible(
                  child: SingleChildScrollView(
                    child: label(
                      'Ничего не найдено. Измените фильтры или добавьте упражнение.',
                    ),
                  ),
                )
              else
                Expanded(
                  child: GlassPanel(
                    child: grouped
                        ? ListView(
                            key: const PageStorageKey('exercise-groups'),
                            children: [
                              for (final (i, group)
                                  in groups.entries.indexed) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    indent: 64,
                                    endIndent: 16,
                                  ),
                                ExpansionTile(
                                  key: PageStorageKey(group.key),
                                  tilePadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  shape: const Border(),
                                  collapsedShape: const Border(),
                                  iconColor: orange,
                                  collapsedIconColor: muted,
                                  title: Text(group.key),
                                  leading: SizedBox(
                                    width: 32,
                                    child: label(
                                      '${group.value.length}',
                                      size: 13,
                                      align: TextAlign.center,
                                    ),
                                  ),
                                  children: group.value
                                      .map(exerciseTile)
                                      .toList(),
                                ),
                              ],
                            ],
                          )
                        : ListView.separated(
                            itemCount: results.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              indent: 58,
                              endIndent: 16,
                            ),
                            itemBuilder: (c, i) => exerciseTile(results[i]),
                          ),
                  ),
                ),
              gap(12),
            ],
          ),
        ),
      ),
    );
  });
}
