part of 'plans.dart';

String _date(int ms) {
  final day = civil(DateTime.fromMillisecondsSinceEpoch(ms));
  return day == today() ? "Сегодня" : stamp(day);
}

String _time(int ms) {
  final date = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(date.hour)}:${two(date.minute)}';
}

Widget _submit(String text, VoidCallback? save, String? error) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    if (error != null) ...[
      Semantics(liveRegion: true, child: label(error, color: red)),
      gap(Space.small),
    ],
    action(text, save, accent: true),
  ],
);

Widget markerPicker(Marker selected, ValueChanged<Marker> onChanged) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    heading(
      'Цветовая метка',
      const [
        'Без метки',
        'Серебристая',
        'Зелёная',
        'Жёлтая',
        'Оранжевая',
        'Красная',
      ][selected.index],
    ),
    LayoutBuilder(
      builder: (context, bounds) {
        final columns = bounds.maxWidth < Marker.values.length * Space.touch
            ? 3
            : Marker.values.length;
        return Wrap(
          runSpacing: Space.small,
          children: [
            for (final m in Marker.values)
              SizedBox(
                width: bounds.maxWidth / columns,
                height: Space.touch,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: const [
                    'Без метки',
                    'Серебристая',
                    'Зелёная',
                    'Жёлтая',
                    'Оранжевая',
                    'Красная',
                  ][m.index],
                  isSelected: m == selected,
                  onPressed: () => onChanged(m),
                  icon: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: m == selected
                          ? Border.all(color: Colors.white)
                          : null,
                    ),
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: m == Marker.none
                          ? AppColors.panel
                          : markerColor(m),
                      child: m == Marker.none
                          ? const Icon(
                              Icons.remove,
                              size: 18,
                              color: Colors.white,
                            )
                          : m == selected
                          ? const Icon(
                              Icons.check,
                              size: 16,
                              color: Colors.black,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  ],
);

Future<T?> _selectOption<T>(
  BuildContext context,
  String title,
  Map<T, String> options,
  T current,
) => showDialog<T>(
  context: context,
  builder: (c) => Dialog(
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(),
    insetPadding: const EdgeInsets.all(20),
    constraints: const BoxConstraints(maxWidth: 420),
    child: GlassPanel(
      raised: true,
      frosted: true,
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              namesRoute: true,
              header: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(title, style: Theme.of(c).textTheme.titleLarge),
              ),
            ),
            for (final entry in options.entries)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: Space.page,
                ),
                leading: Icon(
                  entry.key == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: entry.key == current ? orange : muted,
                ),
                title: Text(entry.value),
                onTap: () => close(c, entry.key),
              ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            TextButton(onPressed: () => close(c), child: const Text('Отмена')),
          ],
        ),
      ),
    ),
  ),
);

class _DetailsForm extends StatefulWidget {
  const _DetailsForm(this.plan, {this.day, required this.create});
  final Plan plan;
  final int? day;
  final bool create;
  @override
  State<_DetailsForm> createState() => _DetailsFormState();
}

class _DetailsFormState extends State<_DetailsForm> {
  late final plan = widget.plan.copy();
  bool get isDay => widget.day != null;
  late final info = !isDay
      ? plan.info
      : widget.create
      ? PlanInfo(_nextDayName())
      : plan.dayInfo[widget.day] ?? PlanInfo(plan.dayName(widget.day!));
  late final name = TextEditingController(text: info.name);
  late final description = TextEditingController(text: info.description);
  late int created = plan.createdAt ?? nowMs();
  bool busy = false;
  String? error;

