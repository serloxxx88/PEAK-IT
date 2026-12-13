import 'dart:math' as math;
import 'package:flutter_svg/flutter_svg.dart';
import '../ui.dart';
import 'workout.dart';
import 'plans.dart';
import 'athlete.dart';
import '../widgets/home_rating.dart';
import 'statistics_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onStats});
  final VoidCallback? onStats;
  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  DateTime month = date(today());
  void shift(int n) =>
      setState(() => month = DateTime.utc(month.year, month.month + n));
  Future<void> transfer(BuildContext c, int day) async {
    final to = await pickDay(c, day + 1, min: day + 1, max: day + 365);
    if (to == null) return;
    if (diary.slot(to) != null ||
        diary.stopped(to) ||
        diary.transfers.containsKey(to)) {
      hint('Выберите свободный день');
      return;
    }
    final ok = await store.change((j) => j.transfers[day] = to);
    if (ok && c.mounted) {
      close(c);
      hint('Занятие перенесено на ${stamp(to)}');
    }
  }

  void daySheet(int d) {
    final slot = diary.slot(d),
        pause = diary.stopped(d),
        linked = diary.linked(d);
    final history = diary.history.where((w) => w.day == d).toList();
    final passed = linked != null && diary.passed(linked);
    final moved = diary.transfers[d];
    sheet<void>(
      context,
      stamp(d),
      (c, _) => [
        if (pause) label('Пауза · без очков и штрафов', color: orange),
        if (moved != null) label('Перенесено на ${stamp(moved)}'),
        if (slot != null) ...[
          title(slot.plan.name),
          if (slot.source != d) label('Перенесено с ${stamp(slot.source)}'),
          if (!pause)
            label(
              passed
                  ? 'Зачтено'
                  : d < today()
                  ? 'Пропущено'
                  : 'Для зачёта · ${workingSets(slot.requiredSets)}',
              color: passed ? green : orange,
            ),
          for (final m in slot.moves)
            stat(
              m.ex.name,
              '${m.target} × ${m.goal}${m.ex.kind.timed ? " с" : ""}',
            ),
          if (d > today() && slot.source == d && !pause)
            item(
              'Перенести занятие',
              () => transfer(c, d),
              icon: Icons.event_repeat,
            ),
        ] else if (moved == null && !pause)
          label(
            diary.active(d) == null ? 'Плана на этот день нет' : 'День отдыха',
          ),
        for (final w in history)
          item(
            workoutName(w),
            () {
              close(c);
              push(context, Summary(w.id));
            },
            sub: '${workingSets(w.work.length)} · ${clock(w.seconds(0))}',
          ),
        gap(),
        if (d <= today()) ...[
          if (diary.draft == null && slot != null && linked == null) ...[
            action('Записать по плану', () {
              close(c);
              start(context, d, planned: true);
            }),
            gap(),
          ],
          action(
            diary.draft == null
                ? 'Свободная тренировка'
                : 'Продолжить тренировку',
            () {
              close(c);
              start(context, d);
            },
            primary: false,
          ),
        ],
      ],
    );
  }

  Widget calendar(double scale) {
    final first = DateTime.utc(month.year, month.month);
    final base = civil(first) - first.weekday + 1;
    final completed = diary.history.map((s) => s.day).toSet();
    final passed = diary.history.where(diary.passed).map((w) => w.day).toSet();
    final currentDay = today();
    Widget cell(int index) {
      final d = base + index;
      final current = d == currentDay;
      final dim = date(d).month != month.month;
      final has = completed.contains(d);
      final slot = diary.slot(d) != null;
      final paused = diary.stopped(d);
      final missed = slot && d < currentDay && !passed.contains(d);
      final moved = diary.transfers.containsKey(d);
      final status = paused
          ? 'Пауза'
          : missed
          ? 'План пропущен'
          : has
          ? 'Тренировка завершена'
          : slot
          ? 'Запланировано'
          : moved
          ? 'Перенесено'
          : '';
      final marker = paused
          ? Icons.pause
          : missed
          ? Icons.keyboard_arrow_down
          : has
          ? Icons.keyboard_arrow_up
          : slot
          ? Icons.fitness_center
          : moved
          ? Icons.redo
          : null;
      return Expanded(
        child: Semantics(
          button: true,
          selected: current,
          label: '${stamp(d)} $status',
          excludeSemantics: true,
          child: Material(
            color: dim ? AppColors.navigationIcon : AppColors.panel,
            child: InkWell(
              onTap: () => daySheet(d),
              child: Container(
                height: math.max(44, 51 * scale),
                decoration: BoxDecoration(
                  border: Border(
                    right: index % 7 == 6
                        ? BorderSide.none
                        : const BorderSide(color: muted),
                    bottom: index >= 35
                        ? BorderSide.none
                        : const BorderSide(color: muted),
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${date(d).day}',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20 * scale,
                            fontWeight: current
                                ? FontWeight.w500
                                : FontWeight.w300,
                          ),
                        ),
                      ),
                    ),
                    if (marker != null)
                      Positioned(
                        bottom: 2,
                        child: Icon(
                          marker,
                          size: 13 * scale,
                          color: paused
                              ? Colors.white
                              : missed
                              ? red
                              : has
                              ? green
                              : orange,
                        ),
                      )
                    else if (current)
                      Positioned(
                        bottom: 5,
                        child: Container(width: 11, height: 2, color: orange),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget arrow(bool next) => IconButton(
      tooltip: next ? 'Следующий месяц' : 'Предыдущий месяц',
      onPressed: !next && month.year == 1970 && month.month == 1
          ? null
          : () => shift(next ? 1 : -1),
      padding: EdgeInsets.zero,
      icon: Transform.flip(
        flipX: !next,
        child: SvgPicture.asset(
          'design/assets/home/arrow.svg',
          height: 33.5 * scale,
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 22.5 * scale),
      child: Column(
        children: [
          SizedBox(
            height: 40 * scale,
            child: Row(
              children: [
                for (final name in week)
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Opacity(
                          opacity: .49,
                          child: gradientText(
                            name.toLowerCase(),
                            size: 19 * scale,
                            weight: FontWeight.w700,
                            gradient: AppColors.weekday,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Column(
              children: [
                for (int row = 0; row < 6; row++)
                  Row(
                    children: [
                      for (int col = 0; col < 7; col++) cell(row * 7 + col),
                    ],
                  ),
              ],
            ),
          ),
          SizedBox(
            height: math.max(50, 63 * scale),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 10 * scale),
              child: Row(
                children: [
                  arrow(false),
                  Expanded(
                    child: TextButton(
                      onPressed: () => setState(() => month = date(today())),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: gradientText(
                          '${months[month.month - 1].toUpperCase()} ${month.year} г',
                          size: 20 * scale,
                          gradient: AppColors.heading,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  arrow(true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget masthead(double scale) {
    final topGap = math.max(
      6.0,
      30 * scale -
          View.of(context).padding.top / View.of(context).devicePixelRatio,
    );
    return ColoredBox(
      color: AppColors.navigationBackground,
      child: Column(
        children: [
          SizedBox(
            height: 108 * scale + topGap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 10 * scale),
              child: Column(
                children: [
                  gap(topGap),
                  logo(width: 221 * scale),
                  gap(23 * scale),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: gradientText(
                      'Больше не значит лучше. Нужно ровно столько, сколько требуется',
                      size: 12 * scale,
                      height: 1.16,
                      weight: FontWeight.w500,
                    ),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: gradientText(
                        'Майк Ментцер',
                        size: 12 * scale,
                        height: 1.16,
                        weight: FontWeight.w300,
                      ),
                    ),
                  ),
                  gap(22 * scale),
                ],
              ),
            ),
          ),
          Container(
            height: 56 * scale,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: gradientText(
                'Главная',
                weight: FontWeight.w500,
                size: 20 * scale,
                gradient: AppColors.heading,
              ),
            ),
          ),
          const SizedBox(height: 2),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => live(
    () => LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, 520.0);
        final scale = width / 402;
        final draft = diary.draft;
        return Material(
          color: Colors.black,
          child: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: width,
                child: Column(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: math.max(
                          0,
                          constraints.maxHeight - 30 * scale,
                        ),
                      ),
                      child: Column(
                        children: [
                          masthead(scale),
                          gap(14 * scale),
                          HomeRating(
                            score: store.score,
                            onOpen: () => push(context, const RatingPage()),
                            onStats:
                                widget.onStats ??
                                () => push(
                                  context,
                                  const StatisticsScreen(standalone: true),
                                ),
                          ),
                          calendar(scale),
                          if (store.clockError)
                            label(
                              'Проверьте время устройства. Сроки рейтинга временно зафиксированы.',
                              color: red,
                            ),
                          if (draft != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                              ),
                              child: action(
                                'Продолжить тренировку',
                                () => start(context, today()),
                                icon: Icons.play_arrow,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      height: 30 * scale,
                      color: AppColors.navigationBackground,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 20,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: diaryActions(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  List<Widget> diaryActions() {
    final day = today(), draft = diary.draft;
    final planned =
        diary.slot(day) != null &&
        diary.linked(day) == null &&
        !diary.stopped(day);
    final monday = day - date(day).weekday + 1;
    final summary = Totals(
      diary.history.where((w) => w.day >= monday && w.day <= day),
    );
    return [
      if (draft == null)
        action(
          planned ? 'Начать по плану' : 'Начать тренировку',
          () => start(context, day, planned: planned),
          icon: Icons.add,
        ),
      if (draft != null)
        label(
          '${stamp(draft.day)} · ${workingSets(draft.work.length)}',
          align: TextAlign.center,
        )
      else if (planned)
        TextButton(
          onPressed: () => start(context, day),
          child: const Text('Свободная тренировка'),
        )
      else if (diary.active(day) == null)
        TextButton(
          onPressed: () => push(context, const Programs()),
          child: const Text('Выбрать программу'),
        )
      else if (diary.stopped(day))
        label('План на паузе', align: TextAlign.center),
      gap(18),
      box(
        Column(
          children: [
            stat('За неделю', '${summary.workouts} трен.'),
            stat('Рабочие подходы', '${summary.sets}'),
            stat('Время', clock(summary.elapsed)),
          ],
        ),
      ),
      item(
        'История тренировок',
        () => push(context, const History()),
        icon: Icons.history,
      ),
      if (diary.history.isEmpty && draft == null) ...[
        gap(),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title('Первая тренировка'),
              gap(6),
              label(
                'Начните с чистого листа или выберите программу. Запишите рабочие подходы и завершите занятие — здесь появится ваша неделя. Профиль и рейтинг можно настроить позже.',
              ),
            ],
          ),
        ),
      ],
    ];
  }
}
