import 'dart:math';
import 'package:flutter/foundation.dart' show listEquals;
import '../ui.dart';
import 'workout.dart';
import 'plans.dart';

typedef Point = ({int day, double value});

class Trend extends StatefulWidget {
  final List<Point> values;
  final String name;
  final Color color;
  const Trend(
    this.name,
    this.values,
    this.color, {
    super.key,
    this.mini = false,
    this.detail = false,
    this.measurement = false,
  });
  final bool mini, measurement, detail;
  @override
  State<Trend> createState() => _TrendState();
}

class _TrendState extends State<Trend> {
  int? selected;
  @override
  void didUpdateWidget(Trend old) {
    super.didUpdateWidget(old);
    if (widget.name != old.name || !listEquals(widget.values, old.values)) {
      selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Trend(:name, :values, :mini, :color, :measurement, :detail) = widget;
    final compact = !measurement && MediaQuery.sizeOf(context).height < 840;
    var maxValue = values.firstOrNull?.value ?? 0.0;
    var minValue = maxValue;
    for (final p in values) {
      maxValue = max(maxValue, p.value);
      minValue = min(minValue, p.value);
    }
    final current = selected ?? values.length - 1;
    final latest = current < 0 ? null : values[current];
    final span = values.isEmpty ? 0 : values.last.day - values.first.day;
    final shortDate = MaterialLocalizations.of(context).formatShortMonthDay;
    final sameYear =
        span > 0 && date(values.first.day).year == date(values.last.day).year;
    String axisDate(Day d) => sameYear ? shortDate(date(d)) : stamp(d);
    final step = (maxValue - minValue) / 4;
    final showTicks =
        step >= .01 && MediaQuery.textScalerOf(context).scale(11) <= 17;
    final parts = name.split(' · ');
    final unit = parts.length == 1 ? '' : parts.last;
    final duration = unit == 'мин', timed = unit == 'с';
    String show(double v) {
      if (duration || timed) return elapsedText(v.round());
      final value = numText(
        v,
      ).replaceFirstMapped(RegExp(r'^-?\d+'), (m) => grouped(int.parse(m[0]!)));
      return '$value $unit'.trim().replaceAll(' ', '\u00a0');
    }

    final before = current <= 0
        ? null
        : measurement && selected == null
        ? values.first
        : values[current - 1];
    final delta = before == null ? null : latest!.value - before.value;
    void table() => push(
      context,
      page(name, [
        for (final p in values.reversed)
          stat(
            stamp(p.day),
            timed ? '${p.value.round()} с' : show(p.value),
            color: color,
          ),
      ]),
    );
    Widget tableButton() =>
        MediaQuery.textScalerOf(context).scale(16) > 18 ||
            MediaQuery.sizeOf(context).width < 360
        ? IconButton(
            tooltip: 'Таблица значений',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: table,
          )
        : TextButton(onPressed: table, child: const Text('Таблица'));
    if (mini) {
      return InkWell(
        onTap: latest == null
            ? null
            : () => push(
                context,
                page(
                  parts.first,
                  [Trend(name, values, color, detail: true)],
                  actions: [Builder(builder: (_) => tableButton())],
                ),
              ),
        child: Container(
          constraints: BoxConstraints(minHeight: compact ? 76 : 92),
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: compact ? 6 : 10,
          ),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final value = latest == null ? 'Нет данных' : show(latest.value);
              final free =
                  bounds.maxWidth -
                  textWidth(
                    context,
                    value,
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ) -
                  48;
              final stacked = free < 56;
              final summary = metricCell(parts.first, value);
              if (latest == null) return summary;
              final chart = SizedBox(
                width: stacked ? bounds.maxWidth - 30 : min(free, 120),
                height: 56,
                child: CustomPaint(
                  painter: _Curve(
                    values,
                    measurement ? green : color,
                    minValue,
                    maxValue,
                  ),
                ),
              );
              return Row(
                children: [
                  Expanded(
                    child: stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [summary, chart],
                          )
                        : summary,
                  ),
                  if (!stacked) chart,
                  gap(8),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: muted,
                  ),
                ],
              );
            },
          ),
        ),
      );
    }
    String tick(double v) => numText(duration ? v / 60 : v);
    final ticks = [
      if (maxValue != minValue) ...[
        tick(maxValue),
        if (showTicks) tick(maxValue - 2 * step),
        tick(minValue),
      ],
    ];
    const axisGap = 9.0;
    final axisWidth = ticks.isEmpty
        ? 0.0
        : ticks
              .map(
                (tick) =>
                    textWidth(context, tick, const TextStyle(fontSize: 12)),
              )
              .reduce(max)
              .ceilToDouble()
              .clamp(40.0, 58.0)
              .toDouble();
    return box(
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 3, 16, 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: latest == null
                ? 90
                : measurement
                ? 236
                : compact
                ? 210
                : 254,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!detail)
                Row(
                  children: [
                    Expanded(
                      child: metric(
                        measurement && latest != null
                            ? show(latest.value)
                            : parts.first,
                        size: measurement ? 29 : 19,
                      ),
                    ),
                    if (latest != null) tableButton(),
                  ],
                ),
              if (latest == null)
                label('Нет данных за период')
              else ...[
                if (!measurement)
                  metric(show(latest.value), size: 30, color: color),
                gap(5),
                label(
                  [
                    date(latest.day).year == date(today()).year
                        ? shortDate(date(latest.day))
                        : stamp(latest.day),
                    if (delta != null)
                      '${delta > 0 ? '+' : ''}${show(delta)} ${measurement ? 'за период' : 'к ${axisDate(before!.day)}'}',
                  ].join('   ·   '),
                ),
                if (duration) label('Шкала · мин', size: 12),
                gap(8),
                SizedBox(
                  height: measurement
                      ? 110
                      : compact
                      ? 76
                      : 104,
                  child: Row(
                    children: [
                      if (ticks.isNotEmpty) ...[
                        SizedBox(
                          width: axisWidth,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (final tick in ticks)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: label(tick, size: 12),
                                ),
                            ],
                          ),
                        ),
                        gap(axisGap),
                      ],
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, bounds) => GestureDetector(
                            onTapUp: (tap) {
                              final ratio =
                                  ((tap.localPosition.dx - _Curve.edge) /
                                          max(
                                            1,
                                            bounds.maxWidth - 2 * _Curve.edge,
                                          ))
                                      .clamp(0, 1);
                              final day = values.first.day + ratio * span;
                              var nearest = 0;
                              for (var i = 1; i < values.length; i++) {
                                if ((values[i].day - day).abs() <=
                                    (values[nearest].day - day).abs()) {
                                  nearest = i;
                                }
                              }
                              setState(
                                () => selected = selected == nearest
                                    ? null
                                    : nearest,
                              );
                            },
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _Curve(
                                  values,
                                  measurement ? green : color,
                                  minValue,
                                  maxValue,
                                  selected,
                                ),
                                size: Size.infinite,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                gap(4),
                Padding(
                  padding: EdgeInsets.only(
                    left:
                        (ticks.isEmpty ? 0 : axisWidth + axisGap) + _Curve.edge,
                    right: _Curve.edge,
                  ),
                  child: Row(
                    mainAxisAlignment: span == 0
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: label(axisDate(values.first.day), size: 12),
                      ),
                      if (sameYear &&
                          span >= 2 &&
                          MediaQuery.sizeOf(context).width >= 360 &&
                          MediaQuery.textScalerOf(context).scale(12) <= 15)
                        Flexible(
                          child: label(
                            axisDate(values.first.day + span ~/ 2),
                            size: 12,
                          ),
                        ),
                      if (span > 0)
                        Flexible(
                          child: label(axisDate(values.last.day), size: 12),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      padding: 0,
      radius: measurement ? 15 : 17,
    );
  }
}

