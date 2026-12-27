import 'dart:async';
import 'dart:math' show max;
import '../ui.dart';
import 'elo_details.dart';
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

Widget sessionTile(BuildContext c, Session w) => item(
  workoutName(w),
  () => push(c, Summary(w.id)),
  sub: '${stamp(w.day)}  ·  ${clock(w.seconds(0))}  ·  ${w.work.length} подх.',
  icon: Icons.fitness_center,
);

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
    return page(
      'История',
      [
        if (ordered.isEmpty) label('Завершённые тренировки появятся здесь.'),
        for (final g in groups.entries) ...[
          gap(3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.small,
              runSpacing: Space.inset,
              children: [
                title('${months[g.key % 12]} ${g.key ~/ 12}'),
                label(sessionsText(g.value.length)),
              ],
            ),
          ),
          gap(compact ? 16 : 24),
          groupRows(
            [
              for (final w in g.value)
                actionRow(
                  workoutName(w),
                  () => push(context, Summary(w.id)),
                  height: compact ? 58 : 65,
                  horizontalPadding: rowInset,
                  sub: [
                    '${w.work.length} ${plural(w.work.length, 'подход', 'подхода', 'подходов')}',
                    if (stacked) durationText(w.seconds(0)),
                  ].join('\n'),
                  leading: SizedBox(
                    width: dateWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        metric('${date(w.day).day}', size: 19),
                        label(week[date(w.day).weekday - 1].toLowerCase()),
                      ],
                    ),
                  ),
                  trailing: stacked
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 83),
                              child: Text(
                                durationText(w.seconds(0)),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 15,
                                ),
                                textAlign: TextAlign.end,
                              ),
                            ),
                            gap(6),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: muted,
                              size: 20,
                            ),
                          ],
                        ),
                ),
            ],
            indent: rowInset + dateWidth + Space.page,
            colors: AppColors.calendarGradient,
          ),
          gap(12),
        ],
      ],
      bottom: action(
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
    );
  });
}

