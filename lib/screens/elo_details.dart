import '../domain/elo_scale.dart';
import '../ui.dart';
import 'sport_rating.dart';
import 'sport_discipline.dart';

String _weight(EloExercise rule, int grams) =>
    eloWeight(rule, grams, format: diary.weight);

String _points(int value) => '${grouped(value)} ${pointUnit(value)}';

String _kind(EloExercise rule) =>
    rule.accessory ? 'Дополнительное' : 'Основное';

bool _usesLegacy(Score score, String id) =>
    score.legacyFor(id) > (score.best[id]?.points ?? 0);

String _goal(Score score, EloExercise rule, Cable cable) {
  final goal = score.nextGoal(rule.id);
  if (goal == null) {
    final steps = score.steps(rule.id);
    if (steps.isEmpty) return 'Для этой массы нет доступных ступеней.';
    if (steps.last == score.best[rule.id]) return 'Достигнута верхняя ступень.';
    return 'Следующие ступени пока не увеличат общий ELO.';
  }
  final grams = goal.step.grams;
  final plates = rule.plates(grams);
  final stack = cable.divisor;
  return [
    'Цель · ${_weight(rule, grams)} × 1 · +${goal.delta} ELO',
    if (rule.pair) 'В дневнике · ${diary.weight(grams * 2)} за пару',
    if (rule.cable && stack != null && cable != Cable.handle)
      'На плитах · ${diary.weight(grams * stack)} ($stack:1)',
    if (rule.cable && stack == null)
      for (final ratio in [1, 2, 4])
        'На плитах · ${diary.weight(grams * ratio)} ($ratio:1)',
    if (plates != null)
      plates.isEmpty
          ? 'Только гриф'
          : 'На сторону · ${plates.map((p) => mass(p, false)).join(" + ")} кг',
  ].join('\n');
}

String _status(Score score, EloExercise rule) {
  final id = rule.id;
  final step = score.best[id];
  if (_usesLegacy(score, id)) {
    return 'По прежней шкале · ${_points(score.legacyFor(id))}';
  }
  if (step == null) return 'Первая ступень пока не достигнута';
  final remaining = score.daysLeft(id);
  return [
    '${_points(step.points)} · ступень ${_weight(rule, step.grams)}',
    if (remaining != null)
      remaining == 0
          ? 'Последний день подтверждения'
          : 'На подтверждение · $remaining дн.',
  ].join('\n');
}

class StrengthDirections extends StatelessWidget {
  final Score score;
  const StrengthDirections(this.score, {super.key});

  String _count(String direction) {
    final count = eloExercises.values
        .where(
          (rule) =>
              rule.direction == direction && score.contribution(rule.id) > 0,
        )
        .length;
    return count == 0 ? 'Упражнения и ступени' : 'Зачтено упражнений · $count';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      groupRows([
        for (final e in score.directionTotals.entries)
          item(
            '${e.key} · ${_points(e.value)}',
            () => push(context, _direction(context, e.key)),
            sub: _count(e.key),
            horizontalPadding: Space.page,
          ),
      ], colors: AppColors.calendarGradient),
      gap(Space.small),
      label(
        'ELO 2.0 · ${eloExercises.length} упражнений · масса ${diary.weight(score.bodyGrams).replaceAll(" ", "\u00A0")}',
      ),
    ],
  );

  Widget _direction(BuildContext context, String direction) => page(direction, [
    label(
      'Очки всех упражнений складываются. В каждом засчитывается лучшая действующая ступень. Дополнительные упражнения дают на $accessoryDiscount% меньше очков.',
    ),
    for (final rule in eloExercises.values.where(
      (e) => e.direction == direction,
    ))
      item(
        knownExercises[rule.id]!.name,
        () => push(context, _scale(score, rule)),
        sub:
            '${_kind(rule)} · ${score.contribution(rule.id) > 0 ? _status(score, rule) : "0 очков"}',
        color: score.contribution(rule.id) > 0 ? orange : AppColors.text,
      ),
  ]);
}

Widget _scale(Score score, EloExercise rule) {
  final steps = score.steps(rule.id);
  final current = score.best[rule.id];
  return page('Силовые ступени', [
    title(knownExercises[rule.id]!.name),
    section('Очки за упражнение'),
    label(
      'Прибавка равна разнице между новой ступенью и уже зачтёнными очками.',
    ),
    if (rule.pair) label('Вес одной гантели. В дневник внесите сумму двух.'),
    if (rule.perSide) label('Нужен полный повтор с каждой стороны.'),
    if (rule.cable)
      label('Учитывается нагрузка на рукояти с известной маркировкой.'),
    if (rule.body) label('В таблице указан дополнительный груз.'),
    gap(Space.page),
    for (final step in steps)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          children: [
            stat(
              _weight(rule, step.grams),
              _points(step.points),
              color: current == step ? orange : null,
            ),
            gauge(
              step.points / rule.maxPoints,
              height: 4,
              color: step.grams <= (current?.grams ?? -1) ? orange : muted,
            ),
          ],
        ),
      ),
  ]);
}

