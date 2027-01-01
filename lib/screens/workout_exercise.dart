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
    if (m.ex.kind == Format.weight && stats.grams > 0)
      diary.weight(stats.grams),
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
typedef _Suggestion = ({int number, Entry entry, String id});

class _ExerciseViewState extends State<_ExerciseView> {
  Session get session => widget.session();
  Move get move => session.moves[widget.index];
  bool compare = true, sameDay = false;
  String? selected;
  bool filtersOpen = true;
  Offset? submitPoint;
  OverlayEntry? shield;
  Timer? doubleTap;

  void clearShield() {
    doubleTap?.cancel();
    submitPoint = null;
    shield?.remove();
    shield?.dispose();
    shield = null;
  }

  @override
  void dispose() {
    clearShield();
    super.dispose();
  }

  // The outgoing page slides relative to the exercise. Keep the small
  // protected region fixed at the actual screen coordinates of the tap.
  void protectSubmit(Offset point) {
    clearShield();
    submitPoint = point;
    doubleTap = Timer(const Duration(milliseconds: 300), clearShield);
  }

  Iterable<_Previous> get earlier {
    final s = session;
    final previous = diary.previousMoves(
      move.ex,
      s.day,
      s.start,
      exclude: s.id,
    );
    if (!sameDay) return previous;
    final ids = diary.programIds;
    String? program(Session w) => ids[w.source] ?? w.source;
    int dayKey(Session w) =>
        w.setup?.weekday ?? diary.slot(w.day)?.dayKey ?? date(w.day).weekday;
    return previous.where(
      (p) => program(p.session) == program(s) && dayKey(p.session) == dayKey(s),
    );
  }

  String blockId(_Previous p) =>
      '${p.session.id}:${p.session.moves.indexOf(p.move)}';

