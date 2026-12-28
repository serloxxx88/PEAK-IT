import '../ui.dart';
import '../widgets/glass_segments.dart';
import 'record_history.dart';
import 'sport_rating.dart';
import 'statistics_screen.dart';

String _measurement(int type) => switch (type) {
  3 => 'Обхват бёдер',
  5 => 'Обхват одного бедра',
  _ => measures[type],
};

int _firstPeriod(Measure? m) => m == null || m.type != 0
    ? -1
    : diary.periods.indexWhere((p) => p.evidence.contains(m.day));

Future<void> measure(BuildContext context, int type, [Measure? old]) async {
  int d = old?.day ?? today();
  final owner = store.profile;
  final lb = diary.lb;
  final text = TextEditingController(
    text: old == null
        ? ''
        : type == 0
        ? mass(old.value, lb)
        : numText(old.value / 10),
  );
  int? value() {
    final n = type == 0
        ? grams(text.text, lb)
        : ((parse(text.text) ?? 0) * 10).round();
    return n == null || n < 1 || n > (type == 0 ? 1000000 : 10000) ? null : n;
  }

  Measure? duplicate() => diary.body
      .where((m) => m.type == type && m.day == d && d != old?.day)
      .firstOrNull;
  bool submitted = false, checkedDay = false, busy = false;
  await sheet<void>(context, _measurement(type), (c, update) {
    final conflict = _firstPeriod(old);
    final existing = duplicate();
    Future<void> save(bool remove) async {
      if (busy || store.saving || owner != store.profile) return;
      final n = value();
      if (!remove && (n == null || existing != null)) {
        submitted = true;
        update();
        return;
      }
      if (!remove && old != null && d == old.day && n == old.value) {
        close(c);
        return;
      }
      final affected = conflict < 0
          ? <Period>[]
          : diary.periods.skip(conflict).toList();
      final credits = affected.expand((p) => p.credits).length;
      final confirmDay = today();
      final editing = diary;
      if (conflict >= 0 && old != null) {
        final command = remove
            ? 'Удалить замер'
            : n != old.value
            ? 'Изменить вес'
            : 'Изменить дату';
        final before = '${stamp(old.day)} · ${diary.weight(old.value)}';
        if (!await confirm(
          c,
          [
            'Вес для рейтинга',
            if (remove)
              'Удалить · $before'
            else
              '$before → ${stamp(d)} · ${diary.weight(n!)}',
            'С ${stamp(affected.first.day)} сбросится периодов · ${affected.length}.',
            'Ручные изменения этих периодов удалятся. Операций · $credits.',
            'Тренировки сохранятся. Рейтинг пересчитается.',
          ].join('\n'),
          no: 'Назад к замеру',
          yes: '$command и сбросить периоды',
          danger: true,
        )) {
          return;
        }
      } else if (remove &&
          !await confirm(c, 'Удалить замер?', yes: 'Удалить')) {
        return;
      }
      if (!c.mounted || owner != store.profile || busy) return;
      if (editing != diary ||
          confirmDay != today() ||
          _firstPeriod(old) != conflict ||
          (conflict >= 0 &&
              (affected.length != diary.periods.length - conflict ||
                  diary.periods
                          .skip(conflict)
                          .expand((p) => p.credits)
                          .length !=
                      credits)) ||
          (old != null &&
              !diary.body.any(
                (m) =>
                    m.day == old.day && m.type == type && m.value == old.value,
              )) ||
          (!remove && duplicate() != null)) {
        hint('Данные изменились. Проверьте замер ещё раз.');
        update();
        return;
      }
      busy = true;
      update();
      final ok = await store.change((j) {
        if (conflict >= 0) j.periods.removeRange(conflict, j.periods.length);
        j.body.removeWhere((m) => m.type == type && m.day == old?.day);
        if (!remove) j.body.add(Measure(d, type, n!));
      });
      busy = false;
      if (c.mounted) {
        if (ok) {
          close(c);
        } else {
          update();
        }
      }
    }

    return [
      if (conflict >= 0) label('Вес для рейтинга', color: orange),
      if (type == 3 || type == 5)
        label(type == 3 ? 'Вокруг бёдер и ягодиц' : 'Вокруг одной ноги'),
      item(
        stamp(d),
        () async {
          final day = await pickDay(c, d);
          if (day != null && c.mounted) {
            d = day;
            checkedDay = true;
            update();
          }
        },
        icon: Icons.calendar_month,
        horizontalPadding: 0,
      ),
      if (existing != null && (checkedDay || submitted)) ...[
        label('За эту дату уже есть замер', color: red),
        TextButton(
          onPressed: () async {
            await measure(c, type, existing);
            if (c.mounted) update();
          },
          child: const Text('Открыть замер'),
        ),
      ],
      gap(Space.field),
      field(
        text,
        type == 0 ? diary.unit : 'см',
        number: true,
        focus: true,
        onChange: (_) {
          if (submitted) update();
        },
      ),
      if (submitted && value() == null) ...[
        gap(Space.inset),
        label('Проверьте значение', color: red),
      ],
      gap(Space.field),
      action('Сохранить', busy ? null : () => save(false), busy: busy),
      if (old != null)
        TextButton(
          onPressed: busy ? null : () => save(true),
          child: label('Удалить', color: red),
        ),
    ];
  }, locked: () => busy);
}

