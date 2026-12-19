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
    Widget card(Plan plan, {bool draft = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: box(
        item(
          plan.name,
          () => push(context, PlanEditor(plan, draft: draft)),
          sub: [
            if (plans.contains(plan)) '№${plans.indexOf(plan) + 1}',
            if (plan.goal != null) plan.goal!.title,
            if (diary.hasSchedule(plan))
              scheduleLabel(plan)
            else
              switch (plan.days.length) {
                0 => 'Нет тренировочных дней',
                1 => '1 день',
                2 || 3 || 4 => '${plan.days.length} дня',
                _ => '${plan.days.length} дней',
              },
          ].join(' · '),
          icon: plan.info.marker == Marker.none ? null : Icons.circle,
          iconColor: markerColor(plan.info.marker),
          tail: draft || plans.contains(plan)
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (plan == active)
                      const Icon(
                        Icons.check_circle,
                        color: green,
                        semanticLabel: 'Активна',
                      ),
                    IconButton(
                      tooltip: draft ? 'Удалить черновик' : 'Удалить программу',
                      onPressed: () => discard(context, plan, draft: draft),
                      icon: const Icon(Icons.delete_outline, color: muted),
                    ),
                  ],
                )
              : const Icon(Icons.chevron_right),
        ),
        padding: 5,
      ),
    );
    return page('Программы', [
      action('Своя программа', () => create(context), icon: Icons.add),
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
      if (diary.planDrafts.isNotEmpty) ...[
        section('Черновики'),
        for (final plan in diary.planDrafts.reversed) card(plan, draft: true),
      ],
      if (plans.isNotEmpty) ...[
        section('Мои версии'),
        ...plans.reversed.map(card),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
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
          sub: text.isEmpty ? 'Оставить комментарий…' : text,
          tail: const Icon(Icons.edit_outlined, color: muted, size: 20),
        ),
      ],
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
      'Программа',
      [
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.draft)
                item(
                  p.name,
                  details,
                  icon: Icons.assignment_outlined,
                  iconColor: markerColor(p.info.marker),
                  tail: const Icon(Icons.edit_outlined, size: 20, color: muted),
                )
              else
                field(name, 'Название программы'),
              gap(6),
              if (p.info.description.isNotEmpty) Text(p.info.description),
              if (p.goal != null) label(p.goal!.title, color: Colors.white),
              if (p.createdAt != null)
                label(
                  '${_date(p.createdAt!)} · ${_time(p.createdAt!)}',
                  color: markerColor(p.info.marker),
                  size: 13,
                ),
            ],
          ),
        ),
        section('Тренировочные дни'),
        if (days.isEmpty)
          _empty('Нажмите «+», чтобы добавить первый день.', openDay),
        for (final d in days) ...[
          box(
            item(
              p.dayName(d),
              () => openDay(d),
              icon: (p.dayInfo[d]?.marker ?? Marker.none) == Marker.none
                  ? null
                  : Icons.circle,
              iconColor: markerColor(p.dayInfo[d]?.marker ?? Marker.none),
              sub: [
                if (p.days[d]!.isEmpty)
                  'Нет упражнений'
                else
                  ...p.days[d]!.map((m) => m.ex.name),
              ].join(' · '),
              tail: IconButton(
                tooltip: 'Удалить день',
                onPressed: () => removeDay(d),
                icon: const Icon(Icons.delete_outline, color: muted),
              ),
            ),
            padding: 5,
          ),
          gap(8),
        ],
        if (days.isNotEmpty && days.length < 7)
          TextButton.icon(
            onPressed: openDay,
            icon: const Icon(Icons.add),
            label: const Text('Добавить день'),
          ),
        gap(),
        draft.comment(context),
        gap(),
        if (p.ready)
          action(
            'Сохранить без активации',
            saving ? null : () => save(false),
            primary: false,
          )
        else
          label(
            'Черновик сохраняется в «Программах». В расписание попадут только дни с упражнениями.',
            size: 13,
          ),
      ],
      actions: [
        if (!widget.draft)
          IconButton(
            tooltip: 'Параметры программы',
            onPressed: details,
            icon: const Icon(Icons.edit_outlined),
          ),
      ],
      floating: days.length < 7 ? _addButton('Добавить день', openDay) : null,
      bottom: p.ready
          ? action('Активировать', saving ? null : () => save(true))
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
          GlassPanel(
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
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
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
