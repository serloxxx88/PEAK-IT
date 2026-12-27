import '../domain/elo_scale.dart' show eloExercises;
import '../ui.dart';
import '../widgets/glass_segments.dart';
import '../widgets/exercise_photo.dart';
import 'exercise_library.dart';

export 'exercise_library.dart';

part 'plan_forms.dart';
part 'plan_schedule.dart';

class Programs extends StatelessWidget {
  const Programs({super.key});

  Future<void> create(BuildContext context) async {
    final plans = [...diary.visiblePlans, ...diary.planDrafts];
    final names = plans.map((p) => p.name).toSet();
    var n = plans.length + 1;
    while (names.contains('Программа №$n')) {
      n++;
    }
    final plan = Plan('Программа №$n', {});
    final saved = await push<int>(context, _DetailsForm(plan, create: true));
    if (saved != null && context.mounted) {
      await push(context, PlanEditor(plan, draft: true));
    }
  }

  Future<void> discard(BuildContext c, Plan p, {required bool draft}) async {
    final scheduled = diary.active(today() + 1)?.id == p.id;
    if (await confirm(
      c,
      draft
          ? 'Удалить черновик «${p.name}» вместе с тренировочными днями?'
          : 'Удалить программу «${p.name}»? История и план на сегодня сохранятся.'
                '${scheduled ? " С завтрашнего дня программа отключится." : ""}',
      yes: 'Удалить',
    )) {
      await store.change((j) {
        if (draft) {
          j.planDrafts.removeWhere((d) => d.id == p.id);
        } else {
          j.deletePlan(p.id, today());
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => live(() {
    final now = today(), active = diary.active(now);
    final changes = diary.schedule.keys.where((d) => d > now).toList()..sort();
    final plans = diary.visiblePlans;
    Widget card(Plan plan, {bool draft = false}) {
      final count = plan.days.length;
      final deletion = draft ? 'Удалить черновик' : 'Удалить программу';
      void open() => push(context, PlanEditor(plan, draft: draft));
      return box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (plan.info.marker != Marker.none) ...[
                  Icon(
                    Icons.circle,
                    color: markerColor(plan.info.marker),
                    size: 12,
                  ),
                  gap(6),
                ],
                Expanded(child: metric(plan.name, size: 20)),
                PopupMenuButton<String>(
                  tooltip: 'Действия · ${plan.name}',
                  icon: const Icon(Icons.more_horiz),
                  onSelected: (v) => v == 'open'
                      ? open()
                      : discard(context, plan, draft: draft),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'open', child: Text('Изменить')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(deletion, style: const TextStyle(color: red)),
                    ),
                  ],
                ),
              ],
            ),
            label(
              [
                if (draft)
                  'Черновик'
                else if (plan == active)
                  'Активна'
                else
                  'Версия №${plans.indexOf(plan) + 1}',
                ?plan.goal?.title,
                '$count ${plural(count, 'день', 'дня', 'дней')}',
              ].join(' · '),
              color: plan == active ? green : muted,
            ),
            if (count > 0) ...[
              gap(9),
              label(
                (plan.days.keys.toList()..sort())
                    .map(plan.dayName)
                    .join('  ·  '),
              ),
            ],
            if (diary.hasSchedule(plan)) label(scheduleLabel(plan)),
          ],
        ),
        tap: open,
        padding: 14,
      );
    }