class Measurements extends StatefulWidget {
  const Measurements({super.key});
  @override
  State<Measurements> createState() => _MeasurementsState();
}

class _MeasurementsState extends State<Measurements> {
  int type = 0;
  @override
  Widget build(BuildContext context) => live(() {
    final list = diary.body.where((m) => m.type == type).toList();
    final evidence = diary.evidence(today());
    final unit = type == 0 ? diary.unit : 'см';
    final factor = type == 0
        ? diary.lb
              ? pound
              : 1000
        : 10;
    return page(
      'Замеры',
      [
        box(
          actionRow(
            _measurement(type),
            () => sheet<void>(
              context,
              'Показатель',
              (c, _) => [
                for (int i = 0; i < measures.length; i++)
                  item(
                    _measurement(i),
                    () {
                      setState(() => type = i);
                      close(c);
                    },
                    tail: i == type
                        ? const Icon(Icons.check, color: orange)
                        : null,
                    horizontalPadding: 0,
                  ),
              ],
            ),
            height: 56,
            leading: const Icon(Icons.straighten, color: orange, size: 20),
            trailing: const Icon(Icons.expand_more, color: muted),
          ),
          colors: AppColors.calendarGradient,
          padding: 0,
        ),
        if (type == 0 &&
            diary.current != null &&
            evidence.isNotEmpty &&
            category(evidence.last.value) != diary.current!.kg)
          item(
            'Доступна смена категории',
            () => configureRating(context),
            sub: categoryText(category(evidence.last.value)),
            icon: Icons.balance,
          ),
        gap(17),
        if (list.isEmpty)
          label('Запишите первый замер, чтобы увидеть динамику.')
        else ...[
          Trend(
            '${_measurement(type)} · $unit',
            [for (final m in list) (day: m.day, value: m.value / factor)],
            AppColors.text,
            measurement: true,
          ),
          heading(
            'История замеров',
            '${list.length} ${plural(list.length, 'запись', 'записи', 'записей')}',
            top: Space.section,
            bottom: 14,
          ),
          groupRows([
            for (final m in list.reversed)
              InkWell(
                onTap: () => measure(context, type, m),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.page,
                    vertical: Space.small,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          runSpacing: Space.inset,
                          spacing: Space.small,
                          children: [
                            Text(
                              stamp(m.day),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (_firstPeriod(m) >= 0)
                              label('Вес для рейтинга', color: orange),
                            label(
                              '${numText(m.value / factor)} $unit',
                              color: AppColors.text,
                              size: 16,
                              bold: true,
                            ),
                          ],
                        ),
                      ),
                      gap(14),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 19,
                        color: muted,
                      ),
                    ],
                  ),
                ),
              ),
          ], colors: AppColors.calendarGradient),
        ],
      ],
      topPadding: Space.top,
      bottom: action(
        'Записать замер',
        () => measure(context, type),
        accent: true,
        fontSize: 17,
        icon: Icons.add,
      ),
    );
  });
}

