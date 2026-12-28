import 'dart:async';
import 'dart:math' show max;
import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import '../domain/workout_markers.dart';
import '../ui.dart';
import '../widgets/workout_marker.dart';
import 'elo_details.dart';
import 'record_history.dart';
import 'plans.dart';
import '../widgets/glass_segments.dart';
import '../widgets/exercise_photo.dart';
import 'statistics_screen.dart';
import 'workout_entry.dart';
import 'workout_options.dart';
import 'workout_setup.dart';

part 'workout_clock.dart';
part 'workout_start.dart';
part 'workout_exercise.dart';

String setText(Exercise e, Entry a) {
  if (a.plateLabel case final plate?) return '$plate × ${a.reps}';
  final x = e.kind;
  final load = x == Format.time
      ? ''
      : x == Format.body && a.g == 0
      ? 'Свой вес'
      : '${x == Format.assist
            ? "−"
            : x == Format.body
            ? "+"
            : ""}${diary.weight(a.g)}';
  return '${load.isEmpty ? "" : "$load × "}${x.timed ? "${a.seconds} с" : "${a.reps}"}';
}

WorkoutTypeLabel _sessionType(Session session, {bool pending = false}) {
  final planned = isPlanSession(diary, session);
  return WorkoutTypeLabel(
    planned: planned,
    filled:
        !pending &&
        (planned ? isPlanCompleted(diary, session) : session.end != null),
  );
}

({String title, String? program}) _titles(Session w) {
  final seed = w.setup;
  final program = _program(w.source);
  if (seed != null &&
      seed.name.isEmpty &&
      seed.weekday != null &&
      program != null) {
    final day = program
        .dayName(seed.weekday!)
        .replaceFirstMapped(
          RegExp(r'^День №\d+$'),
          (m) => m[0]!.replaceAll(' ', '\u00a0'),
        );
    return (title: day, program: program.name);
  }
  return (title: workoutName(w), program: null);
}

Widget _sessionHeading(Session w, double size, {bool pending = false}) {
  final marker = w.setup?.marker ?? Marker.none;
  return Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: Space.small,
    runSpacing: Space.inset,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (marker != Marker.none) ...[
            Icon(Icons.circle, size: 12, color: markerColor(marker)),
            gap(9),
          ],
          Flexible(
            child: metric(
              [?_titles(w).program, _titles(w).title].join('\n'),
              size: size,
            ),
          ),
        ],
      ),
      _sessionType(w, pending: pending),
    ],
  );
}

Widget sessionTile(
  BuildContext c,
  Session w, {
  Exercise? filter,
  double? dateWidth,
  double inset = 10,
}) {
  final sets = w.work.length;
  final name = _titles(w);
  final filtered = w.moves
      .where((m) => m.ex.id == filter?.id)
      .expand((m) => m.work)
      .length;
  final count = filter == null
      ? '$sets ${plural(sets, 'подход', 'подхода', 'подходов')}'
      : '$filtered из $sets ${plural(sets, 'подхода', 'подходов', 'подходов')}';
  final plan = isPlanSession(diary, w)
      ? WorkoutDay(diary, w.day, today: today())
      : null;
  return InkWell(
    onTap: () => push(c, Summary(w.id)),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: inset, vertical: 12),
      child: Row(
        children: [
          if (dateWidth != null) ...[
            SizedBox(
              width: dateWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  metric('${date(w.day).day}', size: 19),
                  label(week[date(w.day).weekday - 1].toLowerCase()),
                ],
              ),
            ),
            gap(Space.page),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.small,
                  children: [
                    label(
                      name.title,
                      size: 16,
                      bold: true,
                      color: AppColors.text,
                    ),
                    label(
                      dateWidth == null
                          ? '${stamp(w.day)} · ${elapsedText(w.seconds(0))}'
                          : elapsedText(w.seconds(0)),
                    ),
                  ],
                ),
                if (name.program != null) label(name.program!),
                gap(Space.inset),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.field,
                  children: [
                    _sessionType(w),
                    if (filter == null)
                      label(count)
                    else
                      Semantics(
                        label: '${filter.name} · $count',
                        excludeSemantics: true,
                        child: label(
                          '${filter.name.length > 18 ? 'По фильтру' : filter.name} · $count',
                        ),
                      ),
                    if (plan != null && !plan.planDone) label(plan.planStatus),
                  ],
                ),
              ],
            ),
          ),
          gap(5),
          const Icon(Icons.chevron_right_rounded, color: muted, size: 20),
        ],
      ),
    ),
  );
}

