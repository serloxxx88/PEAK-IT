import '../ui.dart';
import '../widgets/glass_segments.dart';
import 'plans.dart';

enum WorkoutMode { live, logged, planned }

class WorkoutSetup extends StatefulWidget {
  const WorkoutSetup({
    super.key,
    required this.day,
    required this.planned,
    required this.onConfirm,
    this.initial,
    this.initialMode,
  });

  final Day day;
  final bool planned;
  final WorkoutSeed? initial;
  final WorkoutMode? initialMode;
  final Future<bool> Function(WorkoutMode mode, WorkoutSeed seed) onConfirm;

  @override
  State<WorkoutSetup> createState() => _WorkoutSetupState();
}

class _WorkoutSetupState extends State<WorkoutSetup> {
  late final name = TextEditingController(text: widget.initial?.name);
  late final goal = TextEditingController(text: widget.initial?.goal);
  late Marker marker = widget.initial?.marker ?? Marker.none;
  late WorkoutMode mode;
  late Day day;
  int? minute, weekday;
  Plan? plan;
  bool useProgram = false, autoSelect = false, busy = false;
  String? error;

  int get currentMinute {
    final time = TimeOfDay.now();
    return time.hour * 60 + time.minute;
  }

  @override
  void initState() {
    super.initState();
    final seed = widget.initial;
    day = seed?.day ?? widget.day;
    final now = today();
    mode =
        widget.initialMode ??
        (day < now
            ? WorkoutMode.logged
            : day > now
            ? WorkoutMode.planned
            : WorkoutMode.live);
    normalizeDay();
    minute = seed?.minute;
    if (mode == WorkoutMode.logged) minute ??= currentMinute;
    if (mode == WorkoutMode.live) {
      minute = null;
    }
    if (seed != null) {
      useProgram = seed.source != null;
      if (useProgram) {
        plan = [
          ...diary.plans,
          ...templates,
        ].where((p) => p.id == seed.source).firstOrNull;
        if (plan?.days.containsKey(seed.weekday) == true) {
          weekday = seed.weekday;
        }
      }
    } else if (widget.planned) {
      autoSelect = true;
      selectSlot();
    }
  }

  @override
  void dispose() {
    name.dispose();
    goal.dispose();
    super.dispose();
  }

  void normalizeDay() {
    final now = today();
    if (mode == WorkoutMode.live ||
        (mode == WorkoutMode.logged && day > now) ||
        (mode == WorkoutMode.planned && day < now)) {
      day = now;
    }
  }

  void selectSlot() {
    final slot = diary.slot(day);
    plan = slot?.plan;
    weekday = slot?.dayKey;
    useProgram = slot != null;
  }

  void changeMode(WorkoutMode next) {
    if (busy || next == mode) return;
    setState(() {
      mode = next;
      normalizeDay();
      minute = mode == WorkoutMode.logged ? currentMinute : null;
      if (autoSelect) selectSlot();
      error = null;
    });
  }

  Future<void> changeDay() async {
    final planning = mode == WorkoutMode.planned;
    final now = today();
    final chosen = await pickDay(
      context,
      planning ? day.clamp(now, 100000) : day.clamp(0, now),
      min: planning ? now : null,
      max: planning ? 100000 : now,
    );
    if (!mounted || chosen == null) return;
    setState(() {
      day = chosen;
      if (autoSelect) selectSlot();
      error = null;
    });
  }