Future<void> configureRating(BuildContext context) async {
  if (diary.evidence(today()).isEmpty && diary.current == null) {
    await measure(context, 0);
    if (diary.current == null && diary.evidence(today()).isEmpty) return;
  }
  if (!context.mounted) return;
  final owner = store.profile;
  String group = diary.current?.group ?? '';
  bool adult = diary.current != null;
  bool busy = false;
  await sheet<void>(context, 'Рейтинговая категория', (c, update) {
    final current = diary.current;
    final day = today();
    final evidence = diary.evidence(day);
    if (evidence.isEmpty && current == null) {
      return [label('Сначала запишите массу тела.')];
    }
    // A group change does not require evidence for another weight category.
    final anchor = current?.evidence.reduce((a, b) => a > b ? a : b);
    final reading =
        evidence.lastOrNull ??
        diary.body.firstWhere((m) => m.type == 0 && m.day == anchor);
    final kg = category(reading.value);
    final changeCategory = current != null && kg != current.kg;
    final changeGroup = current != null && group != current.group;
    String name(String code) => code == 'M' ? 'Мужская' : 'Женская';
    String consequences() {
      final days = store.sport?.days;
      return [
        if (changeGroup)
          '${name(current.group)} → ${name(group)}'
        else if (current != null)
          name(current.group),
        if (changeCategory)
          '${categoryText(current.kg)} → ${categoryText(kg)}'
        else if (current != null)
          categoryText(current.kg),
        if (days != null) ...[
          'Сезон · ${grouped(days.season)} → 0',
          'Личный баланс · ${grouped(days.personal)} сохранится',
          'Силу нужно собрать заново.',
        ],
      ].join('\n');
    }

    return [
      if (changeCategory) ...[
        label(
          '${categoryText(current.kg)} → ${categoryText(kg)}',
          bold: true,
          color: AppColors.text,
        ),
        for (final m in evidence)
          label('${stamp(m.day)} · ${diary.weight(m.value)}'),
      ] else
        title(categoryText(kg)),
      gap(),
      label(
        'Спортивный ELO для взрослых. Цели зависят от группы и вашей массы (${diary.weight(reading.value)}).',
      ),
      gap(Space.small),
      choices({'M': 'Мужская', 'F': 'Женская'}, group, (s) {
        group = s;
        update();
      }),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: adult,
        title: const Text('Мне есть 18 лет'),
        onChanged: (v) {
          adult = v!;
          update();
        },
      ),
      label(
        'Соберите четыре направления после подтверждения. До этого видны результаты отдельных упражнений и очки сезона.',
      ),
      gap(),
      action(
        current == null
            ? 'Включить рейтинг'
            : changeCategory
            ? 'Сменить категорию'
            : changeGroup
            ? 'Сменить группу'
            : 'Сменить группу или категорию',
        busy || !adult || group.isEmpty || current?.key == '$group$kg'
            ? null
            : () async {
                final notice = consequences();
                if (current != null &&
                    !await confirm(
                      c,
                      notice,
                      no: changeCategory
                          ? 'Остаться в текущей'
                          : 'Оставить группу',
                      yes: changeCategory
                          ? 'Сменить категорию'
                          : 'Сменить группу',
                    )) {
                  return;
                }
                if (!c.mounted || owner != store.profile || busy) return;
                final updated = diary.evidence(today());
                if (current != diary.current ||
                    day != today() ||
                    notice != consequences() ||
                    updated.length != evidence.length ||
                    !updated.every(evidence.contains)) {
                  update();
                  hint('Данные изменились. Проверьте условия перехода.');
                  return;
                }
                busy = true;
                update();
                final ok = await store.change((j) {
                  j.periods.add(
                    Period(day, nowMs(), kg, group, [
                      if (evidence.isEmpty) reading.day,
                      for (final m in evidence) m.day,
                    ]),
                  );
                });
                busy = false;
                if (c.mounted) {
                  if (ok) {
                    close(c);
                  } else {
                    update();
                  }
                }
              },
        busy: busy,
      ),
    ];
  }, locked: () => busy);
}

