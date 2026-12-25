import '../ui.dart';
import '../widgets/exercise_photo.dart';
import 'statistics_screen.dart';
import 'workout.dart';

Future<void> measure(BuildContext context, int type, [Measure? old]) async {
  int d = old?.day ?? today();
  final lb = diary.lb;
  final text = TextEditingController(
    text: old == null
        ? ''
        : type == 0
        ? mass(old.value, lb)
        : numText(old.value / 10),
  );
  String? error;
  await sheet<void>(context, measures[type], (c, update) {
    Future<void> save(bool remove) async {
      final value = type == 0
          ? grams(text.text, lb)
          : ((parse(text.text) ?? 0) * 10).round();
      if (!remove &&
          (value == null ||
              value < 1 ||
              value > (type == 0 ? 1000000 : 10000))) {
        error = 'Проверьте значение';
        update();
        return;
      }
      if (!remove &&
          diary.body.any(
            (m) => m.day != old?.day && m.day == d && m.type == type,
          )) {
        error = 'За эту дату уже есть замер. Измените его в списке.';
        update();
        return;
      }
      final conflict = old != null && type == 0
          ? diary.periods.indexWhere((p) => p.evidence.contains(old.day))
          : -1;
      if (conflict >= 0) {
        if (!await confirm(
          c,
          'На этом замере основана категория. Отменить переход и все последующие периоды с ${stamp(diary.periods[conflict].day)}? Ручные изменения ELO за эти периоды удалятся. Рейтинг пересчитается. Тренировки сохранятся.',
          yes: 'Отменить переходы',
        )) {
          return;
        }
      } else if (remove &&
          !await confirm(c, 'Удалить замер?', yes: 'Удалить')) {
        return;
      }
      final ok = await store.change((j) {
        if (conflict >= 0) j.periods.removeRange(conflict, j.periods.length);
        j.body.removeWhere((m) => m.type == type && m.day == old?.day);
        if (!remove) j.body.add(Measure(d, type, value!));
      });
      if (ok && c.mounted) close(c);
    }

    return [
      item(stamp(d), () async {
        final day = await pickDay(c, d);
        if (day != null) {
          d = day;
          update();
        }
      }, icon: Icons.calendar_month),
      field(text, type == 0 ? diary.unit : 'см', number: true, focus: true),
      gap(),
      if (error != null) label(error!, color: red),
      action('Сохранить', () => save(false)),
      if (old != null)
        TextButton(
          onPressed: () => save(true),
          child: label('Удалить', color: red),
        ),
    ];
  });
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
            measures[type],
            () => sheet<void>(
              context,
              'Показатель',
              (c, _) => [
                for (final (i, name) in measures.indexed)
                  item(
                    name,
                    () {
                      setState(() => type = i);
                      close(c);
                    },
                    tail: i == type
                        ? const Icon(Icons.check, color: orange)
                        : null,
                  ),
              ],
            ),
            height: 58,
            leading: const Icon(Icons.straighten, color: orange),
            trailing: const Icon(Icons.expand_more),
          ),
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
            '${measures[type]} · $unit',
            [for (final m in list) (day: m.day, value: m.value / factor)],
            AppColors.text,
            measurement: true,
          ),
          gap(8),
          heading(
            'История замеров',
            '${list.length} ${plural(list.length, 'запись', 'записи', 'записей')}',
          ),
          groupRows([
            for (final m in list.reversed)
              actionRow(
                stamp(m.day),
                () => measure(context, type, m),
                height: 52,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
                      child: label(
                        '${numText(m.value / factor)} $unit',
                        color: AppColors.text,
                        bold: true,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 19,
                      color: muted,
                    ),
                  ],
                ),
              ),
          ]),
        ],
      ],
      bottom: action(
        'Записать замер',
        () => measure(context, type),
        accent: true,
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
  final evidence = diary.evidence(today());
  if (evidence.isEmpty) {
    hint('Для перехода нужны три устойчивых замера.');
    return;
  }
  final kg = category(evidence.last.value);
  String group = diary.current?.group ?? '';
  bool adult = diary.current != null;
  await sheet<void>(
    context,
    'Рейтинговая категория',
    (c, update) => [
      title(categoryText(kg)),
      gap(),
      label(
        'Сравнение с результатами взрослых участников соревнований OpenPowerlifting. Группу для сравнения выбираете вы. Дневник доступен без рейтинга.',
      ),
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
        'Новый период начинается с 0 ELO. Прежние записи останутся в истории. Учитываются занятия, завершённые после подтверждения с даты перехода.',
      ),
      gap(),
      action(
        diary.current == null
            ? 'Включить рейтинг'
            : 'Сменить категорию и обнулить ELO',
        !adult || group.isEmpty || diary.current?.key == '$group$kg'
            ? null
            : () async {
                if (diary.current != null &&
                    !await confirm(
                      c,
                      'Текущий рейтинг, серии и сроки будут сброшены. Начать новый период?',
                      yes: 'Начать с нуля',
                    )) {
                  return;
                }
                if (await store.change(
                      (j) => j.periods.add(
                        Period(
                          today(),
                          nowMs(),
                          kg,
                          group,
                          evidence.map((m) => m.day).toList(),
                        ),
                      ),
                    ) &&
                    c.mounted) {
                  close(c);
                }
              },
      ),
    ],
  );
}

