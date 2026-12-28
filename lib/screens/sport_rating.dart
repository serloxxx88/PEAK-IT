import 'dart:math';
import '../domain/elo_scale.dart';
import '../domain/workout_markers.dart';
import '../ui.dart';
import '../widgets/glass_segments.dart';
import 'sport_discipline.dart';
import 'workout.dart' show Summary, Workout;
import 'profile_screen.dart' show Settings;
import 'athlete.dart' show adjustElo, configureRating, undoCredit, ratingRules;

String get sportStrengthRules => diary.usesV4
    ? 'Спортивный ELO 4.0 учитывает лучший результат в каждом из четырёх направлений. База — 70% силы. Выполнение программы открывает ещё 30%. Выше 80% дисциплины добавляется премия до 5% силы, максимум 100 ELO.'
    : 'Для спортивного ELO нужны четыре направления. В каждом учитывается лучший действующий результат. Регулярность определяет от 85 до 100% оценки силы.';
String get sportTrainingRules => diary.usesV4
    ? 'За день полагается одна награда. Три рабочих подхода дают +15 в сезон. Выполненный план приносит от +20 до +30 в сезон и личный баланс.\n\n'
          'С ${stamp(splitStart)} за два зачётных дня подряд можно получить полную награду. Сравниваем подходы по основным группам мышц. За 100% берём день с меньшим числом подходов. При совпадении от 50% за второй день даём +8 и сбрасываем серию.\n\n'
          'Если данных о группах не хватает для решения, даём +8 и сохраняем серию без роста. То же правило действует, если группы разные, план выполнен, но за весь второй день набралось только 1–2 рабочих подхода.'
    : 'За три рабочих подхода за день даётся 15 очков, за выполненный план — от 20 до 30. Если вчера был зачёт, сегодня даётся 8. Очки идут в сезон и личный баланс.';

String _result(SportScore score) => score.elo == null
    ? 'Собрано ${score.collected} из 4'
    : '${grouped(score.elo!)} ELO';

String _exerciseCount(int count) =>
    '$count ${plural(count, 'упражнение', 'упражнения', 'упражнений')}';

String _load(String id, num g, {bool target = false, bool exact = false}) {
  final rule = eloExercises[id];
  final grams = max(0, g.round());
  String format(int n) {
    if (!diary.lb) return diary.weight(n).replaceAll(' кг', '\u00a0кг');
    if (!exact) return overviewWeight(n, target: target);
    // Always round a minimum upward, including the per-dumbbell threshold.
    final lbs = target ? (n / pound * 1000).ceil() / 1000 : n / pound;
    return '${numText(lbs, 3)}\u00a0фунт. (${mass(n, false)}\u00a0кг)';
  }

  if (diary.lb && !exact) {
    if (rule?.pair == true) return '${format(grams)} за гантель';
    if (rule?.body == true && grams > 0) return 'Груз ${format(grams)}';
  }
  return rule == null ? format(grams) : eloWeight(rule, grams, format: format);
}

String _mark(SportScore score, SportResult result) {
  final grace = result.grace;
  return [
    _load(result.id, result.grams),
    ?legVariantLabels[result.loadVariant],
    if (result.equipment.isNotEmpty) result.equipment,
    stamp(result.day),
    if (grace != null) 'На подтверждение ${28 - score.active + grace} дн.',
  ].join(' · ');
}

String _precise(num n) {
  final s = numText(n, 2).split(',');
  return [
    grouped(int.parse(s.first)).replaceAll(' ', '\u00a0'),
    ...s.skip(1),
  ].join(',');
}

final _legMilestones = [...levels.skip(1), 3500, 5000];

