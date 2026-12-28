import '../domain/calculators.dart';
import '../ui.dart';
import '../widgets/glass_segments.dart';

enum _Input {
  load('Поднимаемый вес', '', 0, 2000),
  reps('Повторения', '', 1, 10, integer: true),
  wrist('Обхват запястья', 'см', 5, 50),
  height('Рост', 'см', 50, 270),
  age('Возраст', 'лет', 18, 100, integer: true),
  abdomen('Складка на животе', 'мм', 1, 60),
  triceps('Складка на трицепсе', 'мм', 1, 60),
  thigh('Складка на бедре', 'мм', 1, 60),
  side('Складка на боку', 'мм', 1, 60),
  resting('Пульс в покое', 'уд/мин', 20, 200, integer: true),
  weight('Масса тела', '', 20, 500),
  duration('Длительность тренировки', 'мин', 1, 1440),
  pulse('Средний пульс', 'уд/мин', 59, 250, integer: true),
  total('Общий вес', 'кг', 0, 2000),
  bar('Вес грифа', 'кг', 0, 2000),
  kilograms('Килограммы', 'кг', 0, 1000000),
  pounds('Фунты', 'фунт.', 0, 1000000);

  const _Input(
    this.title,
    this.unit,
    this.min,
    this.max, {
    this.integer = false,
  });
  final String title, unit;
  final int min, max;
  final bool integer;
  bool get useProfileUnit => this == load || this == weight;

  String? bounds(bool lb) {
    if (!useProfileUnit && this != total && this != bar) return null;
    final limit = grouped(max).replaceAll(' ', ' ');
    final base = 'Больше $min, до $limit кг включительно';
    if (!lb || !useProfileUnit) {
      return this == weight ? 'От $min до $limit кг' : base;
    }
    String fixed(int cents) =>
        '${grouped(cents ~/ 100).replaceAll(" ", " ")},${two(cents % 100)}';
    final low = fixed((min * 100000 / pound).ceil()),
        high = fixed((max * 100000 / pound).floor());
    return this == weight
        ? '$min–$limit кг · при двух знаках $low–$high фунта'
        : '$base · до $high фунта при двух знаках';
  }

  String? validate(String? text, bool pounds) {
    final raw = text?.trim() ?? '';
    if (raw.isEmpty) return 'Заполните поле';
    final value = parse(raw);
    if (value == null || !RegExp(r'^\d+([.,]\d+)?$').hasMatch(raw)) {
      return 'Введите число';
    }
    if (integer && int.tryParse(raw) == null) return 'Нужно целое число';
    final scale = pounds && useProfileUnit ? 1000 / pound : 1.0;
    final from = min * scale;
    final to = max * scale;
    if (min == 0 && value == 0) {
      return 'Введите число больше нуля';
    }
    if (value < from || value > to) {
      return bounds(pounds) ?? 'Допустимо от ${from.ceil()} до ${to.floor()}';
    }
    return null;
  }
}

