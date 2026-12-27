import 'dart:math';
import '../domain/elo_scale.dart';
import '../ui.dart';
import 'athlete.dart' show adjustElo, configureRating, undoCredit;

const sportStrengthRules =
    'Для спортивного ELO нужны четыре направления. В каждом учитывается лучший действующий результат. Регулярность определяет от 85 до 100% оценки силы.';
const sportTrainingRules =
    'За три рабочих подхода за день даётся 15 очков, за выполненный план — от 20 до 30. Если вчера был зачёт, сегодня даётся 8. Очки идут в сезон и личный баланс.';

String _result(SportScore score) => score.elo == null
    ? 'Собрано ${score.collected} из 4'
    : '${grouped(score.elo!)} ELO';

String _load(String id, num g) => eloWeight(
  eloExercises[id]!,
  max(0, g.round()),
  format: diary.weight,
).replaceAll(' кг', '\u00a0кг');

String _mark(SportScore score, SportResult result) {
  final grace = result.grace;
  return [
    _load(result.id, result.grams),
    stamp(result.day),
    if (grace != null) 'На подтверждение ${28 - score.active + grace} дн.',
  ].join(' · ');
}

String _target(SportScore score, String id) {
  final lift = sportLifts[id]!;
  final current = score.best[id];
  final marks = score.marks(id);
  final leader = score.leaders[lift.direction];
  final step = lift.step;
  final maxLoad = eloExercises[id]!.pair ? 1000000 : 2000000;
  var target = current == null
      ? max(0, marks.grams.first)
      : marks.next(current.grams);
  // A heavier weight than one's own last attempt may still be below the
  // leading exercise. Find the first attainable load that beats the leader.
  if (target > maxLoad) return 'Выберите другой вариант движения';
  if (leader != null && marks.value(target) <= leader.points) {
    var lo = target ~/ step;
    var hi = maxLoad ~/ step;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (marks.value(mid * step) > leader.points) {
        hi = mid;
      } else {
        lo = mid + 1;
      }
    }
    target = lo * step;
    if (marks.value(target) <= leader.points) {
      return 'Выберите другой вариант движения';
    }
  }
  return 'Цель · ${_load(id, target)} → ${grouped(marks.value(target).floor())}';
}

Widget _header(SportScore score) {
  final elo = score.elo;
  final complete = elo != null;
  final total = score.total;
  return box(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (complete)
              levelIcon(score.rank!, size: 54)
            else
              const Icon(Icons.grid_view_rounded, size: 35, color: orange),
            gap(Space.page),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(
                    complete ? 'Уровень ${score.rank}' : 'Спортивный ELO',
                    bold: true,
                  ),
                  gap(4),
                  metric(_result(score), size: complete ? 30 : 23),
                ],
              ),
            ),
          ],
        ),
        gap(Space.page),
        if (complete) ...[
          gauge(elo.fraction),
          gap(Space.small),
          label(elo.caption),
          if (elo >= 2000)
            label(
              elo >= 5000
                  ? 'Исключительная сила'
                  : elo >= 3500
                  ? 'Ориентир профессионального уровня'
                  : 'Верхняя ступень для любителей',
              color: orange,
            ),
        ] else ...[
          Row(
            children: [
              for (final (i, result) in score.leaders.indexed) ...[
                if (i > 0) gap(6),
                Expanded(child: gauge(result == null ? 0 : 1)),
              ],
            ],
          ),
          gap(Space.field),
          label(
            'Чтобы узнать уровень, запишите по одному результату в каждом направлении.',
          ),
        ],
        if (total != null) ...[
          gap(Space.small),
          stat('Сила', numText(total.strength, 2)),
          label(total.limiter),
        ],
      ],
    ),
    colors: AppColors.ratingGradient,
  );
}