({String text, bool limited, String? forecast}) _goal(
  SportScore score,
  String id, {
  bool? floorBar,
  Entry? set,
  bool details = false,
}) {
  final lift = score.lifts[id]!;
  final leader = score.leaders[lift.direction];
  final current = score.best[id];
  final marks = score.marks(id);
  final leg = legVariants.containsKey(id);
  final bar =
      floorBar ?? (set?.loadVariant ?? current?.loadVariant) == 'floorBar20';
  final milestone = leg
      ? _legMilestones.where((n) => n > (current?.points ?? 0)).firstOrNull
      : null;
  final own = milestone != null
      ? marks.target(milestone, floorBar: bar)
      : current == null
      ? max(0, marks.grams.first)
      : marks.next(current.grams, floorBar: bar);
  final maximum = eloExercises[id]?.pair == true ? 1000000 : 2000000;
  final limit = score.stackLimit(id, set);
  final capped = limit != null && own > limit;
  int target = own;
  if (capped) {
    target = limit;
  } else if (!leg &&
      leader != null &&
      leader.id != id &&
      marks.value(own) <= leader.points) {
    // At a tie the current leader is not guaranteed to change.
    final step = lift.step;
    var lo = own ~/ step;
    var hi = maximum ~/ step;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (marks.value(mid * step) > leader.points) {
        hi = mid;
      } else {
        lo = mid + 1;
      }
    }
    if (marks.value(lo * step) > leader.points) target = lo * step;
  }
  if (target > maximum) {
    return (
      text: 'Выберите другой вариант движения',
      limited: false,
      forecast: null,
    );
  }
  final previous = set?.g ?? current?.grams ?? 0;
  final value = marks.value(target);
  final moveAhead = leader != null && leader.id != id && value > leader.points;
  final ownTitle = leader?.id == id
      ? 'Следующий шаг'
      : current == null
      ? 'Первый рубеж'
      : 'Следующий рубеж';
  String line(String title, int g) =>
      '$title · ${_load(id, g, target: true)} → ${strengthPoints(marks.value(g))}';
  final showGoal = !capped || previous < target;
  return (
    text: [
      if (showGoal && (!details || !leg))
        line(moveAhead ? 'Обойти лидера' : ownTitle, target),
      if (details && moveAhead && own != target) line(ownTitle, own),
      if (details && leg && showGoal)
        diary.lb
            ? line(moveAhead ? 'Обойти лидера' : ownTitle, target)
            : '${moveAhead ? 'Обойти лидера' : ownTitle}. При ${_load(id, target, target: true)} ожидается ${strengthPoints(value)}.',
      if (details && diary.lb && showGoal)
        'Точный порог · ${_load(id, target, target: true, exact: true)}',
      if (capped)
        'Предел стека · ${_load(id, limit)}. Для следующего рубежа выберите другое упражнение.',
    ].join('\n'),
    limited: capped,
    forecast: details && leg && showGoal && value != value.floor()
        ? 'Прогноз при ${_load(id, target, target: true)} · ${_precise(value)}'
        : null,
  );
}

String _target(SportScore score, String id, {Entry? set}) =>
    _goal(score, id, set: set).text;

List<Widget> _resultDetails(SportScore score, String id, {String? forecast}) {
  final result = score.best[id];
  final fraction = result != null && result.points != result.points.floor();
  final first = score.leaders[score.lifts[id]!.direction]?.id == id;
  return [
    if (result != null) ...[
      gap(Space.small),
      label(
        '${first ? 'Сейчас' : 'Оценка упражнения'} · ${_mark(score, result)} · ${strengthPoints(result.points)}',
        color: AppColors.text,
      ),
    ],
    if (fraction || forecast != null || (result != null && diary.lb))
      ExpansionTile(
        title: const Text('Подробности'),
        tilePadding: EdgeInsets.zero,
        children: [
          if (fraction) label('Расчётная оценка · ${_precise(result.points)}'),
          if (result != null && diary.lb)
            label(_load(id, result.grams, exact: true)),
          if (forecast != null) label(forecast),
        ],
      ),
  ];
}

