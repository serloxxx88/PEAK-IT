import 'dart:math' as math;
import 'package:flutter/gestures.dart'
    show Drag, DragStartBehavior, HorizontalDragGestureRecognizer;
import 'package:flutter_svg/flutter_svg.dart';
import '../ui.dart';
import 'workout.dart';
import 'plans.dart';
import 'athlete.dart';
import '../widgets/home_rating.dart';
import '../widgets/bench/bench_sequence.dart';
import '../widgets/calendar_lens.dart';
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
        if (pause) label('Пауза · без очков и штрафов', color: orange),
        if (moved != null) label('Перенесено на ${stamp(moved)}'),
        if (slot != null) ...[
          title(slot.plan.name),
          if (slot.plan.dayInfo[slot.dayKey] case final info?) ...[
            label(info.name, color: markerColor(info.marker), bold: true),
            if (info.description.isNotEmpty) label(info.description),
            if (info.comment.isNotEmpty) label(info.comment),
          ] else
            label(slot.plan.dayName(slot.dayKey), bold: true),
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
          section('Разовая тренировка'),
          title(seedName(booking)),
          if (booking.time.isNotEmpty) label(booking.time),
          if (booking.goal.isNotEmpty) label(booking.goal),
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
            sub: '${workingSets(w.work.length)} · ${clock(w.seconds(0))}',
          ),
        gap(),
        if (d <= today()) ...[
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

  Widget masthead(
    double height,
    double scale, {
    required bool compact,
  }) => Column(
    children: [
      Container(
        color: AppColors.navigationBackground,
        height: height,
        width: double.infinity,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: compact ? 5 : 9,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              logo(width: 221 * scale),
              gap(compact ? 4 : 9),
              const Flexible(
                child: BenchHomeQuote(
                  background: AppColors.navigationBackground,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      children: [
                        Text(
                          'Больше не значит лучше. Нужно ровно столько, сколько требуется',
                          style: TextStyle(
                            color: Color(0xFFB2B2B5),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          'Майк Ментцер',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF8F8F94),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      screenTitle('Главная', height: compact ? 38 : 50),
    ],
  );

  @override
  Widget build(BuildContext context) => live(
    () => LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, 520.0);
        final scale = width / 402;
        final reserve = widget.hasDock
            ? MediaQuery.paddingOf(context).bottom
            : 0.0;
        final available = constraints.maxHeight - reserve;
        final compact = available < 670;
        final spacing = compact ? 8.0 : 14.0;
        // Reserve room for the expanded controls, including when minimized.
        final fixed =
            (compact ? 38 + 28 + 48 : 50 + 36 + 56) +
            HomeRating.height * scale +
            spacing +
            (widget.hasDock ? 6 : spacing + 62);
        final free = available - fixed;
        final header = (free * .275).clamp(72.0, 126.0);
        // The mountain backdrop keeps the area under the dock clear.
        // Fit the month controls above that edge on shorter phones.
        final clearDock =
            widget.hasDock && diary.background == AppBackground.mountain;
        final rowHeight = ((free - header) / 6).clamp(
          clearDock ? 32.0 : 38.0,
          54.0,
        );
        // Keep the summary heading under the middle of the accessory at rest.
        // On tall screens leave extra content visible instead of a large gap.
        final summaryGap = widget.hasDock
            ? (free - header - 6 * rowHeight + 16).clamp(10.0, 40.0)
            : spacing;
        return SingleChildScrollView(
          key: const PageStorageKey('home-scroll-view'),
          padding: EdgeInsets.only(bottom: reserve + 20),
          child: RepaintBoundary(
            child: Center(
              child: SizedBox(
                width: width,
                child: Column(
                  children: [
                    masthead(header, scale, compact: compact),
                    gap(spacing),
                    RepaintBoundary(
                      child: HomeRating(
                        key: widget.ratingKey,
                        score: store.score,
                        onOpen: () => push(context, const RatingPage()),
                        onStats:
                            widget.onStats ??
                            () => push(
                              context,
                              const StatisticsScreen(standalone: true),
                            ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 23 * scale),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Calendar(
                            key: widget.calendarSwipes?._key,
                            rowHeight: rowHeight,
                            compact: compact,
                            onDay: daySheet,
                          ),
                          gap(summaryGap),
                          if (store.clockError) ...[
                            label(
                              'Проверьте время устройства. Сроки рейтинга временно зафиксированы.',
                              color: red,
                            ),
                            gap(),
                          ],
                          if (!widget.hasDock && diary.draft != null)
                            action(
                              'Продолжить тренировку',
                              () => start(context, today()),
                              icon: Icons.play_arrow_rounded,
                            ),
                          ...diaryActions(),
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
      if (!widget.hasDock && draft == null)
        action(
          planned ? 'Начать по плану' : 'Начать тренировку',
          () => start(
            context,
            day,
            planned: planned,
            initial: diary.bookings[day],
          ),
          icon: Icons.add_rounded,
        ),
      if (!widget.hasDock) gap(14),
      box(
        Column(
          children: [
            Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 17,
                  color: orange,
                ),
                gap(8),
                title('За неделю'),
              ],
            ),
            gap(13),
            Row(
              children: [
                for (final (labelText, value) in [
                  ('Тренировки', '${summary.workouts}'),
                  ('Время', clock(summary.elapsed)),
                  ('Подходы', '${summary.sets}'),
                ])
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            value,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        gap(3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: label(labelText, size: 12),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      gap(8),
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
    final bounds = RRect.fromRectAndRadius(
      Offset.zero & box.size,
      const Radius.circular(_Calendar.radius),
    );
    if (!bounds.contains(box.globalToLocal(event.position))) return;
    calendar._swipe.addPointer(event);
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({
    super.key,
    required this.rowHeight,
    required this.compact,
    required this.onDay,
  });
  static const radius = 18.0;
  final double rowHeight;
  final bool compact;
  final ValueChanged<int> onDay;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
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
    final compact = widget.compact;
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
          ? Icons.keyboard_arrow_up
          : slot || booked != null
          ? Icons.fitness_center
          : moved
          ? Icons.redo
          : null;
      return Semantics(
        button: true,
        selected: current,
        onTap: () => widget.onDay(d),
        label: '${stamp(d)} $status',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onDay(d),
          child: Container(
            height: rowHeight,
            color: dim ? const Color(0x24FFFFFF) : null,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (current)
                  Center(
                    child: Container(
                      width: rowHeight * .81,
                      height: rowHeight * .81,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0x50FFFFFF),
                          width: .8,
                        ),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0x28FFFFFF),
                            Color(0x0CFFFFFF),
                            Color(0x20FFFFFF),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  top: 2,
                  bottom: marker == null ? 2 : 7,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${date(d).day}',
                        style: TextStyle(
                          fontFeatures: const [FontFeature.tabularFigures()],
                          fontSize: compact ? 17 : 20,
                          fontWeight: current
                              ? FontWeight.w600
                              : FontWeight.w300,
                          color: dim ? const Color(0xFFB6B6B9) : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
                if (marker != null)
                  Positioned(
                    bottom: current ? (compact ? 2 : 4) : 0,
                    child: Icon(
                      marker,
                      size: 14,
                      color: paused
                          ? Colors.white
                          : missed
                          ? red
                          : has
                          ? green
                          : booked != null && booked.marker != Marker.none
                          ? markerColor(booked.marker)
                          : orange,
                    ),
                  )
                else if (current)
                  Positioned(
                    bottom: compact ? 6 : 8,
                    child: Container(width: 12, height: 2.5, color: orange),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    // Let the table draw straight dividers on its actual cell boundaries.
    // Adjacent months share a single divider while the page is moving.
    final divider = MediaQuery.highContrastOf(context)
        ? const BorderSide(color: Colors.white60)
        : const BorderSide(color: Color(0x3CF1F1F4), width: .55);
    final edge = divider.copyWith(width: divider.width / 2);
    return Table(
      border: TableBorder(
        horizontalInside: divider,
        verticalInside: divider,
        left: edge,
        right: edge,
      ),
      children: [
        for (int row = 0; row < 6; row++)
          TableRow(
            children: [for (int col = 0; col < 7; col++) cell(row * 7 + col)],
          ),
      ],
    );
  }

  Widget _monthControls(BuildContext context, int page, Widget? child) {
    final month = DateTime.utc(1970, page + 1);
    final compact = widget.compact;
    Widget arrow(bool next) => IconButton(
      tooltip: next ? 'Следующий месяц' : 'Предыдущий месяц',
      onPressed: !next && page == 0
          ? null
          : () => shift(page + (next ? 1 : -1)),
      padding: EdgeInsets.zero,
      icon: Transform.flip(
        flipX: !next,
        child: SvgPicture.asset(
          'design/assets/home/arrow.svg',
          height: compact ? 21 : 24,
        ),
      ),
    );
    return Row(
      children: [
        arrow(false),
        Expanded(
          child: TextButton(
            onPressed: () => _months.jumpToPage(currentPage),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${months[month.month - 1].toUpperCase()} ${month.year} г',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: compact ? 16 : 18,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
        arrow(true),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    // Only the PageView needs to receive horizontal drags. The fallback
    // above is used while the parent tab temporarily ignores its children.
    _swipe.gestureSettings = MediaQuery.gestureSettingsOf(context);
    return Column(
      children: [
        SizedBox(
          height: compact ? 28 : 36,
          child: Row(
            children: [
              for (final name in week)
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: label(
                        name.toUpperCase(),
                        color: const Color(0xFF96969B),
                        size: compact ? 12 : 14,
                        bold: true,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // One fixed clip and glass foreground over all scrolling months.
        RepaintBoundary(
          child: GlassPanel(
            key: const ValueKey('calendar-glass'),
            radius: _Calendar.radius,
            raised: true,
            softRim: true,
            interactive: true,
            tint: const Color(0x98313236),
            child: RepaintBoundary(
              child: SizedBox(
                height: widget.rowHeight * 6,
                child: CalendarLens(
                  child: PageView.builder(
                    controller: _months,
                    onPageChanged: (page) => _visiblePage.value = page,
                    itemBuilder: _buildMonth,
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: compact ? 48 : 56,
          child: ValueListenableBuilder<int>(
            valueListenable: _visiblePage,
            builder: _monthControls,
          ),
        ),
      ],
    );
  }
}