    return page(
      'Программы',
      [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: title('Мои программы'),
        ),
        gap(20),
        for (final (i, p) in diary.planDrafts.reversed.indexed) ...[
          if (i > 0) gap(Space.field),
          card(p, draft: true),
        ],
        for (final (i, p) in plans.reversed.indexed) ...[
          if (i > 0 || diary.planDrafts.isNotEmpty) gap(Space.field),
          card(p),
        ],
        if (plans.isEmpty && diary.planDrafts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.inset),
            child: label('Создайте свою программу или выберите готовую.'),
          ),
        for (final from in changes) ...[
          gap(),
          label(
            '${from == now + 1 ? "С завтрашнего дня" : "С ${stamp(from)}"} · ${diary.active(from)?.name ?? "Свободный режим"}',
            color: orange,
          ),
        ],
        if (diary.active(now + 1) != null ||
            changes.any((d) => diary.active(d) != null))
          item('Отключить план с завтрашнего дня', () async {
            if (await confirm(
              context,
              'История и сегодняшний план сохранятся. Отключить будущие занятия?',
            )) {
              await store.change((j) => j.activate(null, today()));
            }
          }),
        section('Готовые программы', top: Space.section, bottom: Space.field),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.inset),
          child: label(
            'Выберите шаблон и настройте упражнения, цели и расписание.',
            size: 15,
          ),
        ),
        gap(Space.section),
        groupRows(
          [
            for (final p in templates)
              actionRow(
                p.name,
                () => push(context, PlanEditor(p)),
                height: 80,
                horizontalPadding: 14,
                sub:
                    '${p.days.length} ${plural(p.days.length, 'день', 'дня', 'дней')}',
                leading: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.panel,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < p.days.length.clamp(3, 7); i++)
                        Container(
                          width: p.days.length <= 4 ? 6 : 4,
                          height: 20,
                          margin: EdgeInsets.symmetric(
                            horizontal: p.days.length <= 4 ? 2 : 1,
                          ),
                          decoration: BoxDecoration(
                            color: i < p.days.length ? orange : Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
          indent: 14 + 46 + Space.page,
          colors: AppColors.calendarGradient,
        ),
      ],
      topPadding: Space.top,
      bottom: action(
        'Создать программу',
        () => create(context),
        icon: Icons.add,
        fontSize: 17,
        accent: true,
      ),
    );
  });
}

/// Resolve by id after each transaction, including rollbacks that replace the journal.
class _Draft {
  _Draft(this.seed);
  final Plan seed;
  Plan get current =>
      diary.planDrafts.where((p) => p.id == seed.id).firstOrNull ?? seed;

  Future<bool> update(void Function(Plan) change) {
    final copy = current.copy();
    change(copy);
    return store.change((j) => j.savePlanDraft(copy));
  }

  Widget comment(BuildContext context, {int? day}) {
    final info = day == null ? current.info : current.dayInfo[day];
    final text = info?.comment ?? '';
    return box(
      item(
        'Комментарий',
        () async {
          final edit = TextEditingController(text: text);
          await sheet<void>(
            context,
            'Комментарий',
            (c, _) => [
              field(edit, 'Комментарий', lines: 3),
              gap(),
              action('Сохранить', () async {
                final ok = await update((p) {
                  final target = day == null
                      ? p.info
                      : p.dayInfo.putIfAbsent(
                          day,
                          () => PlanInfo(p.dayName(day)),
                        );
                  target.comment = edit.text.trim();
                });
                if (ok && c.mounted) close(c);
              }),
            ],
          );
        },
        sub: text.isEmpty ? null : text,
        color: text.isEmpty ? muted : AppColors.text,
        tail: const Icon(Icons.article_outlined, color: muted, size: 20),
      ),
      padding: 0,
    );
  }
}

Widget _addButton(String tooltip, VoidCallback tap) => FloatingActionButton(
  tooltip: tooltip,
  onPressed: tap,
  shape: const CircleBorder(),
  elevation: 0,
  backgroundColor: orange,
  foregroundColor: Colors.black,
  child: const Icon(Icons.add, size: 30),
);

Widget _empty(String text, VoidCallback tap) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 28),
  child: Column(
    children: [
      const Icon(Icons.lightbulb_outline, size: 32, color: muted),
      gap(),
      label(text, align: TextAlign.center),
      TextButton(onPressed: tap, child: const Text('Добавить')),
    ],
  ),
);