Widget _scaleRow(String load, String score, {bool heading = false}) =>
    Semantics(
      excludeSemantics: true,
      label: heading ? '$load. $score' : '$load. $score баллов силы',
      child: stat(load, score, color: heading ? muted : AppColors.text),
    );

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
            score.collected == 3
                ? 'Осталось одно направление · ${score.directions[score.leaders.indexOf(null)]}'
                : 'Чтобы узнать уровень, запишите по одному результату в каждом направлении.',
          ),
        ],
        if (total != null) ...[
          gap(Space.small),
          label(total.limiter),
          if (total.v4 case final parts?)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: label(
                'Как получились ${grouped(parts.elo)} ELO',
                color: AppColors.text,
                bold: true,
              ),
              children: [
                label(
                  '${grouped(parts.base)} + ${grouped(parts.unlocked)} + ${grouped(parts.premium)} = ${grouped(parts.elo)}',
                  color: AppColors.text,
                ),
                stat('База', grouped(parts.base)),
                stat('За программу', grouped(parts.unlocked)),
                stat('Премия', grouped(parts.premium), color: orange),
                gap(Space.small),
                label('Сила · ${_precise(total.strength)}'),
                label('Предел премии · ${_precise(parts.premiumCap)} ELO'),
              ],
            )
          else
            stat('Сила', numText(total.strength, 2)),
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
  final prior = before.days.training!;
  final training = after.days.training!;
  final earned = after.days.seasonEarned - before.days.seasonEarned;
  final personal = after.days.personalEarned - before.days.personalEarned;
  final d = after.discipline;
  final previous = before.elo;
  final current = after.elo;
  final rows = <Widget>[];
  for (final (direction, title) in after.directions.indexed) {
    final ids = {
      for (final m in session.moves)
        if (after.lifts[m.ex.id]?.direction == direction && m.sets.isNotEmpty)
          m.ex.id,
    };
    if (ids.isEmpty) continue;
    final leader = after.leaders[direction];
    rows.add(
      Padding(
        padding: const EdgeInsets.all(Space.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label(title, bold: true),
            if (leader != null)
              label(
                '${leader.day == session.day ? 'Лидер' : 'Лучший на ${stamp(leader.day)}'} · ${after.name(leader.id)} · ${strengthPoints(leader.points)}',
              ),
          ],
        ),
      ),
    );
    for (final id in ids) {
      num? load;
      Entry? best;
      final details = <Widget>[];
      final blocks = session.moves.where((m) => m.ex.id == id).toList();
      for (final m in blocks) {
        final block = session.moves.indexOf(m);
        for (final (i, set) in m.sets.indexed) {
          final (:grams, :reason) = sportLoad(m, set, version: after.version);
          if (grams != null && (load == null || grams >= load)) {
            load = grams;
            best = set;
          }
          final prefix = blocks.length == 1
              ? 'Подход ${i + 1}'
              : 'Блок ${block + 1} · подход ${i + 1}';
          final description = reason != null
              ? (id == 'bridge' && reason.contains('внешнее отягощение')
                    ? 'без дополнительного веса, без оценки силы'
                    : reason)
              : grams != null && after.bodyGrams > 0
              ? '${_load(id, grams)} · ${strengthPoints(after.marks(id).value(grams))}'
              : 'Нет оценки силы';
          details.add(
            item(
              '$prefix · $description',
              () =>
                  push(context, Workout(history: session, editSet: (block, i))),
            ),
          );
        }
      }
      final points = load == null || after.bodyGrams <= 0
          ? null
          : after.marks(id).value(load);
      rows.add(
        ExpansionTile(
          key: PageStorageKey('score-${session.id}-$id'),
          title: Text(after.name(id)),
          subtitle: points == null
              ? const Text('Без оценки силы')
              : Text('${_load(id, load!)} · ${strengthPoints(points)}'),
          children: [
            if (points != null && points != points.floor())
              label('Расчётная оценка · ${_precise(points)}'),
            if (after.bodyGrams > 0)
              item(
                _target(after, id, set: best),
                () => push(context, sportScalePage(after, id, set: best)),
              ),
            ...details,
          ],
        ),
      );
    }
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
            if (d != null) ...[
              stat('Дисциплина', disciplineText(d.q)),
              gap(Space.small),
              label(planOutcome(session)),
              if (isPlanSession(diary, session) &&
                  diary.slot(session.day)!.totalSets >= 3)
                label(
                  'Зачёт недели · ${d.current.done} из ${d.current.planned}. Пересчёт дисциплины ${stamp(d.nextMonday)}.',
                ),
            ],
          ],
        ),
        colors: AppColors.ratingGradient,
      ),
      section('Начисления'),
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _balanceChanges(earned, personal, after.days),
            const Divider(height: 24),
            if (!training.qualified)
              label('За дату ${training.sets} из 3 рабочих подходов.')
            else if (earned == 0 && personal == 0)
              label('Награда за эту дату уже учтена.')
            else if (prior.qualified &&
                prior.totalReward != training.totalReward)
              label(
                training.passed && !prior.passed && earned > 0
                    ? 'Доплата за план. За день +${training.totalReward}.'
                    : 'Пересчёт за день · +${prior.totalReward} → +${training.totalReward}.',
              ),
            if (training.splitDescription case final description?)
              label(description)
            else if (training.reduced)
              label('Дни подряд · бонусная серия сброшена.'),
            if (training.planBonus > 0 && earned > 0)
              label(trainingBreakdown(training)),
            if (training.passed &&
                training.reduced &&
                isPlanSession(diary, session))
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