class History extends StatelessWidget {
  const History({super.key});
  @override
  Widget build(BuildContext context) => live(() {
    final font = MediaQuery.textScalerOf(context).scale(16);
    final compact = MediaQuery.sizeOf(context).height < 840;
    final stacked =
        font > 20 || (font > 16 && MediaQuery.sizeOf(context).width < 340);
    final rowInset = stacked || MediaQuery.sizeOf(context).width < 340
        ? Space.small
        : Space.page;
    final dateWidth = max(
      38.0,
      textWidth(
        context,
        '28',
        Theme.of(context).textTheme.bodyMedium!.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          fontFeatures: digits,
        ),
      ),
    );
    final groups = <int, List<Session>>{};
    final ordered = diary.history.toList()
      ..sort(
        (a, b) => a.day == b.day
            ? b.start.compareTo(a.start)
            : b.day.compareTo(a.day),
      );
    for (final w in ordered) {
      final d = date(w.day);
      (groups[d.year * 12 + d.month - 1] ??= []).add(w);
    }
    final anchors = {for (final id in groups.keys) id: GlobalKey()};
    String month(int id) => '${months[id % 12]} ${id ~/ 12}';
    Future<void> jump() async {
      final id = await sheet<int>(
        context,
        'Месяц',
        (c, _) => [
          for (final id in groups.keys) item(month(id), () => close(c, id)),
        ],
      );
      final target = anchors[id]?.currentContext;
      if (target != null && context.mounted) {
        await Scrollable.ensureVisible(target);
      }
    }

    return PeakScaffold(
      appBar: AppBar(title: const Text('История')),
      body: SafeArea(
        bottom: false,
        child: Builder(
          builder: (c) => CustomScrollView(
            slivers: [
              if (ordered.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.page),
                    child: label('Завершённые тренировки появятся здесь.'),
                  ),
                ),
              for (final g in groups.entries)
                SliverMainAxisGroup(
                  key: anchors[g.key],
                  slivers: [
                    PinnedHeaderSliver(
                      child: Material(
                        color: AppColors.panel,
                        child: InkWell(
                          onTap: groups.length < 2 ? null : jump,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: Space.page,
                              vertical: compact ? 13 : 16,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(child: title(month(g.key))),
                                    if (groups.length > 1)
                                      const Icon(
                                        Icons.expand_more,
                                        semanticLabel: 'Выбрать месяц',
                                      ),
                                  ],
                                ),
                                label(sessionsText(g.value.length)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.page,
                          8,
                          Space.page,
                          12,
                        ),
                        child: groupRows(
                          [
                            for (final w in g.value)
                              sessionTile(
                                context,
                                w,
                                dateWidth: dateWidth,
                                inset: rowInset,
                              ),
                          ],
                          indent: rowInset + dateWidth + Space.page,
                          colors: AppColors.calendarGradient,
                        ),
                      ),
                    ),
                  ],
                ),
              SliverToBoxAdapter(child: gap(actionClearance(c))),
            ],
          ),
        ),
      ),
      bottomNavigationBar: dockAction(
        action(
          'Записать за прошлую дату',
          () async {
            if (diary.draft != null) {
              hint('Сначала завершите текущую тренировку');
              return;
            }
            final d = await pickDay(context, today());
            if (d == null || !context.mounted) return;
            final plan =
                diary.slot(d) != null &&
                diary.linked(d) == null &&
                !diary.stopped(d) &&
                await confirm(
                  context,
                  'Связать тренировку с планом? При отмене откроется свободная запись.',
                  yes: 'По плану',
                );
            if (context.mounted) start(context, d, planned: plan, logged: true);
          },
          icon: Icons.calendar_month_outlined,
          fontSize: 17,
          accent: true,
        ),
      ),
    );
  });
}

Widget? _lostAwards(Set<int> lost) => switch (lost.length) {
  0 => null,
  1 => label(
    'Будет отозвано достижение „${earnedTitle(lost.single)}“',
    color: orange,
  ),
  _ => ExpansionTile(
    title: Text('Будет отозвано достижений · ${lost.length}'),
    children: [for (final id in lost) label(earnedTitle(id))],
  ),
};

class Summary extends StatefulWidget {
  final String id;
  final String? exercise;
  final Entry? source;
  final Peak? record;
  const Summary(this.id, {super.key, this.exercise, this.source, this.record});
  @override
  State<Summary> createState() => _SummaryState();
}

