import '../ui.dart';
import 'sport_rating.dart';
import 'sport_discipline.dart';

/// Compare an edited workout with the saved one, keeping its original dates.
/// A set can earn a medal in the past without remaining active today.
String? legEditPreview(Session edited) {
  final before = store.sport;
  if (before == null || edited.end == null) return null;
  final saved = diary.history.where((w) => w.id == edited.id).firstOrNull;
  if (saved == null) return null;
  final ids = {
    for (final m in [...saved.moves, ...edited.moves])
      if (legVariants.containsKey(m.ex.id)) m.ex.id,
  };
  if (ids.isEmpty) return null;
  String loads(Session w, String id) {
    final rows = <String>[];
    for (final m in w.moves.where((m) => m.ex.id == id)) {
      for (final a in m.sets) {
        final (:grams, :reason) = sportLoad(m, a);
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
    final index = sportLifts[id]!.direction;
    lines.addAll([
      '${before.name(id)} · ${sportDirections[index]}',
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
    '${sportResult(before)} → ${sportResult(after)}',
  ].join('\n');
}

typedef TrainingNotice = ({String message, int season, int personal});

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
  if (sport == null) return null;
  final preview = previewTraining(
    diary,
    session,
    now,
    deleting: deleting,
    until: store.scoreDay,
    before: sport.days,
  );
  if (preview == null) return null;
  final day = preview.day, delta = preview.delta;
  final oldDay = diary.history
      .where((w) => w.id == session.id)
      .firstOrNull
      ?.day;
  final nearby = {
    session.day,
    session.day + 1,
    if (oldDay != null) ...[oldDay, oldDay + 1],
  };
  final changes = preview.changes.where((c) => nearby.contains(c.day)).toList();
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
    if (day != null && day.planned && !day.passed && day.day == store.scoreDay)
      'План не выполнен. При закрытии дня штраф до ${day.streak < 0 ? 30 : 20} очков.',
  ].join('\n');
  return (message: message, season: delta, personal: preview.personalDelta);
}

class WorkoutRating extends StatelessWidget {
  const WorkoutRating(this.session, {super.key});
  final Session session;

  @override
  Widget build(BuildContext context) => sportSummary(context, session);
}