Widget _balanceChanges(int season, int personal, SportDays totals) {
  final rows = [
    ('Очки сезона', season, grouped(totals.season)),
    ('Личный баланс', personal, grouped(totals.personal)),
  ];
  Color changeColor(int amount) => amount < 0
      ? red
      : amount > 0
      ? green
      : muted;
  return LayoutBuilder(
    builder: (context, constraints) {
      double width(String text) =>
          textWidth(context, text, const TextStyle(fontSize: 14));
      final minimum =
          width('Личный баланс') +
          width('За тренировку') +
          max(width('Всего'), rows.map((r) => width(r.$3)).reduce(max)) +
          32;
      if (minimum > constraints.maxWidth) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            label('За тренировку', bold: true, color: AppColors.text),
            for (final (name, change, _) in rows)
              stat(name, signed(change), color: changeColor(change)),
            const Divider(height: 20),
            label('Всего', bold: true, color: AppColors.text),
            for (final (name, _, amount) in rows) stat(name, amount),
          ],
        );
      }
      return Table(
        columnWidths: const {
          1: IntrinsicColumnWidth(),
          2: IntrinsicColumnWidth(),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              const SizedBox.shrink(),
              label('За тренировку'),
              Padding(
                padding: const EdgeInsets.only(left: 20),
                child: label('Всего', align: TextAlign.end),
              ),
            ],
          ),
          for (final (name, change, amount) in rows)
            TableRow(
              children: [
                label(name),
                label(
                  signed(change),
                  bold: true,
                  align: TextAlign.end,
                  color: changeColor(change),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 0, 8),
                  child: label(
                    amount,
                    bold: true,
                    align: TextAlign.end,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
        ],
      );
    },
  );
}

Widget sportPage(BuildContext context, SportScore score) {
  final days = score.days;
  final period = score.period;
  final evidence = diary.evidence(today());
  final latest = diary.body
      .where((m) => m.type == 0 && m.day <= today())
      .lastOrNull;
  final pausedUntil = diary.breaks.entries
      .where((e) => e.key <= today() && e.value >= today())
      .firstOrNull
      ?.value;
  return page('Рейтинг', [
    _header(score),
    if (pausedUntil != null)
      item(
        'Управлять паузой',
        () => push(context, const Settings(showPause: true)),
        sub: 'Пауза по ${stamp(pausedUntil)} включительно',
      ),
    section('Сила по направлениям', top: Space.section),
    groupRows([
      for (final (i, name) in score.directions.indexed)
        actionRow(
          name,
          () => push(context, _direction(score, i)),
          height: 66,
          sub: score.leaders[i] == null
              ? 'Упражнения и ориентиры'
              : '${grouped(score.leaders[i]!.points.floor())} · ${score.name(score.leaders[i]!.id)}',
        ),
    ], colors: AppColors.calendarGradient),
    gap(Space.small),
    label('В каждом направлении учитывается один лучший результат.'),
    if (score.discipline case final d?) ...[
      section('Дисциплина'),
      disciplineCard(d, score.total?.strength),
    ] else ...[
      section('Регулярность'),
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              label: 'Охвачено ${days.coverage} из 56 дней. Цель 42 дня',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  label(
                    days.coverage >= 42
                        ? 'Полный зачёт · ${days.coverage} из 56 дней'
                        : 'Для полного зачёта · ${days.coverage} из 42 дней',
                  ),
                  gap(Space.small),
                  gauge(days.coverage / 42),
                ],
              ),
            ),
            label('Учитываются последние 56 дней'),
            gap(Space.field),
            label(
              'В зачёте силы · ${numText(sportFactor(days.coverage) * 100, 2)} %',
              color: AppColors.text,
            ),
          ],
        ),
        colors: AppColors.calendarGradient,
      ),
    ],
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
        sub: [
          '${period.group == 'M' ? 'Мужская' : 'Женская'} · ${categoryText(period.kg)}',
          'При подтверждении · ${diary.weight(score.bodyGrams)} · ${stamp(period.evidence.reduce(max))}',
          if (latest != null && latest.value != score.bodyGrams)
            'Последний замер · ${diary.weight(latest.value)} · ${stamp(latest.day)}',
        ].join('\n'),
        leading: const Icon(Icons.person_outline, color: muted),
      ),
      actionRow(
        'Личные медали',
        () => push(context, _medals(score)),
        leading: const Icon(Icons.military_tech_outlined, color: muted),
      ),
      if (score.excluded.isNotEmpty) _exclusionsRow(context),
      actionRow(
        'Правила PEAK-IT',
        () => push(context, ratingRules()),
        leading: const Icon(Icons.menu_book_outlined, color: muted),
      ),
      compareRatingsRow(context),
    ]),
  ], topPadding: Space.top);
}

