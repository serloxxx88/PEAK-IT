import '../ui.dart';
import '../widgets/glass_segments.dart';
import 'record_history.dart';
import 'elo_details.dart';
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
        ] else
          'Текущий рейтинг, серии и сроки будут сброшены.',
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
        diary.usesSport
            ? 'Спортивный ELO для взрослых. Цели зависят от группы и вашей массы (${diary.weight(reading.value)}).'
            : 'Шкала ELO 2.0 для взрослых. Ступени зависят от выбранной группы и подтверждённой массы тела (${diary.weight(reading.value)}). Дневник доступен без рейтинга.',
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
        diary.usesSport
            ? 'Соберите четыре направления после подтверждения. До этого видны результаты отдельных упражнений и очки сезона.'
            : 'Новый период начинается с 0 ELO. Прежние записи останутся в истории. Учитываются занятия, завершённые после подтверждения с даты перехода.',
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
                  if (j.current == null) j.sportVersion = 4;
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

Future<void> adjustElo(BuildContext context, {bool subtract = false}) async {
  if (store.score == null) await configureRating(context);
  final score = store.score;
  if (!context.mounted || score == null) return;
  final personal = store.sport != null;
  final current = store.sport?.days.personal ?? score.r;
  String balanceText(int n) => '$n ${personal ? pointUnit(n) : 'ELO'}';
  if (subtract && current == 0) {
    hint('Баланс уже равен нулю');
    return;
  }
  bool allowed(int n) =>
      n > 0 &&
      (subtract
          ? n <= current
          : personal
          ? n <= 0x7fffffffffffffff - current && creditsFit(score.period, n)
          : score.canAdd(n));
  final amount = TextEditingController();
  final note = TextEditingController();
  final id = uid();
  bool submitted = false;
  String? error;
  await sheet<void>(
    context,
    personal
        ? (subtract ? 'Убрать очки' : 'Добавить очки')
        : subtract
        ? 'Убрать ELO'
        : 'Добавить ELO',
    (c, update) {
      final text = amount.text.trim();
      final points = int.tryParse(text, radix: 10) ?? 0;
      final valid = allowed(points);
      final delta = subtract ? -points : points;
      final result = current + (valid ? delta : 0);
      final amountTitle = subtract
          ? 'Сколько убрать · от 1 до $current'
          : 'Сколько добавить';
      const noteTitle = 'Причина (необязательно)';
      Widget balance(
        String title,
        String value, {
        Color color = Colors.white,
      }) => Padding(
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
        balance(
          personal ? 'Личный баланс' : 'Текущий рейтинг',
          balanceText(current),
        ),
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
        if (personal)
          label('Спортивный ELO и очки сезона сохранятся.')
        else
          balance('Уровень', '${level(result)}'),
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
                          (store.sport?.days.personal ?? store.score?.r) ==
                              current &&
                          (store.sport != null) == personal,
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
    },
  );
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
    store.sport != null
        ? 'Отменить $operation ${signed(credit.points)} от ${stamp(credit.day)}? Личный баланс пересчитается.'
        : 'Отменить $operation ${signed(credit.points)} ELO от ${stamp(credit.day)}? Рейтинг, уровень и достижения пересчитаются.',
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

const eloStrengthRules =
    'В ELO 2.0 у каждого из 36 упражнений свой лучший действующий результат. Все эти очки складываются. '
    'Основное упражнение даёт 40–400 очков, дополнительное — на 30% меньше, 28–280. '
    'Например, 50 очков за жим штанги и 85 за жим гантелей дают в сумме 135. Если улучшить жим штанги до 60 очков, прибавится ещё 10.';

const eloTrainingRules =
    'За 3 рабочих подхода за день даётся +15 ELO. Подходы всех завершённых тренировок складываются. '
    'Выполненный план даёт от +20 до +30 ELO за день, даже если в нём меньше трёх подходов. '
    'В ELO 2.0 второй зачётный день подряд даёт +8 ELO и обнуляет бонусную серию. Силовые очки начисляются полностью.';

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
  final sport = diary.usesSport, v4 = diary.usesV4;
  final version = v4 ? 4 : diary.sportVersion;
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
    section('${sport ? 'Спортивный ' : ''}ELO $version.0', top: 0),
    label(
      sport
          ? 'Сила и регулярность определяют рейтинг. У тренировок отдельные счета.'
          : 'Очки силы и тренировок складываются с ручными изменениями.',
    ),
    topic('Как получить очки?', [
      if (v4)
        'Например, за первый план на верх тела в воскресенье вы получите +20, а за полный план на ноги в понедельник +21. Каждый следующий план в серии добавляет одно очко до +30.',
      sport ? sportTrainingRules : eloTrainingRules,
      'На дату полагается одна награда. Считаются рабочие подходы всех завершённых занятий, включая замены. Разминка не входит. При выполнении плана позже в тот же день добавится только разница.',
      'Для зачёта выполните 60% назначенных подходов с округлением вверх. На каждое упражнение засчитывается не больше назначенного. Бонус за план +5, за каждый предыдущий план в серии ещё +1, максимум +10. Достижения за 3 и 10 планов считаются отдельно.',
      if (v4)
        'Добавление занятия может уменьшить награду за день. Свободное занятие даёт очки только в сезон.'
      else
        'За соседние зачётные дни серия бонусов обнуляется. День без зачёта возвращает полную награду.',
    ]),
    topic('Что будет при пропуске?', [
      'Первый пропуск в конце дня стоит до 20 ${sport ? "очков" : "ELO"}, следующие — до 30. Пропуск обнуляет бонус. Свободное занятие не заменяет план. Зачётный день прерывает череду пропусков.',
      if (sport)
        'Штраф применяется к каждому счёту в пределах остатка. Во время паузы нет наград и штрафов за занятия. Кварталы продолжают меняться по календарю.'
      else
        'Отдых сохраняет серию. Во время паузы меняют баланс только ручные операции. После паузы доступна полная награда. До ${stamp(trainingStart)} действуют прежние правила дисциплины.',
    ]),
    topic('Как учитывается сила?', [
      'Нужен один полный рабочий повтор без помощи. Считается фактический вес. Для двух гантелей введите сумму, для турника и брусьев — дополнительный груз. На блоке укажите маркировку. Пока она неизвестна, подход остаётся в рекордах без очков силы.',
      sport ? sportStrengthRules : eloStrengthRules,
      if (sport) ...[
        'Повторы не пересчитываются в предполагаемый максимум. В оценке силы участвуют ${sportLiftsFor(version).length} упражнений. Остальные учитываются в тренировках и личных рекордах.',
        'Учитываем среднее, второй по силе результат и самое слабое направление. Для силы 2 000 нужно среднее от 2 000, минимум по 1 800 везде и по 2 000 в двух направлениях. После 5 000 рост определяет слабейший результат.',
      ] else
        'Если упражнение оценено по старой и новой шкале, засчитывается больший результат за это упражнение. Очки за остальные упражнения прибавляются полностью. Личные рекорды сохраняются и после истечения срока.',
      if (v4) ...[
        'Для квадрицепсов можно выбрать жим ногами под 45° или гакк-приседания. Для задней поверхности бедра и ягодиц подойдут мост на полу и сгибания ног лёжа или сидя. Хватает одного упражнения на каждое направление.',
        'Подтвердите вариант и способ записи веса в подходе. Для контрольных дней укажите тот же тренажёр или снаряд. Старые подходы можно уточнить в истории тренировок.',
      ],
    ]),
    topic('Когда подтвердить силу?', [
      'Обычная лёгкая тренировка очки не снимает. После 56 активных дней без подтверждения или двух контрольных дней ниже результата за 28 дней на подтверждение остаётся 28 активных дней.',
      if (sport)
        'Затем в зачёт войдёт лучший сохранившийся результат. Пауза останавливает сроки силы. Окно регулярности движется по календарю.',
    ]),
    if (sport)
      topic('Когда меняется сезон?', [
        quarterRule,
        'При смене группы или категории сезонный зачёт начинается с нуля, а личный баланс сохраняется. Силу нужно собрать заново.',
      ]),
    if (v4)
      topic('Как считать дисциплину?', [
        'Один день из одного даёт 50%. Каждый понедельник берём 24 лучшие недели из 26 полных. За неделю делим число зачтённых дней на число плановых, минимум на два. Пустые недели дают ноль.',
        'Для зачёта нужен день регулярной программы с заданием от трёх подходов. В одном занятии выполните от 60% плана и минимум три подхода по заданным позициям. Паузы, короткие планы, разовые и свободные занятия в дисциплину не входят.',
        'До 80% дисциплины доля силы растёт равномерно от 70 до 100%. При силе 2 000 и дисциплине 80% вы получите 2 000 ELO, при 90% — 2 050, при 100% — 2 100.',
      ])
    else if (sport)
      topic('Как считать регулярность?', [
        'В окне последних 56 дней каждый зачёт охватывает свою дату и шесть предыдущих. Общие даты считаются один раз. При 42 охваченных днях сила учитывается полностью.',
      ]),
    topic(
      'Когда меняется категория?',
      [
        'Для перехода нужны три замера новой категории в разные дни за 14 дней с интервалом от недели между крайними и запасом 0,5 кг за границей. Смена только по подтверждению.',
        if (!sport)
          'Ступени зависят от группы и массы при подтверждении категории. Смена категории или группы начинает новый период с нуля.',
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
        if (sport)
          'Отметки 3 500 и 5 000 служат ориентирами. Место среди спортсменов можно определить только по реальной выборке.'
        else
          'Вручную можно добавить любое целое число очков больше нуля или списать до текущего баланса.',
      ],
      extra: [
        for (final (i, n) in levels.indexed)
          stat('Уровень ${i + 1}', _ruleText('${grouped(n)} ELO')),
      ],
    ),
  ], topPadding: Space.top);
}

