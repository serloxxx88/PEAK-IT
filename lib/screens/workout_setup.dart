import '../ui.dart';
import '../widgets/glass_segments.dart';
import '../widgets/workout_marker.dart';
import 'profile_screen.dart' show Settings;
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
  final moments = <WorkoutMode, (Day, int?)>{};
  final dateChoice = GlobalKey();
  String? dateError;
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
      if (seed.day >= now) {
        moments[WorkoutMode.planned] = (seed.day, seed.minute);
      }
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
      moments[mode] = (day, minute);
      mode = next;
      final cached = moments[next];
      day = cached?.$1 ?? widget.initial?.day ?? widget.day;
      if (cached == null || next == WorkoutMode.live) normalizeDay();
      minute = cached == null
          ? (mode == WorkoutMode.logged ? currentMinute : null)
          : cached.$2;
      dateError = mode == WorkoutMode.planned && day < today()
          ? 'Выберите сегодня или будущую дату'
          : null;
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
      dateError = null;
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
      dateError = null;
      minute = time.hour * 60 + time.minute;
      error = null;
    });
  }

  Future<void> choosePlan() async {
    FocusScope.of(context).unfocus();
    final selected = await push<Plan>(context, const Programs(picking: true));
    if (selected == null || !mounted) return;
    setState(() {
      autoSelect = false;
      useProgram = true;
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

  Widget ratingNotice() {
    final booking = widget.initial?.day == day;
    final canLink = mode != WorkoutMode.planned && (!booking || !diary.usesV4);
    final slot = canLink && seed.countsForPlan(diary) ? diary.slot(day) : null;
    final first = diary.periods.firstOrNull;
    final rated = first != null && first.day <= day;
    final previous = diary.history.where(
      (w) =>
          w.day == day &&
          w.end != null &&
          (w.day != first?.day || (w.completedAt ?? w.start) >= first!.at),
    );
    final done = previous.fold<int>(0, (n, w) => n + w.work.length);
    const free = 'По шаблону · не засчитывается в план';
    final condition = switch (slot) {
      _ when diary.stopped(day) => 'Пауза · без очков и штрафов',
      Slot() when !rated || !diary.usesV4 =>
        'Для плана · ${slot.requiredSets} из ${slot.totalSets}',
      Slot() => planThresholds(slot.totalSets),
      null when mode == WorkoutMode.planned || !rated =>
        useProgram ? free : null,
      null when !diary.usesSport && day < trainingStart =>
        'В этот день за свободную тренировку нет награды.',
      null when done >= 3 || previous.any(diary.passedForRating) =>
        'День уже зачтён',
      null when done == 0 => 'Нужно 3 рабочих подхода за день',
      null =>
        'За день $done из 3 · ${done == 2 ? "остался 1 подход" : "осталось 2 подхода"}',
    };
    if (condition == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.field),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WorkoutTypeLabel(planned: slot != null, filled: false),
          gap(Space.small),
          if (useProgram && slot == null && condition != free) label(free),
          label(condition, bold: true, color: AppColors.text),
          if (rated && !diary.stopped(day) && mode != WorkoutMode.planned)
            ExpansionTile(
              key: ValueKey((day, plan?.id, weekday)),
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: const Text('Как считается зачёт'),
              children: [
                label(
                  !diary.usesSport
                      ? 'Награда за день входит в ELO.'
                      : !diary.usesV4
                      ? 'Очки за день пополняют сезон и личный баланс.'
                      : slot == null
                      ? 'Очки пойдут только в сезон. Дисциплина не изменится.'
                      : 'Зачтённый план пополняет сезон и личный баланс. Лишние подходы одного упражнения не заменяют другое.',
                ),
                if (diary.usesSport && useProgram && plan != null) ...[
                  gap(),
                  planCoverage(plan!),
                ],
              ],
            ),
        ],
      ),
    );
  }

  void invalidDate(String message) {
    setState(() => dateError = message);
    final target = dateChoice.currentContext;
    if (target != null) Scrollable.ensureVisible(target, alignment: .25);
  }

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
      day = now;
      if (autoSelect) selectSlot();
      invalidDate('Наступил новый день. Проверьте дату и время.');
      return;
    }
    if (mode == WorkoutMode.planned && day < now) {
      invalidDate('Выберите сегодня или будущую дату');
      return;
    }
    if (mode != WorkoutMode.planned &&
        (day > now || (day == now && (minute ?? 0) > currentMinute))) {
      invalidDate('Время начала ещё не наступило');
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
                WorkoutMode.live: 'Сейчас',
                WorkoutMode.planned: 'Позже',
              },
              semantics: const {
                WorkoutMode.logged: 'Внести прошедшую тренировку',
                WorkoutMode.live: 'Начать сейчас',
                WorkoutMode.planned: 'Запланировать тренировку',
              },
              value: mode,
              onChanged: changeMode,
            ),
            if (mode == WorkoutMode.logged ||
                mode == WorkoutMode.planned && !diary.usesV4) ...[
              gap(8),
              label(
                mode == WorkoutMode.logged
                    ? 'Внесите результаты и укажите длительность при завершении.'
                    : 'Тренировка появится в календаре. Регулярное расписание и зачёт останутся прежними.',
              ),
            ],
            gap(12),
            KeyedSubtree(
              key: dateChoice,
              child: contentPanel(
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
                                ? 'Текущее время'
                                : 'Без времени',
                            style: const TextStyle(fontSize: 16),
                          ),
                          if (minute == null)
                            const Icon(
                              Icons.expand_more,
                              size: 19,
                              color: muted,
                            ),
                        ],
                      ),
                    ),
                    if (minute != null && mode != WorkoutMode.logged)
                      IconButton(
                        tooltip: 'Сбросить время',
                        onPressed: () => setState(() {
                          minute = null;
                          dateError = null;
                          error = null;
                        }),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                  ],
                ),
              ),
            ),
            if (dateError != null)
              Semantics(liveRegion: true, child: label(dateError!, color: red)),
            gap(compact ? 12 : 16),
            if (externalLabel) ...[
              ExcludeSemantics(child: label(nameLabel)),
              gap(Space.small),
            ],
            Semantics(
              label: externalLabel ? nameLabel : null,
              child: TextField(
                key: const ValueKey('workout-name-input'),
                controller: name,
                maxLines: null,
                minLines: 1,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: externalLabel ? null : nameLabel,
                ),
              ),
            ),
            section('Программа', top: compact ? 18 : 28),
            if (!useProgram)
              box(
                actionRow(
                  'Без программы',
                  choosePlan,
                  leading: const Icon(Icons.layers_outlined, color: muted),
                ),
                padding: 0,
              ),
            if (useProgram) ...[
              TextButton(
                onPressed: () => setState(() {
                  useProgram = false;
                  plan = null;
                  weekday = null;
                  autoSelect = false;
                  error = null;
                }),
                child: const Text('Без программы'),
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
                            : programInfoButton(context, selected),
                      ),
                    ),
                    if (selected != null) ...[
                      const Divider(height: 1, indent: 50),
                      KeyedSubtree(
                        key: const ValueKey('workout-day'),
                        child: item(
                          dayKey == null
                              ? 'Тренировочный день'
                              : selected.dayName(dayKey),
                          chooseWeekday,
                          icon: Icons.event_available_outlined,
                          sub: dayKey == null
                              ? 'Выберите день программы'
                              : _daySummary(selected, dayKey),
                          tail: dayKey == null
                              ? null
                              : programInfoButton(context, selected, dayKey),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (!useProgram || selected != null && dayKey != null)
              ratingNotice(),
            gap(compact ? 12 : 16),
            field(goal, 'Цель тренировки'),
            if (mode != WorkoutMode.logged) ...[
              gap(compact ? 12 : 18),
              label(
                [
                  diary.auto
                      ? 'Автоотдых · ${durationText(diary.rest)}${diary.rest >= 60 && diary.rest % 60 != 0 ? " ${diary.rest % 60} с" : ""}'
                      : 'Автоотдых выключен',
                  if (selected?.days[dayKey]?.any(
                        (m) =>
                            m.settings.work != null ||
                            m.settings.finish != null ||
                            m.settings.warm != null,
                      ) ==
                      true)
                    'По умолчанию',
                ].join(' · '),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () async {
                    await push(context, const Settings(showRest: true));
                    if (mounted) setState(() {});
                  },
                  child: const Text('Настройки отдыха'),
                ),
              ),
            ],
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

String _daySummary(Plan p, int day) => [
  if (diary.hasSchedule(p))
    if (p.cycle == null) week[day - 1] else scheduleLabel(p),
  'Упражнений · ${p.days[day]?.length ?? 0}',
].join(' · ');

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
  Widget build(BuildContext context) {
    final days = plan.days.keys.toList()..sort();
    return page('Выбор дня', [
      Row(
        children: [
          Expanded(child: title(plan.name)),
          programInfoButton(context, plan),
        ],
      ),
      section('Тренировочные дни', top: Space.section, bottom: Space.field),
      groupRows(
        [
          for (final (i, day) in days.indexed)
            programDayRow(
              plan,
              day,
              i,
              onTap: () => close(context, (plan: plan, weekday: day)),
              subtitle: diary.hasSchedule(plan) ? _daySummary(plan, day) : null,
              trailing: programInfoButton(context, plan, day),
            ),
        ],
        indent: 14 + Space.touch + Space.page,
        colors: AppColors.calendarGradient,
      ),
      if (days.length < 7) ...[
        gap(12),
        action(
          'Добавить день в новой версии',
          editCopy,
          icon: Icons.add,
          primary: false,
          background: AppColors.panel,
          height: 52,
        ),
      ],
      if (plan.info.comment.isNotEmpty) ...[
        section('Комментарий'),
        Text(plan.info.comment),
      ],
    ], topPadding: Space.top);
  }
}
