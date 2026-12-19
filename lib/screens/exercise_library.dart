import '../ui.dart';
import '../widgets/exercise_photo.dart';
import '../widgets/muscle_badge.dart';
import 'statistics_screen.dart';

List<Exercise> get allExercises => [...catalog, ...diary.custom];
Future<Exercise?> chooseExercise(BuildContext c) =>
    push<Exercise>(c, const Library(pick: true));

class Library extends StatefulWidget {
  final bool pick;
  final Future<bool> Function(Exercise)? configure;
  const Library({super.key, this.pick = false, this.configure});
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  String query = '', muscle = '', gear = '';
  bool favorite = false, archive = false;
  final expanded = <String>{};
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
      (c, update) => [
        ExercisePictures(e),
        label('${e.muscle} · ${e.gear} · ${e.kind.title}'),
        gap(),
        if (e.info.isNotEmpty) Text(e.info),
        item(
          diary.favorites.contains(e.id)
              ? 'Убрать из избранного'
              : 'Добавить в избранное',
          () async {
            await toggleFavorite(e);
            if (c.mounted) update();
          },
          icon: diary.favorites.contains(e.id)
              ? Icons.star_rounded
              : Icons.star_outline_rounded,
          iconColor: orange,
        ),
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

  Future<void> toggleFavorite(Exercise e) async {
    await store.change((j) {
      if (!j.favorites.remove(e.id)) j.favorites.add(e.id);
    });
  }

  Widget exerciseTile(Exercise e) {
    final liked = diary.favorites.contains(e.id);
    return ListTile(
      key: ValueKey('exercise-${e.id}'),
      contentPadding: const EdgeInsets.fromLTRB(12, 4, 2, 4),
      horizontalTitleGap: 12,
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          ExercisePhoto(e),
          if (liked)
            const Positioned(
              bottom: -2,
              right: -2,
              child: CircleAvatar(
                radius: 10,
                backgroundColor: panel,
                child: Icon(
                  Icons.star_rounded,
                  color: orange,
                  size: 17,
                  semanticLabel: 'В избранном',
                ),
              ),
            ),
        ],
      ),
      title: Text(
        e.name,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          height: 1.24,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: label('${e.gear} · ${e.kind.title}', size: 12),
      ),
      onTap: () => select(e),
      onLongPress: () => toggleFavorite(e),
      trailing: IconButton(
        tooltip: 'Описание',
        onPressed: () => details(e),
        icon: const Icon(Icons.info_outline_rounded, color: muted, size: 21),
      ),
    );
  }

  Widget groupTile(BuildContext context, String name, int count) {
    final open = expanded.contains(name);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Semantics(
      expanded: open,
      child: InkWell(
        onTap: () {
          setState(() {
            if (open) {
              expanded.remove(name);
            } else {
              expanded.add(name);
            }
          });
          if (!open) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                Scrollable.ensureVisible(
                  context,
                  duration: duration,
                  curve: Curves.easeOutCubic,
                );
              }
            });
          }
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
          child: Row(
            children: [
              AnimatedRotation(
                turns: open ? .5 : 0,
                duration: duration,
                child: Icon(
                  Icons.expand_more_rounded,
                  size: 23,
                  color: open ? orange : muted,
                ),
              ),
              gap(9),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    height: 1.23,
                  ),
                ),
              ),
              gap(6),
              label('$count', size: 14, color: open ? orange : muted),
              gap(10),
              MuscleBadge(name),
            ],
          ),
        ),
      ),
    );
  }

  Widget rows(List<Exercise> results, bool grouped) {
    final groups = <String, List<Exercise>>{};
    if (grouped) {
      for (final e in results) {
        (groups[e.muscle] ??= []).add(e);
      }
    }
    // Flatten only expanded sections so long groups decode images on demand.
    final entries = <({String? header, Exercise? exercise})>[
      if (!grouped)
        for (final e in results) (header: null, exercise: e)
      else
        for (final group in groups.entries) ...[
          (header: group.key, exercise: null),
          if (expanded.contains(group.key))
            for (final e in group.value) (header: null, exercise: e),
        ],
    ];
    return ListView.builder(
      key: ValueKey(
        grouped
            ? 'exercise-groups'
            : 'result-$query-$muscle-$gear-$favorite-$archive',
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final row = entries[i];
        final name = row.header;
        return Column(
          key: ValueKey(
            name == null ? 'row-${row.exercise!.id}' : 'group-$name',
          ),
          children: [
            if (i > 0)
              Divider(
                height: 1,
                indent: name == null ? 74 : 42,
                endIndent: 12,
                color: line,
              ),
            if (name != null)
              // The list builder's context belongs to the sliver. Scroll
              // the tapped header itself into view, not the whole list.
              Builder(
                builder: (rowContext) =>
                    groupTile(rowContext, name, groups[name]!.length),
              )
            else
              exerciseTile(row.exercise!),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => live(() {
    final list = [
      ...allExercises,
      if (favorite)
        ...legacyExercises.where((e) => diary.favorites.contains(e.id)),
    ];
    final terms = query.split(RegExp(r'\s+'));
    final results = list.where((e) {
      if (diary.archived.contains(e.id) != archive ||
          (favorite && !diary.favorites.contains(e.id)) ||
          (muscle.isNotEmpty && e.muscle != muscle) ||
          (gear.isNotEmpty && e.gear != gear)) {
        return false;
      }
      if (query.isEmpty) return true;
      final text = '${e.name} ${e.muscle} ${e.gear} ${e.searchAliases}'
          .toLowerCase()
          .replaceAll('ё', 'е');
      return terms.every(text.contains);
    }).toList();
    final grouped = query.isEmpty && muscle.isEmpty && !favorite && !archive;

    final filtered = muscle.isNotEmpty || gear.isNotEmpty;
    return PeakScaffold(
      appBar: AppBar(
        title: const Text('Упражнения'),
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
                Expanded(child: GlassPanel(child: rows(results, grouped))),
              gap(12),
            ],
          ),
        ),
      ),
    );
  });
}