  /// A manual set fills the next matching slot. Explicit repeats reserve
  /// their exact source row, even when the athlete starts with row three.
  Iterable<_Suggestion> suggestions(_Previous? previous) sync* {
    if (previous == null) return;
    final used = <String>{};
    var warmups = 0, working = 0;
    for (final set in move.sets) {
      if (set.suggestionId case final id?) {
        used.add(id);
      } else if (set.warm) {
        warmups++;
      } else {
        working++;
      }
    }
    final block = blockId(previous);
    for (final (i, a) in previous.move.sets.indexed) {
      final id = '$block:$i:${a.at}';
      if (used.contains(id)) continue;
      if (a.warm && warmups > 0) {
        warmups--;
      } else if (!a.warm && working > 0) {
        working--;
      } else {
        yield (number: i + 1, entry: a, id: id);
      }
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
    if (seconds != null) session.startRest(seconds, widget.now());
  }

  Future<void> repeat(_Suggestion suggestion) async {
    if (move.sets.any((a) => a.suggestionId == suggestion.id)) return;
    final saved = await save(suggestion.entry.repeat(suggestion.id));
    if (saved && mounted) shieldSubmit();
  }

  Future<void> input({
    int? index,
    Entry? suggestion,
    String? suggestionId,
  }) async {
    final m = move;
    var saved = false;
    await push<void>(
      context,
      WorkoutEntry(
        move: m,
        session: session,
        onSubmitDown: protectSubmit,
        editing: index != null,
        suggestionId: suggestionId,
        initial: index == null ? suggestion : m.sets[index],
        onSave: (a) async => saved = await save(a, index),
        onDelete: index == null
            ? null
            : () => change(() {
                move.sets.removeAt(index);
                if (move.sets.isEmpty) move.finished = false;
              }),
      ),
    );
    if (mounted && saved) shieldSubmit();
  }

  void shieldSubmit() {
    final point = submitPoint;
    if (point != null && shield == null) {
      shield = OverlayEntry(
        builder: (_) => Positioned.fromRect(
          rect: Rect.fromCircle(center: point, radius: Space.touch),
          child: const AbsorbPointer(),
        ),
      );
      Overlay.of(context).insert(shield!);
    }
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

  String _startTime(Session s) {
    final local = DateTime.fromMillisecondsSinceEpoch(
      s.start,
      isUtc: true,
    ).add(Duration(minutes: s.offset));
    return '${two(local.hour)}:${two(local.minute)}';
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
                title('${stamp(p.session.day)} · ${_startTime(p.session)}'),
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

  String repeatLabel(Entry a) {
    final kind = move.ex.kind;
    final seconds =
        '${a.seconds} ${plural(a.seconds, 'секунду', 'секунды', 'секунд')}';
    final repeats = '${a.reps} ${plural(a.reps, 'раз', 'раза', 'раз')}';
    final massValue = mass(a.g, diary.lb);
    final number = int.tryParse(massValue);
    final unit = diary.lb
        ? number == null
              ? 'фунта'
              : plural(number, 'фунт', 'фунта', 'фунтов')
        : number == null
        ? 'килограмма'
        : plural(number, 'килограмм', 'килограмма', 'килограммов');
    final load =
        a.plateLabel ??
        (kind == Format.body && a.g == 0 ? 'свой вес' : '$massValue $unit');
    return 'Повторить ${switch (kind) {
      Format.time => seconds,
      Format.carry => '$load, $seconds',
      Format.assist => 'помощь $load, $repeats',
      Format.body when a.g > 0 => 'свой вес и $load, $repeats',
      _ => '$load, $repeats',
    }}${a.warm ? ', разминка' : ''}${a.assisted ? ', с помощью' : ''}';
  }

  Widget tableRow(
    int number,
    Entry a, {
    _Suggestion? suggestion,
    required bool stacked,
    required double effortColumn,
  }) {
    final suggested = suggestion != null;
    final color = suggested ? AppColors.metric : Colors.white;
    final band = a.warm
        ? warmUpColor
        : a.effort == null
        ? line
        : effortColor(a.effort!);
    final ex = move.ex;
    final load = a.plateLabel != null
        ? '—'
        : ex.kind == Format.body && a.g == 0
        ? 'Свой вес'
        : mass(a.g, diary.lb);
    final effort = a.warm ? 'Разминка' : a.effort?.title;
    final details = [
      if (a.control) 'Контроль',
      if (a.assisted) 'С помощью',
      if (!stacked) ?a.plateLabel,
      if (a.cable != Cable.unknown) cableSetText(ex, a),
      if (a.loadVariant == 'floorBar20') 'Включая гриф ${diary.weight(20000)}',
      ...a.conditions.where(
        (value) =>
            value != a.cable.title && value != legVariantLabels['floorBar20'],
      ),
      if (!suggested && a.note.isNotEmpty) a.note,
    ];
    void activate() => suggested
        ? input(suggestion: a, suggestionId: suggestion.id)
        : input(index: number - 1);
    final shortEffort =
        effort == Effort.maximum.title &&
        !stacked &&
        textWidth(
              context,
              Effort.maximum.title,
              const TextStyle(fontSize: 15),
            ) >
            effortColumn;
    final effortLabel = Text(
      shortEffort ? 'Макс.' : effort ?? '—',
      semanticsLabel: effort,
      textAlign: stacked ? TextAlign.left : TextAlign.center,
      style: TextStyle(color: color, fontSize: 15),
    );
    return Semantics(
      button: true,
      container: true,
      child: InkWell(
        key: ValueKey(
          suggested ? 'suggest-${suggestion.number}' : 'entry-$number',
        ),
        onTap: activate,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                width: 3,
                color: suggested ? band.withValues(alpha: .45) : band,
              ),
            ),
          ),
          padding: const EdgeInsets.only(left: 13),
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
                        suggested ? '$number*' : '$number',
                        semanticsLabel: suggested
                            ? 'Прошлый подход $number, изменить перед добавлением'
                            : 'Подход $number',
                      ),
                    ),
                    if (stacked)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_boundSet(ex, a)),
                            if (effort != null) effortLabel,
                          ],
                        ),
                      )
                    else ...[
                      if (ex.kind != Format.time)
                        Expanded(
                          flex: 6,
                          child: Text(load, textAlign: TextAlign.center),
                        ),
                      Expanded(
                        flex: 4,
                        child: Text(
                          ex.kind.timed ? '${a.seconds}' : '${a.reps}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                    if (!stacked) Expanded(flex: 6, child: effortLabel),
                    SizedBox.square(
                      dimension: Space.touch,
                      child: suggested
                          ? Listener(
                              onPointerDown: (e) => protectSubmit(e.position),
                              child: IconButton(
                                key: ValueKey('repeat-${suggestion.number}'),
                                onPressed: () => repeat(suggestion),
                                icon: Icon(
                                  Icons.check_circle_outline_rounded,
                                  semanticLabel: repeatLabel(a),
                                  size: 23,
                                  color: muted,
                                ),
                              ),
                            )
                          : const Icon(
                              Icons.edit_outlined,
                              semanticLabel: 'Изменить подход',
                              size: 19,
                              color: muted,
                            ),
                    ),
                  ],
                ),
              ),
              if (details.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(
                    left: 28,
                    right: Space.touch,
                    bottom: 8,
                  ),
                  child: label(
                    details.join(' · '),
                    size: 12,
                    color: suggested ? AppColors.metric : muted,
                    align: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget sets(_Previous? previous) {
    final m = move, kind = m.ex.kind;
    final hints = suggestions(previous).toList();
    // Recorded and suggested rows share the same column boundaries. When one field
    // will not fit, the effort moves under the full result for every row.
    final room =
        MediaQuery.sizeOf(context).width -
        2 * Space.page -
        16 -
        28 -
        Space.touch;
    final effortColumn = room * 6 / 16;
    final amountColumn = room * 4 / 16;
    bool fits(String s, double width, double size, {bool bold = false}) =>
        textWidth(
          context,
          s,
          TextStyle(
            fontSize: size,
            fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          ),
        ) <=
        width;
    bool splitEffort(Entry a) => !fits(
      a.warm
          ? 'Разминка'
          : a.effort == Effort.maximum
          ? 'Макс.'
          : a.effort?.title ?? '—',
      effortColumn,
      15,
    );
    final loadName =
        '${kind == Format.assist
            ? 'Помощь'
            : kind == Format.body
            ? 'Доп. вес'
            : 'Вес'}, ${diary.unit}';
    final stacked =
        !fits('№', 28, 13) ||
        !fits('Повт.', amountColumn, 13) ||
        !fits('Усилие', effortColumn, 13) ||
        (kind != Format.time && !fits(loadName, effortColumn, 13)) ||
        m.sets
            .followedBy(hints.map((h) => h.entry))
            .any(
              (a) =>
                  splitEffort(a) ||
                  !fits(
                    kind.timed ? '${a.seconds}' : '${a.reps}',
                    amountColumn,
                    17,
                    bold: true,
                  ) ||
                  !fits(
                    kind == Format.body && a.g == 0
                        ? 'Свой вес'
                        : mass(a.g, diary.lb),
                    effortColumn,
                    17,
                    bold: true,
                  ),
            );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          session.day == today() ? 'Подходы' : stamp(session.day),
          m.target > 0
              ? '${m.work.length} из ${m.target}'
              : workingSets(m.work.length),
          top: 6,
        ),
        groupRows([
          if (!stacked)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 9, Space.touch, 9),
              child: Row(
                children: [
                  SizedBox(width: 28, child: label('№', size: 13)),
                  if (kind != Format.time)
                    Expanded(
                      flex: 6,
                      child: label(loadName, size: 13, align: TextAlign.center),
                    ),
                  Expanded(
                    flex: 4,
                    child: label(
                      kind.timed ? 'Время, с' : 'Повт.',
                      size: 13,
                      align: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    flex: 6,
                    child: label('Усилие', size: 13, align: TextAlign.center),
                  ),
                ],
              ),
            ),
          for (final (i, a) in m.sets.indexed)
            tableRow(i + 1, a, stacked: stacked, effortColumn: effortColumn),
          for (final (i, hint) in hints.indexed)
            tableRow(
              m.sets.length + i + 1,
              hint.entry,
              suggestion: hint,
              stacked: stacked,
              effortColumn: effortColumn,
            ),
          if (m.sets.isEmpty && hints.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.page,
                vertical: Space.small,
              ),
              child: label('Здесь появятся записанные подходы.'),
            ),
        ]),
        if (previous != null) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              label(
                hints.isEmpty ? 'Для сравнения' : '* Прошлые подходы',
                size: 13,
              ),
              TextButton(
                onPressed: choosePrevious,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: EdgeInsets.zero,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        stamp(previous.session.day),
                        semanticsLabel:
                            'Выбрать тренировку для сравнения, ${stamp(previous.session.day)}',
                      ),
                    ),
                    const Icon(Icons.expand_more),
                  ],
                ),
              ),
            ],
          ),
          if (earlier.any(
            (p) =>
                p.session != previous.session &&
                p.session.day == previous.session.day,
          ))
            label(
              '${_startTime(previous.session)} · ${workoutName(previous.session)}',
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = move;
    final prior = reference;

    final finishLabel = m.finished
        ? 'К тренировке'
        : m.sets.isEmpty
        ? 'Пропустить упражнение'
        : 'Завершить упражнение';
    final height = MediaQuery.sizeOf(context).height;
    final compact = height < 840;
    // At 200% the two clock rows plus wrapped commands can leave less
    // than one tappable row in the exercise list on a short screen.
    final clockInList =
        widget.liveSession &&
        height < 660 &&
        MediaQuery.textScalerOf(context).scale(16) > 21;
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
              if (widget.liveSession && !clockInList) ...[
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
                input,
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
              if (clockInList) ...[
                _WorkoutClock(widget.now, slim: true),
                gap(Space.small),
              ],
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
                            Row(
                              children: [
                                _finishIcon(m),
                                gap(Space.inset),
                                Expanded(
                                  child: label(
                                    _completed(m)
                                        ? 'Завершено'
                                        : _moveStatus(m),
                                    color: _completed(m) ? green : muted,
                                  ),
                                ),
                              ],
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
              if (compare && prior == null)
                item(
                  'Предыдущие результаты',
                  null,
                  sub: 'Нет более ранних записей',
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
