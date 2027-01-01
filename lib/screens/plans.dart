import 'dart:convert' show jsonEncode;
import '../domain/elo_scale.dart' show eloExercises;
import '../ui.dart';
import '../widgets/glass_segments.dart';
import '../widgets/exercise_photo.dart';
import 'exercise_library.dart';

export 'exercise_library.dart';

part 'plan_forms.dart';
part 'plan_schedule.dart';

Widget programInfoButton(BuildContext context, Plan plan, [int? day]) =>
    IconButton(
      tooltip: day == null ? 'Состав программы' : 'Состав дня',
      icon: const Icon(Icons.info_outline, color: muted, size: 22),
      onPressed: () => sheet<void>(
        context,
        day == null ? plan.name : plan.dayName(day),
        (_, _) {
          final info = day == null ? plan.info : plan.dayInfo[day];
          return [
            if (plan.goal != null) label(plan.goal!.title),
            if (info != null && info.description.isNotEmpty)
              Text(info.description),
            if (info != null && info.comment.isNotEmpty) label(info.comment),
            for (final d
                in day == null ? (plan.days.keys.toList()..sort()) : [day]) ...[
              if (day == null) section(plan.dayName(d)),
              for (final move in plan.days[d]!)
                stat(move.ex.name, move.prescription),
            ],
          ];
        },
      ),
    );

String _exerciseCount(int count) =>
    '$count ${plural(count, 'упражнение', 'упражнения', 'упражнений')}';

Widget programDayRow(
  Plan plan,
  int day,
  int index, {
  required VoidCallback onTap,
  required Widget trailing,
  String? subtitle,
}) => LayoutBuilder(
  builder: (context, bounds) {
    final count = plan.days[day]!.length;
    final sub = subtitle ?? _exerciseCount(count);
    final marker = plan.dayInfo[day]?.marker ?? Marker.none;
    // Keep room for the day number and a separate 48 dp action.
    final available =
        bounds.maxWidth - 2 * 14 - 2 * Space.touch - Space.page - 5;
    return actionRow(
      plan.dayName(day),
      onTap,
      height: 81,
      horizontalPadding: 14,
      leading: Container(
        width: Space.touch,
        height: Space.touch,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(12),
        ),
        child: metric(
          two(index + 1),
          size: 18,
          color: marker == Marker.none ? orange : markerColor(marker),
        ),
      ),
      sub: sub,
      stackSub:
          textWidth(context, sub, const TextStyle(fontSize: 14)) > available,
      trailing: trailing,
    );
  },
);

// Compare the visible day order and the user-editable date, not the version ID.
String _content(Plan plan) => jsonEncode([
  plan.info,
  if (plan.createdAt != null) plan.createdAt! ~/ 60000,
  plan.goal?.name,
  plan.cycle,
  for (final key in plan.days.keys.toList()..sort())
    [
      key,
      plan.dayInfo[key] ?? PlanInfo(plan.dayName(key)),
      for (final move in plan.days[key]!)
        [
          move.ex,
          move.target,
          move.goal,
          move.original,
          move.note,
          move.finished,
          move.settings,
          move.sets,
        ],
    ],
]);

int _number(Plan plan) =>
    diary.visiblePlans.indexWhere((p) => p.programId == plan.programId) + 1;

String _status(Plan plan) {
  final day = today();
  final start = diary.pendingStart(plan.id, day);
  if (diary.active(day)?.programId == plan.programId) {
    final changes =
        diary.schedule.keys
            .where(
              (d) => d > day && diary.active(d)?.programId != plan.programId,
            )
            .toList()
          ..sort();
    return changes.isEmpty
        ? 'Активна'
        : 'Активна · отключится ${stamp(changes.first)}';
  }
  return start != null ? 'Начнётся ${stamp(start)}' : 'Не активна';
}

String _equipment(Plan plan) {
  final gear = plan.days.values
      .expand((moves) => moves)
      .map((m) => m.ex.gear)
      .toSet();
  if (gear.difference({
    'Тренажёр',
    'Блок',
    'Гантели',
    'Собственный вес',
    'Без снаряда',
  }).isNotEmpty) {
    return 'Зал';
  }
  return gear.contains('Гантели') ? 'тренажёры и гантели' : 'тренажёры';
}