Widget sportSummary(BuildContext context, Session session) {
  final receipt = sportReceipt(diary, session);
  if (receipt == null) {
    return label(
      diary.stopped(session.day)
          ? 'Пауза · без начислений'
          : 'Тренировка завершена до включения рейтинга.',
    );
  }
  final (:before, :after) = receipt;
  final training = after.days.training!;
  final earned = after.days.earned - before.days.earned;
  final previous = before.elo;
  final current = after.elo;
  final rows = <Widget>[];
  for (final m in session.moves) {
    final id = m.ex.id;
    final lift = sportLifts[id];
    final sets = m.work.map((a) => sportLoad(m, a)).toList();
    if (sets.isEmpty) continue;
    final values = sets.map((s) => s.grams).whereType<num>();
    final reasons = sets.map((s) => s.reason).whereType<String>().toSet();
    final info = <String>[];
    if (lift != null && values.isNotEmpty) {
      final leader = after.leaders[lift.direction]!;
      final load = values.reduce(max);
      final points = after.marks(id).value(load);
      info.add('${_load(id, load)} · оценка ${numText(points, 2)}');
      if (leader.id != id) {
        info.add('В зачёте · ${knownExercises[leader.id]!.name}');
      } else if (points < leader.points) {
        info.add('Сохраняется лучший результат · ${_load(id, leader.grams)}');
      } else {
        info.add('В зачёте · ${sportDirections[lift.direction]}');
      }
      info.add(_target(after, id));
    }
    info.addAll(reasons);
    rows.add(
      item(
        m.ex.name,
        lift == null ? null : () => push(context, sportScalePage(after, id)),
        sub: info.join('\n'),
        horizontalPadding: Space.page,
      ),
    );
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      section('Спортивный ELO', top: Space.section),
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            metric(_result(after), size: 24),
            if (current != null && previous != null)
              label('Изменение · ${signed(current - previous)} ELO'),
            gap(Space.small),
            stat('За тренировку', signed(earned)),
            stat('Очки сезона', grouped(after.days.season)),
            stat('Личный баланс', grouped(after.days.personal)),
            if (!training.qualified)
              label('За дату ${training.sets} из 3 рабочих подходов.')
            else if (earned == 0)
              label('Награда за эту дату уже учтена.')
            else if (training.consecutive)
              label('Дни подряд · бонусная серия сброшена.')
            else if (training.passed && earned < training.totalReward)
              label('Доплата за план. За день +${training.totalReward}.'),
            if (training.passed && !training.consecutive && earned > 0)
              label(trainingBreakdown(training)),
            if (training.passed && training.consecutive)
              label('План зачтён без бонуса.'),
          ],
        ),
        colors: AppColors.ratingGradient,
      ),
      if (rows.isNotEmpty) ...[
        gap(Space.small),
        groupRows(rows, colors: AppColors.calendarGradient),
      ],
    ],
  );
}

