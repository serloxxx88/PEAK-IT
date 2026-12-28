import 'dart:math' as math;

import '../domain/elo_scale.dart';
import '../ui.dart';
import '../widgets/effort_selector.dart';
import '../widgets/glass_segments.dart';

/// A suggested entry is only a starting point. The workout owns all writes.
class WorkoutEntry extends StatefulWidget {
  const WorkoutEntry({
    super.key,
    required this.move,
    this.initial,
    this.session,
    this.onSubmitDown,
    this.suggestionId,
    required this.editing,
    required this.onSave,
    this.onDelete,
  }) : assert(!editing || initial != null);

  final Move move;
  final Session? session;
  final ValueChanged<Offset>? onSubmitDown;
  final Entry? initial;
  final String? suggestionId;
  final bool editing;
  final Future<bool> Function(Entry) onSave;
  final Future<bool> Function()? onDelete;

  @override
  State<WorkoutEntry> createState() => _WorkoutEntryState();
}

class _WorkoutEntryState extends State<WorkoutEntry> {
  static const _panelRadius = 16.0;

  Format get format => widget.move.ex.kind;
  String get id => widget.move.ex.id;
  bool get legInput => diary.usesV4 && legVariants.containsKey(id);
  bool get plateNumber => variant == 'plateNumber';
  bool get stackInput => isLegStack(id) && legVariants[id]!.contains(variant);
  final weightFocus = FocusNode();
  final weight = TextEditingController();
  final count = TextEditingController();
  final note = TextEditingController();
  final equipment = TextEditingController();
  final stack = TextEditingController();
  final _techniqueKey = GlobalKey();
  bool techniqueOpen = false;
  bool lostControl = false;
  String? variant;
  ({String raw, bool? lb})? original;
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
      if (legInput || widget.editing) {
        variant = previous.loadVariant;
        if (previous.inputWeight case final raw?) {
          original = (raw: raw, lb: previous.inputLb);
          lb = previous.inputLb ?? lb;
        }
        if (previous.stackMax case final max?) stack.text = mass(max, lb);
      }
      if (plateNumber || previous.g > 0 || format == Format.body) {
        weight.text = original?.raw ?? mass(previous.g, lb);
      }
    }
    if (format == Format.body && previous == null) weight.text = '0';
    techniqueOpen = equipment.text.isNotEmpty && !legInput;
    if (old == null) {
      final goal = widget.move.goalAt(workIndex);
      if (goal > 0) {
        count.text = '$goal';
      } else if (previous != null) {
        count.text = '${format.timed ? previous.seconds : previous.reps}';
      }
      return;
    }
    count.text = '${format.timed ? old.seconds : old.reps}';
    warm = old.warm;
    effort = widget.editing ? old.effort : null;
    assisted = old.assisted;
    if (widget.editing) {
      bothSides = old.bothSides;
      control = old.control;
      note.text = old.note;
    }
  }

  @override
  void dispose() {
    weightFocus.dispose();
    weight.dispose();
    count.dispose();
    note.dispose();
    equipment.dispose();
    stack.dispose();
    super.dispose();
  }

  int? get load =>
      plateNumber || weight.text.trim().isEmpty ? 0 : grams(weight.text, lb);
  int? get stackMax => stack.text.trim().isEmpty ? null : grams(stack.text, lb);
  int get quantity => int.tryParse(count.text.trim(), radix: 10) ?? 0;
  String get unit => lb ? 'фунт.' : 'кг';
  String display(int g) => '${mass(g, lb)} $unit';

  void removeControl() {
    if (control) lostControl = true;
    control = false;
  }

  // Switching display units must not replace the original input.
  void amountChanged(TextEditingController edit) {
    if (edit == weight &&
        legInput &&
        (load == 0 || variant == 'floorBar20' && (load ?? 0) < 20000)) {
      removeControl();
    }
    if (_invalid == edit || _invalid == stack || _invalid == null) error = null;
    if (edit != weight ||
        !(legInput || widget.editing && widget.initial?.inputWeight != null)) {
      return;
    }
    final raw = weight.text.trim();
    original = raw.isEmpty ? null : (raw: raw, lb: plateNumber ? null : lb);
  }

  Entry readEntry({bool clearControl = false}) {
    final old = widget.editing ? widget.initial : null;
    return Entry(
      legacyStrength: old?.legacyStrength ?? false,
      eloV2: old?.eloV2 ?? true,
      cable: cable,
      bothSides: bothSides,
      equipment: equipment.text.trim(),
      loadVariant: variant,
      stackMax: stackMax,
      inputWeight: original?.raw,
      inputLb: original?.lb,
      suggestionId: old == null ? widget.suggestionId : old.suggestionId,
      g: load ?? -1,
      reps: format.timed ? 0 : quantity,
      seconds: format.timed ? quantity : 0,
      warm: warm,
      effort: warm ? null : effort,
      assisted: assisted,
      control: control && !clearControl,
      note: note.text.trim(),
      at: old?.at,
    );
  }

  bool canControlLeg(Entry entry) =>
      entry.equipment.isNotEmpty &&
      sportLoad(widget.move, entry, version: 4).grams != null;

  void changeUnit(bool value) {
    if (value == lb) return;
    final g = load;
    if (g == null) {
      _reportInputError(weight, 'Проверьте вес перед сменой единицы');
      return;
    }
    final max = stackMax;
    if (stack.text.trim().isNotEmpty && (max == null || max == 0)) {
      _reportInputError(stack, 'Проверьте предел стека перед сменой единицы');
      return;
    }
    setState(() {
      lb = value;
      if (weight.text.isNotEmpty) {
        weight.text = original?.lb == lb ? original!.raw : mass(g, lb);
      }
      if (max != null) stack.text = mass(max, lb);
      error = null;
    });
  }

  // The goal preview and both submit buttons use precisely the same checks.
  (TextEditingController, String)? invalid(Entry entry) {
    final raw = weight.text.trim();
    if (plateNumber) {
      if (!RegExp(r'^[0-9]{1,9}$').hasMatch(raw) || int.tryParse(raw) == 0) {
        return (weight, 'Введите целый номер плиты от 1 до 999 999 999');
      }
    } else if (format != Format.time) {
      if (raw.isEmpty) {
        return (
          weight,
          switch (format) {
            Format.body => 'Введите 0 или дополнительный вес',
            Format.assist => 'Укажите вес помощи',
            _ => 'Укажите вес',
          },
        );
      }
      if (load == null) {
        final parsed = double.tryParse(raw.replaceAll(',', '.'));
        if (parsed != null &&
            parsed.isFinite &&
            parsed * (lb ? pound : 1000) > 2000000) {
          return (weight, 'Максимальный вес — ${display(2000000)}');
        }
        return (weight, 'Проверьте вес');
      }
      if (entry.g == 0 && format != Format.body) {
        return (weight, 'Вес должен быть больше 0');
      }
    }
    final timed = format.timed;
    if (count.text.trim().isEmpty) {
      return (
        count,
        timed ? 'Укажите время в секундах' : 'Укажите число повторений',
      );
    }
    if (!RegExp(r'^[0-9]+$').hasMatch(count.text.trim())) {
      return (
        count,
        timed ? 'Укажите целое число секунд' : 'Укажите целое число повторений',
      );
    }
    if (quantity > (timed ? 86400 : 10000) ||
        int.tryParse(count.text.trim()) == null) {
      return (
        count,
        timed ? 'Максимум 86 400 секунд' : 'Максимум 10 000 повторений',
      );
    }
    if (quantity <= 0) {
      return (
        count,
        timed
            ? 'Время должно быть больше 0'
            : 'Число повторений должно быть больше 0',
      );
    }
    if (stack.text.trim().isNotEmpty &&
        (stackMax == null || stackMax == 0 || stackMax! < entry.g)) {
      return legInput && stackInput
          ? (
              stack,
              'Укажите предел не меньше рабочего веса или оставьте поле пустым.',
            )
          : (
              weight,
              'Вес превышает предел стека. Уточните предел и вариант в ELO 4.0.',
            );
    }
    if (!entry.valid(format)) {
      return (count, 'Для контроля нужны вес и 1–10 повторов');
    }
    if (legInput &&
        control &&
        entry.equipment.isEmpty &&
        legVariants[id]!.contains(variant)) {
      return (
        equipment,
        id == 'bridge'
            ? 'Назовите снаряд для сравнения'
            : 'Назовите тренажёр для сравнения',
      );
    }
    return null;
  }

  Future<void> commit({bool remove = false}) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    var entry = readEntry();
    if (!remove) {
      if (invalid(entry) case final problem?) {
        _reportInputError(problem.$1, problem.$2);
        return;
      }
    }
    if (control &&
        legVariants.containsKey(id) &&
        entry.g != widget.initial?.g &&
        !canControlLeg(entry)) {
      entry = readEntry(clearControl: true);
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
      final loadName = plateNumber
          ? '№ плиты'
          : switch (format) {
              Format.body => 'Доп. вес',
              Format.assist => 'Помощь',
              _ => 'Вес',
            };
      final countName = format.timed ? 'Секунды' : 'Повторения';
      final hasLoad = format != Format.time;
      final captionSize = bounds.maxWidth < 320 ? 14.0 : 15.0;
      final caption = TextStyle(fontSize: captionSize);
      // Both rows share the same columns, even when only one value is long.
      final room = bounds.maxWidth - 2 * (Space.field + Space.touch);
      final nameWidth = [
        room - 84,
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
        captionSize: captionSize,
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
        radius: _panelRadius,
        colors: AppColors.calendarGradient,
      );
    },
  );

  Widget number(
    TextEditingController edit,
    String caption, {
    required double? nameWidth,
    required double captionSize,
    required TextStyle style,
  }) {
    final plate = edit == weight && plateNumber;
    final decimal = edit == weight && !plate;
    void adjust(int delta) {
      final current = decimal
          ? parse(edit.text) ?? 0
          : int.tryParse(edit.text.trim(), radix: 10) ?? 0;
      final next = current + delta;
      if (next < 0) return;
      final value = decimal ? numText(next, 3) : '$next';
      if (decimal
          ? grams(value, lb) == null
          : next >
                (plate
                    ? 999999999
                    : format.timed
                    ? 86400
                    : 10000)) {
        return;
      }
      setState(() {
        edit.text = value;
        amountChanged(edit);
      });
    }

    final name = decimal ? '$caption, $unit' : caption;
    final text = label(name, size: captionSize);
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
        fixedSize: const Size.square(40),
        iconSize: 20,
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        padding: EdgeInsets.zero,
      ),
      icon: Icon(delta < 0 ? Icons.remove_rounded : Icons.add_rounded),
    );

    return Container(
      constraints: const BoxConstraints(minHeight: 76),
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
                    focusNode: edit == weight ? weightFocus : null,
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
                    textInputAction: edit == weight
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onChanged: (_) => setState(() => amountChanged(edit)),
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.only(left: 3),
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

  String get legHint => switch (id) {
    'legpress' =>
      'Платформа 45°, две ноги. Укажите сумму блинов с обеих сторон без каретки.',
    'hack' =>
      'Две ноги, упор спины и плеч в наклонную каретку. Только блины с двух сторон.',
    'bridge' =>
      'Плечи и стопы на полу. Только внешний вес на тазу, включая гриф штанги.',
    'legcurl' => 'Лёжа, двумя ногами. Укажите вес на одном общем стеке.',
    _ => 'Сидя, двумя ногами. Укажите вес на одном общем стеке.',
  };

  Future<void> chooseVariant({bool massOnly = false}) async {
    FocusScope.of(context).unfocus();
    final selected = await sheet<String>(
      context,
      'Как записан вес',
      (c, _) => [
        label(legHint),
        gap(Space.small),
        for (final option in [
          ...legVariants[id]!,
          if (!massOnly && isLegStack(id)) 'plateNumber',
          if (!massOnly) 'other',
        ])
          item(
            variantName(option),
            () => close(c, option),
            sub: diary.current == null
                ? null
                : switch (option) {
                    'plateNumber' => 'Вес плиты неизвестен · без оценки силы',
                    'other' => 'Сохранить в дневнике без оценки силы',
                    _ => null,
                  },
            tail: option == variant
                ? const Icon(Icons.check_rounded, color: orange)
                : null,
          ),
        if (variant != null && !massOnly)
          item('Снять подтверждение', () => close(c, 'clear')),
      ],
    );
    if (!mounted || selected == null || selected == variant) return;
    setState(() {
      // A plate index is not a mass, even if the two numbers look plausible.
      if (plateNumber != (selected == 'plateNumber')) {
        weight.clear();
        original = null;
      }
      variant = selected == 'clear' ? null : selected;
      if (!stackInput) stack.clear();
      removeControl();
      error = null;
    });
    if (massOnly) weightFocus.requestFocus();
  }

  String variantName(String option) => option == 'floorBar20'
      ? 'Штанга · гриф ${display(20000)}'
      : legVariantLabels[option] ?? 'Неизвестный вариант';

  Iterable<Widget> legDetails(Entry entry) sync* {
    final confirmed = legVariants[id]!.contains(variant);
    final rated = diary.current != null;
    final result = sportLoad(widget.move, entry, version: 4);
    final valid = invalid(entry) == null;
    final bodyZero =
        id == 'bridge' && weight.text.trim().isNotEmpty && load == 0;
    yield gap();
    yield box(
      item(
        variant == null
            ? 'Уточнить вариант'
            : variant == 'press45Plates'
            ? '45° · Блины с двух сторон, без каретки'
            : variantName(variant!),
        chooseVariant,
        sub: plateNumber
            ? entry.inputWeight == null
                  ? 'Укажите номер плиты'
                  : 'Плита №${entry.inputWeight}${rated ? ' · без оценки силы' : ''}'
            : variant == 'other'
            ? rated
                  ? 'Подход сохранится без оценки силы.'
                  : null
            : variant == 'floorBar20'
            ? 'Вес вместе с грифом'
            : confirmed
            ? null
            : legHint,
        color: confirmed ? AppColors.text : orange,
        horizontalPadding: Space.page,
      ),
      padding: 0,
      radius: _panelRadius,
    );
    if (plateNumber) {
      yield TextButton(
        onPressed: () => chooseVariant(massOnly: true),
        child: Text('Указать вес в $unit'),
      );
    }
    if (!legVariantLabels.containsKey(variant)) {
      if (rated && !bodyZero) {
        yield gap(Space.small);
        yield label(
          widget.editing || variant != null
              ? 'Уточните вариант и способ записи веса'
              : 'Без подтверждения подход сохранится без оценки силы.',
        );
      }
      if (widget.editing && (id == 'legpress' || id == 'hack')) {
        yield label(
          'Если записали вес вместе с кареткой, исправьте его вручную.',
        );
      }
    }
    if (bodyZero && rated && variant != 'other' && !warm && !assisted) {
      yield gap(Space.small);
      yield label('Без груза запишем только повторы');
    }
    if (confirmed) {
      if (rated &&
          valid &&
          !warm &&
          !assisted &&
          !bodyZero &&
          variant == 'floorBar20') {
        yield gap(Space.small);
        yield result.grams == null
            ? label('Для рейтинга нужен общий вес от ${display(20000)}')
            : label(
                'В зачёт силы · ${display(result.grams!.toInt())}',
                color: orange,
              );
      }
      if (stackInput) {
        yield gap(Space.small);
        yield detailField(
          field(
            stack,
            'Предел стека, $unit',
            number: true,
            onChange: (_) => setState(() => error = null),
          ),
        );
        if (_invalid == stack && error != null) {
          yield Semantics(
            key: _message,
            liveRegion: true,
            child: label(error!, color: red),
          );
        } else {
          yield label('Необязательно. Поможет проверить доступность цели.');
        }
      }
    }
  }

  Iterable<Widget> loadDetails(EloExercise rule) sync* {
    String divided(int divisor) {
      final value = load! / divisor / (lb ? pound : 1000);
      return '${numText(value, lb ? 3 : 5)} $unit';
    }

    if (rule.cable) {
      yield heading('Где указан вес?', '', top: Space.small);
      yield choices(
        {for (final c in Cable.values) c: c.title},
        cable,
        (value) => setState(() {
          cable = value;
          if (cable == Cable.unknown) removeControl();
        }),
      );
      yield gap(Space.small);
      if (cable == Cable.unknown) {
        yield label(
          diary.current != null
              ? 'Запишем в дневник без оценки силы'
              : 'Запишем в дневник',
        );
      } else if ((load ?? 0) > 0) {
        yield label('На рукояти · ${divided(cable.divisor!)}');
      }
      yield ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Как узнать?'),
        expandedAlignment: Alignment.centerLeft,
        children: [
          label(
            'Проверьте маркировку на тренажёре или схему у стека. При передаче 2:1 40 кг по плитам дают 20 кг на рукояти.'
            '${rule.perSide ? '' : ' Для общей рукояти или каната введите вес один раз.'}',
          ),
        ],
      );
      if (rule.id == 'cross') {
        yield label(
          'Введите меньший вес на одну сторону. При разной передаче выберите '
          '«На рукояти» и укажите меньшую нагрузку после пересчёта.',
        );
      }
    } else if (rule.pair) {
      yield gap(Space.small);
      yield label(
        (load ?? 0) > 0
            ? 'Вес пары · по ${divided(2)} на гантель'
            : 'Введите суммарный вес двух гантелей.',
      );
    } else if (rule.id == 'dbrow') {
      yield gap(Space.small);
      yield label('Введите вес одной гантели.');
    }
    if (rule.perSide) {
      yield flag(
        'Выполнено с обеих сторон',
        subtitle: const Text(
          'Для ELO нужен хотя бы один повтор каждой стороной. Укажите результат более слабой стороны.',
        ),
        value: bothSides,
        onChanged: (v) => setState(() {
          bothSides = v!;
          if (!bothSides) removeControl();
        }),
      );
    }
  }

  Widget metrics(Entry entry, {required bool valid}) {
    final best = entry.best;
    final volume = valid && !warm ? display(entry.g * entry.reps) : '—';
    final name = cable == Cable.unknown ? 'Тоннаж' : 'Тоннаж по записи';
    const estimateTitle = 'Максимум на 1 повтор';
    final result = valid && best != null
        ? '≈ ${numText(best / (lb ? pound : 1000), 1)} $unit'
        : '—';
    return contentPanel(
      padding: const EdgeInsets.all(Space.page),
      radius: _panelRadius,
      child: format.timed
          ? metricCell(
              'Время',
              entry.seconds < 3600
                  ? clock(entry.seconds).substring(3)
                  : '${entry.seconds ~/ 3600}${clock(entry.seconds).substring(2)}',
            )
          : format == Format.body
          ? metricCell('Дополнительный вес × повторы', volume)
          : LayoutBuilder(
              builder: (context, bounds) {
                final left = metricCell(name, volume);
                final right = metricCell(estimateTitle, result);
                const style = TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  fontFeatures: digits,
                );
                double needed(String title, String value) => math.max(
                  textWidth(context, title, const TextStyle(fontSize: 14)),
                  textWidth(context, value, style),
                );
                // Aim for 40/60, shifting the divider to fit wider labels or values.
                final minLeft = needed(name, volume) + Space.small;
                final maxLeft =
                    bounds.maxWidth -
                    needed(estimateTitle, result) -
                    Space.page -
                    1;
                if (minLeft > maxLeft) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      left,
                      const Divider(height: Space.section),
                      right,
                    ],
                  );
                }
                return IntrinsicHeight(
                  child: Row(
                    children: [
                      SizedBox(
                        width: (bounds.maxWidth * .4).clamp(minLeft, maxLeft),
                        child: left,
                      ),
                      const VerticalDivider(width: 1),
                      gap(Space.page),
                      Expanded(child: right),
                    ],
                  ),
                );
              },
            ),
    );
  }

  // The card clips the fill and owns the optional outline, just like the
  // surrounding panels. Floating labels stay inside the field on focus.
  Widget detailField(Widget child) => box(
    InputDecorationTheme(
      data: InputDecorationTheme.of(context).copyWith(
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.field,
          vertical: Space.inset,
        ),
        fillColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const Color(0xFF23242A)
              : AppColors.field,
        ),
        suffixIconColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.focused) ? orange : muted,
        ),
      ),
      child: child,
    ),
    radius: _panelRadius,
    padding: 0,
  );

  Widget flag(
    String title, {
    required bool value,
    required ValueChanged<bool?>? onChanged,
    Widget? subtitle,
  }) => CheckboxTheme(
    data: const CheckboxThemeData(
      visualDensity: VisualDensity(horizontal: -3),
      side: BorderSide(color: muted, width: 1.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(4.5)),
      ),
    ),
    child: CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      minTileHeight: Space.touch,
      minLeadingWidth: 0,
      horizontalTitleGap: Space.small,
      checkboxScaleFactor: 20 / 18,
      title: Text(title),
      subtitle: subtitle,
      value: value,
      onChanged: onChanged,
    ),
  );

  String comparison(Entry input) {
    final session = widget.session;
    final day = session?.day ?? today();
    final period = diary.periods
        .where(
          (p) =>
              p.day <= day &&
              (p.day < day || p.at <= (session?.completedAt ?? nowMs())),
        )
        .lastOrNull;
    for (final previous in diary.previousMoves(
      widget.move.ex,
      day,
      session?.start ?? nowMs(),
      exclude: session?.id,
    )) {
      final w = previous.session;
      if (w.end == null ||
          diary.stopped(w.day) ||
          period != null &&
              (w.day < period.day ||
                  w.day == period.day &&
                      (w.completedAt ?? w.start) < period.at)) {
        continue;
      }
      for (final a in previous.move.sets.reversed) {
        if (!a.control ||
            !a.valid(format) ||
            a.loadVariant != input.loadVariant ||
            a.equipment.trim() != input.equipment ||
            a.cable != input.cable) {
          continue;
        }
        if (diary.usesSport &&
            sportLiftsFor(diary.sportVersion).containsKey(id) &&
            sportLoad(previous.move, a, version: diary.sportVersion).grams ==
                null) {
          continue;
        }
        final name = format == Format.body && a.g == 0
            ? 'Свой вес'
            : display(a.g);
        return 'В прошлый раз · ${stamp(w.day)} · $name × ${a.reps}';
      }
    }
    return 'С этим подходом сравним следующий';
  }

  void revealTechnique() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _techniqueKey.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  Iterable<Widget> technique(EloExercise? rule, Entry entry) sync* {
    final required = legInput && control;
    final open = required || techniqueOpen;
    if (!required) {
      yield gap(Space.small);
      yield ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.inset),
        title: const Text('Техника и инвентарь'),
        subtitle: label('Для сравнения личных рекордов'),
        trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
        onTap: () {
          setState(() => techniqueOpen = !open);
          if (!open) revealTechnique();
        },
      );
    }
    if (open) {
      final machine = id == 'bridge'
          ? 'Название снаряда'
          : 'Название тренажёра';
      final missing = required && entry.equipment.isEmpty;
      yield Builder(
        builder: (c) {
          final bottom = MediaQuery.paddingOf(c).bottom;
          return Padding(
            key: _techniqueKey,
            padding: EdgeInsets.only(bottom: bottom + Space.small),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                detailField(
                  TextField(
                    controller: equipment,
                    textInputAction: TextInputAction.done,
                    scrollPadding: EdgeInsets.only(
                      bottom: bottom + Space.section,
                    ),
                    decoration: InputDecoration(
                      labelText: legInput
                          ? machine
                          : rule?.cable == true
                          ? 'Тренажёр, выход, рукоять'
                          : 'Вариант выполнения',
                      hintText: rule?.cable == true
                          ? 'Узкая рукоять'
                          : id == 'bench'
                          ? 'С паузой на груди'
                          : null,
                    ),
                    onChanged: (_) => setState(() {
                      if (_invalid == equipment) error = null;
                    }),
                  ),
                ),
                if (missing)
                  Semantics(
                    key: _invalid == equipment ? _message : null,
                    liveRegion: true,
                    child: label(
                      id == 'bridge'
                          ? 'Назовите снаряд для сравнения'
                          : 'Назовите тренажёр для сравнения',
                      color: orange,
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }
  }

  Widget submitTarget(Widget child) => Listener(
    onPointerDown: (event) {
      if (!busy) widget.onSubmitDown?.call(event.position);
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final exercise = widget.move.ex;
    final rule = eloExercises[exercise.id];
    final entry = readEntry();
    final valid = invalid(entry) == null;
    final legReady =
        legInput &&
        legVariants[id]!.contains(variant) &&
        (weight.text.trim().isEmpty ||
            (load ?? 0) > 0 && (variant != 'floorBar20' || load! >= 20000));
    final eligible =
        legReady ||
        entry.legacyStrength && lifts.containsKey(exercise.id) ||
        entry.eloV2 &&
            rule != null &&
            (!rule.cable || cable.divisor != null) &&
            (!rule.perSide || bothSides);
    final allowControl = eligible && !warm && !assisted;
    final showControl =
        allowControl || lostControl || legInput && variant == null;
    final index = workIndex;
    final setNumber = index + 1;
    final goal = widget.move.goalAt(index);
    final target = widget.move.target;
    final caption = widget.editing ? 'Сохранить' : 'Добавить подход';
    final titleStyle = Theme.of(context).textTheme.bodyMedium!.copyWith(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      height: 28 / 22,
    );
    // Keep the comment with the numeric fields when the load selector needs
    // a separate section of its own.
    final beforeDetails =
        entry.eloV2 && (rule?.cable == true || rule?.perSide == true);
    final comment = detailField(
      TextField(
        controller: note,
        textInputAction: TextInputAction.done,
        cursorColor: orange,
        decoration: const InputDecoration(
          labelText: 'Комментарий',
          suffixIcon: Icon(Icons.article_outlined, size: 18),
        ),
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
                gap(6),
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
                      if (goal > 0 && !warm && valid)
                        Semantics(
                          label: quantity >= goal ? 'Цель достигнута' : null,
                          child: label(
                            '$quantity из $goal${format.timed ? ' с' : ''}',
                            color: quantity >= goal ? green : muted,
                          ),
                        ),
                    ],
                  ),
                ),
                gap(Space.top),
                numberPanel(),
                if (format.timed && valid) ...[
                  gap(),
                  metrics(entry, valid: true),
                ],
                if (format == Format.body &&
                    load == 0 &&
                    weight.text.trim().isNotEmpty &&
                    !(id == 'bridge' && legInput && diary.current != null)) ...[
                  gap(Space.small),
                  label('0 — без груза'),
                ],
                if (legInput) ...legDetails(entry),
                if (beforeDetails) ...[gap(), comment],
                if (rule != null)
                  if (entry.eloV2 || diary.usesSport && diary.current != null)
                    ...loadDetails(rule)
                  else ...[
                    gap(Space.small),
                    label(
                      'Этот подход сохранит прежние правила рейтинга. ELO 2.0 действует для новых подходов.',
                    ),
                  ],
                EffortSelector(
                  warm: warm,
                  effort: effort,
                  onPick: (level) => setState(() {
                    warm = level == null && !warm;
                    if (warm) removeControl();
                    effort = effort == level ? null : level;
                    error = null;
                  }),
                ),
                if (!beforeDetails) ...[gap(), comment],
                if ((format == Format.weight && !plateNumber) ||
                    (format == Format.body &&
                        entry.g > 0 &&
                        valid &&
                        !warm)) ...[
                  gap(),
                  metrics(entry, valid: valid),
                ],
                gap(),
                if (!format.timed && format != Format.assist)
                  flag(
                    'С помощью или неполный',
                    value: assisted,
                    onChanged: (v) => setState(() {
                      assisted = v!;
                      if (assisted) removeControl();
                      error = null;
                    }),
                  ),
                if (showControl)
                  flag(
                    'Контрольный подход',
                    subtitle: !allowControl
                        ? label(
                            assisted
                                ? 'С помощью контроль недоступен'
                                : warm
                                ? 'Разминка не участвует в контроле'
                                : legInput && variant == null
                                ? 'Уточните вариант для контроля'
                                : 'Контроль недоступен при этих условиях',
                          )
                        : control && (!legInput || entry.equipment.isNotEmpty)
                        ? label(comparison(entry))
                        : null,
                    value: control && allowControl,
                    onChanged: !allowControl
                        ? null
                        : (v) {
                            setState(() {
                              control = v!;
                              lostControl = false;
                              error = null;
                            });
                            if (control && legInput) revealTechnique();
                          },
                  ),
                if (legInput && control && eligible) ...technique(rule, entry),
                if ((rule != null && entry.eloV2 || legInput) &&
                    !(legInput && control && eligible))
                  ...technique(rule, entry),
                if (widget.editing && widget.onDelete != null)
                  TextButton(
                    onPressed: busy ? null : () => commit(remove: true),
                    child: label('Удалить подход', color: red),
                  ),
              ],
            ),
          ],
          topPadding: Space.small,
          scrollUnderActions: false,
          actions: [
            submitTarget(
              IconButton(
                tooltip: caption,
                onPressed: busy ? null : commit,
                icon: const Icon(Icons.check_rounded, color: orange),
              ),
            ),
          ],
          bottom: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              gap(),
              if (_invalid == null && error != null) ...[
                Semantics(liveRegion: true, child: label(error!, color: red)),
                gap(Space.small),
              ],
              submitTarget(
                action(
                  caption,
                  busy ? null : commit,
                  accent: true,
                  icon: widget.editing ? Icons.check : Icons.add,
                  fontSize: 17,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