class _Curve extends CustomPainter {
  static const edge = 2.0;
  final List<Point> points;
  final Color color;
  final double low, high;
  final int? selected;
  _Curve(this.points, this.color, this.low, this.high, [this.selected]);

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 8.0, left = edge;
    final bottom = size.height - inset;
    final grid = Paint()
      ..color = line
      ..strokeWidth = .8;
    canvas.drawLine(
      Offset(size.width / 2, inset),
      Offset(size.width / 2, bottom),
      grid,
    );
    for (int i = 0; i <= 2; i++) {
      final y = inset + (bottom - inset) * i / 2;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
    }
    if (points.length == 1) {
      canvas.drawCircle(size.center(Offset.zero), 3, Paint()..color = color);
      return;
    }
    final span = points.last.day - points.first.day;
    final path = Path();
    final dots = <Offset>[];
    for (final (index, point) in points.indexed) {
      final x = span == 0
          ? size.width / 2
          : left +
                (size.width - 2 * left) * (point.day - points.first.day) / span;
      final y = low == high
          ? size.height / 2
          : inset + (bottom - inset) * (high - point.value) / (high - low);
      dots.add(Offset(x, y));
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      Path.from(path)
        ..lineTo(dots.last.dx, bottom)
        ..lineTo(dots.first.dx, bottom)
        ..close(),
      Paint()..color = color.withValues(alpha: .085),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final outline = Paint()..color = AppColors.card;
    final point = Paint()..color = color;
    final markers = <(Offset, double)>[];
    void mark(int index, double radius) {
      final dot = dots[index];
      if (markers.any((m) => (m.$1 - dot).distance < m.$2 + radius + 3.4)) {
        return;
      }
      markers.add((dot, radius));
      canvas.drawCircle(dot, radius + .7, outline);
      canvas.drawCircle(dot, radius, point);
      if (index == selected) canvas.drawCircle(dot, 2, outline);
    }

    if (selected != null) mark(selected!, 5);
    mark(dots.length - 1, 4);
    for (var i = 0; i < dots.length - 1; i++) {
      if ((dots[i + 1] - dots[i]).distance >= 7.8 &&
          (i == 0 || (dots[i] - dots[i - 1]).distance >= 7.8)) {
        mark(i, 2.2);
      }
    }
  }