  String _nextDayName() {
    var i = plan.days.length + 1;
    while (plan.dayInfo.values.any((d) => d.name == 'День №$i')) {
      i++;
    }
    return 'День №$i';
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Введите название');
      FocusScope.of(context).unfocus();
      return;
    }
    info.name = name.text.trim();
    info.description = description.text.trim();
    final result = plan.copy();
    if (isDay) {
      result.setDay(
        widget.day!,
        info.copy(),
        previous: widget.create ? null : widget.day,
      );
    } else {
      result.createdAt = created;
    }
    setState(() => busy = true);
    final ok = await store.change((j) => j.savePlanDraft(result));
    if (!mounted) return;
    if (ok) {
      close(context, widget.day ?? 0);
    } else {
      setState(() => busy = false);
    }
  }

  Future<void> chooseGoal() async {
    final choice = await _selectOption(context, 'Цель', {
      for (final g in PlanGoal.values) g.name: g.title,
      '': 'Без цели',
    }, plan.goal?.name ?? '');
    if (choice != null && mounted) {
      setState(
        () =>
            plan.goal = choice.isEmpty ? null : PlanGoal.values.byName(choice),
      );
    }
  }

  Future<void> chooseTime(bool calendar) async {
    final old = DateTime.fromMillisecondsSinceEpoch(created);
    if (calendar) {
      final picked = await pickDay(context, civil(old), max: 99999);
      if (picked == null || !mounted) return;
      final d = date(picked);
      setState(
        () => created = DateTime(
          d.year,
          d.month,
          d.day,
          old.hour,
          old.minute,
        ).millisecondsSinceEpoch,
      );
    } else {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(old),
      );
      if (time == null || !mounted) return;
      setState(
        () => created = DateTime(
          old.year,
          old.month,
          old.day,
          time.hour,
          time.minute,
        ).millisecondsSinceEpoch,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final button = !widget.create
        ? 'Сохранить'
        : isDay
        ? 'Добавить в программу'
        : 'Добавить в дневник';
    return page(
      isDay ? 'День' : 'Программа',
      [
        field(name, isDay ? 'Название дня' : 'Название программы'),
        gap(Space.field),
        field(description, 'Краткое описание', lines: 2),
        gap(),
        if (!isDay) ...[
          item(
            'Цель',
            chooseGoal,
            sub: plan.goal?.title ?? 'Не задана',
            icon: Icons.flag_outlined,
          ),
          const Divider(),
          section('Дата и время составления'),
          Wrap(
            spacing: Space.small,
            runSpacing: Space.small,
            children: [
              TextButton.icon(
                onPressed: () => chooseTime(true),
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(_date(created)),
              ),
              TextButton.icon(
                onPressed: () => chooseTime(false),
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(_time(created)),
              ),
            ],
          ),
        ],
        markerPicker(info.marker, (m) => setState(() => info.marker = m)),
      ],
      topPadding: Space.top,
      actions: [
        IconButton(
          tooltip: 'Готово',
          onPressed: busy ? null : save,
          icon: const Icon(Icons.check),
        ),
      ],
      bottom: _submit(button, busy ? null : save, error),
    );
  }
}

/// A session edits its own copy without changing the saved program.
Widget workoutExerciseForm({
  required Move initial,
  required ValueChanged<Exercise> onDetails,
  required Future<bool> Function(Move) onSave,
}) => _ExerciseForm(initial.ex, onSave, initial: initial, onDetails: onDetails);

class _ExerciseForm extends StatefulWidget {
  const _ExerciseForm(
    this.exercise,
    this.onSave, {
    this.initial,
    this.onDetails,
  });
  final Exercise exercise;
  final Future<bool> Function(Move) onSave;
  final Move? initial;
  final ValueChanged<Exercise>? onDetails;
  @override
  State<_ExerciseForm> createState() => _ExerciseFormState();
}

enum _Strategy {
  free('Не задано', 0),
  fixed('Одинаковая цель', 0),
  increasing('По возрастанию', 1),
  decreasing('По убыванию', -1);

  const _Strategy(this.label, this.step);
  final String label;
  final int step;
}

class _ExerciseFormState extends State<_ExerciseForm> {
  bool get session => widget.onDetails != null;
  late Exercise exercise = widget.exercise;

  String initialText(int? value, int fallback) {
    if (value != null && value > 0) return '$value';
    return session ? '' : '$fallback';
  }

  late final count = TextEditingController(
    text: initialText(widget.initial?.target, 3),
  );
  late final goal = TextEditingController(
    text: initialText(widget.initial?.goal, exercise.kind.timed ? 30 : 8),
  );
  late final settings = widget.initial?.settings ?? const SetPlan();
  late final rest = [settings.warm, settings.work, settings.finish];
  late _Strategy strategy = switch (settings.step) {
    1 => _Strategy.increasing,
    -1 => _Strategy.decreasing,
    _ when !session && (widget.initial?.target ?? 0) == 0 => _Strategy.free,
    _ => _Strategy.fixed,
  };
  late Marker marker = settings.marker;
  String? error;
  bool busy = false;
  static const stages = [
    'Разминочный подход',
    'Рабочий подход',
    'Завершение упражнения',
  ];

  @override
  void dispose() {
    count.dispose();
    goal.dispose();
    super.dispose();
  }

  Future<void> changeExercise() async {
    final e = await chooseExercise(context);
    if (e == null || !mounted) return;
    setState(() {
      if (e.kind.timed != exercise.kind.timed) {
        if (session) {
          goal.clear();
          strategy = _Strategy.fixed;
        } else {
          goal.text = e.kind.timed ? '30' : '8';
        }
      }
      exercise = e;
      error = null;
    });
  }

  Future<void> chooseRest(int index) async {
    final value = rest[index];
    final edit = TextEditingController(
      text: '${value == null || value == 0 ? diary.rest : value}',
    );
    String? warning;
    final seconds = await sheet<int>(
      context,
      stages[index],
      (c, update) => [
        item(
          'Авто',
          () => close(c, -1),
          sub: index == 0
              ? 'Без таймера после разминки'
              : diary.auto
              ? 'Из настроек · ${diary.rest} с'
              : 'В настройках таймер отключён',
        ),
        item('Без отдыха', () => close(c, 0)),
        gap(),
        field(edit, 'Отдых, с', number: true),
        if (warning != null) label(warning!, color: red),
        gap(),
        action('Применить', () {
          final n = int.tryParse(edit.text.trim());
          if (n == null || n < 5 || n > 3600) {
            warning = 'Введите от 5 до 3 600 секунд';
            update();
          } else {
            close(c, n);
          }
        }),
      ],
    );
    if (mounted && seconds != null) {
      setState(() => rest[index] = seconds == -1 ? null : seconds);
    }
  }