enum _Tool {
  max(
    'Одноповторный максимум',
    Icons.fitness_center,
    [_Input.load, _Input.reps],
    'Оцените вес на одно повторение по результату рабочего подхода.',
    'Введите суммарный вес и число повторений. Для 2–10 повторений сравниваются формулы Бжицки, Эпли и Лэндера. Для одного повтора берётся фактический вес. Расчёт не меняет рекорды и рейтинг.',
  ),
  frame(
    'Тип телосложения',
    Icons.person_outline_rounded,
    [_Input.wrist],
    'Индекс Соловьёва использует обхват запястья.',
    'Измерьте запястье в самом узком месте. Средний диапазон по этой шкале для мужчин составляет 18–20 см, для женщин 15–17 см. Это условная классификация, по ней нельзя судить о здоровье или составе тела.',
    sex: true,
  ),
  proportions(
    'Пропорции тела',
    Icons.straighten_outlined,
    [_Input.wrist],
    'Формула Маккаллума оценивает восемь обхватов тела по размеру запястья.',
    'Измерьте запястье в сантиметрах. Модель умножает этот обхват на 6,5 и по полученной окружности груди оценивает остальные размеры. Это исторические пропорции из бодибилдинга. Универсального идеала телосложения нет.',
  ),
  fat(
    'Процент жира в теле',
    Icons.percent_rounded,
    [_Input.age, _Input.abdomen, _Input.triceps, _Input.thigh, _Input.side],
    'Оценка по четырём кожным складкам методом Джексона — Поллока.',
    'Измеряйте складки калипером в миллиметрах. Для каждой точки возьмите среднее нескольких замеров.\n\nЖивот — вертикально, примерно в 2,5 см справа от пупка.\nТрицепс — вертикально на задней стороне плеча, посередине между плечевым суставом и локтем.\nБедро — вертикально спереди между паховой складкой и коленом.\nБок — по диагонали над гребнем подвздошной кости.\n\nТочность сильно зависит от техники измерений.',
    sex: true,
  ),
  step(
    'Длина шага',
    Icons.directions_walk_outlined,
    [_Input.height],
    'Приблизительная длина шага и число шагов на километр ходьбы.',
    'Для оценки рост умножается на 0,415 у мужчин и на 0,413 у женщин. Число шагов округляется до десятков. Для точной настройки шагомера разделите пройденное расстояние на число шагов.',
    sex: true,
  ),
  pulse(
    'Диапазон пульса',
    Icons.monitor_heart_outlined,
    [_Input.age, _Input.resting],
    'Оценка по возрасту и пульсу в покое.',
    'Метод Карвонена. Измерьте пульс в покое. Из 220 вычитаются возраст и пульс в покое. К 60 % и 70 % полученного резерва прибавляется пульс в покое.',
  ),
  metabolism(
    'Базовый метаболизм',
    Icons.local_fire_department_outlined,
    [_Input.weight, _Input.height, _Input.age],
    'Расход энергии в покое и за сутки с учётом активности.',
    'Упрощённая формула Харриса — Бенедикта оценивает базовый обмен взрослого человека. Для оценки суточного расхода результат умножается на коэффициент обычной активности. Это приблизительный расход энергии, а не назначение рациона.',
    sex: true,
  ),
  calories(
    'Расход калорий',
    Icons.trending_up_rounded,
    [_Input.weight, _Input.duration, _Input.pulse],
    'Оценка расхода энергии за тренировку по среднему пульсу.',
    'Используйте средний пульс за всё указанное время, включая отдых. При переменной нагрузке, например при силовой тренировке, погрешность может быть большой. Для пульса ниже 59 уд/мин эта формула неприменима.',
  ),
  discs(
    'Подбор дисков',
    Icons.adjust,
    [_Input.total, _Input.bar],
    'Сколько дисков надеть с каждой стороны грифа.',
    'Расчёт симметричный, без замков. Доступны пары по 25, 20, 15, 10, 5, 2,5, 1,25, 0,5 и 0,25 кг. Если точный вес не собрать, выводится ближайший меньший.',
  ),
  units(
    'Килограммы и фунты',
    Icons.swap_horiz,
    [_Input.kilograms, _Input.pounds],
    'Перевод массы в обе стороны.',
    'Один фунт равен 0,45359237 кг. Введите значение в любом из полей.',
  );

  const _Tool(
    this.title,
    this.icon,
    this.inputs,
    this.summary,
    this.description, {
    this.sex = false,
  });
  final String title, summary, description;
  final IconData icon;
  final List<_Input> inputs;
  final bool sex;
}

Widget pulseCalculator() => const _Calculator(_Tool.pulse);