  @override
  bool shouldRepaint(_Curve old) =>
      selected != old.selected ||
      color != old.color ||
      low != old.low ||
      high != old.high ||
      !listEquals(points, old.points);
}

class StatisticsScreen extends StatefulWidget {
  final Exercise? exercise;
  final bool standalone;
  final ScrollController? controller;
  const StatisticsScreen({
    super.key,
    this.controller,
    this.exercise,
    this.standalone = false,
  });
  @override
  State<StatisticsScreen> createState() => _StatisticsState();
}

class _StatisticsState extends State<StatisticsScreen> {
  int period = 0;
  int? from, to;
  late Exercise? exercise = widget.exercise;
  String? program;
  static const periods = {
    0: 'За всё время',
    7: '7 дней',
    30: '30 дней',
    90: '90 дней',
    365: '365 дней',
    -1: 'Свой период',
  };
  Future<void> periodPicker() async {
    await sheet<void>(
      context,
      'Период',
      (c, _) => [
        for (final p in periods.entries)
          item(
            p.value,
            () async {
              if (p.key == -1) {
                final range = await pickJournalPeriod(
                  c,
                  from == null
                      ? null
                      : DateTimeRange(start: date(from!), end: date(to!)),
                );
                if (range == null || !mounted) return;
                from = civil(range.start);
                to = civil(range.end);
              }
              setState(() => period = p.key);
              if (c.mounted) close(c);
            },
            sub: p.key > 0
                ? '${stamp(today() - p.key + 1)} — ${stamp(today())}'
                : null,
          ),
      ],
    );
  }

  Future<void> chooseFromHistory(Iterable<Session> sessions) async {
    final mine = <String, Exercise>{
      for (final w in sessions.toList().reversed)
        for (final m in w.moves)
          if (m.work.isNotEmpty) m.ex.id: m.ex,
    };
    var query = '';
    bool matches(Exercise e) =>
        e.name.toLowerCase().replaceAll('ё', 'е').contains(query);
    final chosen = await sheet<Exercise>(
      context,
      'Из моих тренировок',
      (c, update) => [
        TextField(
          decoration: const InputDecoration(labelText: 'Поиск упражнения'),
          onChanged: (v) {
            query = v.toLowerCase().replaceAll('ё', 'е').trim();
            update();
          },
        ),
        if (mine.isEmpty)
          label('В этом периоде и программе нет рабочих подходов.')
        else if (!mine.values.any(matches))
          label('В выбранных тренировках такого упражнения нет.'),
        for (final e in mine.values.where(matches))
          item(e.name, () => close(c, e)),
        if (exercise != null)
          item('Снять фильтр упражнения', () {
            setState(() => exercise = null);
            close(c);
          }),
        item('Весь каталог', () async {
          final e = await chooseExercise(c);
          if (e != null && c.mounted) close(c, e);
        }),
      ],
    );
    if (chosen != null && mounted) setState(() => exercise = chosen);
  }

  double get _filterInset =>
      MediaQuery.sizeOf(context).width < 380 ? 10 : Space.page;

