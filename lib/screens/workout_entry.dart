import '../ui.dart';

/// A suggested entry is only a starting point. The workout owns all writes.
class WorkoutEntry extends StatefulWidget {
  const WorkoutEntry({
    super.key,
    required this.move,
    this.initial,
    this.suggestionId,
    required this.editing,
    required this.onSave,
    this.onDelete,
  }) : assert(!editing || initial != null);

  final Move move;
  final Entry? initial;
  final String? suggestionId;
  final bool editing;
  final Future<bool> Function(Entry) onSave;
  final Future<bool> Function()? onDelete;

  @override
  State<WorkoutEntry> createState() => _WorkoutEntryState();
}

class _WorkoutEntryState extends State<WorkoutEntry> {
  Format get format => widget.move.ex.kind;
  final weight = TextEditingController();
  final count = TextEditingController();
  final note = TextEditingController();
  bool lb = diary.lb;
  bool busy = false, warm = false, assisted = false, control = false;
  Effort? effort;
  String? error;
  TextEditingController? _invalid;
  final _message = GlobalKey();

  void _reportInputError(TextEditingController field, String message) {
    setState(() {
      _invalid = field;
      error = message;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _message.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, alignment: .5);
      }
    });
  }

  // Only working sets count towards a per-set target. For an edit, ignore
  // later rows and the row being edited.
  int get goal {
    final m = widget.move;
    final index = widget.editing
        ? m.sets
              .takeWhile((a) => a != widget.initial)
              .where((a) => !a.warm)
              .length
        : m.work.length;
    return index < m.target ? m.goalAt(index) : 0;
  }

  @override
  void initState() {
    super.initState();
    final old = widget.initial;
    if (old == null) {
      final last = widget.move.work.where((a) => !a.assisted).lastOrNull;
      if (last != null && last.g > 0) weight.text = mass(last.g, lb);
      if (goal > 0) {
        count.text = '$goal';
      } else if (last != null) {
        count.text = '${format.timed ? last.seconds : last.reps}';
      }
      return;
    }
    if (old.g > 0) weight.text = mass(old.g, lb);
    count.text = '${format.timed ? old.seconds : old.reps}';
    warm = old.warm;
    effort = old.effort;
    assisted = old.assisted;
    if (widget.editing) {
      control = old.control;
      note.text = old.note;
    }
  }

  @override
  void dispose() {
    weight.dispose();
    count.dispose();
    note.dispose();
    super.dispose();
  }

  int? get load => weight.text.trim().isEmpty ? 0 : grams(weight.text, lb);
  int get quantity => int.tryParse(count.text.trim(), radix: 10) ?? 0;
  String get unit => lb ? 'фунт.' : 'кг';
  String display(int g) => '${mass(g, lb)} $unit';

  Entry readEntry() => Entry(
    legacyStrength: widget.editing && widget.initial!.legacyStrength,
    suggestionId: widget.editing
        ? widget.initial!.suggestionId
        : widget.suggestionId,
    g: load ?? -1,
    reps: format.timed ? 0 : quantity,
    seconds: format.timed ? quantity : 0,
    warm: warm,
    effort: warm ? null : effort,
    assisted: assisted,
    control: control,
    note: note.text.trim(),
    at: widget.editing ? widget.initial!.at : null,
  );

  void changeUnit(bool value) {
    if (value == lb) return;
    final g = load;
    if (g == null) {
      _reportInputError(weight, 'Проверьте вес перед сменой единицы');
      return;
    }
    setState(() {
      lb = value;
      if (weight.text.isNotEmpty) weight.text = mass(g, lb);
      error = null;
    });
  }

  Future<void> commit({bool remove = false}) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    final entry = readEntry();
    if (!remove && !entry.valid(format)) {
      final invalidWeight =
          load == null ||
          (entry.g == 0 && format != Format.body && format != Format.time);
      _reportInputError(
        invalidWeight ? weight : count,
        control
            ? 'Для контроля нужны вес и 1–10 повторов'
            : invalidWeight
            ? 'Проверьте вес. Максимум — ${display(2000000)}'
            : format.timed
            ? 'Введите от 1 до 86 400 целых секунд'
            : 'Введите от 1 до 10 000 целых повторов',
      );
      return;
    }
    if (remove) {
      if (!await confirm(context, 'Удалить подход?', yes: 'Удалить') ||
          !mounted ||
          busy) {
        return;
      }
    }
    setState(() => busy = true);
    final ok = remove ? await widget.onDelete!() : await widget.onSave(entry);
    if (!mounted) return;
    if (ok) {
      close(context);
    } else {
      setState(() {
        busy = false;
        _invalid = null;
        error = 'Не удалось сохранить изменения. Повторите попытку.';
      });
    }
  }

  Widget number(TextEditingController edit, String caption) {
    final decimal = edit == weight;
    void adjust(int delta) {
      final current = decimal ? parse(edit.text) ?? 0 : quantity;
      final next = current + delta;
      if (next < 0) return;
      final value = decimal ? numText(next, 3) : '$next';
      if (decimal
          ? grams(value, lb) == null
          : next > (format.timed ? 86400 : 10000)) {
        return;
      }
      setState(() {
        edit.text = value;
        error = null;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (decimal)
          PopupMenuButton<bool>(
            tooltip: 'Единица веса',
            initialValue: lb,
            onSelected: changeUnit,
            itemBuilder: (_) => const [
              PopupMenuItem(value: false, child: Text('Килограммы')),
              PopupMenuItem(value: true, child: Text('Фунты')),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: label(
                    '$caption, $unit',
                    color: Colors.white,
                    bold: true,
                  ),
                ),
                const Icon(Icons.arrow_drop_down, color: muted),
              ],
            ),
          )
        else
          label(caption, color: Colors.white, bold: true),
        Row(
          children: [
            IconButton(
              tooltip: 'Уменьшить · $caption',
              onPressed: () => adjust(-1),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.panel,
                minimumSize: const Size.square(48),
              ),
              icon: const Icon(Icons.remove_rounded),
            ),
            Expanded(
              child: Semantics(
                label: decimal ? '$caption, $unit' : caption,
                child: TextField(
                  controller: edit,
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: decimal,
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  onTap: () => edit.selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: edit.text.length,
                  ),
                  textInputAction: decimal
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onChanged: (_) => setState(() => error = null),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 6),
                    hintText: '0',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Увеличить · $caption',
              onPressed: () => adjust(1),
              color: orange,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.panel,
                minimumSize: const Size.square(48),
              ),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        if (_invalid == edit && error != null)
          Semantics(
            key: _message,
            liveRegion: true,
            child: label(error!, color: red),
          ),
      ],
    );
  }

  Widget effortSelector() {
    final selected = warm ? -1 : effort?.index ?? -2;
    Widget option(int index, String name) {
      final active = selected == index;
      return Semantics(
        selected: active,
        inMutuallyExclusiveGroup: true,
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            backgroundColor: active ? orange.withValues(alpha: .21) : null,
            foregroundColor: active ? orange : muted,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () => setState(() {
            warm = index == -1 && !warm;
            if (warm) control = false;
            effort = index < 0 || index == effort?.index
                ? null
                : Effort.values[index];
            error = null;
          }),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (active) ...[const Icon(Icons.check_rounded), gap(5)],
              Flexible(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final vertical = MediaQuery.textScalerOf(context).scale(16) > 20;
    return box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          option(-1, 'Разминка'),
          const Divider(),
          if (vertical)
            for (final e in Effort.values) option(e.index, e.title)
          else
            for (int r = 0; r < 2; r++) ...[
              if (r > 0) const Divider(),
              IntrinsicHeight(
                child: Row(
                  children: [
                    for (final e in Effort.values.skip(2 * r).take(2)) ...[
                      if (e.index.isOdd) const VerticalDivider(width: 6),
                      Expanded(child: option(e.index, e.title)),
                    ],
                  ],
                ),
              ),
            ],
        ],
      ),
      padding: 5,
    );
  }

  Widget metrics(Entry entry) {
    final valid = entry.valid(format);
    final best = entry.best;
    return box(
      format == Format.weight
          ? split(
              metricCell(
                'Тоннаж',
                valid && !warm ? display(entry.g * entry.reps) : '—',
              ),
              metricCell(
                'Расчётный 1ПМ',
                valid && best != null ? display(best) : '—',
              ),
            )
          : metricCell(
              format.timed ? 'Время' : 'Повторения',
              !valid
                  ? '—'
                  : format.timed
                  ? clock(entry.seconds)
                  : '${entry.reps}',
            ),
      padding: 13,
    );
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.move.ex;
    final caption = widget.editing ? 'Сохранить' : 'Добавить подход';
    return PopScope(
      canPop: !busy,
      child: AbsorbPointer(
        absorbing: busy,
        child: page(
          'Подход',
          [
            // Keep the numeric fields mounted so an error can scroll back
            // to them even when the comment is focused on a small phone.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                metric(exercise.name, size: 22),
                gap(3),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    label(
                      [
                        'Подход ${widget.editing ? widget.move.sets.indexOf(widget.initial!) + 1 : widget.move.sets.length + 1}${widget.move.target > 0 ? ' из ${widget.move.target}' : ''}',
                        if (goal > 0)
                          'Цель $goal ${format.timed ? 'с' : 'повт.'}',
                      ].join('  ·  '),
                    ),
                    if (goal > 0 && !warm)
                      label(
                        '${readEntry().valid(format) ? quantity : '—'} / $goal${format.timed ? ' с' : ''}',
                        color: quantity >= goal ? green : muted,
                      ),
                  ],
                ),
                gap(16),
                box(
                  Column(
                    children: [
                      if (format != Format.time) ...[
                        number(weight, switch (format) {
                          Format.body => 'Доп. вес',
                          Format.assist => 'Помощь',
                          _ => 'Вес',
                        }),
                        const Divider(height: 12),
                      ],
                      number(count, format.timed ? 'Секунды' : 'Повторения'),
                    ],
                  ),
                  padding: 9,
                ),
                heading('Усилие', 'Один вариант'),
                effortSelector(),
                if (!format.timed && format != Format.assist)
                  CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('С помощью или неполный'),
                    value: assisted,
                    onChanged: (v) => setState(() {
                      assisted = v!;
                      if (assisted) control = false;
                      error = null;
                    }),
                  ),
                if (widget.editing &&
                    widget.initial!.legacyStrength &&
                    lifts.containsKey(exercise.id) &&
                    !warm &&
                    !assisted)
                  CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Контрольный подход'),
                    subtitle: const Text('Сопоставим с прошлой проверкой силы'),
                    value: control,
                    onChanged: (v) => setState(() {
                      control = v!;
                      error = null;
                    }),
                  ),

                metrics(readEntry()),
                gap(18),
                field(note, 'Комментарий'),
                if (widget.editing && widget.onDelete != null)
                  TextButton(
                    onPressed: busy ? null : () => commit(remove: true),
                    child: label('Удалить подход', color: red),
                  ),
              ],
            ),
          ],
          actions: [
            IconButton(
              tooltip: caption,
              onPressed: busy ? null : commit,
              icon: const Icon(Icons.check_rounded, color: orange),
            ),
          ],
          bottom: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_invalid == null && error != null) ...[
                Semantics(liveRegion: true, child: label(error!, color: red)),
                gap(6),
              ],
              action(
                caption,
                busy ? null : commit,
                accent: true,
                icon: widget.editing ? Icons.check : Icons.add,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