class _SummaryState extends State<Summary> {
  final _anchor = GlobalKey();
  String get id => widget.id;
  bool _pulse = false;
  @override
  void initState() {
    super.initState();
    if (widget.source != null || widget.exercise != null) {
      _pulse = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final target = _anchor.currentContext;
        if (target == null || !mounted) return;
        await Scrollable.ensureVisible(target, alignment: .28);
        await Future<void>.delayed(const Duration(milliseconds: 1300));
        if (mounted) setState(() => _pulse = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) => live(() {
    final w = diary.history.where((e) => e.id == id).firstOrNull;
    if (w == null) {
      return page('Итоги тренировки', [label('Результат изменился')]);
    }
    final peak = widget.record;
    final target =
        widget.source ??
        w.moves
            .where((m) => m.ex.id == widget.exercise)
            .firstOrNull
            ?.sets
            .firstOrNull;
    final valid = target != null && w.moves.any((m) => m.sets.contains(target));
    bool marked(Move m, Entry a) =>
        valid &&
        (a == target ||
            (peak != null && peak.ex.id == m.ex.id && peak.includes(a)));
    final first = w.moves
        .expand((m) => m.sets.where((a) => marked(m, a)))
        .firstOrNull;
    final stats = Totals([w]);
    final prs = records(
      diary.history,
      weight: diary.weight,
    ).where((p) => p.session == w);
    final groups = recordGroups(prs)
      ..sort(
        (a, b) => (a.any((p) => p.improved) ? 0 : 1).compareTo(
          b.any((p) => p.improved) ? 0 : 1,
        ),
      );
    final improved = prs.where((p) => p.improved).length;
    final receipt = store.sport == null ? null : sportReceipt(diary, w);
    final legacy = store.sport == null && diary.periods.isNotEmpty
        ? workoutElo(diary, store.groups, w)
        : null;
    final content = <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.inset),
        child: _sessionHeading(
          w,
          MediaQuery.textScalerOf(context).scale(26) * 5.7 >
                  MediaQuery.sizeOf(context).width -
                      2 * (Space.page + Space.inset)
              ? 24
              : 26,
        ),
      ),
      gap(Space.inset),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.inset),
        child: label(
          [
            '${MaterialLocalizations.of(context).formatShortMonthDay(date(w.day))} ${date(w.day).year}',
            if (w.setup?.goal.isNotEmpty ?? false) w.setup!.goal,
          ].join('  ·  '),
          size: 15,
        ),
      ),
      gap(26),
      box(
        LayoutBuilder(
          builder: (context, constraints) {
            const divider = Divider(height: 28);
            final columnWidth = (constraints.maxWidth - 28) / 2;
            final stacked =
                textWidth(
                  context,
                  'Длительность',
                  const TextStyle(fontSize: 14),
                ) >
                columnWidth;
            Widget pair(Widget left, Widget right) => stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [left, divider, right],
                  )
                : split(left, right);
            final sets = metricCell(
              'Рабочие подходы',
              '${stats.sets}',
              size: 24,
            );
            final timed = metricCell(
              'Время в подходах',
              elapsedText(stats.workSeconds),
              size: 20,
            );
            final reps = metricCell('Повторения', '${stats.reps}', size: 24);
            final items = [
              if (stats.weighted > 0) _volumeBreakdown(w, stats) else sets,
              metricCell('Длительность', elapsedText(w.seconds(0)), size: 20),
              if (stats.weighted > 0) sets,
              if (stats.reps > 0 || stats.workSeconds == 0) reps,
              if (stats.workSeconds > 0) timed,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < items.length; i += 2) ...[
                  if (i != 0) divider,
                  if (i + 1 < items.length)
                    pair(items[i], items[i + 1])
                  else
                    items[i],
                ],
                if (isPlanSession(diary, w)) ...[
                  label(WorkoutDay(diary, w.day, today: today()).planStatus),
                  if (diary.slot(w.day) case final slot?
                      when !isPlanCompleted(diary, w) && !diary.stopped(w.day))
                    stat(
                      'Для зачёта',
                      '${slot.count(w)} из ${slot.requiredSets}',
                    ),
                ],
              ],
            );
          },
        ),
      ),
      if (w.note.isNotEmpty) ...[gap(), Text(w.note)],
      if (!valid && (widget.source != null || widget.exercise != null))
        label('Результат изменился'),
      if (store.sport != null ||
          (w.work.any((a) => a.eloV2) && diary.periods.isNotEmpty))
        ExpansionTile(
          key: PageStorageKey('rating-$id'),
          title: const Text('Рейтинг'),
          subtitle: receipt != null
              ? Text(
                  'За занятие · ${signed(receipt.after.days.seasonEarned - receipt.before.days.seasonEarned)} в сезон',
                )
              : legacy != null
              ? Text(
                  'За занятие · ${signed(legacy.after.r - legacy.before.r)} ELO',
                )
              : null,
          children: [WorkoutRating(w)],
        ),
      if (groups.isNotEmpty)
        ExpansionTile(
          key: PageStorageKey('records-$id'),
          title: const Text('Личные рекорды'),
          subtitle: Text(
            improved > 0
                ? 'Улучшений · $improved'
                : 'Первые результаты · ${groups.length}',
          ),
          children: [
            for (final group in groups)
              ExpansionTile(
                key: PageStorageKey(group.first.group),
                title: Text(group.first.ex.name),
                subtitle: Text(recordHeadline(group)),
                children: [recordDetails(context, group)],
              ),
          ],
        ),
      section('Подходы', top: Space.section, bottom: Space.page),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, m) in w.moves.indexed) ...[
            if (index > 0) gap(Space.small),
            box(
              ExpansionTile(
                key: PageStorageKey('move-$id-$index'),
                initiallyExpanded: m.sets.any((a) => marked(m, a)),
                shape: const Border(),
                leading: ExercisePhoto(m.ex, size: 52),
                title: Text(
                  m.ex.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Wrap(
                  spacing: Space.field,
                  runSpacing: Space.inset,
                  children: [
                    label(
                      m.sets.isEmpty ? 'Пропущено' : workingSets(m.work.length),
                    ),
                    if (m.work.lastOrNull case final a?)
                      label(setText(m.ex, a)),
                  ],
                ),
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  if (m.original != null)
                    label(
                      isPlanSession(diary, w)
                          ? 'Замена по плану'
                          : 'Замена упражнения',
                    ),
                  if (m.note.isNotEmpty) label(m.note),
                  if (m.sets.isEmpty) label('Подходов нет'),
                  if (peak != null && peak.aggregate && m.sets.contains(first))
                    label('Тоннаж · ${peakValue(peak)}', color: orange),
                  for (final (i, a) in m.sets.indexed)
                    AnimatedContainer(
                      key: identical(first, a) ? _anchor : null,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 350),
                      color: _pulse && marked(m, a)
                          ? orange.withValues(alpha: .21)
                          : Colors.transparent,
                      child: stat(
                        '${i + 1}. ${a.warm
                            ? "Разминка"
                            : a.control
                            ? "Контроль"
                            : "Рабочий"}${a.effort == null ? "" : " · ${a.effort!.title} усилие"}${a.assisted ? " · с помощью или неполный" : ""}${a.conditions.where((v) => v != a.cable.title && (barDetail(a) == null || v != legVariantLabels[a.loadVariant])).map((v) => " · $v").join()}${a.note.isEmpty ? "" : " · ${a.note}"}',
                        barDetail(a) != null
                            ? '${barDetail(a)} × ${a.reps}'
                            : a.cable != Cable.unknown
                            ? cableSetText(m.ex, a)
                            : setText(m.ex, a),
                      ),
                    ),
                ],
              ),
              padding: 0,
            ),
          ],
        ],
      ),
    ];
    return page(
      'Итоги тренировки',
      valid
          ? [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: content,
              ),
            ]
          : content,
      actions: [
        overflowActions('Действия с тренировкой', {
          'Редактировать': () => push(context, Workout(history: w)),
          'Удалить тренировку': () async {
            final owner = store.profile;
            final day = today();
            final lost = store.lostForWorkout(w, deleting: true);
            final preview = store.sport?.version == 4
                ? trainingNotice(w, nowMs(), deleting: true)
                : null;
            if (!await confirm(
              context,
              [
                'Удалить запись? Рейтинг, достижения и статистика пересчитаются.',
                if (preview != null) ...[
                  'Очки сезона ${signed(preview.season!)} · личный баланс ${signed(preview.personal!)}',
                  if (preview.message.isNotEmpty) preview.message,
                ],
              ].join('\n\n'),
              detail: _lostAwards(lost),
              yes: 'Удалить',
            )) {
              return;
            }
            if (!context.mounted) return;
            if (store.profile != owner ||
                !diary.history.contains(w) ||
                today() != day ||
                !setEquals(lost, store.lostForWorkout(w, deleting: true))) {
              hint('Данные изменились. Проверьте запись ещё раз.');
              return;
            }
            if (await store.change(
                  (j) => j.history.removeWhere((s) => s.id == id),
                ) &&
                context.mounted) {
              close(context);
            }
          },
        }, destructive: 'Удалить тренировку'),
      ],
    );
  });
}

