part of 'workout.dart';

String? _averageEffort(Iterable<Entry> entries) {
  final percent = effortPercent(entries);
  return percent == null ? null : '$percent %';
}

String _restHint(Move move) {
  String rest(int? seconds) => seconds == null || seconds == 0
      ? '—'
      : seconds >= 3600
      ? clock(seconds)
      : clock(seconds).substring(3);
  final settings = move.settings;
  final work = settings.work ?? (diary.auto ? diary.rest : 0);
  final warm = settings.warm ?? 0;
  final finish = settings.finish ?? (diary.auto ? diary.rest : 0);
  if (warm == 0 && work == finish) return 'Отдых ${rest(work)}';
  return 'Отдых  ${rest(warm)} / ${rest(work)} / ${rest(finish)}';
}

String _moveStats(Move m) {
  final stats = m.exerciseStats;
  return [
    if (m.ex.kind == Format.weight) diary.weight(stats.grams),
    '${stats.sets} подх.',
    m.ex.kind.timed ? clock(stats.amount) : '${stats.amount} повт.',
    if (stats.effort case final effort?) '$effort %',
  ].join(' · ');
}

Widget _exerciseTotals(Move move, {Day? previousDay}) {
  final stats = move.exerciseStats;
  final percent = stats.effort;
  final amount = move.ex.kind.timed ? clock(stats.amount) : '${stats.amount}';
  final load = diary.lb || stats.grams < 10000
      ? diary.weight(stats.grams)
      : '${numText(stats.grams / 1000000, stats.grams < 100000 ? 3 : 2)} т';
  final parts = [if (stats.grams > 0) load, '${stats.sets} / $amount'];
  final previous = previousDay != null;
  final description = [
    if (previousDay != null) stamp(previousDay),
    if (stats.grams > 0) 'Тоннаж $load',
    workingSets(stats.sets),
    move.ex.kind.timed ? 'Время $amount' : 'Повторений $amount',
    if (percent != null) 'Среднее усилие $percent%',
  ].join(', ');
  return Tooltip(
    message: description,
    excludeFromSemantics: true,
    child: Text.rich(
      TextSpan(
        children: [
          if (previousDay != null)
            TextSpan(
              text: '${stamp(previousDay)}   ',
              style: const TextStyle(fontSize: 12),
            ),
          TextSpan(text: parts.join(' • ')),
          if (percent != null) ...[
            const TextSpan(text: ' • '),
            TextSpan(
              text: '$percent%',
              style: TextStyle(
                color: effortColor(Effort.values[(percent / 25).round() - 1]),
              ),
            ),
          ],
        ],
      ),
      semanticsLabel: description,
      textAlign: TextAlign.right,
      style: TextStyle(
        fontSize: previous ? 14 : 16,
        fontWeight: previous ? FontWeight.w400 : FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: previous ? muted : Colors.white,
      ),
    ),
  );
}

class _ExerciseView extends StatefulWidget {
  const _ExerciseView({
    required this.index,
    required this.session,
    required this.modify,
    required this.now,
    required this.liveSession,
  });
  final int index;
  final Session Function() session;
  final Future<bool> Function(void Function()) modify;
  final int Function() now;
  final bool liveSession;
  @override
  State<_ExerciseView> createState() => _ExerciseViewState();
}

typedef _Previous = ({Session session, Move move});

class _ExerciseViewState extends State<_ExerciseView> {
  Session get session => widget.session();
  Move get move => session.moves[widget.index];
  bool compare = true, sameDay = false;
  String? selected;
  bool filtersOpen = true;

  Iterable<_Previous> get earlier {
    final s = session;
    return diary.previousMoves(move.ex, s.day, s.start, exclude: s.id).where((
      p,
    ) {
      if (!sameDay) return true;
      final other = p.session;
      int dayKey(Session w) =>
          w.setup?.weekday ?? diary.slot(w.day)?.dayKey ?? date(w.day).weekday;
      return other.source == s.source && dayKey(other) == dayKey(s);
    });
  }

  String blockId(_Previous p) =>
      '${p.session.id}:${p.session.moves.indexOf(p.move)}';

