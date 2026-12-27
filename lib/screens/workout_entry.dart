import '../domain/elo_scale.dart';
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
  final equipment = TextEditingController();
  Cable cable = Cable.unknown;
  bool bothSides = false;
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
  int get workIndex {
    final m = widget.move;
    return widget.editing
        ? m.sets
              .takeWhile((a) => a != widget.initial)
              .where((a) => !a.warm)
              .length
        : m.work.length;
  }

  @override
  void initState() {
    super.initState();
    final old = widget.initial;
    final previous =
        old ?? widget.move.work.where((a) => !a.assisted).lastOrNull;
    if (previous != null) {
      cable = previous.cable;
      equipment.text = previous.equipment;
    }
    if (old == null) {
      final goal = widget.move.goalAt(workIndex);
      if (previous != null && (previous.g > 0 || format == Format.body)) {
        weight.text = mass(previous.g, lb);
      }
      if (goal > 0) {
        count.text = '$goal';
      } else if (previous != null) {
        count.text = '${format.timed ? previous.seconds : previous.reps}';
      }
      return;
    }
    if (old.g > 0 || format == Format.body) weight.text = mass(old.g, lb);
    count.text = '${format.timed ? old.seconds : old.reps}';
    warm = old.warm;
    effort = old.effort;
    assisted = old.assisted;
    if (widget.editing) {
      bothSides = old.bothSides;
      control = old.control;
      note.text = old.note;
    }
  }

  @override
  void dispose() {
    weight.dispose();
    count.dispose();
    note.dispose();
    equipment.dispose();
    super.dispose();
  }

  int? get load => weight.text.trim().isEmpty ? 0 : grams(weight.text, lb);
  int get quantity => int.tryParse(count.text.trim(), radix: 10) ?? 0;
  String get unit => lb ? 'фунт.' : 'кг';
  String display(int g) => '${mass(g, lb)} $unit';

  Entry readEntry() => Entry(
    legacyStrength: widget.editing && widget.initial!.legacyStrength,
    eloV2: !widget.editing || widget.initial!.eloV2,
    cable: cable,
    bothSides: bothSides,
    equipment: equipment.text.trim(),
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
    if (!remove &&
        store.sport != null &&
        format == Format.body &&
        sportLifts.containsKey(widget.move.ex.id) &&
        weight.text.trim().isEmpty) {
      _reportInputError(weight, 'Укажите добавочный вес. Без груза введите 0.');
      return;
    }
    if (!remove && !entry.valid(format)) {
      final invalidWeight =
          load == null ||
          (entry.g == 0 && format != Format.body && format != Format.time);
      _reportInputError(
        invalidWeight ? weight : count,
        control && entry.legacyStrength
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

  static const _numberStyle = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  Widget numberPanel() => LayoutBuilder(
    builder: (context, bounds) {
      final loadName = switch (format) {
        Format.body => 'Доп. вес',
        Format.assist => 'Помощь',
        _ => 'Вес',
      };
      final countName = format.timed ? 'Секунды' : 'Повторения';
      final hasLoad = format != Format.time;
      // The 402 dp design uses a more rounded panel and full-size circles.
      final wide = bounds.maxWidth >= 402 - 2 * Space.page;
      const caption = TextStyle(fontSize: 14);
      // Both rows share the same columns, even when only one value is long.
      final room = bounds.maxWidth - 2 * (Space.field + Space.touch);
      final nameWidth = [
        room * 1.15 / 2.15,
        textWidth(context, countName, caption) + Space.small,
        if (hasLoad)
          textWidth(context, '$loadName, $unit', caption) + 16 + Space.small,
      ].reduce((a, b) => a > b ? a : b);
      final fieldWidth = room - nameWidth;
      // Keep space for the caret. Long fractional loads may use smaller
      // digits, but enlarged system text should reflow instead of shrinking.
      final values = ['0000', if (hasLoad) weight.text, count.text];
      bool fits(TextStyle style) =>
          values.every((s) => textWidth(context, s, style) + 6 <= fieldWidth);
      final style = [
        _numberStyle,
        if (MediaQuery.textScalerOf(context).scale(26) <= 26) ...[
          _numberStyle.copyWith(fontSize: 21),
          _numberStyle.copyWith(fontSize: 16),
        ],
      ].where(fits).firstOrNull;
      Widget row(TextEditingController edit, String name) => number(
        edit,
        name,
        nameWidth: style == null ? null : nameWidth,
        diameter: wide ? 48 : 42,
        style: style ?? _numberStyle,
      );

      return box(
        Column(
          children: [
            if (hasLoad) ...[
              row(weight, loadName),
              const Divider(
                height: 1,
                indent: Space.page,
                endIndent: Space.page,
              ),
            ],
            row(count, countName),
          ],
        ),
        padding: 0,
        radius: wide ? 26 : 15,
        colors: AppColors.calendarGradient,
      );
    },
  );

  Widget number(
    TextEditingController edit,
    String caption, {
    required double? nameWidth,
    required double diameter,
    required TextStyle style,
  }) {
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

    final name = decimal ? '$caption, $unit' : caption;
    final text = label(name);
    final heading = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.inset),
      child: decimal
          ? PopupMenuButton<bool>(
              tooltip: 'Единица веса',
              initialValue: lb,
              onSelected: changeUnit,
              itemBuilder: (_) => const [
                PopupMenuItem(value: false, child: Text('Килограммы')),
                PopupMenuItem(value: true, child: Text('Фунты')),
              ],
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: Space.touch,
                  minHeight: Space.touch,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: text),
                    const Icon(Icons.expand_more, color: muted, size: 16),
                  ],
                ),
              ),
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Space.touch),
              child: Align(alignment: Alignment.centerLeft, child: text),
            ),
    );
    Widget step(int delta) => IconButton(
      tooltip: '${delta < 0 ? 'Уменьшить' : 'Увеличить'} · $caption',
      onPressed: () => adjust(delta),
      color: delta < 0 ? muted : orange,
      style: IconButton.styleFrom(
        side: const BorderSide(color: Colors.white24),
        backgroundColor: AppColors.panel,
        minimumSize: Size.zero,
        fixedSize: Size.square(diameter),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        padding: EdgeInsets.zero,
      ),
      icon: Icon(delta < 0 ? Icons.remove_rounded : Icons.add_rounded),
    );

    return Container(
      constraints: const BoxConstraints(minHeight: 80),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.field,
        vertical: Space.small,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (nameWidth == null) heading,
          Row(
            children: [
              if (nameWidth != null) SizedBox(width: nameWidth, child: heading),
              step(-1),
              Expanded(
                child: Semantics(
                  label: name,
                  child: TextField(
                    controller: edit,
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: decimal,
                    ),
                    textAlign: TextAlign.center,
                    textAlignVertical: TextAlignVertical.top,
                    style: style,
                    onTap: () => edit.selection = TextSelection(
                      baseOffset: 0,
                      extentOffset: edit.text.length,
                    ),
                    textInputAction: decimal
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onChanged: (_) => setState(() => error = null),
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.only(left: 3),
                      hintText: '0',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ),
              step(1),
            ],
          ),
          if (_invalid == edit && error != null)
            Padding(
              padding: const EdgeInsets.only(
                left: Space.inset,
                top: Space.small,
              ),
              child: Semantics(
                key: _message,
                liveRegion: true,
                child: label(error!, color: red),
              ),
            ),
        ],
      ),
    );
  }

  Iterable<Widget> loadDetails(EloExercise rule) sync* {
    String divided(int divisor) {
      final value = load! / divisor / (lb ? pound : 1000);
      return '${numText(value, lb ? 3 : 5)} $unit';
    }

    if (rule.cable) {
      yield heading('Маркировка блока', '', top: Space.small);
      yield choices(
        {for (final c in Cable.values) c: c.title},
        cable,
        (value) => setState(() {
          cable = value;
          if (cable == Cable.unknown) control = false;
        }),
      );
      yield gap(Space.small);
      if (cable == Cable.unknown) {
        yield label(
          diary.usesSport
              ? 'Укажите передачу одного стека или нагрузку на рукояти. При неизвестной схеме подход останется в дневнике без оценки силы.'
              : 'Без маркировки подход сохранится без ELO.',
        );
      } else if ((load ?? 0) > 0) {
        yield label('На рукояти · ${divided(cable.divisor!)}');
      }
      if (rule.id == 'cross') {
        yield label(
          'Введите меньший вес на одну сторону. При разной передаче выберите '
          '«На рукояти» и укажите меньшую нагрузку после пересчёта.',
        );
      } else if (!rule.perSide) {
        yield label('Для общей рукояти или каната введите вес один раз.');
      }
    } else if (rule.pair) {
      yield gap(Space.small);
      yield label(
        (load ?? 0) > 0
            ? 'Вес пары · по ${divided(2)} на гантель'
            : 'Введите суммарный вес двух гантелей.',
      );
    } else if (rule.body) {
      yield gap(Space.small);
      yield label('Укажите только дополнительный груз. Без груза оставьте 0.');
    } else if (rule.id == 'dbrow') {
      yield gap(Space.small);
      yield label('Введите вес одной гантели.');
    }
    if (rule.perSide) {
      yield CheckboxListTile(
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: const Text('Выполнено с обеих сторон'),
        subtitle: const Text(
          'Для ELO нужен хотя бы один повтор каждой стороной. Укажите результат более слабой стороны.',
        ),
        value: bothSides,
        onChanged: (v) => setState(() {
          bothSides = v!;
          if (!bothSides) control = false;
        }),
      );
    }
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
            foregroundColor: active ? orange : AppColors.text,
            side: active ? const BorderSide(color: orange, width: .8) : null,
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
      padding: 4,
      colors: AppColors.calendarGradient,
    );
  }

  Widget metrics(Entry entry, {required bool compact}) {
    final valid = entry.valid(format);
    final best = entry.best;
    final result = valid && best != null ? display(best) : '—';
    final volume = valid && !warm ? display(entry.g * entry.reps) : '—';
    return contentPanel(
      padding: EdgeInsets.symmetric(
        horizontal: Space.page,
        vertical: compact ? 7 : Space.field,
      ),
      radius: 15,
      child: format == Format.weight
          ? LayoutBuilder(
              builder: (context, bounds) {
                final left = metricCell('Тоннаж', volume);
                final right = metricCell('Расчётный 1ПМ', result);
                final column = (bounds.maxWidth - 28) / 2;
                const style = TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  fontFeatures: digits,
                );
                if (textWidth(
                          context,
                          'Расчётный 1ПМ',
                          const TextStyle(fontSize: 14),
                        ) >
                        column ||
                    textWidth(context, volume, style) > column ||
                    textWidth(context, result, style) > column) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      left,
                      const Divider(height: Space.section),
                      right,
                    ],
                  );
                }
                return split(left, right);
              },
            )
          : metricCell(
              format.timed ? 'Время' : 'Повторения',
              !valid
                  ? '—'
                  : format.timed
                  ? clock(entry.seconds)
                  : '${entry.reps}',
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.move.ex;
    final rule = eloExercises[exercise.id];
    final entry = readEntry();
    final allowControl =
        entry.legacyStrength && lifts.containsKey(exercise.id) ||
        entry.eloV2 &&
            rule != null &&
            (!rule.cable || cable.divisor != null) &&
            (!rule.perSide || bothSides);
    final index = workIndex;
    final setNumber = index + 1;
    final goal = widget.move.goalAt(index);
    final target = widget.move.target;
    final caption = widget.editing ? 'Сохранить' : 'Добавить подход';
    final size = MediaQuery.sizeOf(context);
    final compact = size.height < 820;
    final titleStyle = Theme.of(context).textTheme.bodyMedium!.copyWith(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      height: compact ? 1.16 : 1.4,
    );
    // Keep the comment with the numeric fields when the load selector needs
    // a separate section of its own.
    final beforeDetails =
        entry.eloV2 && (rule?.cable == true || rule?.perSide == true);
    final commentFirst =
        size.height - MediaQuery.viewPaddingOf(context).vertical < 740 ||
        textWidth(context, exercise.name, titleStyle) >
            size.width - 2 * (Space.page + Space.inset);
    final comment = TextField(
      controller: note,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        isDense: compact,
        labelText: 'Комментарий',
        suffixIcon: const Icon(Icons.article_outlined, color: muted, size: 20),
      ),
    );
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.inset),
                  child: Text(exercise.name, style: titleStyle),
                ),
                if (!compact) gap(3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.inset),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: Space.small,
                    runSpacing: Space.inset,
                    children: [
                      label(
                        [
                          if (warm)
                            'Разминочный подход'
                          else
                            'Подход $setNumber${setNumber <= target ? ' из $target' : ''}',
                          if (!warm && goal > 0)
                            'Цель $goal ${format.timed ? 'с' : 'повт.'}',
                        ].join('  ·  '),
                      ),
                      if (goal > 0 && !warm)
                        label(
                          '${entry.valid(format) ? quantity : '—'} / $goal${format.timed ? ' с' : ''}',
                          color: quantity >= goal ? green : muted,
                        ),
                    ],
                  ),
                ),
                gap(compact ? 8 : 15),
                numberPanel(),
                if (beforeDetails) ...[gap(Space.small), comment],
                if (rule != null)
                  if (entry.eloV2 || diary.sportVersion == 3)
                    ...loadDetails(rule)
                  else ...[
                    gap(Space.small),
                    label(
                      'Этот подход сохранит прежние правила рейтинга. ELO 2.0 действует для новых подходов.',
                    ),
                  ],
                heading(
                  'Усилие',
                  'Один вариант',
                  top: compact ? Space.small : Space.page,
                ),
                effortSelector(),
                if (!compact) gap(5),
                if (!format.timed && format != Format.assist)
                  CheckboxListTile(
                    visualDensity: compact ? VisualDensity.compact : null,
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
                if (!compact) gap(9),
                if (!beforeDetails && commentFirst) ...[
                  gap(Space.small),
                  comment,
                  gap(Space.section),
                ],
                metrics(entry, compact: compact && !commentFirst),
                if (!beforeDetails && !commentFirst) ...[
                  gap(compact ? Space.small : Space.field),
                  comment,
                ],
                if (allowControl && !warm && !assisted)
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

                if (rule != null && entry.eloV2)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    initiallyExpanded: entry.equipment.isNotEmpty,
                    title: const Text('Техника и инвентарь'),
                    subtitle: label('Для сравнения личных рекордов'),
                    children: [
                      TextField(
                        controller: equipment,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: rule.cable
                              ? 'Тренажёр, выход, рукоять'
                              : 'Вариант выполнения',
                        ),
                      ),
                      gap(Space.small),
                    ],
                  ),
                if (widget.editing && widget.onDelete != null)
                  TextButton(
                    onPressed: busy ? null : () => commit(remove: true),
                    child: label('Удалить подход', color: red),
                  ),
              ],
            ),
          ],
          topPadding: compact ? 2 : 12,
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
                gap(Space.small),
              ],
              action(
                caption,
                busy ? null : commit,
                accent: true,
                icon: widget.editing ? Icons.check : Icons.add,
                fontSize: 17,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