String? barDetail(Entry a) => a.loadVariant == 'floorBar20'
    ? '${diary.weight(a.g)} всего · гриф ${diary.weight(20000)}'
    : null;

String cableSetText(Exercise e, Entry a) =>
    '${a.cable == Cable.handle ? 'Рукоять' : a.cable.title} · ${setText(e, a)}';

Widget _volumeBreakdown(Session w, Totals stats) => Builder(
  builder: (context) => InkWell(
    onTap: () => sheet<void>(
      context,
      'Тоннаж тренировки',
      (c, _) => [
        label('Сумма рабочих подходов с весом и повторами'),
        gap(),
        for (final m in w.moves)
          if (m.ex.kind == Format.weight && m.exerciseStats.grams > 0)
            stat(m.ex.name, diary.weight(m.exerciseStats.grams)),
        const Divider(),
        stat('Итого', diary.weight(stats.volume)),
      ],
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.touch),
      child: metricCell('Тоннаж тренировки', diary.weight(stats.volume)),
    ),
  ),
);

bool _completed(Move m) =>
    m.finished && m.work.isNotEmpty && m.work.length >= m.target;

String _moveStatus(Move m) {
  if (m.finished && m.sets.isEmpty) return 'Пропущено';
  final count = m.target > 0
      ? '${m.work.length} из ${m.target}'
      : workingSets(m.work.length);
  if (!m.finished || _completed(m)) return count;
  return m.work.isEmpty ? 'Только разминка' : 'Частично · $count';
}

Icon _finishIcon(Move m) => Icon(
  m.sets.isEmpty
      ? Icons.remove_circle_outline
      : _completed(m)
      ? Icons.check_circle_rounded
      : Icons.timelapse_rounded,
  color: _completed(m) ? green : muted,
  size: 19,
);

String _boundSet(Exercise ex, Entry a) =>
    setText(ex, a).replaceAll(' ', '\u00a0');