  /// Remember the exact suggestion, even if an athlete begins with row 3.
  Iterable<({int number, Entry entry, String id})> suggestions(
    _Previous? previous,
  ) sync* {
    if (previous == null) return;
    final used = move.sets.map((a) => a.suggestionId).toSet();
    final block = blockId(previous);
    for (final (i, a) in previous.move.sets.indexed) {
      final id = '$block:$i:${a.at}';
      if (!used.contains(id)) yield (number: i + 1, entry: a, id: id);
    }
  }

  _Previous? get reference {
    if (!compare) return null;
    if (selected == null) return earlier.firstOrNull;
    return earlier.where((p) => blockId(p) == selected).firstOrNull ??
        earlier.firstOrNull;
  }

  Future<bool> change(void Function() fn) async {
    final ok = await widget.modify(fn);
    if (mounted) setState(() {});
    return ok;
  }

  Future<void> options() async {
    final original = move.ex.id;
    final ok = await push<bool>(
      context,
      WorkoutOptions(
        move: move,
        onSave: (m) => change(() => session.moves[widget.index] = m),
      ),
    );
    if (mounted && ok == true && original != move.ex.id) {
      setState(() => selected = null);
    }
  }

  Future<bool> save(Entry entry, [int? index]) => change(() {
    final m = move;
    if (index != null) {
      m.sets[index] = entry;
      return;
    }
    m.sets.add(entry);
    m.finished = false;
    if (widget.liveSession) _rest(m.restAfter(entry, diary));
  });

  void _rest(int? seconds) {
    if (seconds == null) return;
    session.restLeft = null;
    session.restEnd = seconds == 0 ? null : widget.now() + seconds * 1000;
  }

  Future<void> input({
    int? index,
    Entry? suggestion,
    String? suggestionId,
  }) async {
    final m = move;
    await push<void>(
      context,
      WorkoutEntry(
        move: m,
        editing: index != null,
        suggestionId: suggestionId,
        initial: index == null ? suggestion : m.sets[index],
        onSave: (a) => save(a, index),
        onDelete: index == null
            ? null
            : () => change(() {
                move.sets.removeAt(index);
                if (move.sets.isEmpty) move.finished = false;
              }),
      ),
    );
  }

  Future<void> finish() async {
    final empty = move.sets.isEmpty;
    if (empty &&
        !await confirm(
          context,
          'Пропустить упражнение без подходов?',
          yes: 'Пропустить',
        )) {
      return;
    }
    if (!mounted) return;
    final ok = await change(() {
      final m = move;
      m.finished = true;
      if (widget.liveSession &&
          !empty &&
          (m.target == 0 || m.work.length != m.target)) {
        _rest(m.settings.finish ?? (diary.auto ? diary.rest : 0));
      }
    });
    if (ok && mounted) close(context);
  }