  Widget _filter(
    String name,
    String value,
    VoidCallback onTap, {
    VoidCallback? clear,
  }) => Semantics(
    label: name,
    child: actionRow(
      value,
      onTap,
      height: MediaQuery.sizeOf(context).height < 840 ? 48 : 52,
      horizontalPadding: _filterInset,
      trailing: clear == null
          ? const Icon(Icons.expand_more, size: 18, color: muted)
          : IconButton(
              tooltip: 'Сбросить упражнение',
              onPressed: clear,
              icon: const Icon(Icons.close, size: 18, color: muted),
            ),
    ),
  );
  Widget _noData() {
    final filtered = program != null || exercise != null || period != 0;
    return contentPanel(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        children: [
          label(
            'Пока нет результатов',
            size: 17,
            bold: true,
            color: Colors.white,
            align: TextAlign.center,
          ),
          gap(8),
          label(
            filtered
                ? 'По выбранным условиям нет завершённых тренировок.'
                : 'Завершите тренировку, чтобы увидеть графики и сводку. Разминка и черновики в расчёт не входят.',
            align: TextAlign.center,
          ),
          if (exercise != null)
            TextButton(
              onPressed: () => setState(() => exercise = null),
              child: const Text('Снять фильтр упражнения'),
            ),
          if (filtered) ...[
            gap(8),
            TextButton(
              onPressed: () => setState(() {
                program = null;
                exercise = null;
                period = 0;
              }),
              child: const Text('Сбросить фильтры'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => live(() {
    final end = period == -1 ? to! : today();
    final begin = period == -1
        ? from!
        : period == 0
        ? 0
        : end - period + 1;
    // Recorded sessions keep the exact plan they used, even after edits.
    final programIds = diary.programIds;
    String? programOf(Session w) => programIds[w.source] ?? w.source;
    final scope = diary.history.where(
      (w) =>
          w.day >= begin &&
          w.day <= end &&
          (program == null || program == programOf(w)),
    );
    final list = scope
        .where(
          (w) =>
              exercise == null ||
              w.moves.any((m) => m.ex.id == exercise!.id && m.work.isNotEmpty),
        )
        .toList();
    final byDay = <Day, List<Session>>{};
    for (final w in list) {
      (byDay[w.day] ??= []).add(w);
    }
    final points = byDay.map(
      (d, w) => MapEntry(d, Totals(w, filter: exercise?.id)),
    );
    final t = Totals(list, filter: exercise?.id);
    final lb = diary.lb;
    final factor = lb ? pound : 1000;
    final unit = diary.unit;
    Widget graph(String name, Color color, double? Function(Totals) metric) {
      final rows = <Point>[];
      points.forEach((day, v) {
        final value = metric(v);
        if (value != null) rows.add((day: day, value: value));
      });
      rows.sort((a, b) => a.day.compareTo(b.day));
      return Trend(
        name,
        rows,
        color,
        mini:
            name.startsWith("Время тренировок") ||
            name.startsWith("Длительность") ||
            name.startsWith("Плотность"),
      );
    }

    var done = 0, miss = 0;
    if (diary.schedule.isNotEmpty) {
      final linked = {
        for (final w in diary.history)
          if (diary.passed(w)) w.day,
      };
      for (
        int day = max(begin, diary.schedule.keys.reduce(min));
        day <= end;
        day++
      ) {
        final slot = diary.slot(day);
        if (slot == null ||
            diary.stopped(day) ||
            program != null && slot.plan.programId != program) {
          continue;
        }
        if (linked.contains(day)) {
          done++;
        } else if (day < today()) {
          miss++;
        }
      }
    }
    final used = diary.history.map(programOf).toSet();
    final sources = [
      ...diary.latestPlans.where(
        (p) => !diary.deletedPlans.contains(p.id) || used.contains(p.programId),
      ),
      ...templates.where((p) => used.contains(p.id)),
    ];
    final selected = sources.where((p) => p.programId == program).firstOrNull;
    final divider = Divider(
      height: 1,
      indent: _filterInset,
      endIndent: _filterInset,
      color: line,
    );
    final stackFilters =
        MediaQuery.textScalerOf(context).scale(16) * 22.5 >
            MediaQuery.sizeOf(context).width ||
        period == -1 ||
        (selected?.name.length ?? 0) > 18;
    final periodFilter = _filter(
      'Период',
      period == -1 ? '${stamp(begin)} — ${stamp(end)}' : periods[period]!,
      periodPicker,
    );
    final programFilter = _filter(
      'Программа',
      selected?.name ?? 'Все программы',
      () => sheet<void>(
        context,
        'Программа',
        (c, _) => [
          item('Все программы', () {
            setState(() => program = null);
            close(c);
          }),
          for (final p in sources)
            item(
              diary.deletedPlans.contains(p.id)
                  ? '${p.name} · удалена'
                  : diary.plans.contains(p)
                  ? '${p.name} · №${diary.visiblePlans.indexOf(p) + 1}'
                  : p.name,
              () {
                setState(() => program = p.programId);
                close(c);
              },
            ),
        ],
      ),
    );
    final content = <Widget>[
      box(
        Column(
          children: [
            if (stackFilters) ...[
              periodFilter,
              divider,
              programFilter,
            ] else
              IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      flex: MediaQuery.sizeOf(context).width < 380 ? 49 : 44,
                      child: periodFilter,
                    ),
                    const VerticalDivider(indent: 12, endIndent: 12),
                    Expanded(flex: 56, child: programFilter),
                  ],
                ),
              ),
            divider,
            _filter(
              'Упражнение',
              exercise?.name ?? 'Все упражнения',
              () => chooseFromHistory(scope),
              clear: exercise == null
                  ? null
                  : () => setState(() => exercise = null),
            ),
          ],
        ),
        padding: 0,
        radius: 17,
      ),
      gap(14),
      if (t.workouts == 0)
        _noData()
      else ...[
        if (exercise?.kind.timed ?? false)
          graph(
            exercise!.id == 'plank' || exercise!.id == 'side'
                ? 'Время удержания · с'
                : 'Время в подходах · с',
            green,
            (v) => v.workSeconds.toDouble(),
          )
        else
          graph(
            'Тоннаж · $unit',
            green,
            (v) => v.weighted == 0 ? null : v.volume / factor,
          ),
        gap(14),
        groupRows([
          graph(
            exercise == null ? 'Длительность · мин' : 'Время тренировок · мин',
            AppColors.silver,
            (v) => v.elapsed.toDouble(),
          ),
          graph(
            'Плотность нагрузки · $unit/мин',
            AppColors.orange,
            (v) => v.density == null ? null : v.density! * 1000 / factor,
          ),
        ]),
        gap(32),
        if (exercise?.kind == Format.weight) ...[
          graph(
            'Расчётный 1ПМ · $unit',
            green,
            (v) => v.strength == null ? null : v.strength! / factor,
          ),
          gap(14),
          graph(
            'Максимальный вес · $unit',
            orange,
            (v) => v.heaviest == null ? null : v.heaviest! / factor,
          ),
        ] else if (exercise != null && !exercise!.kind.timed)
          graph('Повторения', green, (v) => v.reps.toDouble())
        else if (exercise == null)
          label(
            'Выберите упражнение, чтобы увидеть его динамику и расчётный 1ПМ.',
          ),
      ],
      if (t.workouts > 0 || (exercise == null && done + miss > 0)) ...[
        gap(exercise == null ? Space.field : 14),
        box(
          Column(
            children: [
              stat('Тренировок', '${t.workouts}'),
              stat('Упражнений', '${t.moves}'),
              stat('Разновидностей', '${t.unique.length}'),
              stat('Подходов', '${t.sets}'),
              if (exercise?.kind.timed ?? false)
                stat('Время в подходах', elapsedText(t.workSeconds))
              else
                stat('Повторений', '${t.reps}'),
              stat(
                exercise == null ? 'Общее время' : 'Время тренировок',
                clock(t.elapsed),
              ),
              stat(
                'Среднее время',
                t.workouts > 0 ? clock(t.elapsed ~/ t.workouts) : '—',
              ),
              stat(
                'Общий тоннаж',
                t.weighted > 0 ? diary.weight(t.volume) : '—',
              ),
              stat(
                'Средний тоннаж',
                t.weighted > 0
                    ? diary.weight((t.volume / t.weighted).round())
                    : '—',
              ),
              if (exercise == null)
                stat(
                  'Выполнение плана',
                  done + miss == 0 ? '—' : '$done из ${done + miss}',
                ),
            ],
          ),
        ),
      ],
      if (list.isNotEmpty) ...[
        section('Занятия'),
        for (final s in list.reversed.take(widget.standalone ? list.length : 5))
          sessionTile(context, s, filter: exercise),
        if (!widget.standalone && list.length > 5)
          item(
            'Все занятия · ${list.length}',
            () => push(
              context,
              page('Занятия', [
                for (final s in list.reversed)
                  sessionTile(context, s, filter: exercise),
              ]),
            ),
          ),
      ],
    ];
    return widget.standalone
        ? page('Динамика', content)
        : tab(
            'Статистика',
            content,
            controller: widget.controller,
            key: const ValueKey('statistics-scroll-view'),
          );
  });
}