class Calculators extends StatelessWidget {
  const Calculators({super.key});

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 840;
    final wideText =
        MediaQuery.textScalerOf(context).scale(16) * 8 >
        MediaQuery.sizeOf(context).width - 125;
    return page('Калькуляторы', [
      for (final (name, tools) in const [
        ('В зале', [_Tool.max, _Tool.discs, _Tool.units]),
        (
          'Параметры тела',
          [_Tool.frame, _Tool.proportions, _Tool.fat, _Tool.step],
        ),
        (
          'Пульс и энергозатраты',
          [_Tool.pulse, _Tool.metabolism, _Tool.calories],
        ),
      ]) ...[
        section(
          name,
          top: name == 'В зале'
              ? 0
              : compact
              ? 18
              : Space.section,
          bottom: compact ? 11 : 14,
        ),
        groupRows(
          [
            for (final tool in tools)
              actionRow(
                tool.title,
                () => push(context, _Calculator(tool)),
                leading: wideText
                    ? null
                    : SizedBox(
                        width: 25,
                        child: Icon(tool.icon, color: orange, size: 22),
                      ),
                horizontalPadding: wideText ? Space.field : Space.page,
                trailing: wideText ? const SizedBox.shrink() : null,
                height: compact ? 49 : 54,
              ),
          ],
          indent: wideText ? Space.field : Space.page + 25 + Space.page,
          colors: AppColors.calendarGradient,
        ),
      ],
    ], topPadding: Space.page);
  }
}

class _Result {
  const _Result(this.title, this.value, [this.rows = const {}, this.spoken]);
  final String? spoken;
  final String title, value;
  final Map<String, String> rows;
}

class _Calculator extends StatefulWidget {
  const _Calculator(this.tool);
  final _Tool tool;
  @override
  State<_Calculator> createState() => _CalculatorState();
}

class _CalculatorState extends State<_Calculator> {
  final form = GlobalKey<FormState>();
  final output = GlobalKey();
  _Tool get tool => widget.tool;
  late final fields = {
    for (final input in tool.inputs)
      input: TextEditingController(text: input == _Input.bar ? '20' : ''),
  };
  late Sex sex = diary.current?.group == 'F' ? Sex.female : Sex.male;
  Activity activity = Activity.sedentary;
  bool expanded = false;
  _Result? result;
  String? error;

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  double number(_Input input) => parse(fields[input]!.text)!;
  double get kg => number(_Input.weight) * (diary.lb ? pound / 1000 : 1);
  int get age => number(_Input.age).toInt();

  _Result compute() {
    switch (tool) {
      case _Tool.max:
        final values = oneRepMax(
          number(_Input.load),
          number(_Input.reps).toInt(),
        );
        String weight(double n) => '${numText(n, 1)} ${diary.unit}';
        return _Result('Среднее значение', weight(values.mean), {
          'Бжицки': weight(values.brzycki),
          'Эпли': weight(values.epley),
          'Лэндер': weight(values.lander),
        });
      case _Tool.frame:
        final wrist = number(_Input.wrist);
        return _Result(
          'Оценка по обхвату запястья',
          '${bodyFrame(wrist, sex)} · Условная шкала',
        );
      case _Tool.proportions:
        final sizes = proportions(number(_Input.wrist));
        return _Result(
          'Расчётные обхваты',
          'Грудь · ${numText(sizes['Грудь']!, 1)} см',
          {
            for (final e in sizes.entries.skip(1))
              e.key: '${numText(e.value, 1)} см',
          },
        );
      case _Tool.fat:
        final fat = bodyFat(
          age: age,
          sex: sex,
          abdomen: number(_Input.abdomen),
          triceps: number(_Input.triceps),
          thigh: number(_Input.thigh),
          suprailiac: number(_Input.side),
        );
        return _Result('Оценка доли жира', '${numText(fat, 1)} %');
      case _Tool.step:
        final steps = walkingStep(number(_Input.height), sex);
        return _Result('Длина шага', '${numText(steps.cm, 1)} см', {
          'Шагов на 1 км': '≈ ${steps.stepsPerKm}',
        });
      case _Tool.pulse:
        final zone = pulseZone(age, number(_Input.resting).toInt());
        return _Result(
          '60–70 % резерва ЧСС',
          '${zone.low}–${zone.high} уд/мин',
          const {},
          'от ${zone.low} до ${zone.high} ударов в минуту',
        );
      case _Tool.metabolism:
        final energy = metabolism(
          kg: kg,
          height: number(_Input.height),
          age: age,
          activity: activity,
          sex: sex,
        );
        return _Result(
          'С учётом активности',
          '${energy.daily.round()} ккал/сутки',
          {
            'Базовый обмен': '${energy.basal.round()} ккал/сутки',
            'Коэффициент': '× ${numText(activity.factor, 3)}',
          },
        );
      case _Tool.calories:
        final kcal = trainingCalories(
          kg,
          number(_Input.duration),
          number(_Input.pulse).toInt(),
        );
        return _Result('За тренировку', '${kcal.round()} ккал');
      case _Tool.discs:
        final target = number(_Input.total);
        final bar = number(_Input.bar);
        require(target >= bar, 'Общий вес должен быть не меньше веса грифа.');
        final discs = plates(target, bar);
        final actual =
            bar +
            discs.entries.fold<double>(
              0,
              (sum, e) => sum + 2 * e.key * e.value,
            );
        return _Result(
          actual < target - .000001 ? 'Ближайший меньший вес' : 'Общий вес',
          '${numText(actual, 3)} кг',
          {
            if (discs.isEmpty) 'На сторону': 'Без дисков',
            for (final e in discs.entries)
              '${numText(e.key)} кг': '${e.value} шт. на сторону',
          },
        );
      case _Tool.units:
        throw StateError('Unit conversion updates on input');
    }
  }