// Templates and older programs can lack day labels. Keep their displayed
// names stable when inserting or removing a day between existing entries.
void _keepDayNames(Plan plan) {
  for (final day in plan.days.keys) {
    plan.dayInfo.putIfAbsent(day, () => PlanInfo(plan.dayName(day)));
  }
}

class PlanEditor extends StatefulWidget {
  final Plan original;
  final bool draft;
  const PlanEditor(this.original, {this.draft = false, super.key});
  @override
  State<PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<PlanEditor> {
  late final draft = _Draft(
    widget.draft ? widget.original : widget.original.version(),
  );
  late final name = TextEditingController(text: draft.current.name);
  bool saving = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Plan? edited() {
    final title = name.text.trim();
    if (title.isEmpty) {
      hint('Введите название программы');
      return null;
    }
    return draft.current.copy()..name = title;
  }

  Future<void> details() async {
    final p = draft.current.copy()..name = name.text.trim();
    final saved = await push<int>(context, _DetailsForm(p, create: false));
    if (mounted && saved != null) name.text = draft.current.name;
  }

  Future<void> openDay([int? day]) async {
    final p = edited();
    if (p == null) return;
    if (day == null) {
      _keepDayNames(p);
      final last = (p.days.keys.toList()..sort()).lastOrNull ?? 0;
      final free = Iterable.generate(
        7,
        (i) => (i + last) % 7 + 1,
      ).where((d) => !p.days.containsKey(d)).firstOrNull;
      if (free == null) {
        hint('В программе может быть до семи дней');
        return;
      }
      day = await push<int>(context, _DetailsForm(p, day: free, create: true));
    } else if (p.name != draft.current.name &&
        !await draft.update((v) => v.name = p.name)) {
      return;
    }
    if (day == null || !mounted) return;
    await push(context, _DayPage(draft, day));
  }

  Future<void> save(bool activate) async {
    if (saving) return;
    final plan = edited();
    if (plan == null) return;
    if (!plan.ready) {
      hint(
        plan.days.isEmpty
            ? 'Добавьте тренировочный день'
            : 'Добавьте упражнение в каждый день или удалите пустые дни',
      );
      return;
    }
    if (activate) {
      final original = widget.original;
      final saved =
          !widget.draft &&
          draft.current == draft.seed &&
          plan.name == original.name &&
          diary.visiblePlans.any((p) => p.id == original.id);
      final result = await push<Day>(
        context,
        _Activation(
          plan,
          savedId: saved ? original.id : null,
          prefill:
              original.cycle == null &&
                  (diary.hasSchedule(original) || templates.contains(original))
              ? original.days.keys.toSet()
              : const {},
        ),
      );
      if (mounted && result != null) {
        close(context);
        hint(
          result == today()
              ? 'Программа активна'
              : result == today() + 1
              ? 'Новая программа начнётся завтра'
              : 'Программа начнётся ${stamp(result)}',
        );
      }
      return;
    }
    setState(() => saving = true);
    final ok = await store.change(
      (j) => j.finishPlan(plan, today(), select: false),
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => saving = false);
      return;
    }
    close(context);
    hint('Версия сохранена');
  }

  Future<void> removeDay(int d) async {
    if (await confirm(
      context,
      'Удалить день и его упражнения из этой программы?',
      yes: 'Удалить',
    )) {
      await draft.update((p) {
        _keepDayNames(p);
        p.removeDay(d);
      });
    }
  }