Future<void> adjustPersonalBalance(
  BuildContext context, {
  bool subtract = false,
}) async {
  if (store.sport == null) await configureRating(context);
  final score = store.sport;
  if (!context.mounted || score == null) return;
  final current = score.days.personal;
  String balanceText(int n) => '$n ${pointUnit(n)}';
  if (subtract && current == 0) {
    hint('Баланс уже равен нулю');
    return;
  }
  bool allowed(int n) =>
      n > 0 &&
      (subtract
          ? n <= current
          : n <= 0x7fffffffffffffff - current && creditsFit(score.period, n));
  final amount = TextEditingController();
  final note = TextEditingController();
  final id = uid();
  bool submitted = false;
  String? error;
  await sheet<void>(context, subtract ? 'Убрать очки' : 'Добавить очки', (
    c,
    update,
  ) {
    final text = amount.text.trim();
    final points = int.tryParse(text, radix: 10) ?? 0;
    final valid = allowed(points);
    final delta = subtract ? -points : points;
    final result = current + (valid ? delta : 0);
    final amountTitle = subtract
        ? 'Сколько убрать · от 1 до $current'
        : 'Сколько добавить';
    const noteTitle = 'Причина (необязательно)';
    Widget balance(String title, String value, {Color color = Colors.white}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.inset),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: Space.small,
            runSpacing: Space.inset,
            children: [
              label(title, color: AppColors.metric),
              label(value, bold: true, color: color),
            ],
          ),
        );
    return [
      balance('Личный баланс', balanceText(current)),
      gap(),
      ExcludeSemantics(child: label(amountTitle)),
      gap(Space.small),
      Semantics(
        label: amountTitle,
        child: TextField(
          controller: amount,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          onTap: () => amount.selection = TextSelection(
            baseOffset: 0,
            extentOffset: amount.text.length,
          ),
          onChanged: (_) {
            error = null;
            update();
          },
        ),
      ),
      if (text.isNotEmpty && !valid) ...[
        gap(Space.inset),
        label(
          subtract
              ? 'Введите целое число от 1 до $current'
              : RegExp(r'^\+?0*[1-9]\d*$').hasMatch(text)
              ? 'Слишком большое число'
              : 'Введите целое число больше нуля',
          color: red,
        ),
      ],
      if (allowed(10)) ...[
        gap(Space.small),
        Wrap(
          spacing: Space.small,
          runSpacing: Space.small,
          children: [
            for (final n in [10, 50, 100, 200])
              if (allowed(n))
                ActionChip(
                  label: label(
                    signed(subtract ? -n : n),
                    color: AppColors.text,
                  ),
                  onPressed: () {
                    amount.value = TextEditingValue(
                      text: '$n',
                      selection: TextSelection.collapsed(offset: '$n'.length),
                    );
                    error = null;
                    update();
                  },
                ),
          ],
        ),
      ],
      gap(),
      ExcludeSemantics(child: label(noteTitle)),
      gap(Space.small),
      Semantics(
        label: noteTitle,
        child: TextField(controller: note, maxLength: 120),
      ),
      gap(Space.small),
      balance(
        subtract ? 'После списания' : 'После начисления',
        balanceText(result),
        color: orange,
      ),
      label('Спортивный ELO и очки сезона сохранятся.'),
      if (error != null) ...[gap(Space.inset), label(error!, color: red)],
      gap(error == null ? Space.field : Space.small),
      action(
        subtract ? 'Списать' : 'Начислить',
        !valid || submitted
            ? null
            : () async {
                if (submitted) return;
                submitted = true;
                update();
                final ok = await store.change((j) {
                  require(
                    j.current?.at == score.period.at &&
                        store.sport?.days.personal == current,
                    'Рейтинг изменился. Откройте форму ещё раз.',
                  );
                  j.current!.credits.add(
                    EloCredit(id, today(), delta, note.text.trim()),
                  );
                });
                if (!c.mounted) return;
                if (ok) {
                  close(c);
                } else {
                  submitted = false;
                  error =
                      'Не удалось изменить баланс. Проверьте сумму и повторите.';
                  update();
                }
              },
      ),
    ];
  });
}