class RatingPage extends StatelessWidget {
  const RatingPage({super.key});
  @override
  Widget build(BuildContext context) => live(() {
    if (store.sport case final sport?) return sportPage(context, sport);
    final score = store.score;
    final period = score?.period;
    final evidence = diary.evidence(today());
    final compact = MediaQuery.sizeOf(context).height < 850;
    final buttonSize = MediaQuery.sizeOf(context).width < 380 ? 15.0 : 16.0;
    return page('Рейтинг', [
      if (score == null) ...[
        title('Рейтинг по желанию. Дневник работает и без него'),
        gap(),
        label(
          'Настройте рейтинг и запишите по одному результату в четырёх направлениях.',
        ),
        gap(Space.small),
        for (final direction in sportDirectionsFor(4))
          label(direction, color: AppColors.text),
        gap(),
        action('Настроить рейтинг', () => configureRating(context)),
      ] else ...[
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  gap(9),
                  levelIcon(score.rank, size: 56),
                  gap(30),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('Уровень ${score.rank}', size: 16, bold: true),
                        gap(3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: metric('${grouped(score.r)} ELO', size: 29),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              gap(compact ? 12 : 16),
              gauge(score.fraction, height: 6),
              gap(8),
              LayoutBuilder(
                builder: (context, bounds) {
                  final caption = label(
                    score.caption,
                    align: TextAlign.center,
                    color: AppColors.text,
                  );
                  final upper = score.upper;
                  if (upper == null) return caption;
                  final low = grouped(score.lower);
                  final high = grouped(upper);
                  double width(String s) =>
                      textWidth(context, s, const TextStyle(fontSize: 14));
                  final stacked =
                      width(low) + width(high) + width(score.caption) + 10 >
                      bounds.maxWidth;
                  final limits = Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      label(low),
                      if (!stacked) Expanded(child: caption),
                      label(high),
                    ],
                  );
                  return stacked
                      ? Column(children: [limits, gap(Space.inset), caption])
                      : limits;
                },
              ),
            ],
          ),
          colors: AppColors.ratingGradient,
          padding: compact ? 17 : 20,
        ),
        section(
          'Состав рейтинга',
          top: compact ? 22 : 30,
          bottom: compact ? 9 : Space.field,
        ),
        groupRows([
          for (final (name, value) in [
            ('Сила', '${score.s}'),
            ('Тренировки', signed(score.d)),
            ('Вручную', signed(score.manual)),
            if (score.streak < 0)
              ('Пропуски подряд', '${-score.streak}')
            else
              ('Бонусная серия', '${score.streak}'),
          ])
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: compact ? 5 : 8,
              ),
              child: stat(
                name,
                value,
                color: name == 'Вручную' ? orange : AppColors.text,
              ),
            ),
        ], colors: AppColors.calendarGradient),
        if (score.s + score.d + score.manual != score.r) ...[
          gap(Space.small),
          label(
            'Сила показывает действующие ступени. При списании рейтинг не опускается ниже нуля.',
          ),
        ],
        gap(compact ? 12 : 16),
        Row(
          children: [
            Expanded(
              child: action(
                'Добавить ELO',
                () => adjustElo(context),
                icon: Icons.add,
                fontSize: buttonSize,
                background: AppColors.panel,
                height: 52,
                primary: false,
              ),
            ),
            gap(10),
            Expanded(
              child: action(
                'Убрать ELO',
                score.r == 0 ? null : () => adjustElo(context, subtract: true),
                icon: Icons.remove,
                fontSize: buttonSize,
                background: AppColors.panel,
                primary: false,
                height: 52,
              ),
            ),
          ],
        ),
        gap(compact ? 11 : 15),
        label(
          'Операцию можно отменить в истории рейтинга.',
          size: compact ? 13 : 14,
        ),
        if (evidence.isNotEmpty &&
            category(evidence.last.value) != score.period.kg) ...[
          gap(),
          action('Подтвердить новую категорию', () => configureRating(context)),
        ],
        section('Сила по направлениям', top: Space.section),
        StrengthDirections(score),
        gap(Space.page),
        compareRatingsRow(context),
      ],
      gap(Space.page),
      groupRows(
        [
          if (period != null) ...[
            actionRow(
              'История рейтинга',
              () => push(context, const _RatingHistory()),
              height: compact ? 50 : 58,
              leading: const Icon(Icons.history, color: muted),
            ),
            actionRow(
              'Группа и категория',
              () => configureRating(context),
              sub:
                  '${period.group == "M" ? "Мужская" : "Женская"} · ${categoryText(period.kg)}',
              height: compact ? 60 : 64,
              leading: const Icon(Icons.person_outline, color: muted),
            ),
          ],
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

String _eventDetails(Change event) {
  final day = event.training;
  final totals = '${stamp(event.day)} · итог ${grouped(event.r)} ELO';
  if (day != null) {
    if (event.nominal < 0) {
      return 'Штраф ${-event.nominal} · списано ${-event.delta} ELO\n$totals';
    }
    return [
      trainingBreakdown(day),
      if (day.reduced && day.passed) 'План зачтён без бонуса',
      totals,
    ].join('\n');
  }
  final name = event.day < trainingStart ? 'дисциплина' : 'тренировки';
  return [
    'Сила ${event.s} · $name ${event.d}${event.manual != 0 ? " · вручную ${event.manual}" : ""}',
    if (event.nominal != event.delta) 'До ограничений ${signed(event.nominal)}',
    totals,
  ].join('\n');
}

class _RatingHistory extends StatelessWidget {
  const _RatingHistory();
  @override
  Widget build(BuildContext context) => live(() {
    return page('История рейтинга', [
      for (final (index, s) in store.scores.reversed.indexed) ...[
        section(
          '${s.period.group == 'M' ? 'Мужская' : 'Женская'} · ${categoryText(s.period.kg)} · с ${stamp(s.period.day)}',
          top: index == 0 ? 0 : Space.section,
        ),
        Trend('Рейтинг · ELO', [
          for (final e in {for (final c in s.log) c.day: c.r}.entries)
            (day: e.key, value: e.value.toDouble()),
        ], orange),
        for (final event in s.log.reversed)
          item(
            event.reason.replaceAll(' кг', '\u00a0кг'),
            event.credit == null
                ? null
                : () => undoCredit(context, s.period, event.credit!),
            icon: event.credit == null ? null : Icons.undo,
            sub: _eventDetails(event),
            tail: label(
              signed(event.delta),
              color: event.delta >= 0 ? green : red,
            ),
          ),
      ],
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
    final score = store.score;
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
    final rating = store.sport == null ? score?.r : store.sport!.elo;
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