Future<void> adjustElo(BuildContext context, {bool subtract = false}) async {
  if (store.score == null) await configureRating(context);
  final score = store.score;
  if (!context.mounted || score == null) return;
  final remaining = subtract ? score.r : maxElo - score.r;
  if (remaining == 0) {
    hint(
      subtract ? 'Рейтинг уже равен нулю' : 'Достигнут максимум — $maxElo ELO',
    );
    return;
  }
  final amount = TextEditingController();
  final note = TextEditingController();
  final id = uid();
  bool submitted = false;
  String? error;
  await sheet<void>(context, subtract ? 'Убрать ELO' : 'Добавить ELO', (
    c,
    update,
  ) {
    final text = amount.text.trim();
    final points = int.tryParse(text, radix: 10) ?? 0;
    final valid = points > 0 && points <= remaining;
    final delta = subtract ? -points : points;
    final result = score.r + (valid ? delta : 0);
    return [
      stat('Текущий рейтинг', '${score.r} ELO'),
      gap(),
      field(
        amount,
        'Сколько ${subtract ? 'убрать' : 'добавить'} · от 1 до $remaining',
        number: true,
        focus: true,
        onChange: (_) {
          error = null;
          update();
        },
      ),
      if (text.isNotEmpty && !valid)
        label('Введите целое число от 1 до $remaining', color: red),
      Wrap(
        spacing: 8,
        children: [
          for (final n in [10, 50, 100, 200])
            if (n <= remaining)
              ActionChip(
                label: Text(signed(subtract ? -n : n)),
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
      gap(),
      TextField(
        controller: note,
        maxLength: 120,
        decoration: const InputDecoration(labelText: 'Причина (необязательно)'),
      ),
      stat(
        subtract ? 'После списания' : 'После начисления',
        '$result ELO',
        color: orange,
      ),
      stat('Уровень', '${level(result)}'),
      if (error != null) label(error!, color: red),
      gap(),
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
                        store.score?.r == score.r,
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
                      'Не удалось изменить ELO. Проверьте сумму и повторите.';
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
  final operation = credit.points < 0 ? 'списание' : 'начисление';
  if (!await confirm(
    context,
    'Отменить $operation ${signed(credit.points)} ELO от ${stamp(credit.day)}? Рейтинг, уровень и достижения пересчитаются.',
    yes: 'Отменить $operation',
  )) {
    return;
  }
  await store.change((j) {
    final target = j.periods.singleWhere((p) => p.at == period.at);
    target.credits.removeWhere((e) => e.id == credit.id);
  });
}

class RatingPage extends StatelessWidget {
  const RatingPage({super.key});
  @override
  Widget build(BuildContext context) => live(() {
    final score = store.score;
    final period = score?.period;
    final evidence = diary.evidence(today());
    return page('Рейтинг', [
      if (score == null) ...[
        title('Как работает ELO'),
        gap(),
        label(
          'Рейтинг складывается из силы и соблюдения программы. Занятия без плана влияют только на силу. Уровней десять. Для старта укажите массу тела и выберите группу.',
        ),
        gap(),
        action('Настроить рейтинг', () => configureRating(context)),
        gap(),
        action(
          'Добавить ELO',
          () => adjustElo(context),
          icon: Icons.add,
          primary: false,
        ),
      ] else ...[
        gap(2),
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
                        metric('${grouped(score.r)} ELO', size: 29),
                      ],
                    ),
                  ),
                ],
              ),
              gap(16),
              gauge(score.fraction, height: 7),
              gap(8),
              Row(
                children: [
                  label(grouped(score.lower)),
                  gap(5),
                  Expanded(
                    child: label(
                      score.caption,
                      align: TextAlign.center,
                      color: AppColors.text,
                    ),
                  ),
                  gap(5),
                  label(grouped(score.upper)),
                ],
              ),
              gap(8),
              label(
                '${period!.group == "M" ? "Мужская" : "Женская"} категория ${categoryText(period.kg)}',
              ),
            ],
          ),
          colors: AppColors.elevated,
          padding: 20,
        ),
        gap(8),
        section('Состав рейтинга'),
        groupRows([
          for (final (name, value) in [
            ('Сила', '${score.s}'),
            ('Дисциплина', signed(score.d)),
            ('Вручную', signed(score.manual)),
            ('Серия', signed(score.streak)),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: stat(
                name,
                value,
                color: name == 'Вручную' ? orange : AppColors.text,
              ),
            ),
        ]),
        gap(16),
        Row(
          children: [
            Expanded(
              child: action(
                'Добавить ELO',
                score.r == maxElo ? null : () => adjustElo(context),
                icon: Icons.add,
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
                primary: false,
                height: 52,
              ),
            ),
          ],
        ),
        gap(15),
        label('Операцию можно отменить в истории рейтинга.'),
        gap(22),
        if (evidence.isNotEmpty &&
            category(evidence.last.value) != period.kg) ...[
          gap(),
          action('Подтвердить новую категорию', () => configureRating(context)),
        ],
      ],
      groupRows([
        if (score != null) ...[
          actionRow(
            'История рейтинга',
            () => push(context, const _RatingHistory()),
            leading: const Icon(Icons.history, color: muted),
          ),
          actionRow(
            'Группа и категория',
            () => configureRating(context),
            leading: const Icon(Icons.person_outline, color: muted),
          ),
        ],
        actionRow(
          'Правила PEAK-IT',
          () => push(
            context,
            page('Правила PEAK-IT', [
              label(
                'Рейтинг можно изменить вручную в пределах от 0 до $maxElo ELO. Смена категории или группы начинает новый период с нуля.',
              ),
              gap(),
              label(
                'За новые подходы силовые очки пока не начисляются. Для прежних результатов действуют прежние сроки подтверждения.',
              ),
              gap(),
              label(
                'Дисциплина · от −300 до +300. Зачёт от 60% плана. Серии дают +10…20 или −10…30, лимит ±60 в неделю. Оформленная пауза замораживает сроки и очки.',
              ),
              gap(),
              label(
                'Для перехода нужны три замера новой категории в разные дни за 14 дней с интервалом от недели между крайними и запасом 0,5 кг за границей. Смена только по подтверждению.',
              ),
              item(
                'Замеры',
                () => push(context, const Measurements()),
                icon: Icons.straighten,
              ),
            ]),
          ),
          leading: const Icon(Icons.menu_book_outlined, color: muted),
        ),
      ], indent: 56),
    ]);
  });
}