/// Compare an edited workout with the saved one, keeping its original dates.
/// A set can earn a medal in the past without remaining active today.
String? legEditPreview(Session edited) {
  final before = store.sport;
  if (before == null || before.version != 4 || edited.end == null) return null;
  final saved = diary.history.where((w) => w.id == edited.id).firstOrNull;
  if (saved == null) return null;
  final ids = {
    for (final m in [...saved.moves, ...edited.moves])
      if (legVariants.containsKey(m.ex.id)) m.ex.id,
  };
  if (ids.isEmpty) return null;
  String total(SportScore score) => score.elo == null
      ? 'Собрано ${score.collected} из 4'
      : '${grouped(score.elo!)} ELO';
  String loads(Session w, String id) {
    final rows = <String>[];
    for (final m in w.moves.where((m) => m.ex.id == id)) {
      for (final a in m.sets) {
        final (:grams, :reason) = sportLoad(m, a, version: 4);
        final weight = a.plateLabel ?? diary.weight(a.g);
        rows.add(
          [
            weight,
            if (a.equipment.isNotEmpty) a.equipment,
            if (reason != null) reason else legVariantLabels[a.loadVariant]!,
            if (grams != null && a.g != grams)
              'в зачёт ${diary.weight(grams.round())}',
          ].join(' · '),
        );
      }
    }
    return rows.isEmpty ? 'нет подходов' : rows.join('\n');
  }

  final lines = <String>[];
  for (final id in ids) {
    final old = loads(saved, id);
    final next = loads(edited, id);
    if (old == next && saved.day == edited.day) continue;
    final index = before.lifts[id]!.direction;
    lines.addAll([
      '${before.name(id)} · ${before.directions[index]}',
      'Было · ${stamp(saved.day)} · $old',
      'Станет · ${stamp(edited.day)} · $next',
    ]);
  }
  if (lines.isEmpty) return null;
  final after = sportReplay(
    diary,
    store.scoreDay,
    history: [...diary.history, edited],
  )!;
  return [
    ...lines,
    'Рейтинг на ${stamp(store.scoreDay)}',
    '${total(before)} → ${total(after)}',
  ].join('\n');
}

typedef TrainingNotice = ({String message, int? season, int? personal});

String _changeText(RewardChange change) {
  final before = change.oldStreak < 0 ? 0 : change.oldStreak;
  final after = change.streak < 0 ? 0 : change.streak;
  return [
    stamp(change.day),
    if (change.before != change.after)
      'награда ${signed(change.before)} → ${signed(change.after)}',
    if (change.oldPenalty != change.penalty)
      'штраф до ограничения по балансу ${signed(-change.oldPenalty)} → ${signed(-change.penalty)}',
    if (before != after) 'серия $before → $after',
    if (change.before == change.after &&
        before == after &&
        change.oldPenalty == change.penalty)
      'награда ${signed(change.after)}',
  ].join(' · ');
}

TrainingNotice? trainingNotice(
  Session session,
  int now, {
  bool deleting = false,
}) {
  final sport = store.sport;
  final preview = previewTraining(
    diary,
    store.groups,
    session,
    now,
    deleting: deleting,
    until: store.scoreDay,
    sportDays: sport == null
        ? null
        : (day, history) => history == null && day == store.scoreDay
              ? sport.days
              : sportReplay(diary, day, history: history)!.days,
  );
  if (preview == null) return null;
  final day = preview.day, delta = preview.delta;
  final v4 = sport?.discipline != null;
  if (v4) {
    final oldDay = diary.history
        .where((w) => w.id == session.id)
        .firstOrNull
        ?.day;
    final nearby = {
      session.day,
      session.day + 1,
      if (oldDay != null) ...[oldDay, oldDay + 1],
    };
    final changes = preview.changes
        .where((c) => nearby.contains(c.day))
        .toList();
    final later = preview.changes.length - changes.length;
    final message = [
      if (day?.splitDescription case final explanation?)
        explanation
      else if (!deleting && diary.stopped(session.day))
        'Пауза · без начислений'
      else if (!deleting && day == null && session.work.isNotEmpty)
        'До включения рейтинга · без начислений'
      else if (!deleting && (day == null || !day.qualified))
        'За дату ${day?.sets ?? 0} из 3 рабочих подходов · 0 очков за тренировку'
      else if (!deleting &&
          delta == 0 &&
          preview.personalDelta == 0 &&
          changes.isEmpty)
        'За эту дату награда уже учтена.',
      if (!deleting) planOutcome(session),
      for (final c in changes)
        if (deleting ||
            c.day != session.day ||
            session.end != null ||
            c.oldPenalty != c.penalty ||
            c.before > 0)
          _changeText(c),
      if (later > 0) 'Изменятся и следующие дни · ещё $later.',
      if (day != null &&
          day.planned &&
          !day.passed &&
          day.day == store.scoreDay)
        'План не выполнен. При закрытии дня штраф до ${day.streak < 0 ? 30 : 20} очков.',
    ].join('\n');
    return (message: message, season: delta, personal: preview.personalDelta);
  }
  final unit = sport == null ? 'ELO' : 'очков';
  String amount(int n) =>
      '${signed(n)} ${sport == null ? 'ELO' : pointUnit(n)}';
  final warning =
      'За ${stamp(session.day + 1)} останется +8 $unit за тренировку. Бонусная серия обнулится.';
  if (day == null) return (message: warning, season: null, personal: null);
  final message = [
    if (!day.qualified)
      'За дату ${day.sets} из 3 рабочих подходов · 0 $unit за тренировку'
    else if (delta == 0)
      'За эту дату награда уже учтена.'
    else if (day.consecutive)
      'Дни подряд · +8 $unit. Бонусная серия обнулится.'
    else if (sport == null && session.end != null)
      'За тренировки в этот день · ${amount(day.totalReward)}'
    else if (sport == null && day.passed && day.totalReward != delta)
      'Доплата за план · ${amount(delta)}. За день +${day.totalReward}.'
    else if (sport == null)
      'За тренировку · ${signed(delta)} ELO',
    if (day.passed) 'План зачтён.',
    if (day.planned && !day.passed)
      'План не выполнен. При закрытии дня штраф до ${day.streak < 0 ? 30 : 20} $unit.',
    if (preview.resetNext) warning,
  ].join('\n');
  return (
    message: message,
    season: sport == null ? null : delta,
    personal: sport == null ? null : delta,
  );
}