Widget _workoutProgress(Session w) {
  if (diary.stopped(w.day)) return label('Пауза · без очков и штрафов');
  final slot = isPlanSession(diary, w) ? diary.slot(w.day) : null;
  final first = diary.periods.firstOrNull;
  final eligible =
      first != null &&
      (w.day > first.day ||
          w.day == first.day &&
              (w.end == null || (w.completedAt ?? w.start) >= first.at));
  if (slot == null && !eligible) {
    return label(
      first == null ? 'Рейтинг не включён' : 'До включения рейтинга',
    );
  }
  if (slot == null && !diary.usesSport && w.day < trainingStart) {
    return label('За эту дату свободная тренировка не приносит очков за день.');
  }
  final earlier = diary.history.where(
    (s) =>
        s.day == w.day &&
        s.id != w.id &&
        s.end != null &&
        (s.day != first?.day || (s.completedAt ?? s.start) >= first!.at),
  );
  final done =
      slot?.count(w) ??
      earlier.fold<int>(w.work.length, (n, s) => n + s.work.length);
  final target = slot?.requiredSets ?? 3;
  final already =
      slot == null &&
      (done - w.work.length >= target || earlier.any(diary.passedForRating));
  final reached = already || done >= target;
  final color = slot == null ? AppColors.freeWorkout : AppColors.planWorkout;
  final detail = slot != null && eligible && diary.usesV4
      ? slot.totalSets < 3
            ? 'Короткий план не входит в дисциплину.'
            : done >= max(3, target)
            ? 'День войдёт в зачёт дисциплины.'
            : 'Для дисциплины · $done из ${max(3, target)} по плану'
      : null;
  return box(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (slot != null) ...[
          label(
            'По плану · $done из ${slot.totalSets}',
            size: 16,
            bold: true,
            color: AppColors.text,
          ),
          gap(Space.small),
          gauge(
            done / slot.totalSets,
            color: done == slot.totalSets ? green : color,
          ),
          gap(Space.small),
          label(
            done == slot.totalSets
                ? 'Выполнено полностью'
                : reached
                ? 'Порог зачёта достигнут'
                : 'Для зачёта нужно $target ${plural(target, 'подход', 'подхода', 'подходов')}',
            color: reached ? green : muted,
          ),
        ] else ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.small,
            children: [
              label(
                already ? 'День уже зачтён' : 'Зачёт дня',
                size: 16,
                bold: true,
                color: AppColors.text,
              ),
              if (!already)
                label(
                  done > target ? 'Выполнено' : '$done из $target',
                  color: reached ? green : color,
                  bold: true,
                ),
            ],
          ),
          gap(Space.small),
          gauge(reached ? 1 : done / target, color: reached ? green : color),
        ],
        if (detail != null) ...[gap(Space.small), label(detail)],
      ],
    ),
    padding: Space.field,
  );
}

String? durationError(String minutes, String seconds) {
  final m = minutes.trim(), s = seconds.trim();
  if (m.isEmpty && s.isEmpty) return 'Укажите длительность';
  if (m.isNotEmpty &&
      (!RegExp(r'^\d+$').hasMatch(m) || (int.tryParse(m) ?? 10080) > 10079)) {
    return 'Минуты от 0 до 10 079';
  }
  if (s.isNotEmpty &&
      (!RegExp(r'^\d+$').hasMatch(s) || (int.tryParse(s) ?? 60) > 59)) {
    return 'Секунды от 0 до 59';
  }
  if ((int.tryParse(m) ?? 0) + (int.tryParse(s) ?? 0) == 0) {
    return 'Длительность должна быть больше 0';
  }
  return null;
}

class Workout extends StatefulWidget {
  final Session? history;
  final int Function() now;
  final (int, int)? editSet;
  const Workout({super.key, this.history, this.now = nowMs, this.editSet});
  @override
  State<Workout> createState() => _WorkoutState();
}

