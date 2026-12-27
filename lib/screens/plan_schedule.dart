part of 'plans.dart';

enum _Timing { weekly, cycle, interval }

String _days(int n) => '$n ${plural(n, 'день', 'дня', 'дней')}';

String scheduleLabel(Plan plan) {
  final cycle = plan.cycle;
  if (cycle == null) {
    return (plan.days.keys.toList()..sort()).map((d) => week[d - 1]).join(' ');
  }
  if (!cycle.uniform) return 'Цикл · ${_days(cycle.length)}';
  return cycle.interval == 1
      ? 'Ежедневно'
      : 'Интервал · ${_days(cycle.interval)}';
}

String _calendarDate(Day d) => '${week[date(d).weekday - 1]}, ${stamp(d)}';

/// Potential coverage across the entire program, independent of today's sets.
Widget planCoverage(Plan plan) {
  const examples = ['dbpress', 'barrow', 'split', 'rdl'];
  final lifts = plan.days.values
      .expand((moves) => moves)
      .map((move) => sportLifts[move.ex.id])
      .nonNulls
      .toList();
  final covered = lifts.map((lift) => lift.direction).toSet();
  final cableOnly =
      covered.contains(1) &&
      lifts
          .where((lift) => lift.direction == 1)
          .every((lift) => eloExercises[lift.id]!.cable);
  return contentPanel(
    padding: const EdgeInsets.all(Space.field),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label(
          'Направления ELO в программе · ${covered.length} из 4',
          bold: true,
          color: AppColors.text,
          size: 15,
        ),
        if (covered.isNotEmpty) ...[
          gap(Space.inset),
          label(
            [
              for (final (i, name) in sportDirections.indexed)
                if (covered.contains(i)) name,
            ].join(' · '),
          ),
        ],
        if (cableOnly) ...[
          gap(Space.small),
          label(
            'Для зачёта тяги верха укажите передачу блока или вес на рукояти.',
          ),
        ],
        if (covered.length < sportDirections.length) ...[
          gap(Space.small),
          label('Можно выполнить отдельно', color: orange, bold: true),
          for (final (i, id) in examples.indexed)
            if (!covered.contains(i)) ...[
              gap(Space.inset),
              label('• ${knownExercises[id]!.name}'),
            ],
        ],
      ],
    ),
  );
}

class _DayCount extends StatelessWidget {
  const _DayCount({
    required this.title,
    required this.value,
    required this.min,
    required this.onChanged,
  });