  Future<void> choosePrevious() async {
    final options = earlier.toList();
    if (options.isEmpty) {
      hint('Нет предыдущих результатов для этого фильтра');
      return;
    }
    final result = await push<String>(
      context,
      page('Предыдущие результаты', [
        label(
          'Выберите тренировку для сравнения. Подходы можно добавить по одному.',
        ),
        gap(),
        for (final p in options) ...[
          box(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title(stamp(p.session.day)),
                label(workoutName(p.session)),
                gap(6),
                for (final (i, a) in p.move.sets.indexed)
                  Text(
                    '${i + 1}.  ${setText(p.move.ex, a)}${a.warm ? " · Разминка" : ""}',
                  ),
                gap(6),
                label(_moveStats(p.move), color: orange),
              ],
            ),
            tap: () => close(context, blockId(p)),
          ),
          gap(10),
        ],
      ]),
    );
    if (result != null && mounted) {
      setState(() {
        selected = result;
        compare = true;
      });
    }
  }

  Widget tableRow(int number, Entry a, {String? suggestionId}) {
    final suggested = suggestionId != null;
    final stacked = MediaQuery.textScalerOf(context).scale(15) > 18;
    final color = suggested ? muted : Colors.white;
    final band = a.warm
        ? warmUpColor
        : a.effort == null
        ? line
        : effortColor(a.effort!);
    final ex = move.ex;
    final load = ex.kind == Format.body && a.g == 0
        ? 'Свой вес'
        : mass(a.g, diary.lb);
    final effort = a.warm ? 'Разминка' : a.effort?.title;
    final details = [
      if (a.control) 'Контроль',
      if (a.assisted) 'С помощью',
      ...a.conditions,
      if (!suggested && a.note.isNotEmpty) a.note,
    ];
    return InkWell(
      key: ValueKey(suggested ? 'suggest-$number' : 'entry-$number'),
      onTap: () => suggested
          ? input(suggestion: a, suggestionId: suggestionId)
          : input(index: number - 1),
      child: Container(
        constraints: BoxConstraints(minHeight: suggested ? 48 : 50),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              width: 3,
              color: suggested ? band.withValues(alpha: .45) : band,
            ),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(13, 10, 12, 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DefaultTextStyle.merge(
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: suggested ? FontWeight.w400 : FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '$number',
                      semanticsLabel: effort == null
                          ? 'Подход $number'
                          : 'Подход $number, $effort',
                    ),
                  ),
                  if (stacked)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(setText(ex, a)),
                          label(effort ?? '—', color: color),
                        ],
                      ),
                    )
                  else if (suggested)
                    Expanded(flex: 8, child: Text(setText(ex, a)))
                  else ...[
                    if (ex.kind != Format.time)
                      Expanded(
                        flex: 3,
                        child: Text(load, textAlign: TextAlign.center),
                      ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        ex.kind.timed ? '${a.seconds}' : '${a.reps}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  if (!stacked)
                    Expanded(
                      flex: 5,
                      child: label(
                        effort ?? '—',
                        size: 15,
                        color: color,
                        align: MediaQuery.sizeOf(context).width < 350
                            ? TextAlign.center
                            : TextAlign.left,
                      ),
                    ),
                  Icon(
                    suggested ? Icons.add_rounded : Icons.edit_outlined,
                    semanticLabel: suggested
                        ? 'Добавить прошлый подход'
                        : 'Изменить подход',
                    size: suggested ? 25 : 19,
                    color: suggested ? orange : muted,
                  ),
                ],
              ),
            ),
            if (details.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 38, right: 19, top: 4),
                child: label(
                  details.join(' · '),
                  size: 12,
                  align: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget sets(_Previous? previous) {
    final m = move, kind = m.ex.kind;
    final hints = suggestions(previous).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          session.day == today() ? 'Сегодня' : stamp(session.day),
          m.target > 0
              ? '${m.work.length} из ${m.target}'
              : workingSets(m.work.length),
          top: 6,
        ),
        groupRows([
          if (MediaQuery.textScalerOf(context).scale(15) <= 18)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 9, 12, 9),
              child: Row(
                children: [
                  SizedBox(width: 28, child: label('№', size: 13)),
                  if (kind != Format.time)
                    Expanded(
                      flex: 3,
                      child: label(
                        '${kind == Format.assist
                            ? 'Помощь'
                            : kind == Format.body
                            ? 'Доп. вес'
                            : 'Вес'}, ${diary.unit}',
                        size: 13,
                        align: TextAlign.center,
                      ),
                    ),
                  Expanded(
                    flex: 5,
                    child: label(
                      kind.timed ? 'Время, с' : 'Повторения',
                      size: 13,
                      align: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    flex: 5,
                    child: label(
                      'Усилие',
                      size: 13,
                      align: MediaQuery.sizeOf(context).width < 350
                          ? TextAlign.center
                          : TextAlign.left,
                    ),
                  ),
                  const SizedBox(width: 19),
                ],
              ),
            ),
          for (final (i, a) in m.sets.indexed) tableRow(i + 1, a),
          if (m.sets.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.page,
                vertical: Space.small,
              ),
              child: label('Здесь появятся записанные подходы.'),
            ),
        ]),
        if (hints.isNotEmpty) ...[
          InkWell(
            onTap: choosePrevious,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Space.touch),
              child: heading(
                'Из истории',
                date(previous!.session.day).year == date(today()).year
                    ? MaterialLocalizations.of(
                        context,
                      ).formatShortMonthDay(date(previous.session.day))
                    : stamp(previous.session.day),
                top: 10,
              ),
            ),
          ),
          groupRows([
            for (final hint in hints)
              tableRow(hint.number, hint.entry, suggestionId: hint.id),
          ]),
          gap(10),
          label('Нажмите «+», чтобы проверить вес и повторения.'),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = move;
    final prior = reference;
    final extra = suggestions(prior).firstOrNull;
    final finishLabel = m.finished ? 'К тренировке' : 'Завершить упражнение';
    final compact = MediaQuery.sizeOf(context).height < 840;
    void done() {
      if (m.finished) {
        close(context);
      } else {
        finish();
      }
    }

    return PeakScaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Упражнение'),
        ),
        centerTitle: true,
        actions: [
          overflowActions('Действия с упражнением', {
            'Настройки упражнения': options,
            'Динамика упражнения': () => push(
              context,
              StatisticsScreen(exercise: m.ex, standalone: true),
            ),
            'Комментарий': () => _editNote(
              context,
              m.note,
              'Об упражнении',
              (text) => change(() => move.note = text),
            ),
          }),
        ],
      ),
      bottomNavigationBar: ColoredBox(
        color: AppColors.background,
        child: dockAction(
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.liveSession) ...[
                _WorkoutClock(widget.now, slim: true),
                gap(MediaQuery.sizeOf(context).height >= 850 ? 23 : 4),
              ],
              TextButton(
                onPressed: done,
                style: TextButton.styleFrom(foregroundColor: AppColors.text),
                child: Text(finishLabel, style: const TextStyle(fontSize: 16)),
              ),
              gap(MediaQuery.sizeOf(context).height >= 850 ? 17 : 4),
              action(
                'Добавить подход',
                () => input(suggestion: extra?.entry, suggestionId: extra?.id),
                icon: Icons.add,
                accent: true,
                fontSize: 17,
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(
              Space.page,
              Space.top,
              Space.page,
              actionClearance(context),
            ),
            children: [
              contentPanel(
                raised: true,
                onTap: options,
                padding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: compact ? 6 : 10,
                ),
                child: Row(
                  children: [
                    ExercisePhoto(m.ex, size: 64),
                    gap(14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          metric(m.ex.name, size: 20),
                          gap(5),
                          Wrap(
                            spacing: Space.field,
                            runSpacing: Space.inset,
                            children: [
                              if (m.target > 0)
                                label('Цель ${m.prescription}', color: orange),
                              label(_restHint(m), size: 13),
                            ],
                          ),
                          if (m.finished)
                            label(
                              m.sets.isEmpty ? 'Пропущено' : 'Завершено',
                              color: green,
                            ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: muted),
                  ],
                ),
              ),

              sets(prior),
              section('Статистика', top: compact ? Space.page : 18),
              contentPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.page,
                  vertical: Space.field,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _exerciseTotals(m),
                    if (prior != null) ...[
                      gap(6),
                      _exerciseTotals(
                        prior.move,
                        previousDay: prior.session.day,
                      ),
                    ],
                  ],
                ),
              ),
              if (!compact) gap(10),
              InkWell(
                onTap: () => setState(() => filtersOpen = !filtersOpen),
                child: Container(
                  constraints: const BoxConstraints(minHeight: Space.touch),
                  padding: const EdgeInsets.symmetric(horizontal: Space.inset),
                  child: Row(
                    children: [
                      Expanded(child: title('Фильтр подходов')),
                      Icon(
                        filtersOpen ? Icons.expand_less : Icons.expand_more,
                        color: muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (filtersOpen) ...[
                GlassSegments<bool>(
                  options: const {false: 'Текущие', true: '+ Предыдущие'},
                  value: compare,
                  onChanged: (v) => setState(() => compare = v),
                ),
                if (compare && session.source != null)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Учитывать день программы'),
                    value: sameDay,
                    onChanged: (v) => setState(() {
                      sameDay = v!;
                      selected = null;
                    }),
                  ),
              ],
              if (compare)
                item(
                  'Предыдущие результаты',
                  choosePrevious,
                  sub: prior == null
                      ? 'Нет более ранних записей'
                      : '${stamp(prior.session.day)} · ${workoutName(prior.session)}',
                  icon: Icons.history,
                ),
              item(
                'Комментарий',
                () => _editNote(
                  context,
                  m.note,
                  'Об упражнении',
                  (text) => change(() => move.note = text),
                ),
                sub: m.note.nullIfEmpty,
                icon: Icons.edit_note_rounded,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