Widget sportPage(BuildContext context, SportScore score) {
  final days = score.days;
  final period = score.period;
  final evidence = diary.evidence(today());
  return page('Рейтинг', [
    _header(score),
    section('Сила по направлениям', top: Space.section),
    groupRows([
      for (final (i, name) in sportDirections.indexed)
        actionRow(
          name,
          () => push(context, _direction(score, i)),
          height: 66,
          sub: score.leaders[i] == null
              ? 'Выбрать упражнение'
              : '${grouped(score.leaders[i]!.points.floor())} · ${knownExercises[score.leaders[i]!.id]!.name}',
        ),
    ], colors: AppColors.calendarGradient),
    gap(Space.small),
    label('В каждом направлении учитывается один лучший результат.'),
    section('Регулярность'),
    box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          stat(
            'В зачёте силы',
            '${numText(sportFactor(days.coverage) * 100, 2)}%',
          ),
          gap(Space.small),
          gauge(days.coverage / 42),
          gap(Space.field),
          label(
            'Охвачено ${days.coverage} из 56 дней. Для полного зачёта силы нужно 42.',
          ),
        ],
      ),
      colors: AppColors.calendarGradient,
    ),
    section('Тренировки'),
    groupRows([
      actionRow(
        'Очки сезона',
        () => push(context, _seasonPage(score)),
        sub:
            '${grouped(days.season)} · ${(date(store.scoreDay).month - 1) ~/ 3 + 1}-й квартал',
      ),
      actionRow(
        'Личный баланс',
        () => push(context, const _PersonalPage()),
        sub: '${grouped(days.personal)} · ручные операции',
      ),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.page,
          vertical: 10,
        ),
        child: stat(
          days.streak < 0 ? 'Пропуски подряд' : 'Бонусная серия',
          '${days.streak.abs()}',
        ),
      ),
    ]),
    gap(Space.small),
    label('Эти очки не прибавляются к спортивному ELO.'),
    if (evidence.isNotEmpty && category(evidence.last.value) != period.kg) ...[
      gap(),
      action('Подтвердить новую категорию', () => configureRating(context)),
    ],
    gap(Space.section),
    groupRows([
      actionRow(
        'История рейтинга',
        () => push(context, const _SportHistory()),
        leading: const Icon(Icons.history, color: muted),
      ),
      actionRow(
        'Группа и категория',
        () => configureRating(context),
        sub:
            '${period.group == 'M' ? 'Мужская' : 'Женская'} · ${categoryText(period.kg)} · ${diary.weight(score.bodyGrams)}',
        leading: const Icon(Icons.person_outline, color: muted),
      ),
      actionRow(
        'Личные медали',
        () => push(context, _medals(score)),
        leading: const Icon(Icons.military_tech_outlined, color: muted),
      ),
      if (score.excluded.isNotEmpty) _exclusionsRow(context, score),
      actionRow(
        'Правила PEAK-IT',
        () => push(context, sportRulesPage()),
        leading: const Icon(Icons.menu_book_outlined, color: muted),
      ),
      compareRatingsRow(context),
    ]),
  ], topPadding: Space.top);
}

Widget _direction(SportScore score, int index) => Builder(
  builder: (context) => page(sportDirections[index], [
    if (score.leaders[index] case final result?) ...[
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label(
              'В зачёте · ${grouped(result.points.floor())}',
              color: orange,
              bold: true,
            ),
            gap(Space.small),
            title(knownExercises[result.id]!.name),
            gap(Space.small),
            label(_mark(score, result)),
            gap(Space.small),
            label(_target(score, result.id), color: orange),
          ],
        ),
        colors: AppColors.ratingGradient,
      ),
    ] else
      label('Достаточно одного упражнения из списка.'),
    section('Упражнения'),
    groupRows([
      for (final lift in sportLifts.values.where((e) => e.direction == index))
        item(
          knownExercises[lift.id]!.name,
          () => push(context, sportScalePage(score, lift.id)),
          sub: score.best[lift.id] == null
              ? _target(score, lift.id)
              : '${grouped(score.best[lift.id]!.points.floor())} · ${_mark(score, score.best[lift.id]!)}',
          horizontalPadding: Space.page,
        ),
    ]),
    if (index == 1) ...[
      gap(),
      label(
        'Если вес блока ограничен или передача неизвестна, подойдёт тяга штанги или подтягивание.',
      ),
    ],
  ], topPadding: Space.top),
);

