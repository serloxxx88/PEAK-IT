import 'dart:math';
import 'package:flutter/foundation.dart' show listEquals;
import '../ui.dart';
import 'workout.dart';
import 'plans.dart';

typedef Point = ({int day, double value});

class Trend extends StatelessWidget {
  final List<Point> values;
  final String name;
  final Color color;
  const Trend(
    this.name,
    this.values,
    this.color, {
    super.key,
    this.mini = false,
    this.measurement = false,
  });
  final bool mini, measurement;

  @override
  Widget build(BuildContext context) {
    final compact = !measurement && MediaQuery.sizeOf(context).height < 840;
    var maxValue = values.firstOrNull?.value ?? 0.0;
    var minValue = maxValue;
    for (final p in values) {
      maxValue = max(maxValue, p.value);
      minValue = min(minValue, p.value);
    }
    final latest = values.lastOrNull;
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
    String show(double v) =>
        '${numText(v).split(',').first.length > 3 ? numText(v).replaceFirstMapped(RegExp(r'^\d+'), (m) => grouped(int.parse(m[0]!))) : numText(v)} $unit'
            .trim();
    final before = values.length < 2
        ? null
        : measurement
        ? values.first
        : values[values.length - 2];
    final delta = before == null ? null : latest!.value - before.value;
    void table() => push(
      context,
      page(name, [
        for (final p in values.reversed)
          stat(stamp(p.day), show(p.value), color: color),
      ]),
    );
    if (mini) {
      return InkWell(
        onTap: () =>
            push(context, page(parts.first, [Trend(name, values, color)])),
        child: Container(
          constraints: BoxConstraints(minHeight: compact ? 76 : 92),
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: compact ? 6 : 10,
          ),
          child: Row(
            children: [
              Expanded(
                child: metricCell(
                  parts.first,
                  latest == null ? 'Нет данных' : show(latest.value),
                ),
              ),
              gap(6),
              if (values.isNotEmpty &&
                  MediaQuery.textScalerOf(context).scale(14) < 21)
                SizedBox(
                  width: MediaQuery.sizeOf(context).width < 360 ? 72 : 120,
                  height: 56,
                  child: CustomPaint(
                    painter: _Curve(
                      values,
                      measurement ? green : color,
                      minValue,
                      maxValue,
                    ),
                  ),
                ),
              gap(8),
              const Icon(Icons.chevron_right_rounded, size: 20, color: muted),
            ],
          ),
        ),
      );
    }
    final ticks = [
      if (maxValue != minValue) ...[
        numText(maxValue),
        if (showTicks) numText(maxValue - 2 * step),
        numText(minValue),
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
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: Space.inset,
                children: [
                  metric(
                    measurement && latest != null
                        ? show(latest.value)
                        : parts.first,
                    size: measurement ? 29 : 19,
                  ),
                  if (latest != null)
                    TextButton.icon(
                      onPressed: table,
                      icon: const Icon(Icons.table_chart_outlined, size: 17),
                      label: const Text(
                        'Таблица',
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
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
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _Curve(
                              values,
                              measurement ? green : color,
                              minValue,
                              maxValue,
                            ),
                            size: Size.infinite,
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
                        Flexible(child: label(axisDate(latest.day), size: 12)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      padding: 0,
      radius: measurement ? 15 : 20,
      colors: AppColors.calendarGradient,
    );
  }
}

class _Curve extends CustomPainter {
  static const edge = 2.0;
  final List<Point> points;
  final Color color;
  final double low, high;
  _Curve(this.points, this.color, this.low, this.high);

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
    for (final dot in dots) {
      final radius = dot == dots.last ? 4.0 : 2.2;
      canvas.drawCircle(dot, radius + .7, outline);
      canvas.drawCircle(dot, radius, point);
    }
  }

  @override
  bool shouldRepaint(_Curve old) =>
      color != old.color ||
      low != old.low ||
      high != old.high ||
      !listEquals(points, old.points);
}

class StatisticsScreen extends StatefulWidget {
  final Exercise? exercise;
  final bool standalone;
  const StatisticsScreen({super.key, this.exercise, this.standalone = false});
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
    7: 'Неделя',
    30: 'Месяц',
    90: '3 месяца',
    365: 'Год',
    -1: 'Свой период',
  };
  Future<void> periodPicker() async {
    await sheet<void>(
      context,
      'Период',
      (c, _) => [
        for (final p in periods.entries)
          item(p.value, () async {
            if (p.key == -1) {
              final range = await showDateRangePicker(
                context: c,
                firstDate: DateTime(1970),
                lastDate: DateTime.now(),
              );
              if (range == null || !mounted) return;
              from = civil(range.start);
              to = civil(range.end);
            }
            setState(() => period = p.key);
            if (c.mounted) close(c);
          }),
      ],
    );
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
    final list = diary.history
        .where(
          (w) =>
              w.day >= begin &&
              w.day <= end &&
              (program == null || program == w.source) &&
              (exercise == null ||
                  w.moves.any(
                    (m) => m.ex.id == exercise!.id && m.work.isNotEmpty,
                  )),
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
        mini: name.startsWith("Длительность") || name.startsWith("Плотность"),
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
            program != null && slot.plan.id != program) {
          continue;
        }
        if (linked.contains(day)) {
          done++;
        } else if (day < today()) {
          miss++;
        }
      }
    }
    final sources = [
      ...diary.plans.where(
        (p) =>
            !diary.deletedPlans.contains(p.id) ||
            diary.history.any((w) => w.source == p.id),
      ),
      ...templates.where((p) => diary.history.any((w) => w.source == p.id)),
    ];
    final selected = sources.where((p) => p.id == program).firstOrNull;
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
                setState(() => program = p.id);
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
              () async {
                final e = await chooseExercise(context);
                if (e != null && mounted) setState(() => exercise = e);
              },
              clear: exercise == null
                  ? null
                  : () => setState(() => exercise = null),
            ),
          ],
        ),
        padding: 0,
        colors: AppColors.calendarGradient,
        radius: 20,
      ),
      gap(14),
      if (t.workouts == 0)
        _noData()
      else ...[
        graph(
          'Тоннаж · $unit',
          green,
          (v) => v.weighted == 0 ? null : v.volume / factor,
        ),
        gap(14),
        groupRows(
          [
            graph(
              'Длительность · мин',
              AppColors.silver,
              (v) => v.elapsed / 60,
            ),
            graph(
              'Плотность нагрузки · $unit/мин',
              AppColors.orange,
              (v) => v.density == null ? null : v.density! * 1000 / factor,
            ),
          ],
          radius: 20,
          colors: AppColors.calendarGradient,
        ),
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
        ] else if (exercise != null)
          Trend(exercise!.kind.timed ? 'Время · с' : 'Повторения', [
            for (final e in byDay.entries)
              (
                day: e.key,
                value: e.value
                    .expand((w) => w.moves)
                    .where((m) => m.ex.id == exercise!.id)
                    .expand((m) => m.work)
                    .fold<double>(0, (n, a) => n + a.seconds + a.reps),
              ),
          ], green)
        else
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
              stat('Повторений', '${t.reps}'),
              stat('Общее время', clock(t.elapsed)),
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
        for (final s in list.reversed) sessionTile(context, s),
      ],
    ];
    return widget.standalone
        ? page('Динамика', content)
        : tab(
            'Статистика',
            content,
            key: const ValueKey('statistics-scroll-view'),
          );
  });
}