  void warn(String message) {
    setState(() => error = message);
    FocusScope.of(context).unfocus();
  }

  Future<void> save() async {
    if (busy) return;
    final free = strategy == _Strategy.free;
    final n = free ? 0 : int.tryParse(count.text.trim()) ?? 0;
    final v = free ? 0 : int.tryParse(goal.text.trim()) ?? 0;
    final step = strategy.step;
    final maxGoal = exercise.kind.timed ? 86400 : 10000;
    final noGoal = free || session && step == 0 && goal.text.trim().isEmpty;
    final noCount = free || noGoal && count.text.trim().isEmpty;
    if (!noCount && (n < 1 || n > 100)) {
      warn('Введите от 1 до 100 подходов');
      return;
    }
    final last = v + (n - 1) * step;
    if (!noGoal && (v < 1 || v > maxGoal || last < 1 || last > maxGoal)) {
      warn('Цель каждого подхода должна быть от 1 до $maxGoal');
      return;
    }
    setState(() => busy = true);
    final ok = await widget.onSave(
      Move(
        exercise,
        target: n,
        goal: v,
        settings: SetPlan(
          step: step,
          warm: rest[0],
          work: rest[1],
          finish: rest[2],
          marker: marker,
        ),
      ),
    );
    if (!mounted) return;
    if (ok) {
      close(context, true);
    } else {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => page(
    session ? 'Параметры' : 'Упражнение',
    [
      box(
        item(
          exercise.name,
          session ? () => widget.onDetails!(exercise) : changeExercise,
          leading: ExercisePhoto(exercise, size: 44),
          sub: '${exercise.muscle} · ${exercise.gear}',
          tail: session
              ? IconButton(
                  tooltip: 'Заменить упражнение',
                  onPressed: busy ? null : changeExercise,
                  icon: const Icon(Icons.swap_horiz_rounded, color: orange),
                )
              : const Icon(Icons.edit_outlined, color: muted),
        ),
        padding: 5,
      ),
      gap(),
      if (session)
        label(
          'Настройки действуют только в этой тренировке. Нажмите на название, чтобы открыть карточку упражнения.',
          size: 13,
        ),
      item('Стратегия выполнения', () async {
        final result = await _selectOption(context, 'Стратегия выполнения', {
          for (final option in _Strategy.values)
            if (!session || option != _Strategy.free) option: option.label,
        }, strategy);
        if (result != null && mounted) {
          setState(() {
            strategy = result;
            error = null;
          });
        }
      }, sub: strategy.label),
      if (strategy.step != 0)
        label(
          'Каждый следующий рабочий подход меняет цель на ${strategy.step == 1 ? "+1" : "−1"} ${exercise.kind.timed ? "с" : "повтор"}.',
        ),
      if (strategy != _Strategy.free) ...[
        gap(),
        field(count, 'Рабочие подходы', number: true),
        gap(),
        field(
          goal,
          exercise.kind.timed ? 'Секунды' : 'Повторения',
          number: true,
        ),
      ],
      if (session && strategy.step == 0) ...[
        gap(8),
        label('Для свободной записи оставьте оба поля пустыми.', size: 13),
      ],

      section('Отдых после'),
      contentPanel(
        child: Column(
          children: [
            for (final (i, stage) in stages.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                title: Text(stage, style: const TextStyle(fontSize: 15)),
                onTap: () => chooseRest(i),
                trailing: label(switch (rest[i]) {
                  null => 'Авто',
                  0 => 'Выкл.',
                  final n => '$n с',
                }, color: rest[i] == null ? muted : orange),
              ),
            ],
          ],
        ),
      ),
      section('Меры измерения'),
      label(switch (exercise.kind) {
        Format.weight => 'Вес (${diary.unit}) и повторения',
        Format.body => 'Повторения и дополнительный вес (${diary.unit})',
        Format.assist => 'Противовес (${diary.unit}) и повторения',
        Format.time => 'Время в секундах',
        Format.carry => 'Вес (${diary.unit}) и время в секундах',
      }),
      markerPicker(marker, (v) => setState(() => marker = v)),
    ],
    actions: [
      IconButton(
        tooltip: 'Готово',
        onPressed: busy ? null : save,
        icon: const Icon(Icons.check),
      ),
    ],
    bottom: _submit(
      session
          ? 'Сохранить изменения'
          : widget.initial == null
          ? 'Добавить в день'
          : 'Сохранить',
      busy ? null : save,
      error,
    ),
  );
}