Widget sportScalePage(SportScore score, String id) {
  final marks = score.marks(id);
  final rule = eloExercises[id]!;
  return page('Силовые ориентиры', [
    title(knownExercises[id]!.name),
    if (score.best[id] case final result?) ...[
      gap(Space.small),
      label('${numText(result.points, 2)} · ${_mark(score, result)}'),
    ],
    section('Оценка движения'),
    box(
      Column(
        children: [
          for (final (i, n) in [200, 2000, 3500, 5000].indexed)
            stat(_load(id, marks.grams[i]), grouped(n)),
        ],
      ),
      colors: AppColors.calendarGradient,
    ),
    gap(),
    label(
      'Оценка между ориентирами растёт пропорционально весу. Цели для замен предварительные.',
    ),
    if (sportLifts[id]!.bar)
      label(
        'Считается вес с грифом от 20 кг. Для зачёта округляем вниз до 5 кг.',
      ),
    if (rule.pair)
      label('В дневник введите вес пары. Здесь указан вес одной гантели.'),
    if (rule.body)
      label('Без груза введите 0. Учитывается полная масса снаряжения и тела.'),
    if (rule.perSide)
      label('Выполните обеими сторонами и запишите более слабый результат.'),
    if (rule.cable)
      label(
        'При неизвестной передаче или пределе стека подойдёт тяга штанги в наклоне.',
      ),
    gap(),
    label(
      'Ориентиры служат для сравнения записей. Максимальная попытка не требуется.',
    ),
  ], topPadding: Space.top);
}

Widget sportRulesPage() => page('Правила PEAK-IT', [
  section('Спортивный ELO 3.0', top: 0),
  label(sportStrengthRules),
  gap(),
  label(
    'Нужен один полный рабочий повтор без помощи. Повторы не пересчитываются в предполагаемый максимум. 22 упражнения дают оценку силы, остальные участвуют в тренировках и личных рекордах.',
  ),
  gap(),
  label(
    'Учитываем среднее, второй по силе результат и самое слабое направление. Для 2 000 при полной регулярности нужно среднее от 2 000, минимум по 1 800 везде и по 2 000 в двух направлениях. После 5 000 рост определяет слабейший результат.',
  ),
  section('Регулярность'),
  label(
    'В окне последних 56 дней каждый зачёт охватывает свою дату и шесть предыдущих. Общие даты считаются один раз. При 42 охваченных днях сила учитывается полностью.',
  ),
  section('Подтверждение силы'),
  label(
    'После 56 активных дней без подтверждения или двух контрольных дней ниже результата за 28 дней на подтверждение остаётся 28 активных дней. Затем в зачёт войдёт лучший сохранившийся результат. Пауза останавливает сроки силы. Окно регулярности движется по календарю.',
  ),
  section('Тренировки'),
  label(sportTrainingRules),
  gap(),
  label(
    'Для зачёта плана выполните минимум 60% назначенных подходов с округлением вверх. Каждый зачётный день прерывает череду пропусков. За соседние дни серия бонусов обнуляется.',
  ),
  gap(),
  label(
    'Первый пропуск в конце дня стоит до 20 очков, следующие — до 30. Свободное занятие не заменяет план. Штраф применяется к каждому балансу в пределах остатка.',
  ),
  section('Сезон и личный баланс'),
  label(
    'В начале квартала сезон начинается с нуля, половина личных очков переносится с округлением вниз. Смена группы открывает новый сезонный зачёт и новые силовые результаты при сохранении личного баланса.',
  ),
  section('Уровни'),
  box(
    Column(
      children: [
        for (final (i, n) in levels.indexed)
          stat('Уровень ${i + 1}', '${grouped(n)} ELO'),
      ],
    ),
  ),
  gap(),
  label(
    'Уровень 10 продолжается выше 2 000. Отметки 3 500 и 5 000 служат ориентирами. Место среди спортсменов можно определить только по реальной выборке.',
  ),
], topPadding: Space.top);

Widget _seasonPage(SportScore score) {
  final days = score.days;
  return page('Очки сезона', [
    box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          metric(grouped(days.season), size: 30),
          label('Текущий сезон'),
          gap(),
          stat('За всё время начислено', grouped(days.earned)),
          stat('Списано за пропуски', grouped(days.lost)),
        ],
      ),
      colors: AppColors.ratingGradient,
    ),
    gap(),
    label(
      'В начале квартала сезонный счёт обнуляется. В личный баланс переходит половина остатка.',
    ),
    section('Прошлые сезоны'),
    if (days.archives.isEmpty)
      label('Здесь появится итог завершённого сезона.'),
    for (final a in days.archives.reversed)
      item(
        '${stamp(a.start)} – ${stamp(a.end)}',
        null,
        sub:
            'Сезон · ${grouped(a.season)}\nЛичный баланс · ${grouped(a.personal)}',
      ),
  ], topPadding: Space.top);
}

