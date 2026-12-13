import '../ui.dart';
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
        choices(measures.asMap(), type, (v) => setState(() => type = v)),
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
        gap(),
        Trend('${measures[type]} · $unit', [
          for (final m in list) (day: m.day, value: m.value / factor),
        ], green),
        for (final m in list.reversed)
          item(
            '${numText(m.value / factor)} $unit',
            () => measure(context, type, m),
            sub: stamp(m.day),
          ),
      ],
      bottom: action(
        'Записать замер',
        () => measure(context, type),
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
        box(
          Row(
            children: [
              levelIcon(score.rank, size: 70),
              gap(),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title('${score.r} ELO · Уровень ${score.rank}'),
                    label(
                      '${period!.group == "M" ? "Мужская" : "Женская"} · ${categoryText(period.kg)}',
                    ),
                    if (score.rank < 10)
                      label(
                        'До следующего · ${levels[score.rank] - score.r} ELO',
                        color: orange,
                      )
                    else
                      label('Высший уровень', color: green),
                  ],
                ),
              ),
            ],
          ),
        ),
        gap(),
        stat('Сила', '${score.s}'),
        stat('Дисциплина', signed(score.d)),
        if (score.manual != 0)
          stat('Вручную', signed(score.manual), color: orange),
        stat('Серия', signed(score.streak)),
        gap(),
        action(
          score.r == maxElo ? 'Достигнут максимум ELO' : 'Добавить ELO',
          score.r == maxElo ? null : () => adjustElo(context),
          icon: Icons.add,
        ),
        gap(8),
        action(
          'Убрать ELO',
          score.r == 0 ? null : () => adjustElo(context, subtract: true),
          icon: Icons.remove,
          primary: false,
        ),
        if (period.credits.isNotEmpty) ...[
          gap(8),
          label(
            'Чтобы отменить начисление или списание, нажмите на запись в истории.',
            size: 13,
          ),
        ],
        if (evidence.isNotEmpty &&
            category(evidence.last.value) != period.kg) ...[
          gap(),
          action('Подтвердить новую категорию', () => configureRating(context)),
        ],
        item(
          'Группа и категория',
          () => configureRating(context),
          icon: Icons.balance,
        ),
        for (final lift in lifts.entries) ...[
          section(lift.value),
          for (final t in score.thresholds.where((t) => t.lift == lift.key))
            item(
              'T${t.index + 1} · ${diary.weight(t.g)}',
              null,
              sub: t.grace != null
                  ? '${t.stale ? "Нет подтверждения" : "Две проверки ниже порога"} · осталось ${28 - score.active + t.grace!} дн.'
                  : t.lost != null
                  ? 'Утрачен · ${stamp(t.lost!)}'
                  : t.held != null
                  ? 'Удерживается'
                  : 'Не достигнут',
              tail: label(
                '${t.cost} ELO',
                color: t.grace != null
                    ? orange
                    : t.held != null
                    ? green
                    : muted,
              ),
            ),
        ],
      ],
      section('Правила PEAK-IT'),
      label(
        'Рейтинг можно изменить вручную в пределах от 0 до $maxElo ELO. Смена категории или группы начинает новый период с нуля.',
      ),
      gap(),
      label(
        'Игровая шкала v1 · в проверке. Пороги рассчитаны по данным OpenPowerlifting Raw, 2010–2025. Участники соревнований отличаются от посетителей зала. Пороги не определяют безопасную нагрузку.',
      ),
      gap(),
      label(
        'Сила · лучший расчётный 1ПМ за день. Рабочие подходы без помощи, 1–10 повторов. Очки выдаются за каждый удерживаемый порог один раз. После двух контрольных дней ниже порога за 28 дней или 56 дней без подтверждения даётся 28 дней на восстановление.',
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
      if (store.scores.isNotEmpty) section('История рейтинга'),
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
    return page('Рекорды и достижения', [
      for (final (i, name) in awards.indexed)
        item(
          name,
          null,
          icon: store.earned.containsKey(i)
              ? Icons.emoji_events
              : Icons.lock_outline,
          color: store.earned.containsKey(i) ? orange : muted,
          sub: store.earned[i] == null
              ? 'Пока не получено'
              : stamp(store.earned[i]!),
        ),
      section('История рекордов'),
      if (peaks.isEmpty) label('Завершите тренировку с рабочим подходом.'),
      for (final p in peaks.reversed)
        item(
          p.ex.name,
          () => push(context, Summary(p.session.id)),
          sub:
              '${p.type} · ${stamp(p.session.day)}\n${p.improved ? "Улучшение" : "Первый результат"}',
          tail: label(
            p.unit == 'g' ? diary.weight(p.value) : '${p.value} ${p.unit}',
            color: green,
          ),
        ),
    ]);
  });
}