  @override
  Widget build(BuildContext context) => live(() {
    final p = draft.current;
    final days = p.days.keys.toList()..sort();
    return page(
      'Редактор программы',
      [
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.draft)
                InkWell(onTap: details, child: metric(p.name, size: 22))
              else
                TextField(
                  controller: name,
                  maxLines: null,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 22,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Название программы',
                    maintainHintSize: false,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    enabledBorder: InputBorder.none,
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: orange),
                    ),
                  ),
                ),
              if (p.info.description.isNotEmpty) ...[
                gap(Space.inset),
                Text(p.info.description),
              ],
              if (p.goal != null) ...[
                gap(Space.inset),
                label(p.goal!.title, color: AppColors.text, size: 16),
              ],
              if (p.createdAt != null) ...[
                gap(Space.inset),
                label(
                  'Создана ${_date(p.createdAt!).toLowerCase()} в ${_time(p.createdAt!)}',
                  color: markerColor(p.info.marker),
                  size: 13,
                ),
              ],
            ],
          ),
        ),
        heading(
          'Тренировочные дни',
          '${days.length} ${plural(days.length, 'день', 'дня', 'дней')}',
          top: 30,
          bottom: days.isEmpty ? 0 : 18,
          size:
              MediaQuery.textScalerOf(context).scale(19) * 8 >
                  MediaQuery.sizeOf(context).width - 40
              ? 16
              : 19,
        ),
        if (days.isNotEmpty) ...[
          groupRows(
            [
              for (final (i, d) in days.indexed)
                LayoutBuilder(
                  builder: (context, bounds) {
                    final count = p.days[d]!.length;
                    final sub =
                        '$count ${plural(count, 'упражнение', 'упражнения', 'упражнений')}';
                    // Number and menu have separate 48 dp slots in actionRow.
                    final available =
                        bounds.maxWidth -
                        2 * 14 -
                        2 * Space.touch -
                        Space.page -
                        5;
                    return actionRow(
                      p.dayName(d),
                      () => openDay(d),
                      height: 81,
                      horizontalPadding: 14,
                      leading: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.panel,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: metric(
                          two(i + 1),
                          size: 18,
                          color:
                              (p.dayInfo[d]?.marker ?? Marker.none) ==
                                  Marker.none
                              ? orange
                              : markerColor(p.dayInfo[d]!.marker),
                        ),
                      ),
                      sub: sub,
                      stackSub:
                          textWidth(
                            context,
                            sub,
                            const TextStyle(fontSize: 14),
                          ) >
                          available,
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Действия · ${p.dayName(d)}',
                        icon: const Icon(Icons.more_horiz),
                        onSelected: (v) async {
                          if (v == 'delete') {
                            await removeDay(d);
                            return;
                          }
                          if (v == 'open') {
                            await openDay(d);
                            return;
                          }
                          final other = days[i + (v == 'up' ? -1 : 1)];
                          await draft.update((draft) {
                            _keepDayNames(draft);
                            final swap = draft.days[other]!,
                                info = draft.dayInfo[other]!;
                            draft.days[other] = draft.days[d]!;
                            draft.dayInfo[other] = draft.dayInfo[d]!;
                            draft.days[d] = swap;
                            draft.dayInfo[d] = info;
                          });
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'open',
                            child: Text('Изменить'),
                          ),
                          if (i > 0)
                            const PopupMenuItem(
                              value: 'up',
                              child: Text('Выше'),
                            ),
                          if (i + 1 < days.length)
                            const PopupMenuItem(
                              value: 'down',
                              child: Text('Ниже'),
                            ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text(
                              'Удалить день',
                              style: TextStyle(color: red),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
            indent: 14 + Space.touch + Space.page,
            colors: AppColors.calendarGradient,
          ),
        ],
        if (days.length < 7) ...[
          gap(12),
          Tooltip(
            message: 'Добавить день',
            child: action(
              'Добавить день',
              openDay,
              icon: Icons.add,
              primary: false,
              background: AppColors.panel,
              height: 52,
            ),
          ),
        ],
        gap(20),
        draft.comment(context),
        if (!p.ready) ...[
          gap(),
          label(
            days.isEmpty
                ? 'Для активации добавьте тренировочный день. Черновик сохранится в программах.'
                : 'Для активации добавьте упражнения в каждый день или удалите пустые дни.',
          ),
        ],
      ],
      topPadding: Space.top,
      actions: [
        toolbarButton('Параметры программы', Icons.edit_outlined, details),
      ],
      bottom: p.ready
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: saving ? null : () => save(false),
                  child: const Text(
                    'Сохранить без активации',
                    style: TextStyle(color: AppColors.text, fontSize: 16),
                  ),
                ),
                gap(14),
                action(
                  'Активировать',
                  saving ? null : () => save(true),
                  accent: true,
                  fontSize: 17,
                  icon: Icons.calendar_month_outlined,
                ),
              ],
            )
          : null,
    );
  });
}