class _PersonalPage extends StatelessWidget {
  const _PersonalPage();
  @override
  Widget build(BuildContext context) => live(() {
    final score = store.sport;
    if (score == null) return const SizedBox.shrink();
    final amount = score.days.personal;
    return page('Личный баланс', [
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            metric(grouped(amount), size: 32),
            label('Очки за тренировки и ручные операции'),
          ],
        ),
        colors: AppColors.ratingGradient,
      ),
      gap(),
      label('Изменения здесь не влияют на спортивный ELO, уровень или сезон.'),
      gap(),
      action('Добавить очки', () => adjustElo(context), icon: Icons.add),
      gap(),
      action(
        'Убрать очки',
        amount == 0 ? null : () => adjustElo(context, subtract: true),
        icon: Icons.remove,
        primary: false,
      ),
      gap(),
      item(
        'История рейтинга',
        () => push(context, const _SportHistory()),
        sub: 'Нажмите на ручную операцию для отмены',
      ),
    ], topPadding: Space.top);
  });
}

class _SportHistory extends StatelessWidget {
  const _SportHistory();
  @override
  Widget build(BuildContext context) => live(() {
    final score = store.sport;
    if (score == null) return const SizedBox.shrink();
    final dates = <Day, List<Widget>>{};
    for (final c in score.changes.reversed) {
      (dates[c.day] ??= []).add(
        item(
          c.reason,
          null,
          sub: c.elo == null
              ? 'Собрано ${c.collected} из 4'
              : '${grouped(c.elo!)} ELO',
        ),
      );
    }
    for (final e in score.days.log.reversed) {
      final op = e.credit;
      (dates[e.day] ??= []).add(
        item(
          e.reason,
          op == null
              ? null
              : () => undoCredit(
                  context,
                  diary.periods.firstWhere((p) => p.credits.contains(op)),
                  op,
                ),
          icon: op == null ? null : Icons.undo,
          sub: [
            if (e.reward case final reward? when reward.planBonus > 0)
              trainingBreakdown(reward),
            if (op != null && op.points != e.personalDelta)
              'Сумма операции · ${signed(op.points)}',
            if (e.nominal < 0 && op == null) 'Назначен штраф · ${-e.nominal}',
            if (op == null)
              'Сезон ${signed(e.seasonDelta)} · итог ${grouped(e.season)}',
            'Личный баланс ${signed(e.personalDelta)} · итог ${grouped(e.personal)}',
          ].join('\n'),
        ),
      );
    }
    return page('История рейтинга', [
      for (final d in dates.keys.toList()..sort((a, b) => b.compareTo(a))) ...[
        section(stamp(d)),
        groupRows(dates[d]!),
      ],
    ]);
  });
}

Widget _exclusionsRow(BuildContext context, SportScore score) => actionRow(
  'Без оценки силы',
  () => push(
    context,
    page('Без оценки силы', [
      label(
        'Эти подходы остаются в дневнике. Рабочие подходы участвуют в зачёте тренировок.',
      ),
      for (final e
          in score.excluded.entries.toList()
            ..sort((a, b) => b.key.day.compareTo(a.key.day)))
        item(
          e.key.exercise,
          null,
          sub: '${stamp(e.key.day)} · ${e.key.reason} · ${e.value}',
        ),
    ]),
  ),
  sub: 'Причины по упражнениям и датам',
  leading: const Icon(Icons.info_outline, color: muted),
);

