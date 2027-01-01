part of 'plans.dart';

String _date(int ms) {
  final day = civil(DateTime.fromMillisecondsSinceEpoch(ms));
  return day == today() ? "Сегодня" : stamp(day);
}

String _time(int ms) {
  final date = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(date.hour)}:${two(date.minute)}';
}

String markerName(Marker m) => const [
  'Без метки',
  'Серебристая',
  'Зелёная',
  'Жёлтая',
  'Оранжевая',
  'Красная',
][m.index];

Widget markerPicker(Marker selected, ValueChanged<Marker> onChanged) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    heading('Цветовая метка', markerName(selected)),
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
                  tooltip: markerName(m),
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
  barrierColor: GlassStyle.of(context).barrier(),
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
  const _DetailsForm(this.plan, {this.day, required this.create, this.draft});
  final _Draft? draft;
  final Plan plan;
  final int? day;
  final bool create;
  @override
  State<_DetailsForm> createState() => _DetailsFormState();
}

class _DetailsFormState extends State<_DetailsForm> {
  late final plan = widget.plan.copy();
  late int? weekday = widget.day;
  bool get isDay => widget.day != null;
  late final info = !isDay
      ? plan.info
      : widget.create
      ? PlanInfo(_nextDayName())
      : plan.dayInfo[widget.day] ?? PlanInfo(plan.dayName(widget.day!));
  late final name = TextEditingController(text: info.name);
  late final description = TextEditingController(text: info.description);
  late int? created =
      plan.createdAt ?? (widget.create && !isDay ? nowMs() : null);
  final nameFocus = FocusNode();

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
    nameFocus.dispose();

    name.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> save({bool copy = false}) async {
    if (busy) return;
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Введите название');

      nameFocus.requestFocus();
      return;
    }
    info.name = name.text.trim();
    info.description = description.text.trim();
    final result = plan.copy();
    if (isDay) {
      result.setDay(
        weekday!,
        info.copy(),
        previous: widget.create ? null : widget.day,
      );
    } else {
      result.createdAt = created;
    }
    setState(() => busy = true);
    final draft = widget.draft;
    final ok = copy
        ? await store.change(
            (j) => j.finishPlan(result, today(), select: false),
          )
        : draft == null
        ? await store.change((j) => j.savePlanDraft(result))
        : await draft.persist(result);
    if (!mounted) return;
    if (ok) {
      close(context, copy ? -1 : weekday ?? 0);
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
    final old = DateTime.fromMillisecondsSinceEpoch(created ?? nowMs());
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
    final original = widget.draft?.original;
    final button = !widget.create
        ? 'Сохранить'
        : isDay
        ? 'Добавить в программу'
        : 'Создать черновик';
    return page(
      isDay ? 'День' : 'Программа',
      [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: name,
              focusNode: nameFocus,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: isDay ? 'Название дня' : 'Название программы',
                errorText: error,
                errorMaxLines: 3,
              ),
              onChanged: (v) {
                if (error != null && v.trim().isNotEmpty) {
                  setState(() => error = null);
                }
              },
            ),
            gap(Space.field),
            if (isDay &&
                widget.create &&
                plan.cycle == null &&
                original != null &&
                diary.hasSchedule(original)) ...[
              label('День недели'),
              gap(Space.inset),
              GlassSegments<int>(
                options: {for (final (i, name) in week.indexed) i + 1: name},
                value: weekday,
                disabled: plan.days.keys.toSet(),
                onChanged: (v) => setState(() => weekday = v),
              ),
              gap(Space.field),
            ],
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
              ExpansionTile(
                title: const Text('Подробности'),
                tilePadding: EdgeInsets.zero,
                children: [
                  section('Дата и время составления'),
                  Wrap(
                    spacing: Space.small,
                    runSpacing: Space.small,
                    children: [
                      TextButton.icon(
                        onPressed: () => chooseTime(true),
                        icon: const Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                        label: Text(
                          created == null ? 'Указать дату' : _date(created!),
                        ),
                      ),
                      if (created != null)
                        TextButton.icon(
                          onPressed: () => chooseTime(false),
                          icon: const Icon(Icons.schedule, size: 18),
                          label: Text(_time(created!)),
                        ),
                    ],
                  ),
                ],
              ),
              if (widget.draft?.original != null && plan.ready)
                TextButton(
                  onPressed: busy ? null : () => save(copy: true),
                  child: const Text('Создать копию'),
                ),
            ],
            markerPicker(info.marker, (m) => setState(() => info.marker = m)),
          ],
        ),
      ],
      topPadding: Space.top,
      actions: [
        IconButton(
          tooltip: 'Готово',
          onPressed: busy ? null : save,
          icon: const Icon(Icons.check),
        ),
      ],
      bottom: action(button, busy ? null : save, accent: true),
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
    this.otherSets = 0,
  });
  final int otherSets;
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