  Future<void> changeTime() async {
    final value = minute ?? currentMinute;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: value ~/ 60, minute: value % 60),
    );
    if (!mounted || time == null) return;
    setState(() {
      minute = time.hour * 60 + time.minute;
      error = null;
    });
  }

  Future<void> choosePlan() async {
    final selected = await push<Plan>(context, const _ChooseProgram());
    if (selected == null || !mounted) return;
    setState(() {
      autoSelect = false;
      if (selected.id != plan?.id) {
        final slot = diary.slot(day);
        weekday = slot != null && slot.plan.id == selected.id
            ? slot.dayKey
            : selected.days.keys.singleOrNull;
      }
      plan = selected;
      error = null;
    });
  }

  Future<void> chooseWeekday() async {
    final current = plan;
    if (current == null) return;
    final selected = await push<_DayChoice>(context, _ChooseDay(current));
    if (selected == null || !mounted) return;
    setState(() {
      autoSelect = false;
      plan = selected.plan;
      weekday = selected.weekday;
      error = null;
    });
  }

  WorkoutSeed get seed => WorkoutSeed(
    day: day,
    minute: minute,
    name: name.text.trim(),
    goal: goal.text.trim(),
    marker: marker,
    source: useProgram ? plan?.id : null,
    weekday: useProgram ? weekday : null,
  );

  Future<void> submit() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    if (useProgram && (plan == null || !plan!.days.containsKey(weekday))) {
      setState(
        () => error = plan == null
            ? 'Выберите программу'
            : 'Выберите тренировочный день',
      );
      return;
    }
    final now = today();
    if (mode == WorkoutMode.live && day != now) {
      setState(() {
        day = now;
        if (autoSelect) selectSlot();
        error = 'Наступил новый день. Проверьте дату и время.';
      });
      return;
    }
    if (mode == WorkoutMode.planned && day < now) {
      setState(() => error = 'Выберите сегодня или будущую дату');
      return;
    }
    if (mode != WorkoutMode.planned &&
        (day > now || (day == now && (minute ?? 0) > currentMinute))) {
      setState(() => error = 'Время начала ещё не наступило');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final ok = await widget.onConfirm(mode, seed);
    if (!ok && mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    const nameLabel = 'Название тренировки';
    final compact = MediaQuery.sizeOf(context).height < 840;
    final externalLabel =
        textWidth(context, nameLabel, const TextStyle(fontSize: 16)) >
        MediaQuery.sizeOf(context).width - 56;
    final selected = plan;
    final dayKey = weekday;
    final start = switch (mode) {
      WorkoutMode.live => 'Начать тренировку',
      WorkoutMode.logged => 'Внести тренировку',
      WorkoutMode.planned => 'Запланировать',
    };
    return PopScope(
      canPop: !busy,
      child: AbsorbPointer(
        absorbing: busy,
        child: page(
          'Подготовка',
          [
            gap(4),
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: title('Режим тренировки'),
            ),
            gap(12),
            GlassSegments<WorkoutMode>(
              accent: true,
              options: const {
                WorkoutMode.logged: 'Внести',
                WorkoutMode.live: 'Начать',
                WorkoutMode.planned: 'Запланировать',
              },
              value: mode,
              onChanged: changeMode,
            ),
            if (mode != WorkoutMode.live) ...[
              gap(8),
              label(
                mode == WorkoutMode.logged
                    ? 'Внесите результаты и укажите длительность при завершении.'
                    : 'Разовая запись появится в календаре. Регулярное расписание и зачёт останутся прежними.',
              ),
            ],
            gap(12),
            contentPanel(
              padding: EdgeInsets.symmetric(
                horizontal: 6,
                vertical: compact ? 0 : 4,
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceEvenly,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: Space.small,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      disabledForegroundColor: AppColors.text,
                      foregroundColor: AppColors.text,
                    ),
                    onPressed: mode == WorkoutMode.live ? null : changeDay,
                    icon: const Icon(
                      Icons.calendar_month_outlined,
                      size: 21,
                      color: muted,
                    ),
                    label: Text(
                      day == today() ? 'Сегодня' : stamp(day),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  if (minute == null &&
                      MediaQuery.sizeOf(context).width >= 350 &&
                      MediaQuery.textScalerOf(context).scale(16) <= 17)
                    const SizedBox(
                      height: 28,
                      child: VerticalDivider(width: 1),
                    ),
                  TextButton.icon(
                    onPressed: changeTime,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.text,
                    ),
                    icon: const Icon(
                      Icons.timer_outlined,
                      size: 21,
                      color: muted,
                    ),
                    label: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: Space.inset,
                      children: [
                        Text(
                          minute != null
                              ? seed.time
                              : mode == WorkoutMode.live
                              ? 'Сейчас'
                              : 'Без времени',
                          style: const TextStyle(fontSize: 16),
                        ),
                        if (minute == null)
                          const Icon(Icons.expand_more, size: 19, color: muted),
                      ],
                    ),
                  ),
                  if (minute != null && mode != WorkoutMode.logged)
                    IconButton(
                      tooltip: 'Сбросить время',
                      onPressed: () => setState(() {
                        minute = null;
                        error = null;
                      }),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                ],
              ),
            ),
            gap(compact ? 12 : 16),
            if (externalLabel) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.inset),
                child: ExcludeSemantics(child: label(nameLabel)),
              ),
              gap(Space.small),
              Semantics(
                label: nameLabel,
                child: TextField(
                  controller: name,
                  textInputAction: TextInputAction.next,
                ),
              ),
            ] else
              field(name, nameLabel),
            InkWell(
              onTap: () => setState(() {
                autoSelect = false;
                useProgram = true;
                error = null;
              }),
              child: section('Программа', top: compact ? 18 : 28),
            ),
            if (!useProgram)
              box(
                actionRow(
                  'Без программы',
                  () async {
                    await choosePlan();
                    if (mounted && plan != null) {
                      setState(() => useProgram = true);
                    }
                  },
                  leading: const Icon(Icons.layers_outlined, color: muted),
                ),
                padding: 0,
              ),
            if (useProgram) ...[
              TextButton(
                onPressed: () => setState(() {
                  useProgram = false;
                  autoSelect = false;
                  error = null;
                }),
                child: const Text('Отменить выбор программы'),
              ),
              gap(8),
              contentPanel(
                child: Column(
                  children: [
                    KeyedSubtree(
                      key: const ValueKey('workout-program'),
                      child: item(
                        selected?.name ?? 'Выбрать программу',
                        choosePlan,
                        icon: Icons.assignment_outlined,
                        tail: selected == null
                            ? null
                            : _infoButton(context, selected),
                      ),
                    ),
                    if (selected != null) ...[
                      const Divider(height: 1, indent: 50),
                      KeyedSubtree(
                        key: const ValueKey('workout-day'),
                        child: item(
                          dayKey == null
                              ? 'Тренировочный день'
                              : _dayName(selected, dayKey),
                          chooseWeekday,
                          icon: Icons.event_available_outlined,
                          sub: dayKey == null
                              ? 'Выберите день программы'
                              : _daySummary(selected, dayKey),
                          tail: dayKey == null
                              ? null
                              : _infoButton(context, selected, dayKey),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (selected != null &&
                  dayKey != null &&
                  mode != WorkoutMode.planned) ...[
                gap(8),
                label(
                  seed.countsForPlan(diary)
                      ? 'День совпадает с расписанием. Для зачёта выполните не менее 60 % рабочих подходов по плану.'
                      : 'Занятие сохранится отдельно. Для зачёта нужен день по расписанию без паузы и другой привязанной записи.',
                ),
              ],
              if (diary.usesSport && selected != null) ...[
                gap(Space.small),
                planCoverage(selected),
              ],
            ],
            gap(compact ? 12 : 16),
            field(goal, 'Цель тренировки'),
            gap(compact ? 12 : 18),
            box(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (MediaQuery.sizeOf(context).width >= 340) ...[
                    const Icon(Icons.timer_outlined, color: muted, size: 21),
                    gap(10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: Space.small,
                          runSpacing: Space.inset,
                          children: [
                            label(
                              'Отдых между подходами',
                              size: 16,
                              bold: true,
                              color: AppColors.text,
                            ),
                            metric(
                              diary.rest < 3600
                                  ? clock(diary.rest).substring(3)
                                  : clock(diary.rest),
                              size: 16,
                              color: orange,
                            ),
                          ],
                        ),
                        gap(5),
                        label(
                          diary.auto
                              ? 'По умолчанию после рабочего подхода'
                              : 'Автозапуск выключен',
                          size: compact ? 13 : 14,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              padding: compact ? 12 : 16,
            ),
            if (!compact) gap(15),
            markerPicker(marker, (v) => setState(() => marker = v)),
          ],
          bottom: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null) ...[
                Semantics(liveRegion: true, child: label(error!, color: red)),
                gap(Space.small),
              ],
              if (mode == WorkoutMode.live)
                WorkoutButton(onPressed: busy ? null : submit)
              else
                action(
                  start,
                  busy ? null : submit,
                  accent: true,
                  icon: Icons.check,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _dayName(Plan p, int day) => p.dayName(day);
String _daySummary(Plan p, int day) => [
  if (diary.hasSchedule(p))
    if (p.cycle == null) week[day - 1] else scheduleLabel(p),
  'Упражнений · ${p.days[day]?.length ?? 0}',
].join(' · ');

Widget _infoButton(BuildContext context, Plan plan, [int? day]) => IconButton(
  tooltip: day == null ? 'Состав программы' : 'Состав дня',
  icon: const Icon(Icons.info_outline, color: muted, size: 22),
  onPressed: () => sheet<void>(
    context,
    day == null ? plan.name : _dayName(plan, day),
    (_, _) {
      final info = day == null ? plan.info : plan.dayInfo[day];
      return [
        if (plan.goal != null) label(plan.goal!.title),
        if (info != null && info.description.isNotEmpty) Text(info.description),
        if (info != null && info.comment.isNotEmpty) label(info.comment),
        for (final d
            in day == null ? (plan.days.keys.toList()..sort()) : [day]) ...[
          if (day == null) section(_dayName(plan, d)),
          for (final move in plan.days[d]!)
            stat(move.ex.name, move.prescription),
        ],
      ];
    },
  ),
);

class _ChooseProgram extends StatelessWidget {
  const _ChooseProgram();

  @override
  Widget build(BuildContext context) => live(() {
    final visible = diary.visiblePlans;
    Widget row(Plan p) => item(
      p.name,
      () => close(context, p),
      icon: Icons.assignment_outlined,
      iconColor: markerColor(p.info.marker),
      sub: [
        if (visible.contains(p)) '№${visible.indexOf(p) + 1}',
        if (p.createdAt != null)
          stamp(civil(DateTime.fromMillisecondsSinceEpoch(p.createdAt!))),
        if (diary.hasSchedule(p)) scheduleLabel(p),
      ].join(' · '),
      tail: _infoButton(context, p),
    );
    return page(
      'Программы',
      [
        if (visible.isNotEmpty) ...[
          section('Мои версии'),
          ...visible.reversed.map(row),
        ],
        section('Готовые программы'),
        ...templates.map(row),
      ],
      floating: FloatingActionButton(
        tooltip: 'Добавить программу',
        onPressed: () => const Programs().create(context),
        child: const Icon(Icons.add),
      ),
    );
  });
}

typedef _DayChoice = ({Plan plan, int weekday});

class _ChooseDay extends StatefulWidget {
  const _ChooseDay(this.plan);
  final Plan plan;

  @override
  State<_ChooseDay> createState() => _ChooseDayState();
}

class _ChooseDayState extends State<_ChooseDay> {
  late Plan plan = widget.plan;

  Future<void> editCopy() async {
    final previous = diary.plans.length;
    await push(context, PlanEditor(plan));
    if (mounted && diary.plans.length > previous) {
      setState(() => plan = diary.plans.last);
    }
  }

  @override
  Widget build(BuildContext context) => page(
    'Программа',
    [
      box(
        item(
          plan.name,
          null,
          icon: Icons.assignment_outlined,
          tail: _infoButton(context, plan),
        ),
        padding: 5,
      ),
      section('Тренировочные дни'),
      for (final day in plan.days.keys.toList()..sort())
        item(
          _dayName(plan, day),
          () => close(context, (plan: plan, weekday: day)),
          sub: _daySummary(plan, day),
          icon: Icons.event_available_outlined,
          iconColor: markerColor(plan.dayInfo[day]?.marker ?? Marker.none),
          tail: _infoButton(context, plan, day),
        ),
      if (plan.info.comment.isNotEmpty) ...[
        section('Комментарий'),
        Text(plan.info.comment),
      ],
    ],
    floating: plan.days.length == 7
        ? null
        : FloatingActionButton(
            tooltip: 'Добавить день в новой версии',
            onPressed: editCopy,
            child: const Icon(Icons.add),
          ),
  );
}