Widget _medals(SportScore score) {
  final accessory = eloExercises.values.where((e) => e.accessory);
  final marks = score.medals;
  String accessoryLabel(EloExercise rule) {
    final medal = score.accessoryMedals[rule.id];
    if (medal != null) return 'Медаль · ${_load(rule.id, medal)}';
    final first = rule.steps(score.period.group, score.bodyGrams).firstOrNull;
    return first == null
        ? 'Нет шкалы для текущей массы'
        : 'Первая медаль · ${_load(rule.id, first.grams)}';
  }

  return page('Личные медали', [
    label(
      'Медали отмечают пройденные силовые ориентиры. Дополнительных очков за них нет.',
    ),
    section('За всё время'),
    if (marks.isEmpty) label('Первая медаль открывается на отметке 200.'),
    for (final e in marks.entries)
      item(
        knownExercises[e.key]!.name,
        null,
        icon: Icons.military_tech_outlined,
        sub: 'Ориентир · ${grouped(e.value)}',
      ),
    section('Вспомогательные упражнения'),
    label(
      'Эти 14 упражнений учитываются в тренировках и личных рекордах. Для них сохраняются отдельные ступени.',
    ),
    for (final e in accessory)
      item(knownExercises[e.id]!.name, null, sub: accessoryLabel(e)),
  ]);
}

Widget compareRatingsRow(BuildContext context) => actionRow(
  'Сравнить расчёты',
  () => push(context, _Comparison()),
  sub: store.sport == null
      ? 'Попробовать спортивный ELO'
      : 'Спортивный ELO и ELO 2.0',
  leading: const Icon(Icons.compare_arrows, color: muted),
);

class _Comparison extends StatefulWidget {
  @override
  State<_Comparison> createState() => _ComparisonState();
}

class _ComparisonState extends State<_Comparison> {
  late Score source = store.score!;
  late final preview = store.sport ?? sportReplay(diary, store.scoreDay)!;
  late final modern = store.sport != null;
  bool busy = false;
  Future<void> change() async {
    if (busy) return;
    if (!identical(store.score, source)) {
      hint('Дневник изменился. Откройте сравнение заново.');
      close(context);
      return;
    }
    setState(() => busy = true);
    final ok = await store.change((j) => j.switchRating(store.earned));
    if (!mounted) return;
    if (ok) {
      close(context);
    } else {
      // A failed save restores an equivalent diary with a new score object.
      setState(() {
        source = store.score!;
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => page(
    'Сравнить расчёты',
    [
      label(
        'Предпросмотр по одному дневнику. Тренировки, замеры и ручные операции сохранятся. Вы сможете вернуться к прежнему расчёту.',
      ),
      section('ELO 2.0'),
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            metric('${grouped(source.r)} ELO'),
            label(
              'Уровень ${source.rank} · сумма упражнений, наград и ручных операций',
            ),
          ],
        ),
      ),
      section('Спортивный ELO 3.0'),
      _header(preview),
      gap(),
      label(sportStrengthRules),
      gap(),
      box(
        Column(
          children: [
            for (final (i, n) in sportDirections.indexed)
              stat(
                n,
                preview.leaders[i] == null
                    ? '—'
                    : grouped(preview.leaders[i]!.points.floor()),
              ),
            stat('Личный баланс', grouped(preview.days.personal)),
            stat('Очки сезона', grouped(preview.days.season)),
          ],
        ),
      ),
      gap(),
      label(
        'Прежний ELO не переносится в силу. Занятия пересчитываются по датам и массе каждого периода. Ручные операции входят только в личный баланс.',
      ),
      if (preview.excluded.isNotEmpty) _exclusionsRow(context, preview),
    ],
    bottom: action(
      modern ? 'Вернуть ELO 2.0' : 'Включить спортивный ELO',
      busy ? null : change,
      busy: busy,
    ),
    topPadding: Space.top,
  );
}