class Programs extends StatelessWidget {
  const Programs({super.key, this.picking = false});

  final bool picking;

  Future<void> create(BuildContext context) async {
    final plans = [...diary.visiblePlans, ...diary.newPlanDrafts];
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
    final day = today();
    final pending = diary.pendingStart(p.id, day);
    if (await confirm(
      c,
      draft
          ? 'Удалить черновик «${p.name}» вместе с тренировочными днями?'
          : [
              'Удалить «${p.name}», версию №${_number(p)}?',
              _status(p),
              if (pending != null) 'Старт ${stamp(pending)} отменится.',
              if (diary.editFor(p) != null) 'Несохранённые изменения удалятся.',
              if (diary.active(day)?.programId == p.programId &&
                  diary.active(day + 1)?.programId == p.programId)
                'С завтрашнего дня программа отключится.',
              'История и план на сегодня сохранятся.',
            ].join('\n'),
      yes: draft ? 'Удалить черновик' : 'Удалить версию',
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
    final changes = picking
        ? const <Day>[]
        : (diary.schedule.keys.where((d) => d > now).toList()..sort());
    final plans = diary.visiblePlans;
    final drafts = picking ? const <Plan>[] : diary.newPlanDrafts;

    void open(Plan plan, {bool draft = false}) {
      if (picking) {
        close(context, plan);
      } else {
        push(context, PlanEditor(plan, draft: draft));
      }
    }

    Widget card(Plan plan, {bool draft = false}) {
      final count = plan.days.length;
      final edit = draft || picking ? null : diary.editFor(plan);
      final deletion = draft ? 'Удалить черновик' : 'Удалить программу';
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
                if (picking)
                  programInfoButton(context, plan)
                else
                  PopupMenuButton<String>(
                    tooltip: 'Действия · ${plan.name}',
                    icon: const Icon(Icons.more_horiz),
                    onSelected: (v) async {
                      if (v == 'open') {
                        open(plan, draft: draft);
                      } else if (v == 'undo' && edit != null) {
                        if (await confirm(
                          context,
                          'Отменить несохранённые изменения в «${plan.name}»?',
                          yes: 'Отменить изменения',
                        )) {
                          await store.change(
                            (j) => j.planDrafts.removeWhere(
                              (d) => d.id == edit.id,
                            ),
                          );
                        }
                      } else {
                        await discard(context, plan, draft: draft);
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'open',
                        child: Text('Изменить'),
                      ),
                      if (edit != null)
                        const PopupMenuItem(
                          value: 'undo',
                          child: Text('Отменить изменения'),
                        ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          deletion,
                          style: const TextStyle(color: red),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            label(
              [
                if (draft)
                  'Черновик'
                else
                  'Версия №${_number(plan)} · ${_status(plan)}',
                ?plan.goal?.title,
                '$count ${plural(count, 'день', 'дня', 'дней')}',
              ].join(' · '),
              color: plan.programId == active?.programId ? green : muted,
            ),
            if (edit != null) label('Есть изменения', color: orange),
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
        tap: () => open(plan, draft: draft),
        padding: 14,
      );
    }

    return page(
      picking ? 'Выбор программы' : 'Программы',
      [
        if (plans.isNotEmpty || drafts.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: title('Мои программы'),
          ),
          gap(20),
        ],
        for (final (i, p) in drafts.reversed.indexed) ...[
          if (i > 0) gap(Space.field),
          card(p, draft: true),
        ],
        for (final (i, p) in plans.reversed.indexed) ...[
          if (i > 0 || drafts.isNotEmpty) gap(Space.field),
          card(p),
        ],
        for (final from in changes) ...[
          gap(),
          label(
            '${from == now + 1 ? "С завтрашнего дня" : "С ${stamp(from)}"} · ${diary.active(from)?.name ?? "Свободный режим"}',
            color: orange,
          ),
        ],
        if (!picking &&
            (diary.active(now + 1) != null ||
                changes.any((d) => diary.active(d) != null)))
          item('Отключить план с завтрашнего дня', () async {
            if (await confirm(
              context,
              'История и сегодняшний план сохранятся. Отключить будущие занятия?',
            )) {
              await store.change((j) => j.activate(null, today()));
            }
          }),
        if (plans.isEmpty && drafts.isEmpty) ...[
          title('Готовые программы'),
          gap(20),
        ] else
          section('Готовые программы', top: Space.section, bottom: Space.field),
        groupRows(
          [
            for (final p in templates)
              actionRow(
                p.name,
                () => open(p),
                trailing: programInfoButton(context, p),
                height: 80,
                horizontalPadding: 14,
                sub: '${_days(p.days.length)} · ${_equipment(p)}',
              ),
          ],
          indent: 14,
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
  _Draft(this.seed, {this.original});
  final Plan seed;
  final Plan? original;
  bool unchanged(Plan p) =>
      original != null && _content(original!) == _content(p);
  Future<bool> persist(Plan p) => store.change((j) {
    if (unchanged(p)) {
      j.planDrafts.removeWhere((d) => d.id == seed.id);
    } else {
      j.savePlanDraft(p);
    }
  });
  Plan get current =>
      diary.planDrafts.where((p) => p.id == seed.id).firstOrNull ?? seed;

  Future<bool> update(void Function(Plan) change) {
    final copy = current.copy();
    change(copy);
    return persist(copy);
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
  late final draft = prepareDraft();
  _Draft prepareDraft() {
    final original = widget.original;
    if (widget.draft) return _Draft(original);
    if (_number(original) == 0) return _Draft(original.version());
    final edit = diary.editFor(original);
    return _Draft(original.editDraft(id: edit?.id), original: original);
  }

  late final name = TextEditingController(text: draft.current.name);
  bool saving = false;

  @override
  void initState() {
    super.initState();
    name.addListener(refreshName);
  }

  void refreshName() => setState(() {});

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
    final saved = await push<int>(
      context,
      _DetailsForm(p, create: false, draft: draft),
    );
    if (mounted && saved == -1) {
      close(context, diary.currentPlan(p.id));
      hint('Копия сохранена');
      return;
    }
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
      day = await push<int>(
        context,
        _DetailsForm(p, day: free, create: true, draft: draft),
      );
    } else if (p.name != draft.current.name &&
        !await draft.update((v) => v.name = p.name)) {
      return;
    }
    if (day == null || !mounted) return;
    await push(context, _DayPage(draft, day));
  }

  Future<void> save({required bool activate}) async {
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
    final original = widget.original;
    final saved = draft.unchanged(plan) && _number(original) > 0;
    if (saved && diary.planDrafts.any((d) => d.id == plan.id)) {
      setState(() => saving = true);
      final ok = await draft.persist(plan);
      if (!mounted) return;
      setState(() => saving = false);
      if (!ok) return;
    }
    if (!activate && saved) {
      close(context);
      return;
    }
    if (activate) {
      final result = await push<Day>(
        context,
        _Activation(
          plan,
          savedId: draft.original?.id,
          edited: draft.original != null && !saved,
          prefill:
              plan.cycle == null &&
                  (diary.hasSchedule(original) || templates.contains(original))
              ? plan.days.keys.toSet()
              : const {},
        ),
      );
      if (mounted && result != null) {
        close(context, diary.active(result));
        hint(
          result == today()
              ? 'Программа активна'
              : result == today() + 1
              ? 'Расписание изменится завтра'
              : 'Программа начнётся ${stamp(result)}',
        );
      }
      return;
    }
    final existing = draft.original;
    final day = today();
    if (existing != null) {
      final conflicts = diary.conflictingTransfers(existing, plan, day);
      if (conflicts.isNotEmpty &&
          !await confirm(
            context,
            'После изменения программы отменятся переносы на ${conflicts.map(stamp).join(', ')}. Сохранить изменения?',
            yes: 'Сохранить',
          )) {
        return;
      }
      if (!mounted) return;
      if (day != today()) {
        hint('Дата изменилась. Проверьте расписание и сохраните ещё раз.');
        return;
      }
    }
    setState(() => saving = true);
    late final Plan result;
    final ok = await store.change((j) {
      if (existing == null) {
        j.finishPlan(plan, day, select: false);
        result = plan;
      } else {
        result = j.updatePlan(existing.id, plan, day);
      }
    });
    if (!mounted) return;
    if (!ok) {
      setState(() => saving = false);
      return;
    }
    close(context, result);
    final tomorrow =
        diary.active(day)?.programId == result.programId &&
        diary.active(day)?.id != result.id &&
        diary.active(day + 1)?.id == result.id;
    hint(
      existing == null
          ? 'Программа сохранена'
          : tomorrow
          ? 'Изменения вступят в силу завтра'
          : 'Изменения сохранены',
    );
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
    final original = widget.original;
    final existing = draft.original != null;
    final unchanged =
        existing && draft.unchanged(p.copy()..name = name.text.trim());
    final active = diary.active(today());
    final activeHere = existing && active?.programId == original.programId;
    final changed = existing && !unchanged;
    final scheduled = existing && diary.hasSchedule(original);
    final scheduleAction =
        activeHere || diary.pendingStart(original.id, today()) != null
        ? 'Изменить расписание'
        : 'Активировать';
    final state = widget.draft
        ? 'Черновик'
        : !existing
        ? 'Шаблон'
        : unchanged
        ? 'Версия №${_number(original)} · ${_status(original)}'
        : 'Есть изменения';
    final created = widget.draft || existing ? p.createdAt : null;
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
              gap(Space.inset),
              label(state, color: unchanged && activeHere ? green : muted),
              if (created != null) ...[
                gap(Space.inset),
                label(
                  'Создана ${_date(created).toLowerCase()} в ${_time(created)}',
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
                programDayRow(
                  p,
                  d,
                  i,
                  subtitle: scheduled && p.cycle == null
                      ? '${week[d - 1]} · ${_exerciseCount(p.days[d]!.length)}'
                      : null,
                  onTap: () => openDay(d),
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
                        const PopupMenuItem(value: 'up', child: Text('Выше')),
                      if (i + 1 < days.length)
                        const PopupMenuItem(value: 'down', child: Text('Ниже')),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          'Удалить день',
                          style: TextStyle(color: red),
                        ),
                      ),
                    ],
                  ),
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
                  onPressed: saving ? null : () => save(activate: changed),
                  child: Text(
                    changed
                        ? scheduleAction
                        : unchanged
                        ? 'Закрыть'
                        : 'Сохранить программу',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.text, fontSize: 16),
                  ),
                ),
                gap(14),
                action(
                  changed ? 'Сохранить изменения' : scheduleAction,
                  saving ? null : () => save(activate: !changed),
                  accent: true,
                  fontSize: 17,
                  icon: changed ? Icons.check : Icons.calendar_month_outlined,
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
          } else if (moves[index].ex.id == m.ex.id) {
            moves[index] = moves[index].copy(withSettings: m.settings)
              ..target = m.target
              ..goal = m.goal;
          } else {
            moves[index] = m..note = moves[index].note;
          }
        }),
        initial: old,
        otherSets: Slot.total(
          draft.current.days[day]!.where((move) => move != old),
        ),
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
            () => push<int>(
              context,
              _DetailsForm(p, day: day, create: false, draft: draft),
            ),
            icon: Icons.calendar_today_outlined,
            iconColor: markerColor(info.marker),
            sub: info.description.isEmpty ? null : info.description,
            tail: const Icon(Icons.edit_outlined, color: muted, size: 20),
          ),
          padding: 5,
        ),
        section('Упражнения'),
        if (moves.isNotEmpty) ...[
          label(_programThresholds(Slot.total(moves))),
          gap(Space.small),
        ],
        if (moves.isEmpty)
          action(
            'Добавить упражнение',
            () => add(context),
            icon: Icons.add,
            accent: true,
          )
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
                  subtitle: _targets(m),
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
    );
  });
}