  final String title;
  final int value, min;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => contentPanel(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label(title, color: Colors.white, bold: true, size: 16),
        Row(
          children: [
            IconButton(
              tooltip: 'Уменьшить · $title',
              onPressed: value == min ? null : () => onChanged(value - 1),
              icon: const Icon(Icons.remove_rounded),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: label(
                  min == 0
                      ? value == 0
                            ? 'Без отдыха'
                            : '${_days(value)} отдыха'
                      : _days(value),
                  align: TextAlign.center,
                  size: 16,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Увеличить · $title',
              onPressed: value == 99999 + min
                  ? null
                  : () => onChanged(value + 1),
              color: orange,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Activation extends StatefulWidget {
  const _Activation(this.plan, {required this.savedId, required this.prefill});

  final Plan plan;
  final String? savedId;
  final Set<int> prefill;

  @override
  State<_Activation> createState() => _ActivationState();
}

class _ActivationState extends State<_Activation> {
  late final days = widget.plan.days.keys.toList()..sort();
  late _Timing timing = switch (widget.plan.cycle?.uniform) {
    null => _Timing.weekly,
    false => _Timing.cycle,
    true => _Timing.interval,
  };
  late final rest = {
    for (final day in days) day: widget.plan.cycle?.rest[day] ?? 1,
  };
  late int interval = widget.plan.cycle?.interval ?? 2;
  late final pending = diary.pendingStart(widget.savedId, today());
  late Day start = pending ?? diary.earliestStart(today());
  late final weekdays = {
    for (final day in days)
      if (widget.prefill.contains(day)) day: day,
  };
  bool saving = false;

  TrainingCycle? get cycle => switch (timing) {
    _Timing.weekly => null,
    _Timing.cycle => TrainingCycle.after(rest),
    _Timing.interval => TrainingCycle.every(days, interval),
  };

  bool get ready =>
      !saving && (timing != _Timing.weekly || weekdays.length == days.length);

  Future<void> chooseStart() async {
    final first = diary.earliestStart(today());
    final choice = await pickDay(
      context,
      start < first ? first : start,
      min: first,
      max: 100000,
    );
    if (choice != null && mounted) setState(() => start = choice);
  }

  void select(int day, int weekday) {
    if (saving) return;
    setState(() {
      // Allow swaps even with a full seven-day schedule.
      final previous = weekdays[day];
      if (previous != null) {
        final other = weekdays.keys
            .where((d) => weekdays[d] == weekday)
            .firstOrNull;
        if (other != null) weekdays[other] = previous;
      }
      weekdays[day] = weekday;
    });
  }

  Future<void> confirmSchedule() async {
    if (!ready) return;
    final day = today();
    if (start < diary.earliestStart(day)) {
      setState(() => start = diary.earliestStart(day));
      hint('Проверьте новую дату начала');
      return;
    }
    if ((pending != null ||
            diary.transfers.values.any((d) => d >= start) ||
            diary.schedule.keys.any((d) => d >= start)) &&
        !await confirm(
          context,
          'Заменить будущее расписание? Программа начнётся ${stamp(start)}. Переносы, которые пересекаются с новым планом, отменятся.',
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => saving = true);
    final id = widget.savedId;
    final pattern = cycle;
    final ok = await store.change((j) {
      if (id == null) {
        final plan = widget.plan.scheduled(weekdays, cycle: pattern);
        j.finishPlan(plan, day, select: true, start: start);
      } else {
        j.activateSavedPlan(id, weekdays, day, cycle: pattern, start: start);
      }
    });
    if (!mounted) return;
    if (ok) {
      close(context, start);
    } else {
      setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AbsorbPointer(
      absorbing: saving,
      child: page(
        'Расписание',
        [
          title(widget.plan.name),
          gap(),
          GlassSegments<_Timing>(
            options: const {
              _Timing.weekly: 'Дни недели',
              _Timing.cycle: 'Цикл',
              _Timing.interval: 'Интервал',
            },
            value: timing,
            onChanged: (v) => setState(() => timing = v),
          ),
          item(
            'Начало программы',
            chooseStart,
            icon: Icons.calendar_today_outlined,
            sub: _calendarDate(start),
          ),
          gap(6),
          if (cycle case final pattern?)
            ...cycleControls(pattern)
          else ...[
            label(
              days.length == 1
                  ? 'Выберите день недели для тренировки.'
                  : 'Выберите день недели для каждой тренировки.',
            ),
            for (final day in days) ...[
              section(widget.plan.dayName(day)),
              Text(
                widget.plan.days[day]!.map((m) => m.ex.name).join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 13),
              ),
              gap(8),
              GlassSegments<int>(
                key: ValueKey('schedule-day-$day'),
                options: {for (final (i, name) in week.indexed) i + 1: name},
                value: weekdays[day],
                disabled: weekdays.containsKey(day)
                    ? const {}
                    : weekdays.values.toSet(),
                onChanged: (value) => select(day, value),
              ),
            ],
            if (weekdays.length > 1) ...[
              gap(),
              label(
                'Выберите занятый день, чтобы поменять тренировки местами.',
                size: 13,
              ),
            ],
          ],
          if (diary.usesSport) ...[gap(), planCoverage(widget.plan)],
        ],
        bottom: action(
          'Подтвердить',
          ready ? confirmSchedule : null,
          accent: true,
        ),
      ),
    ),
  );

  List<Widget> cycleControls(TrainingCycle pattern) => [
    if (pattern.uniform) ...[
      label(
        'Дни программы чередуются по порядку. Интервал в 2 дня означает тренировку через день.',
      ),
      gap(),
      _DayCount(
        title: 'Интервал между тренировками',
        value: interval,
        min: 1,
        onChanged: (n) => setState(() => interval = n),
      ),
    ] else ...[
      label(
        'Укажите дни отдыха после каждой тренировки. После последнего дня цикл повторится.',
      ),
      for (final d in days) ...[
        gap(),
        _DayCount(
          title: widget.plan.dayName(d),
          value: rest[d]!,
          min: 0,
          onChanged: (n) => setState(() => rest[d] = n),
        ),
      ],
    ],
    section('Ближайшие тренировки'),
    box(
      Column(
        children: [
          for (final entry
              in pattern
                  .upcoming(start)
                  .take(days.length < 4 ? 4 : days.length + 1))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: label(
                      widget.plan.dayName(entry.key),
                      color: Colors.white,
                      bold: true,
                    ),
                  ),
                  gap(8),
                  Expanded(
                    child: label(
                      _calendarDate(entry.day),
                      align: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
    gap(8),
    label(
      'Цикл длится ${_days(pattern.length)}. Пропуски не сдвигают расписание.',
      size: 13,
    ),
  ];
}