class _RatingHistory extends StatelessWidget {
  const _RatingHistory();
  @override
  Widget build(BuildContext context) => live(() {
    return page('История рейтинга', [
      for (final s in store.scores.reversed) ...[
        section(
          '${s.period.group} · ${categoryText(s.period.kg)} · с ${stamp(s.period.day)}',
        ),
        Trend('Рейтинг · ELO', [
          for (final e in {for (final c in s.log) c.day: c.r}.entries)
            (day: e.key, value: e.value.toDouble()),
        ], orange),
        for (final event in s.log.reversed)
          item(
            event.reason,
            event.credit == null
                ? null
                : () => undoCredit(context, s.period, event.credit!),
            icon: event.credit == null ? null : Icons.undo,
            sub:
                '${stamp(event.day)} · сила ${event.s} · дисциплина ${event.d}${event.manual != 0 ? " · вручную ${event.manual}" : ""} · итог ${event.r}${event.nominal != event.delta ? " · до ограничений ${signed(event.nominal)}" : ""}',
            tail: label(
              signed(event.delta),
              color: event.delta >= 0 ? green : red,
            ),
          ),
      ],
    ]);
  });
}

class Achievements extends StatelessWidget {
  const Achievements({super.key});
  @override
  Widget build(BuildContext context) => live(() {
    final peaks = records(diary.history);
    final earned = store.earned.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final left = awards
        .asMap()
        .keys
        .where((id) => !store.earned.containsKey(id))
        .toList();
    final count = left.where((id) => id < 4).firstOrNull;
    final score = store.score;
    final level = left.where((id) => id >= 8).firstOrNull;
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
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [metric(title, size: 16), label(detail, size: 15)],
            ),
          ),
          if (percent != null) ...[gap(16), gauge(percent, height: 7), gap(8)],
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
    if (level != null && score != null) {
      final target = level == 8 ? 5 : 10;
      final need = levels[target - 1] - score.r;
      if (need > 0) {
        left.remove(level);
        goals.add(
          goal(
            'Уровень $target',
            'Ещё $need ELO',
            score.rank + 1 == target ? score.fraction : null,
          ),
        );
      }
    }
    return page('Рекорды и достижения', [
      heading('Получено', '${earned.length} из ${awards.length}'),
      if (earned.isEmpty)
        label('Здесь появятся заработанные награды.')
      else
        groupRows([
          for (final e in earned)
            actionRow(
              e.key == 6 ? 'Личный рекорд улучшен' : awards[e.key],
              null,
              sub: stamp(e.value),
              height: 72,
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
        ]),
      if (goals.isNotEmpty) ...[
        gap(8),
        section('Ближайшие цели'),
        box(
          Column(
            children: [
              for (final (i, g) in goals.indexed) ...[
                if (i > 0) const Divider(),
                g,
              ],
            ],
          ),
          padding: 14,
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
          ),
          padding: 0,
        ),
      ],
      section('История рекордов'),
      if (peaks.isEmpty) label('Завершите тренировку с рабочим подходом.'),
      if (peaks.isNotEmpty)
        groupRows([
          for (final p in peaks.reversed)
            item(
              p.ex.name,
              () => push(context, Summary(p.session.id)),
              leading: ExercisePhoto(p.ex, size: 44),
              sub:
                  '${p.type} · ${stamp(p.session.day)}\n${p.improved ? "Улучшение" : "Первый результат"}',
              tail: label(
                p.unit == 'g' ? diary.weight(p.value) : '${p.value} ${p.unit}',
                color: green,
              ),
            ),
        ]),
    ]);
  });
}