Future<void> undoCredit(
  BuildContext context,
  Period period,
  EloCredit credit,
) async {
  final owner = store.profile;
  final operation = credit.points < 0 ? 'списание' : 'начисление';
  if (!await confirm(
    context,
    'Отменить $operation ${signed(credit.points)} от ${stamp(credit.day)}? Личный баланс пересчитается.',
    no: 'Оставить ${signed(credit.points).replaceFirst('-', '−')}',
    yes: 'Отменить $operation',
  )) {
    return;
  }
  if (owner != store.profile ||
      !diary.periods.contains(period) ||
      !period.credits.contains(credit)) {
    return;
  }
  await store.change((j) {
    final target = j.periods.singleWhere((p) => p.at == period.at);
    target.credits.removeWhere((e) => e.id == credit.id);
  });
}

String _ruleText(String text) => text
    .replaceAllMapped(RegExp(r'(\d) (?=\d{3}(?!\d))'), (m) => '${m[1]}\u00a0')
    .replaceAllMapped(
      RegExp(
        r'(\d) ?(?=%|ELO|кг|дней|дня|день|недел|активных|подход|очков|упражнен)',
      ),
      (m) => '${m[1]}\u00a0',
    )
    .replaceAllMapped(RegExp(r'(\d)–(?=\d)'), (m) => '${m[1]}\u2060–\u2060');