class Summary extends StatelessWidget {
  final String id;
  const Summary(this.id, {super.key});
  @override
  Widget build(BuildContext context) => live(() {
    final w = diary.history.where((e) => e.id == id).firstOrNull;
    if (w == null) return const SizedBox.shrink();
    final stats = Totals([w]);
    final prs = records(
      diary.history,
      weight: diary.weight,
    ).where((p) => p.session == w);
    final groups = <String, List<Peak>>{};
    for (final p in prs) {
      (groups[p.ex.id] ??= []).add(p);
    }
    return page(
      'Итоги тренировки',
      [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.inset),
          child: metric(
            workoutName(w),
            size:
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
              final volume = diary.weight(stats.volume);
              const volumeStyle = TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                fontFeatures: digits,
              );
              final volumeSize =
                  stacked || MediaQuery.textScalerOf(context).scale(24) > 24
                  ? 24.0
                  : (24 * columnWidth / textWidth(context, volume, volumeStyle))
                        .clamp(18.0, 24.0)
                        .floorToDouble();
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
              final reps = metricCell('Повторения', '${stats.reps}', size: 24);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  pair(
                    stats.weighted > 0
                        ? metricCell(
                            'Тоннаж',
                            volume,
                            color: orange,
                            size: volumeSize,
                          )
                        : sets,
                    metricCell(
                      'Длительность',
                      durationText(w.seconds(0)),
                      size: 24,
                    ),
                  ),
                  divider,
                  if (stats.weighted > 0) pair(sets, reps) else reps,
                  if (w.plan != null)
                    stat(
                      'План',
                      diary.stopped(w.day)
                          ? 'Пауза'
                          : diary.passed(w)
                          ? 'Зачтён'
                          : 'Не выполнен',
                    ),
                ],
              );
            },
          ),
        ),
        if (w.note.isNotEmpty) ...[gap(), Text(w.note)],
        if (store.sport != null ||
            (w.work.any((a) => a.eloV2) && diary.periods.isNotEmpty))
          WorkoutRating(w),
        if (groups.isNotEmpty) ...[
          section('Личные рекорды', top: Space.section, bottom: Space.page),
          groupRows([
            for (final (i, peaks) in groups.values.indexed)
              ExpansionTile(
                key: PageStorageKey('record-$id-$i'),
                shape: const Border(),
                initiallyExpanded: i == 0,
                leading: Icon(
                  Icons.emoji_events_outlined,
                  color: i == 0 ? AppColors.yellow : muted,
                ),
                title: Text(
                  peaks.first.ex.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  for (final p in peaks)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: stat(
                        p.reps != null && p.previous != null
                            ? '${p.label} · +${diary.weight(p.value - p.previous!)}'
                            : p.label,
                        p.unit == 'g'
                            ? diary.weight(p.value)
                            : '${p.value} ${p.unit}',
                        color: green,
                      ),
                    ),
                ],
              ),
          ], colors: AppColors.calendarGradient),
        ],
        section('Подходы', top: Space.section, bottom: Space.page),
        for (final (index, m) in w.moves.indexed) ...[
          if (index > 0) gap(Space.small),
          box(
            ExpansionTile(
              key: PageStorageKey('move-$id-$index'),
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
                  if (m.work.lastOrNull case final a?) label(setText(m.ex, a)),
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
                    w.plan == null ? 'Замена упражнения' : 'Замена по плану',
                  ),
                if (m.note.isNotEmpty) label(m.note),
                if (m.sets.isEmpty) label('Подходов нет'),
                for (final (i, a) in m.sets.indexed)
                  stat(
                    '${i + 1}. ${a.warm
                        ? "Разминка"
                        : a.control
                        ? "Контроль"
                        : "Рабочий"}${a.effort == null ? "" : " · ${a.effort!.title} усилие"}${a.assisted ? " · с помощью или неполный" : ""}${a.conditions.map((v) => " · $v").join()}${a.note.isEmpty ? "" : " · ${a.note}"}',
                    setText(m.ex, a),
                  ),
              ],
            ),
            padding: 0,
          ),
        ],
      ],
      actions: [
        overflowActions('Действия с тренировкой', {
          'Редактировать': () => push(context, Workout(history: w)),
          'Удалить тренировку': () async {
            if (!await confirm(
              context,
              'Удалить запись? Рейтинг, достижения и статистика пересчитаются.',
              yes: 'Удалить',
            )) {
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

class Workout extends StatefulWidget {
  final Session? history;
  final int Function() now;
  const Workout({super.key, this.history, this.now = nowMs});
  @override
  State<Workout> createState() => _WorkoutState();
}

class _WorkoutState extends State<Workout> {
  late final editing = widget.history?.clone();
  Session get w => editing ?? diary.draft!;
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
    final subtitle = [
      if (m.target > 0)
        '${m.work.length} из ${m.target}'
      else
        workingSets(m.work.length),
      if (last != null)
        setText(m.ex, last)
      else if (m.goal > 0)
        'Цель ${m.goal} ${m.ex.kind.timed ? 'с' : 'повт.'}',
      if (m.original != null) 'Замена',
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
            if (m.finished)
              SizedBox(
                width: 48,
                child: Icon(
                  m.sets.isEmpty
                      ? Icons.remove_circle_outline
                      : Icons.check_circle_rounded,
                  color: m.sets.isEmpty ? muted : green,
                  size: 19,
                ),
              ),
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
                  label(
                    subtitle.join('  ·  '),
                    size: 14,
                    color: last == null ? muted : orange,
                  ),
                  if (m.target > 0) ...[
                    gap(7),
                    divisions(m.target, m.work.length),
                  ],
                  if (m.finished)
                    label(
                      m.sets.isEmpty ? 'Пропущено' : 'Завершено',
                      size: 12,
                      color: m.sets.isEmpty ? muted : green,
                    ),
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
    final duration = TextEditingController(
      text: editing == null && session.logged
          ? ''
          : clock(session.seconds(widget.now()).clamp(1, 604799)),
    );
    String? error;
    var saving = false;
    var notice = trainingNotice(session, widget.now());
    Future<void> save(BuildContext c, VoidCallback update) async {
      if (saving || ModalRoute.of(c)?.isCurrent != true) return;
      final parts = duration.text
          .split(':')
          .map((s) => int.tryParse(s) ?? -1)
          .toList();
      if (parts.length != 3 ||
          parts.any((v) => v < 0) ||
          parts[0] > 167 ||
          parts[1] > 59 ||
          parts[2] > 59 ||
          parts.every((v) => v == 0)) {
        error = 'Пример длительности: 00:45:00';
        update();
        return;
      }
      final sec = parts[0] * 3600 + parts[1] * 60 + parts[2];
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
        error = 'Не удалось сохранить тренировку. Повторите попытку.';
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
      editing == null ? 'Завершить тренировку' : 'Сохранить изменения',
      (c, update) => [
        label('${stamp(session.day)} · ${workingSets(session.work.length)}'),
        if (notice != null) ...[
          gap(Space.small),
          label(notice!, color: orange),
        ],
        if (editing != null && session.plan == null)
          item('Изменить дату', () async {
            final picked = await pickDay(c, session.day);
            if (picked != null && c.mounted) {
              setState(() => session.changeDay(picked));
              notice = trainingNotice(session, widget.now());
              update();
            }
          }, icon: Icons.calendar_month_outlined),
        if (session.logged ||
            session.day != today() ||
            session.seconds(widget.now()) > 14400)
          label('Уточните фактическое время занятия', color: orange),
        gap(),
        field(duration, 'Длительность · чч:мм:сс'),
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
    final finishLabel = editing == null
        ? 'Завершить тренировку'
        : 'Сохранить изменения';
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
            'Заметка': () => _editNote(
              context,
              w.note,
              'О тренировке',
              (value) => modify(() => w.note = value),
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
          finish,
          icon: Icons.flag_outlined,
          accent: true,
          fontSize: 17,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (liveSession) _WorkoutClock(widget.now),
            Expanded(
              child: Builder(
                builder: (context) => ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    actionClearance(context),
                  ),
                  header: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.inset,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                if (setup != null &&
                                    setup.marker != Marker.none) ...[
                                  Icon(
                                    Icons.circle,
                                    size: 12,
                                    color: markerColor(setup.marker),
                                  ),
                                  gap(9),
                                ],
                                Expanded(
                                  child: metric(
                                    workoutName(w),
                                    size: compact ? 21 : 25,
                                  ),
                                ),
                              ],
                            ),
                            gap(5),
                            label(
                              '${stamp(w.day)}  ·  ${two(when.hour)}:${two(when.minute)}${(setup?.goal.isNotEmpty ?? false) ? '  ·  ${setup!.goal}' : ''}',
                            ),
                            if (w.plan != null)
                              label(
                                'Для зачёта: ${diary.slot(w.day)!.count(w)} из ${diary.slot(w.day)!.requiredSets}',
                                color: orange,
                              ),
                          ],
                        ),
                      ),
                      heading(
                        'Упражнения',
                        '${stats.sets} ${plural(stats.sets, 'подход', 'подхода', 'подходов')}',
                        top: compact ? Space.page : 26,
                        bottom: Space.field,
                      ),
                      if (w.moves.isEmpty) ...[
                        label(
                          'Добавьте упражнение, чтобы записать первый подход.',
                        ),
                        gap(),
                      ],
                    ],
                  ),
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
                  footer: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      gap(5),
                      action(
                        'Добавить упражнение',
                        add,
                        icon: Icons.add,
                        height: 52,
                        background: AppColors.panel,
                        primary: false,
                      ),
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
                              metricCell('Тоннаж', diary.weight(stats.volume)),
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _editNote(
  BuildContext context,
  String current,
  String caption,
  Future<bool> Function(String) save,
) async {
  final text = TextEditingController(text: current);
  await sheet<void>(
    context,
    'Комментарий',
    (c, _) => [
      field(text, caption, lines: 3),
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
