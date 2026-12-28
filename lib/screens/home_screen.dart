import 'dart:math' as math;
import 'package:flutter/gestures.dart'
    show Drag, DragStartBehavior, HorizontalDragGestureRecognizer;
import 'package:flutter_svg/flutter_svg.dart';
import '../ui.dart';
import '../domain/workout_markers.dart';
import '../widgets/workout_marker.dart';
import 'workout_day_sheet.dart';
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
  @override
  Widget build(BuildContext context) => live(
    () => LayoutBuilder(
      builder: (c, constraints) {
        final width = math.min(constraints.maxWidth, 520.0);
        final margin = width <= 340 ? 10.0 : 16.0;
        final reserve = widget.hasDock ? MediaQuery.paddingOf(c).bottom : 0.0;
        final scale = MediaQuery.textScalerOf(c);
        final compact = HomeScreen.isCompact(c);
        // Keep the number centered even when the row grows for large text.
        final rowHeight = math.max(48.0, scale.scale(18) * 1.25 + 25);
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
                        panelKey: widget.ratingKey,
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
                            onDay: (day) => showWorkoutDay(context, day),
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
    final current = WorkoutDay(diary, day, today: day);
    final planned = current.canStartPlan;
    final monday = day - date(day).weekday + 1;
    final summary = Totals(
      diary.history.where((w) => w.day >= monday && w.day <= day),
    );
    final duration = durationText(summary.elapsed).replaceAll(' ', '\u00a0');
    return [
      if (!widget.hasDock && draft == null)
        WorkoutButton(
          label: current.startLabel,
          onPressed: () => openWorkoutChoice(context, current),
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
                          : [
                              sessionsText(
                                summary.workouts,
                              ).replaceAll(' ', '\u00a0'),
                              duration,
                              '${summary.sets}\u00a0${plural(summary.sets, "подход", "подхода", "подходов")}',
                            ].join(' · '),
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
      gap(),
      if (draft != null)
        label(
          '${stamp(draft.day)} · ${workingSets(draft.work.length)}',
          align: TextAlign.center,
        )
      else if (planned && !current.needsChoice)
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
  static const radius = 17.0;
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
    final byDay = <Day, List<Session>>{};
    for (final session in diary.history) {
      if (session.day >= base && session.day < base + 42) {
        (byDay[session.day] ??= []).add(session);
      }
    }
    final currentDay = today();
    Widget cell(int index) {
      final d = base + index;
      final current = d == currentDay;
      final dim = date(d).month != month.month;
      final day = WorkoutDay(
        diary,
        d,
        today: currentDay,
        sessions: byDay[d] ?? const [],
      );
      final diameter = rowHeight - 8;
      final style = day.hasPlan && day.hasFree
          ? WorkoutMarkerStyle.halfBar
          : WorkoutMarkerStyle.bar;
      return Semantics(
        key: ValueKey('calendar-day-$d'),
        button: true,
        selected: current,
        onTap: () => widget.onDay(d),
        label: calendarDayLabel(day),
        excludeSemantics: true,
        child: InkWell(
          onTap: () => widget.onDay(d),
          child: SizedBox(
            height: rowHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: diameter,
                  height: diameter,
                  alignment: Alignment.center,
                  decoration: current
                      ? const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppColors.calendarToday,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x35FF630C),
                              offset: Offset(0, 2),
                              blurRadius: 7,
                            ),
                          ],
                        )
                      : null,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${date(d).day}',
                      style: TextStyle(
                        height: 1.13,
                        fontSize: 18,
                        color: current
                            ? AppColors.calendarTodayText
                            : dim
                            ? const Color(0xffb5b5bc)
                            : AppColors.text,
                        fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                        fontFeatures: digits,
                      ),
                    ),
                  ),
                ),
                if (day.hasPlan || day.hasFree)
                  Positioned(
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.all(1),
                      decoration: current
                          ? const BoxDecoration(
                              color: Color(0xFF18191D),
                              borderRadius: BorderRadius.all(
                                Radius.circular(3),
                              ),
                            )
                          : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        textDirection: TextDirection.ltr,
                        children: [
                          if (day.hasPlan)
                            WorkoutMarker(
                              planned: true,
                              filled: day.planDone,
                              style: style,
                            ),
                          if (day.hasFree)
                            WorkoutMarker(
                              planned: false,
                              filled: day.freeDone,
                              style: style,
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final table = Table(
      border: MediaQuery.highContrastOf(context)
          ? const _WeekDividers(
              horizontalInside: BorderSide(color: Colors.white70),
            )
          : null,
      children: [
        for (int r = 0; r < 6; r++)
          TableRow(
            children: [for (int col = 0; col < 7; col++) cell(r * 7 + col)],
          ),
      ],
    );
    // At large font sizes, reserve 5 dp on each side of a two-digit date.
    // Scale all dates together so single digits stay the same size as pairs.
    return LayoutBuilder(
      builder: (context, bounds) {
        final available = bounds.maxWidth / 7 - 10;
        const pairWidth = 21.0; // Roboto tabular digits at 18 sp.
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: available / pairWidth,
          child: table,
        );
      },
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
        final stack =
            textWidth(context, 'Сентябрь 2000', style) + 40 > available;
        final caption = Semantics(
          onTapHint: 'Выбрать дату из списка',
          onLongPressHint: 'Выбрать дату из списка',
          child: TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, Space.touch),
            ),
            onPressed: () => _selectDay(month),
            onLongPress: () => _selectDay(month),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 20),
                Flexible(
                  child: Text(name, textAlign: TextAlign.center, style: style),
                ),
                const Icon(Icons.expand_more, size: 20),
              ],
            ),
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
                        Expanded(
                          child: Center(
                            child: Text(
                              name,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.caption,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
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
          Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(14, 0, 14, 8)
                : const EdgeInsets.fromLTRB(16, 12, 16, 15),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: Space.small,
              children: [
                const WorkoutTypeLabel(
                  planned: true,
                  filled: true,
                  legend: true,
                ),
                const WorkoutTypeLabel(
                  planned: false,
                  filled: true,
                  legend: true,
                ),
                ValueListenableBuilder<int>(
                  valueListenable: _visiblePage,
                  builder: (_, page, _) => Semantics(
                    selected: page == currentPage,
                    button: true,
                    onTapHint: 'Вернуться к текущему месяцу',
                    child: InkWell(
                      onTap: () {
                        if (page != currentPage) {
                          _months.jumpToPage(currentPage);
                        }
                      },
                      child: _TodayLegend(date(today()).day),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: _visiblePage,
            builder: (_, page, _) {
              final first = civil(DateTime.utc(1970, page + 1));
              final next = civil(DateTime.utc(1970, page + 2));
              final breaks =
                  diary.breaks.entries
                      .where((e) => e.key < next && e.value >= first)
                      .toList()
                    ..sort((a, b) => a.key.compareTo(b.key));
              if (breaks.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: breaks.length == 1
                    ? label('Пауза · ${breakLabel(breaks.single)}')
                    : ExpansionTile(
                        key: ValueKey(page),
                        tilePadding: EdgeInsets.zero,
                        title: Text('Паузы · ${breaks.length}'),
                        children: [
                          for (final e in breaks) label(breakLabel(e)),
                        ],
                      ),
              );
            },
          ),
        ],
      ),
      key: const ValueKey('calendar-glass'),
      padding: 0,
      radius: _Calendar.radius,
    );
  }
}

class _TodayLegend extends StatelessWidget {
  const _TodayLegend(this.day);

  final int day;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(
        child: Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.calendarToday,
          ),
          child: Text(
            '$day',
            textScaler: TextScaler.noScaling,
            style: const TextStyle(
              fontSize: 11,
              height: 1,
              color: AppColors.calendarTodayText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      const SizedBox(width: 7),
      const Flexible(
        child: Text(
          'Сегодня',
          style: TextStyle(
            fontSize: 14,
            height: 18 / 14,
            color: Color(0xFFFF995F),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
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