class _WorkoutState extends State<Workout> {
  late final editing = widget.history?.clone();
  Session get w => editing ?? diary.draft!;
  @override
  void initState() {
    super.initState();
    if (widget.editSet case (final block, final index)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final m = w.moves[block];
        push(
          context,
          WorkoutEntry(
            move: m,
            session: w,
            editing: true,
            initial: m.sets[index],
            onSave: (a) => modify(() => m.sets[index] = a),
            onDelete: () => modify(() {
              m.sets.removeAt(index);
              if (m.sets.isEmpty) m.finished = false;
            }),
          ),
        );
      });
    }
  }

  Future<bool> modify(void Function() fn) async {
    if (editing != null) {
      setState(fn);
      return true;
    }
    final ok = await store.change((_) {
      fn();
    });
    if (mounted) {
      setState(() {});
    }
    return ok;
  }

  Future<void> openMove(int index) async {
    await push<void>(
      context,
      _ExerciseView(
        index: index,
        session: () => w,
        modify: modify,
        now: widget.now,
        liveSession: editing == null && !w.logged,
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> add() async {
    final e = await chooseExercise(context);
    if (e == null || !mounted) return;
    final inserted = diary.prepareMove(Move(e), w.day, w.start, exclude: w.id);
    final added = await modify(() => w.moves.add(inserted));
    if (added && mounted) await openMove(w.moves.indexOf(inserted));
  }

  Future<void> changeMove(Move current, String key) async {
    final i = w.moves.indexOf(current);
    if (i < 0) return;
    switch (key) {
      case 'options':
        await push<bool>(
          context,
          WorkoutOptions(
            move: current,
            onSave: (m) => modify(() => w.moves[i] = m),
          ),
        );
      case 'remove':
        if ((current.sets.isEmpty && current.note.isEmpty) ||
            await confirm(
              context,
              'Убрать упражнение, его подходы и комментарий?',
              yes: 'Убрать',
            )) {
          if (mounted) await modify(() => w.moves.removeAt(i));
        }
      case 'reopen':
        await modify(() => w.moves[i].finished = false);
    }
  }

  Widget exercise(int index, Move m, int position) {
    final compact = MediaQuery.sizeOf(context).height < 840;
    final last = m.work.lastOrNull;
    final status = _moveStatus(m);
    final subtitle = [
      status,
      if (m.original != null) 'Замена',
      if (last != null)
        _boundSet(m.ex, last)
      else if (!m.finished && m.goal > 0)
        'Цель ${m.goal}\u00a0${m.ex.kind.timed ? 'с' : 'повт.'}',
    ];
    return Padding(
      key: ObjectKey(m),
      padding: EdgeInsets.only(bottom: compact ? 8 : 10),
      child: contentPanel(
        onTap: () => openMove(index),
        padding: EdgeInsets.symmetric(vertical: compact ? 7 : 12),
        child: Row(
          children: [
            if (!m.finished)
              ReorderableDragStartListener(
                index: position,
                child: const SizedBox(
                  width: 48,
                  height: 50,
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    color: muted,
                    size: 20,
                  ),
                ),
              ),
            if (m.finished) SizedBox(width: 48, child: _finishIcon(m)),
            ExercisePhoto(m.ex, size: 42),
            gap(8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.ex.name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: m.finished ? muted : Colors.white,
                    ),
                  ),
                  gap(3),
                  Semantics(
                    excludeSemantics: true,
                    label: [
                      if (_completed(m)) 'Завершено',
                      ...subtitle,
                    ].join(', '),
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final color = last == null ? muted : orange;
                        const style = TextStyle(fontSize: 14);
                        final row = subtitle.join(' · ');
                        if (textWidth(context, row, style) <= bounds.maxWidth) {
                          return label(row, color: color);
                        }
                        return Wrap(
                          spacing: Space.small,
                          children: [
                            for (final part in subtitle)
                              label(
                                textWidth(context, part, style) >
                                        bounds.maxWidth
                                    ? part.replaceFirst('\u00a0×', ' ×')
                                    : part,
                                color: color,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  if (last != null)
                    if (barDetail(last) case final info?) label(info, size: 12),
                  if (!m.finished && m.target > 0) ...[
                    gap(7),
                    divisions(m.target, m.work.length),
                  ],
                ],
              ),
            ),
            if (m.settings.marker != Marker.none)
              Icon(
                Icons.circle,
                color: markerColor(m.settings.marker),
                size: 10,
              ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_horiz),
              tooltip: 'Действия · ${m.ex.name}',
              onSelected: (key) => changeMove(m, key),
              itemBuilder: (_) => [
                if (m.finished)
                  const PopupMenuItem(
                    value: 'reopen',
                    child: Text('Вернуть в работу'),
                  ),
                const PopupMenuItem(
                  value: 'options',
                  child: Text('Настроить или заменить'),
                ),
                const PopupMenuItem(value: 'remove', child: Text('Убрать')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> finish() async {
    var session = w;
    if (session.work.isEmpty) {
      hint('Добавьте хотя бы один рабочий подход');
      return;
    }
    final initial = editing == null && session.logged
        ? null
        : session.seconds(widget.now()).clamp(1, 604799);
    final minutes = TextEditingController(
      text: initial == null ? '' : '${initial ~/ 60}',
    );
    final seconds = TextEditingController(
      text: initial == null ? '' : two(initial % 60),
    );
    var checked = false;
    String? error;
    String? storageError;
    void validateDuration() {
      error = durationError(minutes.text, seconds.text);
    }

    void changed(VoidCallback update, {bool paste = false}) {
      if (paste) {
        final parts = RegExp(
          r'^(\d{1,3}):([0-5]\d):([0-5]\d)$',
        ).firstMatch(minutes.text.trim());
        if (parts != null) {
          minutes.text = '${int.parse(parts[1]!) * 60 + int.parse(parts[2]!)}';
          seconds.text = parts[3]!;
        }
      }
      if (checked) validateDuration();
      storageError = null;
      update();
    }

    var saving = false;
    var notice = trainingNotice(session, widget.now());
    var review = legEditPreview(session);
    final owner = store.profile;
    var previewDay = today();
    var lost = editing == null ? <int>{} : store.lostForWorkout(session);
    Future<void> save(BuildContext c, VoidCallback update) async {
      if (saving || ModalRoute.of(c)?.isCurrent != true) return;
      if (store.profile != owner ||
          (editing != null && !diary.history.any((w) => w.id == session.id)) ||
          (editing == null && diary.draft?.id != session.id)) {
        storageError = 'Запись изменилась. Откройте её заново.';
        update();
        return;
      }
      final currentLost = editing == null
          ? <int>{}
          : store.lostForWorkout(session);
      if (today() != previewDay || !setEquals(lost, currentLost)) {
        previewDay = today();
        lost = currentLost;
        notice = trainingNotice(session, widget.now());
        review = legEditPreview(session);
        storageError =
            'Прогноз изменился. Проверьте его и подтвердите ещё раз.';
        update();
        return;
      }
      checked = true;
      validateDuration();
      if (error != null) {
        update();
        return;
      }
      final sec =
          (int.tryParse(minutes.text.trim()) ?? 0) * 60 +
          (int.tryParse(seconds.text.trim()) ?? 0);
      session = w;
      saving = true;
      FocusScope.of(c).unfocus();
      update();
      final ok = await store.change((j) {
        if (editing == null) {
          j.finish(session, sec, widget.now());
        } else {
          session.end = session.start + session.pausedMs + sec * 1000;
          j.history[j.history.indexWhere((x) => x.id == session.id)] = session;
        }
      });
      if (!mounted) return;
      if (!ok) {
        if (!c.mounted) return;
        saving = false;
        setState(() => session = w); // Rollback replaced the draft.
        storageError = 'Не удалось сохранить тренировку. Повторите попытку.';
        update();
        return;
      }
      if (c.mounted) close(c);
      if (editing != null) {
        close(context);
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => Summary(session.id)),
        );
      }
    }

    await sheet<void>(
      context,
      editing != null
          ? 'Сохранить изменения'
          : session.logged
          ? 'Сохранить тренировку'
          : 'Завершить тренировку',
      (c, update) => [
        Wrap(
          spacing: Space.field,
          runSpacing: Space.inset,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _sessionType(session, pending: true),
            label(
              '${stamp(session.day)} · ${workingSets(session.work.length)}',
            ),
          ],
        ),
        if (isPlanSession(diary, session) && !diary.stopped(session.day))
          if (diary.slot(session.day) case final plan?) ...[
            gap(Space.small),
            label('По плану · ${plan.count(session)} из ${plan.totalSets}'),
            label(
              diary.passedForRating(session)
                  ? 'После сохранения план будет зачтён.'
                  : 'После сохранения план останется незачтённым.',
            ),
          ],
        if (notice case final preview?) ...[
          gap(Space.small),
          box(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                label(
                  'Прогноз после сохранения',
                  bold: true,
                  color: AppColors.text,
                ),
                if (preview.season case final season?) ...[
                  stat('Очки сезона', signed(season)),
                  stat('Личный баланс', signed(preview.personal!)),
                ],
                if (preview.message.isNotEmpty) ...[
                  gap(Space.inset),
                  label(preview.message),
                ],
              ],
            ),
            padding: Space.field,
          ),
        ] else if (diary.stopped(session.day)) ...[
          gap(Space.small),
          label('Пауза · без очков и штрафов'),
        ],
        if (review case final changes?) ...[
          gap(Space.small),
          box(label(changes), padding: Space.field),
        ],
        if (editing != null && session.plan == null)
          item('Изменить дату', () async {
            final picked = await pickDay(c, session.day);
            if (picked != null && c.mounted) {
              setState(() => session.changeDay(picked));
              notice = trainingNotice(session, widget.now());
              review = legEditPreview(session);
              lost = store.lostForWorkout(session);
              update();
            }
          }, icon: Icons.calendar_month_outlined),
        if (session.logged ||
            session.day != today() ||
            session.seconds(widget.now()) > 14400)
          label('Уточните фактическое время занятия', color: orange),
        gap(),
        label('Длительность тренировки', bold: true),
        gap(Space.small),
        LayoutBuilder(
          builder: (context, bounds) {
            final stack =
                MediaQuery.textScalerOf(context).scale(16) * 16 >
                bounds.maxWidth;
            Widget part(TextEditingController ctl, String name) => TextField(
              controller: ctl,
              keyboardType: TextInputType.number,
              textInputAction: ctl == minutes
                  ? TextInputAction.next
                  : TextInputAction.done,
              onTap: () => ctl.selection = TextSelection(
                baseOffset: 0,
                extentOffset: ctl.text.length,
              ),
              onChanged: (_) => changed(update, paste: ctl == minutes),
              decoration: InputDecoration(
                labelText: name,
                error: error == null ? null : const SizedBox.shrink(),
              ),
            );
            final m = part(minutes, 'Минуты'), s = part(seconds, 'Секунды');
            return stack ? Column(children: [m, gap(), s]) : split(m, s);
          },
        ),
        ?_lostAwards(lost),
        if (storageError != null) label(storageError!, color: red),
        if (editing != null)
          label('Рекорды, статистика и рейтинг будут пересчитаны.'),
        if (error != null) label(error!, color: red),
        gap(),
        action(
          'Сохранить',
          saving ? null : () => save(c, update),
          busy: saving,
        ),
      ],
      locked: () => saving,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (editing == null && diary.draft == null) return const SizedBox.shrink();
    final liveSession = editing == null && !w.logged;
    final compact = MediaQuery.sizeOf(context).height < 840;
    final order = [
      ...w.moves.where((m) => !m.finished),
      ...w.moves.where((m) => m.finished),
    ];
    final active = order.where((m) => !m.finished).length;
    final setup = w.setup;
    final stats = Totals([w]);
    final when = DateTime.fromMillisecondsSinceEpoch(
      w.start,
      isUtc: true,
    ).add(Duration(minutes: w.offset));
    final needsSet = editing == null && w.work.isEmpty;
    final needsMove = needsSet && active == 0;
    final finishLabel = editing != null
        ? 'Сохранить изменения'
        : needsMove
        ? 'Добавить упражнение'
        : needsSet
        ? 'Записать подход'
        : w.logged
        ? 'Сохранить запись'
        : 'Завершить тренировку';
    return PeakScaffold(
      appBar: AppBar(
        title: Text(
          editing != null
              ? 'Редактор'
              : w.logged
              ? 'Запись тренировки'
              : 'Тренировка',
        ),
        actions: [
          overflowActions('Действия с тренировкой', {
            'Заметка о тренировке': () => _editNote(
              context,
              w.note,
              'Заметка о тренировке',
              (value) => modify(() => w.note = value),
              title: 'Заметка о тренировке',
            ),
            if (editing == null)
              'Отменить тренировку': () async {
                if (await confirm(
                      context,
                      'Удалить черновик и введённые подходы?',
                      yes: 'Удалить',
                    ) &&
                    await store.change((j) => j.draft = null) &&
                    context.mounted) {
                  close(context);
                }
              },
          }, destructive: 'Отменить тренировку'),
        ],
      ),
      bottomNavigationBar: dockAction(
        action(
          finishLabel,
          needsMove
              ? add
              : needsSet
              ? () => openMove(w.moves.indexOf(order.first))
              : finish,
          icon: needsSet ? Icons.add : Icons.flag_outlined,
          accent: true,
          fontSize: 17,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Builder(
          builder: (context) => CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, compact ? 8 : 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.inset,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _sessionHeading(
                              w,
                              compact ? 21 : 25,
                              pending: true,
                            ),
                            gap(compact ? 2 : 5),
                            label(
                              '${stamp(w.day)}  ·  ${two(when.hour)}:${two(when.minute)}${(setup?.goal.isNotEmpty ?? false) ? '  ·  ${setup!.goal}' : ''}',
                            ),
                          ],
                        ),
                      ),
                      gap(Space.small),
                      _workoutProgress(w),
                    ],
                  ),
                ),
              ),
              if (liveSession)
                PinnedHeaderSliver(
                  child: ColoredBox(
                    color: AppColors.background,
                    child: _WorkoutClock(widget.now),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  actionClearance(context),
                ),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading(
                            'Упражнения',
                            '${stats.sets} ${plural(stats.sets, 'подход', 'подхода', 'подходов')}',
                            top: compact ? Space.field : 26,
                            bottom: compact ? Space.small : Space.field,
                          ),
                        ],
                      ),
                    ),
                    SliverReorderableList(
                      itemCount: w.moves.length,
                      itemBuilder: (_, index) => exercise(
                        w.moves.indexOf(order[index]),
                        order[index],
                        index,
                      ),
                      onReorderItem: (from, to) {
                        if (from >= active || active == 0) return;
                        final next = to.clamp(0, active - 1);
                        if (next != from) {
                          modify(() {
                            order.insert(next, order.removeAt(from));
                            w.moves
                              ..clear()
                              ..addAll(order);
                          });
                        }
                      },
                    ),
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!needsMove) ...[
                            gap(5),
                            action(
                              'Добавить упражнение',
                              add,
                              icon: Icons.add,
                              height: 52,
                              background: AppColors.panel,
                              primary: false,
                            ),
                          ],
                          gap(compact ? 12 : 22),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.inset,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              runSpacing: Space.small,
                              spacing: Space.small,
                              children: [
                                if (stats.weighted > 0)
                                  _volumeBreakdown(w, stats),
                                metricCell('Повторения', '${stats.reps}'),
                                if (_averageEffort(w.work) case final effort?)
                                  metricCell('Усилие', effort),
                              ],
                            ),
                          ),
                          if (w.note.isNotEmpty) ...[gap(20), label(w.note)],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _editNote(
  BuildContext context,
  String current,
  String caption,
  Future<bool> Function(String) save, {
  String? title,
}) async {
  final text = TextEditingController(text: current);
  await sheet<void>(
    context,
    title ?? 'Комментарий',
    (c, _) => [
      if (title == null)
        field(text, caption, lines: 3)
      else
        Semantics(
          label: caption,
          child: TextField(
            controller: text,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'Текст заметки'),
          ),
        ),
      gap(),
      action('Сохранить', () async {
        if (await save(text.text.trim()) && c.mounted) close(c);
      }),
    ],
  );
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