Widget _direction(SportScore score, int index) => Builder(
  builder: (context) => page(
    score.version == 4 && index == 3 ? 'Направление' : score.directions[index],
    [
      if (score.version == 4 && index == 3)
        section(score.directions[index], top: 0),
      if (score.leaders[index] case final result?) ...[
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label(
                'В зачёте · ${strengthPoints(result.points)}',
                color: orange,
                bold: true,
              ),
              gap(Space.small),
              title(score.name(result.id)),
              gap(Space.small),
              label(_mark(score, result)),
              gap(Space.small),
              label(_target(score, result.id), color: orange),
            ],
          ),
          colors: AppColors.ratingGradient,
        ),
      ] else
        label(
          'Запишите рабочий подход в одном из этих упражнений. Главная → ${diary.draft == null ? 'Начать тренировку' : 'Продолжить тренировку'}.',
        ),
      section('Упражнения'),
      groupRows([
        for (final lift in score.lifts.values.where(
          (e) => e.direction == index,
        ))
          item(
            score.name(lift.id),
            () => push(
              context,
              sportScalePage(score, lift.id, fromDirection: true),
            ),
            sub: [
              if (score.best[lift.id] case final b?)
                '${strengthPoints(b.points)} · ${_mark(score, b)}',
              if (score.leaders[index]?.id != lift.id) _target(score, lift.id),
            ].join('\n'),
            horizontalPadding: Space.page,
          ),
      ]),
      if (index == 1) ...[
        gap(),
        label(
          'Если вес блока ограничен или передача неизвестна, подойдёт тяга штанги или подтягивание.',
        ),
      ],
    ],
    topPadding: Space.top,
  ),
);

Widget sportScalePage(
  SportScore score,
  String id, {
  Entry? set,
  bool fromDirection = false,
}) {
  if (score.version == 4 && legVariants.containsKey(id)) {
    return _legScale(score, id, set: set, fromDirection: fromDirection);
  }
  final marks = score.marks(id);
  final rule = eloExercises[id];
  return page('Силовые ориентиры', [
    title(score.name(id)),
    ..._resultDetails(score, id),
    gap(Space.small),
    label(_goal(score, id, details: true).text, color: orange, bold: true),
    section('Оценка движения'),
    box(
      Column(
        children: [
          _scaleRow('Нагрузка', 'Очки силы', heading: true),
          for (final load in {for (final g in marks.grams) max(0, g)})
            _scaleRow(
              _load(id, load, target: true, exact: true),
              _precise(marks.value(load).floor()),
            ),
        ],
      ),
      colors: AppColors.calendarGradient,
    ),
    gap(),
    label(
      'Оценка между ориентирами растёт пропорционально весу. Цели для замен предварительные.',
    ),
    if (score.lifts[id]!.bar)
      label(
        'Считается вес с грифом от 20 кг. Для зачёта округляем вниз до 5 кг.',
      ),
    if (rule?.pair == true)
      label('В дневник введите вес пары. Здесь указан вес одной гантели.'),
    if (rule?.body == true)
      label('Без груза введите 0. Учитывается полная масса снаряжения и тела.'),
    if (rule?.perSide == true)
      label('Выполните обеими сторонами и запишите более слабый результат.'),
    if (rule?.cable == true)
      label(
        'При неизвестной передаче или пределе стека подойдёт тяга штанги в наклоне.',
      ),
    gap(),
    label(
      'Ориентиры служат для сравнения записей. Максимальная попытка не требуется.',
    ),
  ], topPadding: Space.top);
}