Widget ratingRules() {
  Widget topic(
    String title,
    List<String> lines, {
    List<Widget> extra = const [],
  }) => ExpansionTile(
    key: PageStorageKey(title),
    tilePadding: EdgeInsets.zero,
    title: label(title, color: AppColors.text, size: 16, bold: true),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final line in lines) ...[label(_ruleText(line)), gap()],
      ...extra,
    ],
  );
  return page('Правила PEAK-IT', [
    section('Спортивный ELO 4.0', top: 0),
    label(
      'Сила и дисциплина определяют рейтинг. У тренировок отдельные счета.',
    ),
    topic('Как получить очки?', [
      'Например, за первый план на верх тела в воскресенье вы получите +20, а за полный план на ноги в понедельник +21. Каждый следующий план в серии добавляет одно очко до +30.',
      sportTrainingRules,
      'На дату полагается одна награда. Считаются рабочие подходы всех завершённых занятий, включая замены. Разминка не входит. При выполнении плана позже в тот же день добавится только разница.',
      'Для зачёта выполните 60% назначенных подходов с округлением вверх. На каждое упражнение засчитывается не больше назначенного. Бонус за план +5, за каждый предыдущий план в серии ещё +1, максимум +10. Достижения за 3 и 10 планов считаются отдельно.',
      'Добавление занятия может уменьшить награду за день. Свободное занятие даёт очки только в сезон.',
    ]),
    topic('Что будет при пропуске?', [
      'Первый пропуск в конце дня стоит до 20 очков, следующие — до 30. Пропуск обнуляет бонус. Свободное занятие не заменяет план. Зачётный день прерывает череду пропусков.',
      'Штраф применяется к каждому счёту в пределах остатка. Во время паузы нет наград и штрафов за занятия. Кварталы продолжают меняться по календарю.',
    ]),
    topic('Как учитывается сила?', [
      'Нужен один полный рабочий повтор без помощи. Считается фактический вес. Для двух гантелей введите сумму, для турника и брусьев — дополнительный груз. На блоке укажите маркировку. Пока она неизвестна, подход остаётся в рекордах без очков силы.',
      sportStrengthRules,
      'Повторы не пересчитываются в предполагаемый максимум. В оценке силы участвуют ${sportLifts.length} упражнений. Остальные учитываются в тренировках и личных рекордах.',
      'Учитываем среднее, второй по силе результат и самое слабое направление. Для силы 2 000 нужно среднее от 2 000, минимум по 1 800 везде и по 2 000 в двух направлениях. После 5 000 рост определяет слабейший результат.',
      'Для квадрицепсов можно выбрать жим ногами под 45° или гакк-приседания. Для задней поверхности бедра и ягодиц подойдут мост на полу и сгибания ног лёжа или сидя. Хватает одного упражнения на каждое направление.',
      'Подтвердите вариант и способ записи веса в подходе. Для контрольных дней укажите тот же тренажёр или снаряд. Старые подходы можно уточнить в истории тренировок.',
    ]),
    topic('Когда подтвердить силу?', [
      'Обычная лёгкая тренировка очки не снимает. После 56 активных дней без подтверждения или двух контрольных дней ниже результата за 28 дней на подтверждение остаётся 28 активных дней.',
      'Затем в зачёт войдёт лучший сохранившийся результат. Пауза останавливает сроки силы. Дисциплина пересчитывается по календарю.',
    ]),
    topic('Когда меняется сезон?', [
      quarterRule,
      'При смене группы или категории сезонный зачёт начинается с нуля, а личный баланс сохраняется. Силу нужно собрать заново.',
    ]),
    topic('Как считать дисциплину?', [
      'Один день из одного даёт 50%. Каждый понедельник берём 24 лучшие недели из 26 полных. За неделю делим число зачтённых дней на число плановых, минимум на два. Пустые недели дают ноль.',
      'Для зачёта нужен день регулярной программы с заданием от трёх подходов. В одном занятии выполните от 60% плана и минимум три подхода по заданным позициям. Паузы, короткие планы, разовые и свободные занятия в дисциплину не входят.',
      'До 80% дисциплины доля силы растёт равномерно от 70 до 100%. При силе 2 000 и дисциплине 80% вы получите 2 000 ELO, при 90% — 2 050, при 100% — 2 100.',
    ]),
    topic(
      'Когда меняется категория?',
      [
        'Для перехода нужны три замера новой категории в разные дни за 14 дней с интервалом от недели между крайними и запасом 0,5 кг за границей. Смена только по подтверждению.',
      ],
      extra: [
        Builder(
          builder: (c) => item(
            'Замеры',
            () => push(c, const Measurements()),
            icon: Icons.straighten,
          ),
        ),
      ],
    ),
    topic(
      'Как растёт уровень?',
      [
        'Уровень 10 открывается при 2 000 ELO. Рейтинг может расти и дальше.',
        'Отметки 3 500 и 5 000 служат ориентирами. Место среди спортсменов можно определить только по реальной выборке.',
      ],
      extra: [
        for (final (i, n) in levels.indexed)
          stat(
            'Уровень ${i + 1}',
            _ruleText(i == 0 ? 'До ${levels[1]} ELO' : '${grouped(n)} ELO'),
          ),
      ],
    ),
  ], topPadding: Space.top);
}

class RatingPage extends StatelessWidget {
  const RatingPage({super.key});
  @override
  Widget build(BuildContext context) => live(() {
    if (store.sport case final sport?) return sportPage(context, sport);
    final compact = MediaQuery.sizeOf(context).height < 850;
    return page('Рейтинг', [
      title('Рейтинг по желанию. Дневник работает и без него'),
      gap(),
      label(
        'Настройте рейтинг и запишите по одному результату в четырёх направлениях.',
      ),
      gap(Space.small),
      for (final direction in sportDirections)
        label(direction, color: AppColors.text),
      gap(),
      action('Настроить рейтинг', () => configureRating(context)),
      gap(Space.page),
      groupRows(
        [
          actionRow(
            'Правила PEAK-IT',
            () => push(context, ratingRules()),
            leading: const Icon(Icons.menu_book_outlined, color: muted),
            height: compact ? 50 : 58,
          ),
        ],
        indent: 56,
        colors: AppColors.calendarGradient,
      ),
    ], topPadding: Space.top);
  });
}

