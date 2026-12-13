import 'dart:math';
import '../ui.dart';
import 'workout.dart';
import 'plans.dart';

typedef Point = ({int day, double value});

class Trend extends StatelessWidget {
  final List<Point> values;
  final String name;
  final Color color;
  const Trend(this.name, this.values, this.color, {super.key});
  @override
  Widget build(BuildContext context) {
    final maxValue = values.fold<double>(0, (n, p) => max(n, p.value));
    final minValue = values.fold<double>(maxValue, (n, p) => min(n, p.value));
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: gradientText(name, weight: FontWeight.w600)),
                if (values.isNotEmpty)
                  label(numText(values.last.value), color: color, bold: true),
              ],
            ),
            gap(),
            if (values.isEmpty)
              label('Нет данных за период')
            else ...[
              SizedBox(
                height: 125,
                child: Row(
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        gradientText(numText(maxValue), size: 11),
                        if (maxValue != minValue)
                          gradientText(numText(minValue), size: 11),
                      ],
                    ),
                    gap(),
                    Expanded(
                      child: CustomPaint(
                        painter: _Curve(values, color, minValue, maxValue),
                        size: Size.infinite,
                      ),
                    ),
                  ],
                ),
              ),
              gap(6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  gradientText(stamp(values.first.day), size: 11),
                  if (values.length > 1)
                    gradientText(stamp(values.last.day), size: 11),
                ],
              ),
            ],
          ],
        ),
        color: Colors.black,
        tap: values.isEmpty
            ? null
            : () => push(
                context,
                page(name, [
                  for (final p in values.reversed)
                    stat(stamp(p.day), numText(p.value), color: color),
                ]),
              ),
      ),
    );
  }
}

class _Curve extends CustomPainter {
  final List<Point> points;
  final Color color;
  final double low, high;
  _Curve(this.points, this.color, this.low, this.high);
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = line;
    for (int i = 0; i < 5; i++) {
      final y = 5 + (size.height - 10) * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final path = Path();
    final span = points.last.day - points.first.day;
    final dots = <Offset>[];
    for (final (i, p) in points.indexed) {
      final x = span == 0
          ? size.width / 2
          : 5 + (size.width - 10) * (p.day - points.first.day) / span;
      final y = low == high
          ? size.height / 2
          : 5 + (size.height - 10) * (high - p.value) / (high - low);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      dots.add(Offset(x, y));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    if (points.length < 32) {
      for (final p in dots) {
        canvas.drawCircle(p, 3, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_Curve old) => points != old.points || color != old.color;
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
              (program == null || program == w.plan) &&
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
      return Trend(name, rows, color);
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
    final selected = diary.plans.where((p) => p.id == program).firstOrNull;
    final content = <Widget>[
      box(
        Column(
          children: [
            item(
              period == -1
                  ? '${stamp(begin)} — ${stamp(end)}'
                  : periods[period]!,
              periodPicker,
              sub: 'Период',
              filter: true,
              icon: Icons.calendar_month_outlined,
            ),
            const Divider(),
            item(
              selected?.name ?? 'Все программы',
              () => sheet<void>(
                context,
                'Программа',
                (c, _) => [
                  item('Все программы', () {
                    setState(() => program = null);
                    close(c);
                  }),
                  for (final (i, p) in diary.plans.indexed)
                    item('${p.name} · №${i + 1}', () {
                      setState(() => program = p.id);
                      close(c);
                    }),
                ],
              ),
              filter: true,
              icon: Icons.list_alt,
            ),
            const Divider(),
            item(
              exercise?.name ?? 'Все упражнения',
              () async {
                final e = await chooseExercise(context);
                if (e != null && mounted) setState(() => exercise = e);
              },
              filter: true,
              icon: Icons.fitness_center,
              tail: exercise == null
                  ? null
                  : IconButton(
                      onPressed: () => setState(() => exercise = null),
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ],
        ),
        color: Colors.black,
        outlined: true,
        padding: 6,
      ),
      gap(18),
      if (t.workouts == 0) ...[
        section('Пока нет результатов'),
        label(
          'Завершите тренировку или измените фильтры. Разминка и черновики в сводку не входят.',
        ),
        gap(18),
      ],
      graph(
        'Тоннаж · $unit',
        green,
        (v) => v.weighted == 0 ? null : v.volume / factor,
      ),
      graph(
        'Длительность занятий · мин',
        AppColors.silver,
        (v) => v.elapsed / 60,
      ),
      graph(
        'Плотность нагрузки · $unit/мин',
        AppColors.orange,
        (v) => v.density == null ? null : v.density! * 1000 / factor,
      ),
      if (exercise?.kind == Format.weight) ...[
        graph(
          'Расчётный 1ПМ · $unit',
          green,
          (v) => v.strength == null ? null : v.strength! / factor,
        ),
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
      section('Сводка'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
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
            stat('Общий тоннаж', t.weighted > 0 ? diary.weight(t.volume) : '—'),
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