Widget _legScale(
  SportScore score,
  String id, {
  required Entry? set,
  required bool fromDirection,
}) {
  final marks = score.marks(id);
  final result = score.best[id];
  final limit = score.stackLimit(id, set);
  final direction = score.lifts[id]!.direction;
  var bar = (set?.loadVariant ?? result?.loadVariant) == 'floorBar20';
  return StatefulBuilder(
    builder: (context, update) {
      final goal = _goal(score, id, floorBar: bar, set: set, details: true);
      return page('Силовые ориентиры', [
        title(score.name(id)),
        ..._resultDetails(score, id, forecast: goal.forecast),
        gap(),
        if (id == 'bridge') ...[
          choices(
            {
              false: legVariantLabels['floorExternal']!,
              true: legVariantLabels['floorBar20']!,
            },
            bar,
            (value) => update(() => bar = value),
          ),
          gap(),
          label(
            bar
                ? 'Укажите вес вместе с грифом 20 кг. Для зачёта округляем вниз до 5 кг.'
                : 'Стопы и плечи на полу. Считается только внешнее отягощение на тазу.',
          ),
        ] else
          label(
            isLegStack(id)
                ? 'Укажите вес одного общего стека для двух ног. Номер плиты без веса не учитывается.'
                : 'Укажите сумму блинов с двух сторон без массы каретки. Движение выполняется двумя ногами.',
          ),
        gap(),
        label(goal.text, color: orange, bold: true),
        if (goal.limited)
          item('Посмотреть другие упражнения группы', () {
            if (fromDirection) {
              close(context);
            } else {
              push(context, _direction(score, direction));
            }
          }),
        gap(),
        label('Указан первый вес, с которым достигается порог.'),
        gap(Space.small),
        box(
          Column(
            children: [
              _scaleRow('Минимальный вес', 'Порог, баллы', heading: true),
              for (final n in _legMilestones)
                if (limit == null || marks.target(n, floorBar: bar) <= limit)
                  _scaleRow(
                    _load(
                      id,
                      marks.target(n, floorBar: bar),
                      target: true,
                      exact: true,
                    ),
                    _precise(n),
                  ),
            ],
          ),
          colors: AppColors.calendarGradient,
        ),
        gap(),
        if (limit != null && !goal.limited)
          label('Предел стека · ${_load(id, limit)}'),
        label(
          'Шкала предварительная. Достаточно одного полного рабочего повтора без помощи. Максимальная попытка не требуется.',
        ),
      ], topPadding: Space.top);
    },
  );
}