Widget _targets(Move m) {
  final color = markerColor(m.settings.marker);
  if (m.settings.step == 0 || m.target == 0) {
    return label(m.target == 0 ? 'Без цели' : m.prescription, color: color);
  }
  final unit = m.ex.kind.timed
      ? 'с'
      : plural(
          m.goalAt(m.target - 1),
          'повторение',
          'повторения',
          'повторений',
        );
  final values = '${List.generate(m.target, m.goalAt).join(", ")} $unit';
  if (m.target <= 4) return label(values, color: color);
  return ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: label(
      '${m.goal} → ${m.goalAt(m.target - 1)} $unit · шаг ${m.settings.step > 0 ? "+1" : "−1"}',
      color: color,
    ),
    children: [label(values)],
  );
}

String _formatOf(Format kind) => switch (kind) {
  Format.weight => 'Вес, ${diary.unit} · Повторения',
  Format.body => 'Доп. вес, ${diary.unit} · Повторения',
  Format.assist => 'Противовес, ${diary.unit} · Повторения',
  Format.time => 'Секунды',
  Format.carry => 'Вес, ${diary.unit} · Секунды',
};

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
  final restSeconds = FocusNode();
  final restRows = List.generate(stages.length, (_) => FocusNode());
  late _Strategy strategy = switch (settings.step) {
    1 => _Strategy.increasing,
    -1 => _Strategy.decreasing,
    _ when !session && (widget.initial?.target ?? 0) == 0 => _Strategy.free,
    _ => _Strategy.fixed,
  };
  late Marker marker = settings.marker;
  final countFocus = FocusNode(), goalFocus = FocusNode();
  bool checking = false;
  bool busy = false;
  static const stages = [
    'Разминочный подход',
    'Рабочий подход',
    'Завершение упражнения',
  ];

  @override
  void dispose() {
    restSeconds.dispose();
    for (final row in restRows) {
      row.dispose();
    }
    countFocus.dispose();
    goalFocus.dispose();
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
      checking = false;
    });
  }

  Future<void> chooseRest(int index) async {
    final value = rest[index];
    FocusScope.of(context).unfocus();
    final input = GlobalKey<FormFieldState<String>>();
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
        TextFormField(
          key: input,
          focusNode: restSeconds,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          initialValue: '${value == null || value == 0 ? diary.rest : value}',
          decoration: const InputDecoration(
            labelText: 'Отдых, с',
            errorMaxLines: 4,
          ),
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: (s) {
            final raw = (s ?? '').trim();
            if (raw.isEmpty) return 'Укажите время в секундах';
            final seconds = int.tryParse(raw, radix: 10);
            if (seconds == 0) {
              return 'Чтобы отключить таймер, выберите „Без отдыха“';
            }
            return seconds == null || seconds < 5 || seconds > 3600
                ? 'Введите от 5 до 3 600 секунд'
                : null;
          },
        ),
        gap(),
        action('Применить', () {
          final field = input.currentState!;
          if (field.validate()) {
            close(c, int.parse(field.value!.trim(), radix: 10));
          } else {
            restSeconds.requestFocus();
          }
        }),
      ],
    );
    if (!mounted) return;
    restRows[index].requestFocus();
    if (seconds != null) {
      setState(() => rest[index] = seconds == -1 ? null : seconds);
    }
  }

  int get n => strategy == _Strategy.free
      ? 0
      : int.tryParse(count.text.trim(), radix: 10) ?? 0;
  int get v => strategy == _Strategy.free
      ? 0
      : int.tryParse(goal.text.trim(), radix: 10) ?? 0;
  bool get noGoal =>
      strategy == _Strategy.free ||
      session && strategy.step == 0 && goal.text.trim().isEmpty;
  bool get badCount =>
      strategy != _Strategy.free &&
      !(noGoal && count.text.trim().isEmpty) &&
      (n < 1 || n > 100);
  int get limit => exercise.kind.timed ? 86400 : 10000;
  int get totalSets => widget.otherSets + (strategy == _Strategy.free ? 1 : n);
  bool get badGoal {
    final last = v + (n - 1) * strategy.step;
    return !noGoal &&
        (v < 1 || v > limit || !badCount && (last < 1 || last > limit));
  }

  Move get proposed => Move(
    exercise,
    target: n,
    goal: v,
    settings: SetPlan(
      step: strategy.step,
      warm: rest[0],
      work: rest[1],
      finish: rest[2],
      marker: marker,
    ),
  );
  Widget number(
    TextEditingController edit,
    FocusNode focus,
    String text,
    String? error,
  ) => TextField(
    controller: edit,
    focusNode: focus,
    keyboardType: TextInputType.number,
    textInputAction: edit == count
        ? TextInputAction.next
        : TextInputAction.done,
    onTap: () => edit.selection = TextSelection(
      baseOffset: 0,
      extentOffset: edit.text.length,
    ),
    decoration: InputDecoration(
      labelText: text,
      errorText: checking ? error : null,
      errorMaxLines: 5,
    ),
    onChanged: (_) => setState(() {}),
  );
  Future<void> save() async {
    if (busy) return;
    if (badCount || badGoal) {
      setState(() => checking = true);
      (badCount ? countFocus : goalFocus).requestFocus();
      return;
    }
    setState(() => busy = true);
    final ok = await widget.onSave(proposed);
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
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          box(
            item(
              exercise.name,
              session ? () => widget.onDetails!(exercise) : changeExercise,
              leading: ExercisePhoto(exercise, size: 44),
              sub:
                  '${exercise.muscle} · ${exercise.gear}\n${_formatOf(exercise.kind)}',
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
            final result =
                await _selectOption(context, 'Стратегия выполнения', {
                  for (final option in _Strategy.values)
                    if (!session || option != _Strategy.free)
                      option: option.label,
                }, strategy);
            if (result != null && mounted) {
              setState(() {
                strategy = result;
                checking = false;
              });
            }
          }, sub: strategy.label),
          if (strategy == _Strategy.free || !badCount && !badGoal && !noGoal)
            _targets(proposed),
          if (strategy != _Strategy.free) ...[
            gap(),
            number(
              count,
              countFocus,
              'Рабочие подходы',
              badCount ? 'От 1 до 100 подходов' : null,
            ),
            gap(),
            number(
              goal,
              goalFocus,
              strategy.step != 0
                  ? (exercise.kind.timed
                        ? 'Первый подход, с'
                        : 'Первый подход, повт.')
                  : exercise.kind.timed
                  ? 'Секунды'
                  : 'Повторения',
              badGoal
                  ? (exercise.kind.timed
                        ? 'В каждом подходе от 1 до 86 400 секунд'
                        : 'В каждом подходе от 1 до 10 000 повторов')
                  : null,
            ),
          ],
          if (session && strategy.step == 0) ...[
            gap(8),
            label('Для свободной записи оставьте оба поля пустыми.', size: 13),
          ],
          if (!session && diary.current != null && !badCount && totalSets < 3)
            Padding(
              padding: const EdgeInsets.only(top: Space.small),
              child: label(planThresholds(totalSets), size: 13),
            ),

          section('Отдых после'),
          contentPanel(
            child: Column(
              children: [
                for (final (i, stage) in stages.indexed) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    title: Text(stage, style: const TextStyle(fontSize: 15)),
                    focusNode: restRows[i],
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
          markerPicker(marker, (v) => setState(() => marker = v)),
        ],
      ),
    ],
    actions: [
      IconButton(
        tooltip: 'Готово',
        onPressed: busy ? null : save,
        icon: const Icon(Icons.check),
      ),
    ],
    bottom: action(
      session
          ? 'Сохранить изменения'
          : widget.initial == null
          ? 'Добавить в день'
          : 'Сохранить',
      busy ? null : save,
      accent: true,
    ),
  );
}