class _DayPage extends StatelessWidget {
  const _DayPage(this.draft, this.day);
  final _Draft draft;
  final int day;
  Future<bool> configure(BuildContext context, Exercise e, {int? index}) async {
    final old = index == null ? null : draft.current.days[day]![index];
    final saved = await push<bool>(
      context,
      _ExerciseForm(
        e,
        (m) => draft.update((p) {
          final moves = p.days[day]!;
          if (index == null) {
            moves.add(m);
          } else {
            moves[index] = m;
          }
        }),
        initial: old,
      ),
    );
    return saved == true;
  }

  Future<void> add(BuildContext context) async {
    await push<void>(
      context,
      Library(pick: true, configure: (e) => configure(context, e)),
    );
  }

  Future<void> remove(BuildContext context, int index) async {
    final name = draft.current.days[day]![index].ex.name;
    if (await confirm(context, 'Убрать «$name» из дня?', yes: 'Убрать')) {
      await draft.update((p) => p.days[day]!.removeAt(index));
    }
  }

  @override
  Widget build(BuildContext context) => live(() {
    final p = draft.current;
    final moves = p.days[day];
    if (moves == null) return const SizedBox.shrink();
    final info = p.dayInfo[day] ?? PlanInfo(p.dayName(day));
    return page(
      'День',
      [
        box(
          item(
            info.name,
            () => push<int>(context, _DetailsForm(p, day: day, create: false)),
            icon: Icons.calendar_today_outlined,
            iconColor: markerColor(info.marker),
            sub: info.description.isEmpty ? null : info.description,
            tail: const Icon(Icons.edit_outlined, color: muted, size: 20),
          ),
          padding: 5,
        ),
        section('Упражнения'),
        if (moves.isEmpty)
          _empty('Нажмите «+», чтобы выбрать упражнение.', () => add(context))
        else
          contentPanel(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: moves.length,
              onReorderItem: (from, to) => draft.update((p) {
                final list = p.days[day]!;
                list.insert(to, list.removeAt(from));
              }),
              itemBuilder: (c, i) {
                final m = moves[i];
                return ListTile(
                  key: ObjectKey(m),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  horizontalTitleGap: 6,
                  title: Text(m.ex.name),
                  subtitle: m.prescription.isEmpty
                      ? null
                      : label(
                          m.prescription,
                          color: markerColor(m.settings.marker),
                        ),
                  onTap: () => configure(context, m.ex, index: i),
                  leading: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: SizedBox.square(
                          dimension: Space.touch,
                          child: Icon(
                            Icons.drag_indicator,
                            color: markerColor(m.settings.marker),
                          ),
                        ),
                      ),
                      ExercisePhoto(m.ex, size: 38),
                    ],
                  ),
                  trailing: IconButton(
                    tooltip: 'Убрать упражнение',
                    onPressed: () => remove(context, i),
                    icon: const Icon(Icons.close, color: muted),
                  ),
                );
              },
            ),
          ),
        if (moves.isNotEmpty)
          TextButton.icon(
            onPressed: () => add(context),
            icon: const Icon(Icons.add),
            label: const Text('Добавить упражнение'),
          ),
        gap(),
        draft.comment(context, day: day),
      ],
      actions: [
        IconButton(
          tooltip: 'К программе',
          onPressed: () => close(context),
          icon: const Icon(Icons.check),
        ),
      ],
      floating: _addButton('Добавить упражнение', () => add(context)),
    );
  });
}
