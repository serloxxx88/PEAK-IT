import '../ui.dart';
import '../widgets/exercise_photo.dart';
import '../widgets/glass_segments.dart';
import '../widgets/muscle_badge.dart';
import 'statistics_screen.dart';
import 'workout_options.dart';

List<Exercise> get allExercises => [...catalog, ...diary.custom];
Future<Exercise?> chooseExercise(BuildContext c) =>
    push<Exercise>(c, const Library(pick: true));

String _spaces(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');
String _groupKey(String s) => _spaces(s).toLowerCase();
String _term(String s) => _groupKey(s).replaceAll('ё', 'е');
Map<String, String> _groups(Iterable<Exercise> list) {
  final names = <String, String>{};
  for (final e in list) {
    names.putIfAbsent(_groupKey(e.muscle), () => _spaces(e.muscle));
  }
  return names;
}

class Library extends StatefulWidget {
  final bool pick, archive;
  final Future<bool> Function(Exercise)? configure;
  const Library({
    super.key,
    this.pick = false,
    this.archive = false,
    this.configure,
  });
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  String query = '', muscle = '', gear = '';
  bool favorite = false;
  bool get archive => widget.archive;
  void openArchive() => push(context, const Library(archive: true));
  void clearFilters() => setState(() {
    search.clear();
    query = muscle = gear = '';
  });
  Future<bool> toggleArchive(Exercise e) async {
    final ok = await store.change((j) {
      if (archive) {
        j.archived.remove(e.id);
      } else {
        j.archived.add(e.id);
      }
    });
    if (ok && mounted && !archive) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Упражнение в архиве'),
            action: SnackBarAction(
              label: 'Отменить',
              onPressed: () => store.change((j) => j.archived.remove(e.id)),
            ),
          ),
        );
    }
    return ok;
  }

  final expanded = <String>{};
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> select(Exercise e) async {
    if (!widget.pick || archive) {
      await push(
        context,
        WorkoutExerciseDetails(
          e,
          edit: diary.custom.contains(e) ? () => edit(e) : null,
          onArchive: diary.custom.contains(e) ? () => toggleArchive(e) : null,
        ),
      );
    } else if (widget.configure == null) {
      close(context, e);
    } else if (await widget.configure!(e) && mounted) {
      close(context);
    }
  }

  Future<void> edit([Exercise? old, String? initial]) async {
    final groups = _groups(allExercises);
    final name = TextEditingController(text: old?.name ?? initial),
        group = TextEditingController(text: old?.muscle),
        equipment = TextEditingController(text: old?.gear),
        note = TextEditingController(text: old?.info);
    var kind = old?.kind ?? Format.weight;
    String? error;
    final id = old?.id ?? uid();
    final focus = FocusNode();
    final result = await sheet<Exercise>(
      context,
      old == null ? 'Новое упражнение' : 'Изменить упражнение',
      (c, update) => [
        TextField(
          controller: name,
          focusNode: focus,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Название',
            errorText: error,
            errorMaxLines: 2,
          ),
          onChanged: (s) {
            if (error != null && s.trim().isNotEmpty) {
              error = null;
              update();
            }
          },
        ),
        gap(),
        label('Необязательно'),
        gap(Space.small),
        field(group, 'Группа мышц', onChange: (_) => update()),
        if (group.text.trim().isNotEmpty)
          Wrap(
            children: [
              for (final g
                  in groups.values
                      .where(
                        (g) =>
                            _groupKey(g).contains(_groupKey(group.text)) &&
                            g != group.text,
                      )
                      .take(4))
                TextButton(
                  onPressed: () {
                    group.text = g;
                    update();
                  },
                  child: Text(g),
                ),
            ],
          ),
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

        gap(),
        action('Сохранить', () async {
          if (name.text.trim().isEmpty) {
            error = 'Введите название';
            focus.requestFocus();
            update();
            return;
          }
          final e = Exercise(
            id,
            name.text.trim(),
            group.text.trim().isEmpty
                ? 'Другое'
                : groups[_groupKey(group.text)] ?? _spaces(group.text),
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
    if (result != null && mounted && widget.pick && !archive) {
      await select(result);
    }
  }

  void details(Exercise e) {
    final mine = diary.custom.contains(e);
    sheet<void>(
      context,
      e.name,
      (c, update) => [
        ExercisePictures(e),
        exerciseTraits(e),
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
        if (widget.pick && !archive)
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
          item(
            archive ? 'Вернуть в каталог' : 'В архив',
            () async {
              if (await toggleArchive(e) && c.mounted) close(c);
            },
            sub: archive ? null : 'В готовых планах останется',
          ),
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
                backgroundColor: AppColors.card,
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
    final large = MediaQuery.textScalerOf(context).scale(16) >= 27;
    final compact = MediaQuery.sizeOf(context).height < 820;
    final caption = Text(
      name,
      style: TextStyle(
        fontSize: compact ? 14.5 : 15,
        fontWeight: FontWeight.w500,
        height: 1.23,
      ),
    );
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
          padding: EdgeInsets.symmetric(
            horizontal: 11,
            vertical: compact ? 5 : 9.5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  MuscleBadge(name),
                  gap(12),
                  if (large) const Spacer() else Expanded(child: caption),
                  gap(6),
                  label('$count', size: 14, color: open ? orange : muted),
                  gap(8),
                  AnimatedRotation(
                    turns: open ? .5 : 0,
                    duration: duration,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 20,
                      color: open ? orange : muted,
                    ),
                  ),
                ],
              ),
              if (large) ...[gap(4), caption],
            ],
          ),
        ),
      ),
    );
  }

  Widget rows(List<Exercise> results, bool grouped, Map<String, String> names) {
    final groups = <String, List<Exercise>>{};
    if (grouped) {
      for (final e in results) {
        (groups[names[_groupKey(e.muscle)]!] ??= []).add(e);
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
                indent: name == null ? 74 : 67,
                endIndent: 16,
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
    final names = _groups(list);
    final terms = query.split(RegExp(r'\s+'));
    final results = list.where((e) {
      if (diary.archived.contains(e.id) != archive ||
          (favorite && !diary.favorites.contains(e.id)) ||
          (muscle.isNotEmpty && _groupKey(e.muscle) != muscle) ||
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
    final noStars =
        favorite &&
        !list.any(
          (e) =>
              diary.favorites.contains(e.id) && !diary.archived.contains(e.id),
        );
    final noArchive = archive && diary.archived.isEmpty;
    final exact = list.where((e) => _term(e.name) == query);
    final archivedMatch = exact.any((e) => diary.archived.contains(e.id));
    final large = MediaQuery.textScalerOf(context).scale(14) > 16;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compact = MediaQuery.sizeOf(context).width < 350;
    final filterStyle = TextButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 48),
      textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(
        fontSize: compact ? 13 : 14,
        letterSpacing: 0,
        fontWeight: FontWeight.w500,
      ),
    );
    Widget filterBar(List<Widget> buttons) => large
        ? SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: Space.small,
              runSpacing: Space.small,
              children: buttons,
            ),
          )
        : Row(children: [for (final b in buttons) Expanded(child: b)]);

    return PeakScaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(archive ? 'Архив упражнений' : 'Каталог упражнений'),
        ),
        actions: [
          if (!archive)
            toolbarButton('Новое упражнение', Icons.add, () => edit()),
          if (widget.pick && !archive)
            PopupMenuButton<String>(
              tooltip: 'Действия каталога',
              onSelected: (_) => openArchive(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'archive',
                  child: Text('Архив упражнений'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.page),
          child: Column(
            children: [
              gap(keyboard ? Space.inset : Space.top),
              TextField(
                controller: search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Очистить поиск',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            search.clear();
                            query = '';
                          }),
                        ),

                  hintText: 'Название или группа мышц',
                  hintMaxLines: 2,
                  hintStyle: const TextStyle(color: muted, fontSize: 16),
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onChanged: (s) => setState(() => query = _term(s)),
              ),
              gap(keyboard ? 4 : 10),
              if (!keyboard || !large)
                filterBar([
                  if (!archive)
                    Tooltip(
                      message: 'Избранное',
                      child: TextButton.icon(
                        style: filterStyle.copyWith(
                          foregroundColor: WidgetStatePropertyAll(
                            favorite ? orange : AppColors.text,
                          ),
                        ),
                        onPressed: () => setState(() => favorite = !favorite),
                        icon: Icon(
                          favorite
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 21,
                        ),
                        label: const Text('Избранное'),
                      ),
                    ),
                  TextButton.icon(
                    icon: const Icon(Icons.tune_rounded, size: 20),
                    style: filterStyle.copyWith(
                      foregroundColor: WidgetStatePropertyAll(
                        filtered ? orange : Colors.white,
                      ),
                    ),
                    onPressed: () => sheet<void>(
                      context,
                      'Фильтры',
                      (c, update) => [
                        label('Мышцы'),
                        gap(Space.small),
                        choices({'': 'Все', ...names}, muscle, (s) {
                          setState(() => muscle = s);
                          update();
                        }),
                        gap(),
                        label('Оборудование'),
                        gap(Space.small),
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
                    label: Text(filtered ? 'Фильтры ✓' : 'Фильтры'),
                  ),
                  if (!widget.pick)
                    TextButton.icon(
                      style: filterStyle.copyWith(
                        foregroundColor: const WidgetStatePropertyAll(
                          AppColors.text,
                        ),
                      ),
                      onPressed: archive ? () => close(context) : openArchive,
                      icon: Icon(
                        archive ? Icons.arrow_back : Icons.inventory_2_outlined,
                        size: 20,
                      ),
                      label: Text(archive ? 'Вернуться в каталог' : 'Архив'),
                    ),
                ]),
              if (!keyboard)
                heading(
                  grouped ? 'Группы мышц' : 'Результаты',
                  '${results.length} ${plural(results.length, 'упражнение', 'упражнения', 'упражнений')}',
                  bottom: Space.field,
                ),
              if (results.isEmpty)
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.inset,
                    ),
                    child: Column(
                      children: [
                        label(
                          archive
                              ? (noArchive
                                    ? 'Архив пуст'
                                    : 'В архиве нет совпадений')
                              : favorite
                              ? (noStars
                                    ? 'Нажмите звезду в карточке упражнения'
                                    : 'В избранном нет совпадений')
                              : 'Ничего не найдено',
                        ),
                        if (noStars)
                          TextButton(
                            onPressed: () => setState(() => favorite = false),
                            child: const Text('Открыть каталог'),
                          )
                        else if (!noArchive) ...[
                          if (filtered || archive || favorite)
                            TextButton(
                              onPressed: clearFilters,
                              child: const Text('Сбросить фильтры'),
                            ),
                          if (!archive && !favorite && query.isNotEmpty)
                            if (archivedMatch)
                              TextButton(
                                onPressed: openArchive,
                                child: const Text('Открыть архив'),
                              )
                            else if (exact.isEmpty)
                              TextButton(
                                onPressed: () => edit(null, search.text.trim()),
                                child: Text('Создать «${search.text.trim()}»'),
                              ),
                        ],
                      ],
                    ),
                  ),
                )
              else
                Expanded(
                  child: box(
                    rows(results, grouped, names),
                    padding: 0,
                    colors: AppColors.calendarGradient,
                  ),
                ),
              gap(keyboard ? Space.small : Space.page),
            ],
          ),
        ),
      ),
    );
  });
}
