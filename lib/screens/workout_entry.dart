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
      setState(() => error = 'Проверьте вес перед сменой единицы');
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
      setState(() {
        error = control
            ? 'Для контроля нужны вес и 1–10 повторов'
            : load == null ||
                  (entry.g == 0 &&
                      format != Format.body &&
                      format != Format.time)
            ? 'Проверьте вес. Максимум — ${display(2000000)}'
            : format.timed
            ? 'Введите от 1 до 86 400 целых секунд'
            : 'Введите от 1 до 10 000 целых повторов';
      });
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
                    fontSize: 24,
                    fontWeight: FontWeight.w500,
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
              icon: const Icon(Icons.add_rounded),
            ),
          ],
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
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name,
              style: const TextStyle(
                fontFamily: 'Roboto',
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    return GlassPanel(
      padding: const EdgeInsets.all(3),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final small =
              bounds.maxWidth < 320 ||
              MediaQuery.textScalerOf(context).scale(13) > 15;
          return Column(
            children: [
              if (small)
                SizedBox(width: double.infinity, child: option(-1, 'Разминка')),
              Row(
                children: [
                  if (!small) Expanded(flex: 12, child: option(-1, 'Разминка')),
                  for (final e in Effort.values)
                    Expanded(
                      flex: 10,
                      child: option(
                        e.index,
                        e == Effort.maximum ? 'Макс.' : e.title,
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget metrics(Entry entry) {
    final valid = entry.valid(format);
    final target = goal;
    final best = entry.best;
    return box(
      Column(
        children: [
          if (format == Format.weight) ...[
            stat(
              'Тоннаж',
              valid && !warm ? display(entry.g * entry.reps) : '—',
            ),
            stat('Расчётный 1ПМ', valid && best != null ? display(best) : '—'),
          ] else if (format.timed)
            stat('Время', valid ? clock(entry.seconds) : '—')
          else
            stat('Повторения', valid ? '${entry.reps}' : '—'),
          if (target > 0 && !warm)
            stat(
              'Цель подхода',
              '${valid ? quantity : "—"} / $target${format.timed ? " с" : ""}',
              color: valid && quantity >= target ? green : null,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.move.ex;
    final caption = widget.editing ? 'Сохранить' : 'Добавить в упражнение';
    return PopScope(
      canPop: !busy,
      child: AbsorbPointer(
        absorbing: busy,
        child: page(
          'Подход',
          [
            title(exercise.name),
            if (exercise.info.isNotEmpty) ...[
              gap(4),
              label(exercise.info, size: 13),
            ],
            gap(),
            box(
              Column(
                children: [
                  if (format != Format.time) ...[
                    number(weight, switch (format) {
                      Format.body => 'Доп. вес',
                      Format.assist => 'Помощь',
                      _ => 'Вес',
                    }),
                    const Divider(height: 18),
                  ],
                  number(count, format.timed ? 'Секунды' : 'Повторы'),
                ],
              ),
              padding: 14,
            ),
            section('Усилие'),
            effortSelector(),
            if (!format.timed && format != Format.assist)
              CheckboxListTile(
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
                contentPadding: EdgeInsets.zero,
                title: const Text('Контрольный подход'),
                subtitle: const Text('Сопоставим с прошлой проверкой силы'),
                value: control,
                onChanged: (v) => setState(() {
                  control = v!;
                  error = null;
                }),
              ),
            section('Статистика'),
            metrics(readEntry()),
            gap(18),
            field(note, 'Комментарий', lines: 2),
            if (widget.editing && widget.onDelete != null)
              TextButton(
                onPressed: busy ? null : () => commit(remove: true),
                child: label('Удалить подход', color: red),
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
              if (error != null) ...[label(error!, color: red), gap(6)],
              action(caption, busy ? null : commit),
            ],
          ),
        ),
      ),
    );
  }
}