class WorkoutRating extends StatelessWidget {
  const WorkoutRating(this.session, {super.key});
  final Session session;

  @override
  Widget build(BuildContext context) {
    if (store.sport != null) return sportSummary(context, session);
    final result = workoutElo(diary, store.groups, session);
    if (result == null) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.page),
        child: label(
          diary.stopped(session.day)
              ? 'Пауза · тренировка не меняет ELO.'
              : 'Тренировка завершена до включения рейтинга.',
        ),
      );
    }
    final (:before, :after) = result;
    final training = after.training;
    final earned = after.d - before.d;
    final exercises = <String, List<Entry>>{};
    for (final move in session.moves) {
      if (!eloExercises.containsKey(move.ex.id)) continue;
      for (final set in move.work.where((a) => a.eloV2)) {
        (exercises[move.ex.id] ??= []).add(set);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section('Рейтинг', top: Space.section),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              metric('${signed(after.r - before.r)} ELO', size: 25),
              gap(Space.small),
              stat('Общий рейтинг', '${before.r} → ${after.r}'),
              stat('Сила', signed(after.s - before.s)),
              stat(
                training == null ? 'Дисциплина' : 'За тренировку',
                signed(earned),
              ),
              if (training != null) ...[
                if (!training.qualified)
                  label('За дату ${training.sets} из 3 рабочих подходов.')
                else if (earned == 0)
                  label('Награда за эту дату уже учтена.')
                else if (training.consecutive)
                  label('Дни подряд · +8 ELO. Бонусная серия сброшена.')
                else if (training.passed)
                  label(
                    earned == training.totalReward
                        ? trainingBreakdown(training)
                        : 'Доплата за план. За день +${training.totalReward} ELO.',
                  ),
                if (training.passed && training.consecutive)
                  label('План зачтён без бонуса.'),
              ],
              if (exercises.isEmpty) label('Нет подходов из силовой шкалы.'),
            ],
          ),
          colors: AppColors.ratingGradient,
        ),
        if (exercises.isNotEmpty) ...[
          gap(Space.small),
          groupRows([
            for (final e in exercises.entries)
              _detail(context, before, after, eloExercises[e.key]!, e.value),
          ], colors: AppColors.calendarGradient),
        ],
      ],
    );
  }

  Widget _detail(
    BuildContext context,
    Score before,
    Score after,
    EloExercise rule,
    List<Entry> sets,
  ) {
    final id = rule.id;
    final valid = sets.where((a) => eloLoad(rule, a) != null);
    final cable = valid.lastOrNull?.cable ?? Cable.unknown;
    final old = before.contribution(id);
    final current = after.contribution(id);
    return item(
      knownExercises[id]!.name,
      () => push(context, _scale(after, rule)),
      sub: [
        if (valid.isEmpty)
          if (sets.every((a) => a.assisted))
            'С помощью или неполный повтор · без очков'
          else if (rule.cable &&
              sets
                  .where((a) => !a.assisted)
                  .every((a) => a.cable == Cable.unknown))
            'Неизвестная передача · без очков'
          else
            'Нужно подтвердить обе стороны'
        else ...[
          if (old != current)
            'В зачёте · $old → ${_points(current)} (${signed(current - old)})'
          else if (current == 0 || _usesLegacy(after, id))
            _status(after, rule)
          else
            'Ступень не изменилась · ${_points(current)}',
        ],
        _goal(after, rule, cable),
      ].join('\n'),
      horizontalPadding: Space.page,
    );
  }
}