class Achievements extends StatelessWidget {
  const Achievements({super.key});
  @override
  Widget build(BuildContext context) => live(() {
    final compact = MediaQuery.sizeOf(context).height < 840;
    final earned = store.earned.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final left = awards
        .asMap()
        .keys
        .where((id) => !store.earned.containsKey(id))
        .toList();
    final count = left.where((id) => id < 4).firstOrNull;
    final levelAward = left.where((id) => id >= 8).firstOrNull;
    final goals = <Widget>[];
    Widget goal(String title, String detail, double? percent) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 6,
              runSpacing: Space.inset,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [metric(title, size: 16), label(detail, size: 15)],
            ),
          ),
          if (percent != null) ...[
            gap(compact ? 11 : 16),
            gauge(percent, height: 6),
            gap(8),
          ],
        ],
      ),
    );
    if (count != null) {
      final n = [1, 10, 50, 100][count];
      left.remove(count);
      goals.add(
        goal(
          awards[count],
          '${diary.history.length} из $n',
          diary.history.length / n,
        ),
      );
    }
    final rating = store.sport?.elo;
    if (levelAward != null && rating != null) {
      final target = levelAward == 8 ? 5 : 10;
      final need = levels[target - 1] - rating;
      if (need > 0) {
        left.remove(levelAward);
        goals.add(
          goal(
            'Уровень $target',
            'Ещё $need ELO',
            level(rating) + 1 == target ? rating.fraction : null,
          ),
        );
      }
    }
    return page('Рекорды и достижения', [
      heading(
        'Получено',
        '${earned.length} из ${awards.length}',
        top: 0,
        bottom: 17,
      ),
      if (earned.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.inset),
          child: label('Здесь появятся заработанные награды.'),
        )
      else
        groupRows(
          [
            for (final e in earned)
              actionRow(
                earnedTitle(e.key),
                null,
                sub: stamp(e.value),
                height: compact ? 60 : 72,
                horizontalPadding: 14,
                leading: CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xff3d311c),
                  child: Icon(
                    e.key == 6
                        ? Icons.workspace_premium_outlined
                        : Icons.emoji_events_outlined,
                    color: AppColors.yellow,
                  ),
                ),
                trailing: const SizedBox.shrink(),
              ),
          ],
          indent: 74,
          colors: AppColors.calendarGradient,
        ),
      if (goals.isNotEmpty) ...[
        section('Ближайшие цели', top: compact ? 18 : 32),
        box(
          Column(
            children: [
              for (final (i, g) in goals.indexed) ...[
                if (i > 0) const Divider(),
                g,
              ],
            ],
          ),
          padding: compact ? 12 : 16,
          colors: AppColors.calendarGradient,
        ),
      ],
      if (left.isNotEmpty) ...[
        gap(12),
        box(
          actionRow(
            'Ещё ${left.length} ${plural(left.length, 'достижение', 'достижения', 'достижений')}',
            () => push(
              context,
              page('Цели', [
                for (final id in left)
                  item(
                    awards[id],
                    null,
                    icon: Icons.lock_outline,
                    sub: 'Пока не получено',
                  ),
              ]),
            ),
            leading: const Icon(Icons.lock_outline, color: muted),
            height: compact ? 50 : 56,
          ),
          padding: 0,
          colors: AppColors.calendarGradient,
        ),
      ],
      section('История рекордов'),
      const RecordHistory(),
    ], topPadding: Space.top);
  });
}