const quarterRule =
    'В начале квартала сезонный счёт обнулится. На личном счёте останется половина его прежней суммы с округлением вниз.';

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
          stat('За всё время начислено', grouped(days.seasonEarned)),
          stat('Списано за пропуски', grouped(days.seasonLost)),
        ],
      ),
      colors: AppColors.ratingGradient,
    ),
    gap(),
    label(quarterRule),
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
            if (score.discipline == null)
              label('Очки за тренировки и ручные операции')
            else ...[
              label('Выполненные планы и ручные операции'),
              stat('За планы за всё время', grouped(score.days.personalEarned)),
              stat('Списано за пропуски', grouped(score.days.personalLost)),
            ],
          ],
        ),
        colors: AppColors.ratingGradient,
      ),
      gap(),
      label('Изменения здесь не влияют на спортивный ELO, уровень или сезон.'),
      gap(Space.small),
      label(quarterRule),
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
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.page,
            vertical: Space.field,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (c.reason.isNotEmpty)
                label(c.reason, color: AppColors.text, size: 16),
              for (final row in c.scores)
                MergeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.inset),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: label(
                            row.name,
                            color: AppColors.text,
                            size: 16,
                          ),
                        ),
                        gap(Space.small),
                        metric(
                          _precise(row.points),
                          size: 16,
                          align: TextAlign.end,
                        ),
                      ],
                    ),
                  ),
                ),
              label(
                c.elo == null
                    ? 'Собрано ${c.collected} из 4'
                    : '${grouped(c.elo!)} ELO',
              ),
            ],
          ),
        ),
      );
    }
    Day? described;
    for (final e in score.days.log.reversed) {
      final op = e.credit;
      // One comparison per date, even if a category changed between sessions.
      final description = described == e.day || e.reward == null
          ? null
          : score.days.daily[e.day]?.splitDescription;
      if (description != null) described = e.day;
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
            ?description,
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

String _exclusionText(SportExclusion key, int count) {
  final n = '$count ${plural(count, 'подход', 'подхода', 'подходов')}';
  final reason = key.reason;
  return reason == 'До включения рейтинга'
      ? '$n до включения рейтинга'
      : '$n · ${reason[0].toLowerCase()}${reason.substring(1)}';
}

Future<void> _openExcluded(
  BuildContext context,
  SportScore score,
  SportExclusion key,
) async {
  final sources = score.exclusionSources[key]!;
  final sessions = {
    for (final w in diary.history)
      if (w.day == key.day) w.id: w,
  };
  final source = sources.length == 1
      ? sources.keys.single
      : await sheet<({String session, String exercise})>(
          context,
          key.exercise,
          (c, _) => [
            for (final source in sources.entries)
              if (sessions[source.key.session] case final w?)
                item(
                  TimeOfDay.fromDateTime(
                    DateTime.fromMillisecondsSinceEpoch(w.start),
                  ).format(c),
                  () => close(c, source.key),
                  sub: _exclusionText(key, source.value),
                ),
          ],
        );
  if (source != null && context.mounted) {
    final w = sessions[source.session];
    final first = w?.moves
        .where((m) => m.ex.id == source.exercise)
        .expand(
          (m) => m.sets.where(
            (set) =>
                sportLoad(m, set, version: score.version).reason == key.reason,
          ),
        )
        .firstOrNull;
    await push(
      context,
      Summary(source.session, exercise: source.exercise, source: first),
    );
  }
}

Widget _exclusionsRow(BuildContext context, [SportScore? preview]) => actionRow(
  'Без оценки силы',
  () => push(
    context,
    Builder(
      builder: (c) => live(() {
        final current = preview ?? store.sport;
        return page('Без оценки силы', [
          if (current == null || current.excluded.isEmpty)
            label('Нет подходов без оценки силы.')
          else ...[
            label(
              'Эти подходы остаются в дневнике. Рабочие подходы участвуют в зачёте тренировок.',
            ),
            for (final e
                in current.excluded.entries.toList()
                  ..sort((a, b) => b.key.day.compareTo(a.key.day)))
              item(
                '${e.key.exercise} · ${stamp(e.key.day)}',
                preview == null && current.exclusionSources.containsKey(e.key)
                    ? () => _openExcluded(c, current, e.key)
                    : null,
                sub: _exclusionText(e.key, e.value),
              ),
          ],
        ]);
      }),
    ),
  ),
  sub: 'Причины по упражнениям и датам',
  leading: const Icon(Icons.info_outline, color: muted),
);

Widget _medals(SportScore score) {
  final accessory = eloExercises.values.where((e) => e.accessory);
  final earned = [
    for (final e in score.medals.entries)
      item(
        score.name(e.key),
        null,
        icon: Icons.military_tech_outlined,
        sub: 'Ориентир · ${grouped(e.value)}',
      ),
    for (final e in score.accessoryMedals.entries)
      item(
        score.name(e.key),
        null,
        icon: Icons.military_tech_outlined,
        sub: 'Медаль · ${_load(e.key, e.value)}',
      ),
  ];
  final goals = <Widget>[], unavailable = <Widget>[];
  for (final rule in accessory) {
    if (score.accessoryMedals.containsKey(rule.id)) continue;
    final step = rule.steps(score.period.group, score.bodyGrams).firstOrNull;
    if (step == null) {
      unavailable.add(item(score.name(rule.id), null));
    } else {
      goals.add(
        item(
          score.name(rule.id),
          null,
          sub: 'Первая медаль · ${_load(rule.id, step.grams, target: true)}',
        ),
      );
    }
  }
  for (final id in score.lifts.keys) {
    if (!score.medals.containsKey(id)) {
      goals.add(
        item(
          score.name(id),
          null,
          sub:
              'Первая медаль · ${_load(id, score.marks(id).grams.first, target: true)}',
        ),
      );
    }
  }
  return page('Личные медали', [
    if (earned.isNotEmpty) ...[section('Получено', top: 0), ...earned],
    if (goals.isNotEmpty)
      ExpansionTile(
        title: const Text('Цели для первой медали'),
        initiallyExpanded: earned.isEmpty,
        children: goals,
      ),
    if (unavailable.isNotEmpty) ...[
      section('Нет шкалы для текущей массы'),
      ...unavailable,
    ],
    label(
      'Медали отмечают пройденные силовые ориентиры. Дополнительных очков за них нет.',
    ),
    label(
      'Эти ${_exerciseCount(accessory.length)} вспомогательных движений учитываются в тренировках и личных рекордах. Для них сохраняются отдельные ступени.',
    ),
  ]);
}

Widget compareRatingsRow(BuildContext context) => actionRow(
  'Сравнить расчёты',
  () => push(context, _Comparison()),
  sub: 'Сейчас ELO ${diary.sportVersion}.0 · сменить версию',
  leading: const Icon(Icons.compare_arrows, color: muted),
);

class _Comparison extends StatefulWidget {
  @override
  State<_Comparison> createState() => _ComparisonState();
}

class _ComparisonState extends State<_Comparison> {
  Score source = store.score!;
  Day asOf = store.scoreDay;
  int current = diary.sportVersion;
  late int target = current == 4 ? 3 : 4;
  final previews = <int, SportScore>{};
  bool busy = false;

  SportScore score(int version) => previews.putIfAbsent(
    version,
    () => version == current
        ? store.sport!
        : sportReplay(diary, asOf, version: version)!,
  );

  void reload() {
    setState(() {
      if (!identical(source, store.score)) previews.clear();
      source = store.score!;
      asOf = store.scoreDay;
      current = diary.sportVersion;
      if (target == current) target = current == 4 ? 3 : 4;
      busy = false;
    });
  }

  Future<void> change() async {
    if (busy) return;
    store.tick();
    if (store.score == null) {
      close(context);
      return;
    }
    if (!identical(store.score, source)) {
      reload();
      hint('Дневник изменился. Проверьте обновлённое сравнение.');
      return;
    }
    setState(() => busy = true);
    final ok = await store.change((j) => j.switchRating(target, store.earned));
    if (!mounted) return;
    if (ok || store.score == null) {
      close(context);
    } else {
      reload();
    }
  }

  Widget details(int version) {
    final s = version == 2 ? null : score(version);
    final rank = s == null ? source.rank : s.rank;
    return box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label(
            '${version == current ? 'Сейчас' : 'После перехода'} · ELO $version.0',
            bold: true,
          ),
          gap(Space.small),
          metric(s == null ? '${grouped(source.r)} ELO' : _result(s), size: 24),
          if (rank != null) label('Уровень $rank'),
          gap(Space.small),
          if (s == null)
            label(_exerciseCount(eloExercises.length))
          else ...[
            label('Сила · ${_exerciseCount(s.lifts.length)}', bold: true),
            for (final (index, direction) in s.directions.indexed)
              stat(
                direction,
                '${s.lifts.values.where((lift) => lift.direction == index).length}',
              ),
            gap(Space.small),
          ],
          stat(
            'Дисциплина',
            s?.discipline == null ? '—' : disciplineText(s!.discipline!.q),
          ),
          stat('Очки сезона', s == null ? '—' : grouped(s.days.season)),
          stat('Личный баланс', s == null ? '—' : grouped(s.days.personal)),
          if (version == 2)
            label(
              'Сумма очков упражнений, наград и ручных операций. Отдельных счетов нет.',
            )
          else if (version == 3)
            label(
              'Учтено ${numText(sportFactor(s!.days.coverage) * 100)}% силы по всем зачётным занятиям за 56 дней.',
            )
          else
            label(
              'К 70% силы добавляется до 30% за выполнение программы и премия до 100 ELO.',
            ),
        ],
      ),
      colors: version == current
          ? AppColors.calendarGradient
          : AppColors.ratingGradient,
    );
  }

  @override
  Widget build(BuildContext context) => page(
    'Сравнить расчёты',
    [
      label('Выберите версию для сравнения'),
      gap(Space.small),
      choices(
        {
          for (final v in Journal.ratingVersions)
            if (v != current) v: 'ELO $v.0',
        },
        target,
        (v) {
          if (busy) return;
          store.tick();
          if (store.score == null) {
            close(context);
            return;
          }
          target = v;
          reload();
        },
      ),
      gap(),
      details(current),
      gap(),
      details(target),
      gap(),
      if (target == 4 || current == 4) ...[
        label(
          'В 4.0 свободные и разовые занятия за всю историю дают очки только в сезон. Личный остаток может измениться.',
        ),
        gap(),
      ],
      label(
        'Данные на ${stamp(asOf)}. Тренировки, замеры, программы и ручные операции сохранятся. Можно вернуться к прежнему расчёту.',
      ),
      if (target != 2 && score(target).excluded.isNotEmpty)
        _exclusionsRow(context, score(target)),
    ],
    bottom: action(
      target == 2 ? 'Вернуть ELO 2.0' : 'Включить ELO $target.0',
      busy ? null : change,
      busy: busy,
    ),
    topPadding: Space.top,
  );
}