  _Input? source;
  void convert(_Input input) {
    final raw = fields[input]!.text.trim().replaceAll(
      RegExp(r'(?<=\d)[   ](?=\d{3}(?:[   .,]|$))'),
      '',
    );
    final other =
        fields[input == _Input.pounds ? _Input.kilograms : _Input.pounds]!;
    final n = double.tryParse(raw.replaceAll(',', '.'));
    setState(() {
      source = input;
      error = raw.isEmpty
          ? 'Заполните поле'
          : n == null || !RegExp(r'^-?\d+([.,]\d+)?$').hasMatch(raw)
          ? 'Введите число'
          : n < 0
          ? 'Введите 0 или больше'
          : n > input.max
          ? 'Максимум — 1 000 000 ${input.unit}'
          : null;
      if (error != null) {
        other.clear();
        return;
      }
      final value = input == _Input.pounds
          ? n! * pound / 1000
          : n! * 1000 / pound;
      other.text = numText(value, 3).replaceFirstMapped(
        RegExp(r'^\d+'),
        (m) => grouped(int.parse(m[0]!)).replaceAll(' ', ' '),
      );
    });
  }

  void clearResult() {
    result = null;
    error = null;
  }

  void calculate() {
    FocusScope.of(context).unfocus();
    final invalid = form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      setState(clearResult);
      Scrollable.ensureVisible(invalid.first.context, alignment: .25);
      return;
    }
    setState(() {
      clearResult();
      try {
        result = compute();
      } on FormatException catch (e) {
        error = e.message;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = output.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> chooseActivity() async {
    final choice = await sheet<Activity>(
      context,
      'Физическая активность',
      (c, _) => [
        for (final level in Activity.values)
          item(
            level.title,
            () => close(c, level),
            sub: level.description,
            tail: Icon(
              level == activity
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: level == activity ? orange : muted,
            ),
          ),
      ],
    );
    if (choice != null && mounted && choice != activity) {
      setState(() {
        activity = choice;
        clearResult();
      });
    }
  }

  Widget inputField(_Input input, {required bool largeText}) {
    final units = tool == _Tool.units;
    final last = units && diary.lb
        ? input == _Input.kilograms
        : input == tool.inputs.last;
    final unit = input.useProfileUnit ? diary.unit : input.unit;
    return Padding(
      padding: EdgeInsets.only(bottom: largeText ? Space.page : Space.field),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (largeText) ...[label(input.title, bold: true), gap(Space.small)],
          Semantics(
            label: largeText ? input.title : null,
            child: TextFormField(
              key: ValueKey(input.name),
              controller: fields[input],
              maxLines: units && largeText ? 3 : 1,
              minLines: 1,
              keyboardType: TextInputType.numberWithOptions(
                decimal: !input.integer,
              ),
              textInputAction: last
                  ? TextInputAction.done
                  : TextInputAction.next,
              decoration: InputDecoration(
                labelText: largeText ? null : input.title,
                suffixText: unit.isEmpty ? null : unit,
                hintText: input == _Input.reps ? '1–10' : null,
                helperText: input.bounds(diary.lb),
                helperMaxLines: 5,
                errorText: units && source == input ? error : null,
                errorMaxLines: 5,
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
              onTap: () {
                final edit = fields[input]!;
                edit.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: edit.text.length,
                );
              },
              onChanged: (_) {
                if (units) {
                  convert(input);
                  return;
                }
                if (result != null || error != null) setState(clearResult);
              },
              validator: units
                  ? null
                  : (value) => input.validate(value, diary.lb),
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              onFieldSubmitted: last && !units ? (_) => calculate() : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget get sexPicker => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      label('Пол', bold: true),
      gap(8),
      GlassSegments<Sex>(
        options: const {Sex.male: 'Мужской', Sex.female: 'Женский'},
        value: sex,
        onChanged: (option) => setState(() {
          if (option != sex) clearResult();
          sex = option;
        }),
      ),
      gap(Space.page),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 24;
    return PeakScaffold(
      appBar: AppBar(title: const Text('Калькулятор')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Space.page,
            Space.top,
            Space.page,
            28,
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (largeText)
                  metric(tool.title, size: 16)
                else
                  Row(
                    children: [
                      Icon(tool.icon, color: orange, size: 24),
                      gap(),
                      Expanded(child: title(tool.title)),
                    ],
                  ),
                gap(),
                label(tool.summary),
                if (expanded) ...[gap(8), label(tool.description)],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => setState(() => expanded = !expanded),
                    label: Text(expanded ? 'Свернуть' : 'Читать дальше'),
                    icon: Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                    ),
                    iconAlignment: IconAlignment.end,
                  ),
                ),
                const Divider(),
                gap(Space.page),
                for (final input
                    in tool == _Tool.units && diary.lb
                        ? tool.inputs.reversed
                        : tool.inputs)
                  inputField(input, largeText: largeText),
                if (tool == _Tool.metabolism) ...[
                  box(
                    item(
                      'Физическая активность',
                      chooseActivity,
                      sub: '${activity.title} · ${activity.description}',
                      tail: const Icon(Icons.expand_more, color: muted),
                    ),
                    padding: 5,
                  ),
                  gap(Space.field),
                ],
                if (tool.sex) sexPicker,
                if (tool != _Tool.units) action('Рассчитать', calculate),
                if (tool != _Tool.units &&
                    (error != null || result != null)) ...[
                  gap(Space.page),
                  Semantics(
                    key: output,
                    liveRegion: true,
                    child: error != null
                        ? label(error!, color: red)
                        : _ResultCard(result!),
                  ),
                ],
                if (tool == _Tool.pulse) ...[
                  gap(),
                  label(
                    'Единой оптимальной зоны для снижения веса нет. При заболеваниях сердца или приёме препаратов, влияющих на пульс, обсудите интенсивность с врачом.',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard(this.result);
  final _Result result;
  @override
  Widget build(BuildContext context) => contentPanel(
    raised: true,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label(result.title, bold: true),
        gap(4),
        if (result.spoken != null)
          Semantics(
            label: result.spoken,
            excludeSemantics: true,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: label(result.value, size: 21, color: orange, bold: true),
              ),
            ),
          )
        else
          label(result.value, size: 24, color: orange, bold: true),
        if (result.rows.isNotEmpty) ...[
          gap(),
          const Divider(),
          gap(6),
          for (final row in result.rows.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(child: label(row.key)),
                  gap(6),
                  Expanded(
                    child: label(
                      row.value,
                      align: TextAlign.end,
                      bold: true,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
