import 'dart:math' as math;
import 'package:flutter/gestures.dart'
    show Drag, DragStartBehavior, HorizontalDragGestureRecognizer;
import 'package:flutter_svg/flutter_svg.dart';
import '../ui.dart';
import 'workout.dart';
import 'plans.dart';
import 'athlete.dart';
import '../widgets/home_rating.dart';
import 'statistics_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.onStats,
    this.hasDock = false,
    this.ratingKey,
    this.calendarSwipes,
  });
  final CalendarSwipeTarget? calendarSwipes;
  final GlobalKey? ratingKey;
  final bool hasDock;
  final VoidCallback? onStats;

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 850 &&
      MediaQuery.textScalerOf(context).scale(14) <= 14;

  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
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
    final booking = diary.bookings[d];
    sheet<void>(
      context,
      stamp(d),
      (c, _) => [
        if (pause) ...[
          label('Пауза · без очков и штрафов', color: orange),
          gap(Space.inset),
        ],
        if (moved != null) ...[
          label('Перенесено на ${stamp(moved)}'),
          gap(Space.inset),
        ],
        if (slot != null) ...[
          title(slot.plan.name),
          gap(Space.inset),
          if (slot.plan.dayInfo[slot.dayKey] case final info?) ...[
            label(info.name, color: markerColor(info.marker), bold: true),
            if (info.description.isNotEmpty) ...[
              gap(Space.inset),
              label(info.description),
            ],
            if (info.comment.isNotEmpty) ...[
              gap(Space.inset),
              label(info.comment),
            ],
          ] else
            label(slot.plan.dayName(slot.dayKey), bold: true),
          if (slot.source != d) ...[
            gap(Space.inset),
            label('Перенесено с ${stamp(slot.source)}'),
          ],
          if (!pause) ...[
            gap(Space.inset),
            label(
              passed
                  ? 'Зачтено'
                  : d < today()
                  ? 'Пропущено'
                  : 'Для зачёта · ${workingSets(slot.requiredSets)}',
              color: passed ? green : orange,
            ),
          ],
          for (final m in slot.moves) stat(m.ex.name, m.prescription),
          if (d > today() && slot.source == d && !pause)
            item(
              'Перенести занятие',
              () => transfer(c, d),
              icon: Icons.event_repeat,
            ),
        ] else if (moved == null && !pause && booking == null)
          label(
            diary.active(d) == null ? 'Плана на этот день нет' : 'День отдыха',
          ),
        if (booking != null) ...[
          if (slot != null || pause || moved != null) gap(Space.page),
          title('Разовая тренировка'),
          gap(Space.small),
          title(seedName(booking)),
          if (booking.time.isNotEmpty) ...[
            gap(Space.inset),
            label(booking.time),
          ],
          if (booking.goal.isNotEmpty) ...[
            gap(Space.inset),
            label(booking.goal),
          ],
          if (diary.draft?.booking != d) ...[
            if (d <= today() && diary.draft == null)
              item(
                'Открыть тренировку',
                () {
                  close(c);
                  start(context, d, initial: booking);
                },
                icon: Icons.play_arrow_rounded,
                color: orange,
              ),
            if (d >= today())
              item('Изменить план на день', () {
                close(c);
                start(context, d, initial: booking, schedule: true);
              }, icon: Icons.edit_calendar_outlined),
            item(
              'Убрать из календаря',
              () async {
                if (await confirm(
                      c,
                      'Удалить только эту разовую тренировку?',
                      yes: 'Удалить',
                    ) &&
                    await store.change((j) => j.bookings.remove(d)) &&
                    c.mounted) {
                  close(c);
                }
              },
              color: red,
              icon: Icons.delete_outline,
            ),
          ],
        ] else if (d >= today())
          item('Запланировать тренировку', () {
            close(c);
            start(context, d, planned: slot != null, schedule: true);
          }, icon: Icons.event_available_outlined),
        for (final w in history)
          item(
            workoutName(w),
            () {
              close(c);
              push(context, Summary(w.id));
            },
            horizontalPadding: 0,
            sub: '${workingSets(w.work.length)} · ${clock(w.seconds(0))}',
          ),
        if (d <= today()) ...[
          gap(),
          if (diary.draft == null &&
              slot != null &&
              linked == null &&
              !pause) ...[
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

  @override
  Widget build(BuildContext context) => live(
    () => LayoutBuilder(
      builder: (c, constraints) {
        final width = math.min(constraints.maxWidth, 520.0);
        final margin = width <= 340 ? 10.0 : 16.0;
        final reserve = widget.hasDock ? MediaQuery.paddingOf(c).bottom : 0.0;
        final scale = MediaQuery.textScalerOf(c);
        final compact = HomeScreen.isCompact(c);
        final rowHeight = math.max(48.0, scale.scale(18) * 1.25 + 21);
        final background = diary.background == AppBackground.mountain
            ? Colors.transparent
            : AppColors.background;
        return Material(
          color: background,
          child: SingleChildScrollView(
            key: const PageStorageKey('home-scroll-view'),
            padding: EdgeInsets.only(bottom: reserve + 20),
            child: Center(
              child: SizedBox(
                width: width,
                child: Column(
                  children: [
                    tabTitle('Главная', width, compact: compact),
                    RepaintBoundary(
                      child: HomeRating(
                        key: widget.ratingKey,
                        score: store.score,
                        sport: store.sport,
                        onOpen: () => push(context, const RatingPage()),
                        onStats:
                            widget.onStats ??
                            () => push(
                              context,
                              const StatisticsScreen(standalone: true),
                            ),
                      ),
                    ),
                    gap(12),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: margin),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Calendar(
                            key: widget.calendarSwipes?._key,
                            rowHeight: rowHeight,
                            onDay: daySheet,
                          ),
                          if (store.clockError) ...[
                            gap(),
                            label(
                              'Проверьте время устройства. Сроки рейтинга временно зафиксированы.',
                              color: red,
                            ),
                          ],
                          if (!widget.hasDock && diary.draft != null)
                            WorkoutButton(
                              label: 'Продолжить тренировку',
                              onPressed: () => start(context, today()),
                            ),
                          ...diaryActions(compact),
                        ],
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
  List<Widget> diaryActions(bool compact) {
    final day = today(), draft = diary.draft;
    final planned =
        diary.slot(day) != null &&
        diary.linked(day) == null &&
        !diary.stopped(day);
    final monday = day - date(day).weekday + 1;
    final summary = Totals(
      diary.history.where((w) => w.day >= monday && w.day <= day),
    );
    final duration = durationText(summary.elapsed).replaceAll(' ', '\u00a0');
    return [
      if (!widget.hasDock && draft == null)
        WorkoutButton(
          label: planned ? 'Начать по плану' : 'Начать тренировку',
          onPressed: () => start(
            context,
            day,
            planned: planned,
            initial: diary.bookings[day],
          ),
        ),
      if (!widget.hasDock) gap(14),
      InkWell(
        onTap: () => push(context, const History()),
        child: Container(
          constraints: BoxConstraints(minHeight: compact ? Space.touch : 80),
          padding: EdgeInsets.symmetric(
            horizontal: 4,
            vertical: compact ? 2 : 10,
          ),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    label(
                      'За неделю',
                      bold: true,
                      color: AppColors.text,
                      size: 16,
                    ),
                    label(
                      summary.workouts == 0
                          ? 'Нет занятий'
                          : '${sessionsText(summary.workouts)}  ·  $duration',
                      align: TextAlign.end,
                      size: 16,
                    ),
                  ],
                ),
              ),
              gap(6),
              const Icon(Icons.chevron_right_rounded, size: 18, color: muted),
            ],
          ),
        ),
      ),
      gap(28),
      label(workingSets(summary.sets), align: TextAlign.center),
      gap(),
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
      item(
        'История тренировок',
        () => push(context, const History()),
        icon: Icons.history,
      ),
    ];
  }
}

/// The tab view ignores its descendants while settling. Give the visible
/// calendar's drag recognizer a chance to compete for that next touch.
class CalendarSwipeTarget {
  final _key = GlobalKey<_CalendarState>();

  void handlePointerDown(PointerDownEvent event) {
    final calendar = _key.currentState;
    if (calendar == null || !calendar._months.hasClients) return;
    // Use the month viewport itself, excluding both rows of controls even
    // when the tab is still translated or the home page has scrolled.
    final viewport = calendar._months.position.context.storageContext;
    final box = viewport.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    if (!(Offset.zero & box.size).contains(box.globalToLocal(event.position))) {
      return;
    }
    calendar._swipe.addPointer(event);
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({super.key, required this.rowHeight, required this.onDay});
  static const radius = 20.0;
  final double rowHeight;
  final ValueChanged<int> onDay;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar>
    with AutomaticKeepAliveClientMixin {
  // Retain the selected month while the neighbouring tabs are visible.
  @override
  bool get wantKeepAlive => true;

  // Page zero is January 1970, the first month of the diary.
  int get currentPage {
    final now = date(today());
    return (now.year - 1970) * 12 + now.month - 1;
  }

  late final _months = PageController(
    initialPage: currentPage,
    keepPage: false,
  );
  late final _visiblePage = ValueNotifier(_months.initialPage);
  Drag? _transitionDrag;
  late final _swipe = HorizontalDragGestureRecognizer(debugOwner: this)
    ..dragStartBehavior = DragStartBehavior.down
    ..onStart = (details) {
      _transitionDrag = _months.position.drag(
        details,
        () => _transitionDrag = null,
      );
    }
    ..onUpdate = (details) {
      _transitionDrag?.update(details);
    }
    ..onEnd = (details) {
      _transitionDrag?.end(details);
    }
    ..onCancel = () => _transitionDrag?.cancel();

  @override
  void dispose() {
    _swipe.dispose();
    _visiblePage.dispose();
    _months.dispose();
    super.dispose();
  }

  void shift(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _months.jumpToPage(page);
    } else {
      _months.animateToPage(
        page,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildMonth(BuildContext context, int page) {
    final rowHeight = widget.rowHeight;
    final month = DateTime.utc(1970, page + 1);
    final base = civil(month) - month.weekday + 1;
    final completed = <int>{}, passed = <int>{};
    for (final session in diary.history) {
      final day = session.day;
      if (day < base || day >= base + 42) continue;
      completed.add(day);
      if (session.plan != null && diary.passed(session)) passed.add(day);
    }
    final currentDay = today();
    Widget cell(int index) {
      final d = base + index;
      final current = d == currentDay;
      final dim = date(d).month != month.month;
      final has = completed.contains(d);
      final slot = diary.slot(d) != null;
      final booked = diary.bookings[d];
      final paused = diary.stopped(d);
      final missed = slot && d < currentDay && !passed.contains(d);
      final moved = diary.transfers.containsKey(d);
      final status = paused
          ? 'Пауза'
          : missed
          ? 'План пропущен'
          : has
          ? 'Тренировка завершена'
          : slot || booked != null
          ? 'Запланировано'
          : moved
          ? 'Перенесено'
          : '';
      final marker = paused
          ? Icons.pause
          : missed
          ? Icons.keyboard_arrow_down
          : has
          ? Icons.check_rounded
          : slot || booked != null
          ? Icons.fitness_center
          : moved
          ? Icons.redo
          : null;
      final color = paused
          ? Colors.white
          : missed
          ? red
          : has
          ? green
          : booked != null && booked.marker != Marker.none
          ? markerColor(booked.marker)
          : orange;
      return Semantics(
        button: true,
        selected: current,
        onTap: () => widget.onDay(d),
        label: '${stamp(d)}${current ? ', сегодня' : ''} $status',
        excludeSemantics: true,
        child: InkWell(
          onTap: () => widget.onDay(d),
          child: SizedBox(
            height: rowHeight,
            child: LayoutBuilder(
              builder: (c, b) {
                final diameter = math.min(40.0, b.maxWidth);
                final iconHeight = marker == null ? 0.0 : 13.0;
                final outside = diameter < 39 || rowHeight > 48;
                final hasColor =
                    booked != null &&
                    booked.marker != Marker.none &&
                    !has &&
                    !paused &&
                    !missed;
                final markerOnCircle = current && !outside && !hasColor;

                return Stack(
                  alignment: Alignment.center,
                  children: [
                    if (current)
                      Transform.translate(
                        offset: Offset(0, outside ? -iconHeight / 2 : 0),
                        child: Container(
                          width: diameter,
                          height: diameter,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: AppColors.amber,
                            ),
                          ),
                        ),
                      ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${date(d).day}',
                              style: TextStyle(
                                height: 1.13,
                                fontSize: 18,
                                color: current
                                    ? Colors.black
                                    : dim
                                    ? const Color(0xffb3b3ba)
                                    : AppColors.text,
                                fontWeight: current
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                fontFeatures: digits,
                              ),
                            ),
                          ),
                        ),
                        if (marker != null)
                          Icon(
                            marker,
                            size: iconHeight,
                            color: markerOnCircle ? AppColors.ink : color,
                            shadows: current && hasColor
                                ? const [
                                    Shadow(color: Colors.black, blurRadius: 3),
                                  ]
                                : null,
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    }

    return Table(
      border: _WeekDividers(
        horizontalInside: BorderSide(
          width: 1,
          color: MediaQuery.highContrastOf(context)
              ? Colors.white70
              : const Color(0xff303136),
        ),
      ),
      children: [
        for (int r = 0; r < 6; r++)
          TableRow(
            children: [for (int col = 0; col < 7; col++) cell(r * 7 + col)],
          ),
      ],
    );
  }

  Future<void> _selectDay(DateTime month) async {
    final first = civil(month);
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final chosen = await sheet<int>(
      context,
      'Выбрать дату',
      (c, _) => [
        for (var i = 0; i < count; i++)
          ListTile(
            minTileHeight: Space.touch,
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${week[(month.weekday - 1 + i) % 7]} · ${stamp(first + i)}',
            ),
            selected: first + i == today(),
            onTap: () => close(c, first + i),
          ),
      ],
    );
    if (mounted && chosen != null) widget.onDay(chosen);
  }

  Widget _monthControls(BuildContext context, int page, Widget? child) {
    final month = DateTime.utc(1970, page + 1);
    Widget arrow(bool next) => IconButton(
      tooltip: next ? 'Следующий месяц' : 'Предыдущий месяц',
      onPressed: !next && page == 0
          ? null
          : () => shift(page + (next ? 1 : -1)),
      padding: EdgeInsets.zero,
      icon: Transform.flip(
        flipX: !next,
        child: SvgPicture.asset('design/assets/home/arrow.svg', height: 16),
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final name = '${months[month.month - 1]} ${month.year}';
        const style = TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 20,
          color: AppColors.text,
        );
        // Keep the controls in place when paging from a short month to a long one.
        final available = bounds.maxWidth - 2 * Space.touch;
        final stack = textWidth(context, 'Сентябрь 2000', style) > available;
        final caption = Semantics(
          onTapHint: 'Вернуться к текущему месяцу',
          onLongPressHint: 'Выбрать дату из списка',
          child: TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, Space.touch),
            ),
            onPressed: () => _months.jumpToPage(currentPage),
            onLongPress: () => _selectDay(month),
            child: Text(name, textAlign: TextAlign.center, style: style),
          ),
        );
        final controls = Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            arrow(false),
            if (!stack) Expanded(child: caption),
            arrow(true),
          ],
        );
        return stack ? Column(children: [caption, controls]) : controls;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // Only the PageView needs to receive horizontal drags. The fallback
    // above is used while the parent tab temporarily ignores its children.
    _swipe.gestureSettings = MediaQuery.gestureSettingsOf(context);
    final compact = HomeScreen.isCompact(context);
    final legendInset = compact && MediaQuery.sizeOf(context).width < 356
        ? Space.small
        : 14.0;
    Widget legend(IconData icon, Color color, String name) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: icon == Icons.circle ? 10 : 15, color: color),
        gap(5),
        Flexible(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 14,
              height: 18 / 14,
              color: name == 'Сегодня' ? orange : muted,
              fontWeight: name == 'Сегодня' ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
    return box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 48 : 56),
              child: ValueListenableBuilder<int>(
                valueListenable: _visiblePage,
                builder: _monthControls,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              children: [
                Container(
                  constraints: BoxConstraints(minHeight: compact ? 20 : 25),
                  child: Row(
                    children: [
                      for (final name in week)
                        Expanded(child: Center(child: label(name))),
                    ],
                  ),
                ),
                RepaintBoundary(
                  child: SizedBox(
                    key: const ValueKey('calendar-grid'),
                    height: widget.rowHeight * 6,
                    child: PageView.builder(
                      controller: _months,
                      onPageChanged: (page) => _visiblePage.value = page,
                      itemBuilder: _buildMonth,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            constraints: BoxConstraints(minHeight: compact ? 26 : 45),
            alignment: Alignment.center,
            // The final row of dates already provides space above the legend.
            padding: EdgeInsets.fromLTRB(
              legendInset,
              compact ? 0 : Space.small,
              legendInset,
              Space.small,
            ),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 6,
                runSpacing: 6,
                children: [
                  legend(Icons.check_rounded, green, 'Выполнено'),
                  legend(Icons.fitness_center_rounded, orange, 'По плану'),
                  legend(Icons.circle, orange, 'Сегодня'),
                ],
              ),
            ),
          ),
        ],
      ),
      key: const ValueKey('calendar-glass'),
      padding: 0,
      radius: _Calendar.radius,
      colors: AppColors.calendarGradient,
    );
  }
}

/// The Pixso card has a 12 dp inset for the five separators, while the
/// seven hit regions start 3 dp from the edge. Paint per moving month.
class _WeekDividers extends TableBorder {
  const _WeekDividers({required super.horizontalInside});

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    required Iterable<double> rows,
    required Iterable<double> columns,
  }) {
    super.paint(
      canvas,
      Rect.fromLTRB(rect.left + 9, rect.top, rect.right - 9, rect.bottom),
      rows: rows,
      columns: columns,
    );
  }
}
