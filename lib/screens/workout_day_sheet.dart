import '../domain/workout_markers.dart';
import '../ui.dart';
import '../widgets/workout_marker.dart';
import 'plans.dart';
import 'workout.dart';

const _monthNames = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];
const _weekdays = [
  'Понедельник',
  'Вторник',
  'Среда',
  'Четверг',
  'Пятница',
  'Суббота',
  'Воскресенье',
];

String breakLabel(MapEntry<Day, Day> period) {
  final a = date(period.key), b = date(period.value);
  final cross = a.year != b.year;
  if (period.key == period.value) return '${a.day} ${_monthNames[a.month - 1]}';
  if (a.month == b.month && !cross) {
    return '${a.day}–${b.day} ${_monthNames[b.month - 1]}';
  }
  return '${a.day} ${_monthNames[a.month - 1]}${cross ? ' ${a.year}' : ''} — ${b.day} ${_monthNames[b.month - 1]}${cross ? ' ${b.year}' : ''}';
}

Future<void> openWorkoutChoice(BuildContext context, WorkoutDay day) =>
    day.needsChoice
    ? showWorkoutDay(context, day.day)
    : start(context, day.day, planned: day.canStartPlan, initial: day.booking);

String _dateText(WorkoutDay day) {
  final d = date(day.day);
  final year = d.year == date(day.today).year ? '' : ' ${d.year}';
  return '${d.day} ${_monthNames[d.month - 1]}$year';
}

String calendarDayLabel(WorkoutDay day) => [
  '${_dateText(day)}${day.day == day.today ? ', сегодня' : ''}',
  if (day.paused) 'Пауза',
  if (day.movedTo case final to?) 'Перенесено на ${stamp(to)}',
  if (day.slot case final slot? when slot.source != day.day)
    'Перенесено с ${stamp(slot.source)}',
  if (day.hasPlan)
    day.planStatus == 'Предстоит' ? 'По плану предстоит' : day.planStatus,
  if (day.freeDone) 'Свободная завершена',
  if (day.booking != null) 'Свободная ${day.bookingStatus.toLowerCase()}',
].join('. ');

Future<void> showWorkoutDay(BuildContext home, Day date) =>
    showModalBottomSheet<void>(
      context: home,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      barrierColor: const Color(0xB3000000),
      builder: (context) => _DaySheet(
        home: home,
        day: WorkoutDay(diary, date, today: today()),
      ),
    );

class _DaySheet extends StatelessWidget {
  const _DaySheet({required this.home, required this.day});
  final BuildContext home;
  final WorkoutDay day;

  Future<void> transfer(BuildContext c) async {
    final d = day.day;
    final to = await showDialog<Day>(
      context: c,
      builder: (_) => _TransferDialog(d),
    );
    if (to == null || !c.mounted) return;
    if (diary.slot(d)?.plan.id != day.slot?.plan.id ||
        d <= today() ||
        diary.stopped(d) ||
        diary.slot(d)?.source != d ||
        transferConflict(diary, to) != null) {
      final again = await confirm(
        c,
        transferConflict(diary, to) ?? 'План изменился. Откройте день заново.',
        yes: 'Выбрать другую дату',
      );
      if (again && c.mounted && diary.slot(d)?.source == d && d > today()) {
        await transfer(c);
      }
      return;
    }
    final ok = await store.change((j) => j.transfers[d] = to);
    if (ok && c.mounted) {
      close(c);
      hint('Занятие перенесено на ${stamp(to)}');
    }
  }

  Future<void> removeBooking(BuildContext c) async {
    if (await confirm(
          c,
          'Убрать тренировку «${seedName(day.booking!)}» на ${stamp(day.day)} из календаря?',
          yes: 'Убрать',
        ) &&
        bookingMatches(day.day, day.booking) &&
        diary.draft?.booking != day.day &&
        await store.change((j) => j.bookings.remove(day.day)) &&
        c.mounted) {
      close(c);
    }
  }

  void open(
    BuildContext c, {
    bool planned = false,
    bool schedule = false,
    WorkoutSeed? initial,
  }) {
    close(c);
    start(
      home,
      day.day,
      planned: planned,
      schedule: schedule,
      initial: initial,
    );
  }

  void details(BuildContext c, Session session) {
    close(c);
    push(home, Summary(session.id));
  }

  void program(BuildContext c, Slot slot) {
    final info = slot.plan.dayInfo[slot.dayKey];
    sheet<void>(
      c,
      slot.plan.name,
      (_, _) => [
        label(
          slot.plan.dayName(slot.dayKey),
          color: markerColor(info?.marker ?? Marker.none),
          bold: true,
        ),
        if (info != null) ...[
          if (info.description.isNotEmpty) label(info.description),
          if (info.comment.isNotEmpty) label(info.comment),
        ],
        gap(),
        for (final m in slot.moves) stat(m.ex.name, m.prescription),
      ],
    );
  }

  bool get rated => diary.periods.any((p) => p.day <= day.day);

  Widget bookingCard(BuildContext c, WorkoutSeed booking) => box(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (booking.marker != Marker.none) ...[
              Icon(
                Icons.circle,
                color: markerColor(booking.marker),
                size: 12,
                semanticLabel: '${markerName(booking.marker)} метка',
              ),
              gap(6),
            ],
            Expanded(
              child: _NameRow(seedName(booking), booking.time, size: 18),
            ),
            if (!day.bookingInProgress)
              PopupMenuButton<String>(
                tooltip:
                    'Свободная · ${seedName(booking)} ${booking.time} · Действия',
                icon: const Icon(Icons.more_horiz),
                itemBuilder: (_) => [
                  if (day.day >= day.today)
                    const PopupMenuItem(value: 'edit', child: Text('Изменить')),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text(
                      'Убрать из календаря',
                      style: TextStyle(color: red),
                    ),
                  ),
                ],
                onSelected: (key) {
                  if (!bookingMatches(day.day, booking) ||
                      diary.draft?.booking == day.day) {
                    return;
                  }
                  if (key == 'edit') {
                    open(c, initial: booking, schedule: true);
                  } else {
                    removeBooking(c);
                  }
                },
              ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 4,
          children: [
            const WorkoutTypeLabel(planned: false, filled: false),
            label(day.bookingStatus),
          ],
        ),
        if (booking.goal.isNotEmpty) ...[gap(8), label(booking.goal)],
      ],
    ),
    tap: day.day <= day.today && day.draft == null
        ? () => open(c, initial: booking)
        : null,
  );

  Widget planCard(BuildContext c, Slot slot) {
    final w = day.planSession;
    final done = w == null ? null : slot.count(w);
    final target = slot.requiredSets;
    final split = rated && target < 3;
    final condition = split
        ? planThresholds(slot.totalSets, done: done)
        : done == null
        ? (rated
              ? planThresholds(slot.totalSets)
              : 'Для плана · $target из ${slot.totalSets}')
        : done > 0 && done < target
        ? 'Для зачёта · $done из $target'
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (condition != null) label(condition),
        item('Упражнения по плану', () => program(c, slot)),
      ],
    );
  }

  Widget season() {
    final entries =
        store.sport?.days.log
            .where(
              (e) =>
                  e.day == day.day &&
                  e.credit == null &&
                  (e.nominal != 0 || e.seasonDelta != 0),
            )
            .toList() ??
        [];
    final points = entries.fold<int>(0, (n, e) => n + e.seasonDelta);
    final estimate =
        day.day == day.today &&
            day.hasPlan &&
            !day.planDone &&
            store.sport != null
        ? sportReplay(diary, day.day + 1)?.days.log
              .where((e) => e.day == day.day)
              .fold<int>(0, (n, e) => n + e.seasonDelta)
        : null;
    if (entries.isEmpty) {
      return estimate != null && estimate != 0
          ? label('Прогноз · ${signed(estimate)} при пропуске плана')
          : const SizedBox.shrink();
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 6,
        children: [
          label('Сезон за день'),
          metric(
            signed(points),
            size: 18,
            color: points < 0
                ? red
                : points > 0
                ? green
                : muted,
          ),
        ],
      ),
      subtitle: day.day == day.today ? label('На сейчас') : null,
      children: [
        if (estimate != null && estimate != points)
          label('Прогноз · ${signed(estimate)} при пропуске плана'),
        for (final e in entries)
          stat(
            e.reward != null
                ? 'Тренировка'
                : e.nominal < 0
                ? 'План'
                : e.reason.startsWith('Новый квартал')
                ? 'Новый квартал'
                : 'Смена категории или группы',
            signed(e.seasonDelta),
          ),
      ],
    );
  }

  List<Widget> rows(BuildContext c) {
    final slot = day.slot;
    final editable = diary.currentPlan(slot?.plan.id);
    return [
      if (day.needsChoice) ...[
        _WorkoutRow(
          name: slot!.plan.dayName(slot.dayKey),
          time: '',
          planned: true,
          filled: false,
          status: day.planStatus,
          onTap: () => open(c, planned: true),
        ),
        bookingCard(c, day.booking!),
      ],
      for (final w in day.saved)
        _WorkoutRow(
          name: workoutName(w),
          time: _time(w),
          planned: w == day.planSession,
          filled: w != day.planSession || day.planDone,
          status: w == day.planSession ? day.planStatus : 'Завершена',
          onTap: () => details(c, w),
        ),
      if (slot != null && day.planSession == null && !day.needsChoice)
        _WorkoutRow(
          name: slot.plan.dayName(slot.dayKey),
          time: '',
          planned: true,
          filled: false,
          status: day.planStatus,
          onTap: () =>
              day.canStartPlan ? open(c, planned: true) : program(c, slot),
          trailing: day.day > day.today && day.hasPlan
              ? PopupMenuButton<String>(
                  tooltip:
                      'По плану · ${slot.plan.dayName(slot.dayKey)} · Действия',
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'view',
                      child: Text('Состав дня'),
                    ),
                    if (editable != null)
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Изменить программу'),
                      ),
                    if (slot.source == day.day)
                      const PopupMenuItem(
                        value: 'move',
                        child: Text('Перенести занятие'),
                      ),
                  ],
                  onSelected: (key) {
                    if (key == 'move') {
                      transfer(c);
                    } else if (key == 'edit' && editable != null) {
                      close(c);
                      push(home, PlanEditor(editable));
                    } else {
                      program(c, slot);
                    }
                  },
                )
              : null,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = day.day;
    final isToday = d == day.today;
    final booking = day.booking;
    final slot = day.slot;
    final session = day.planSession;
    final items = rows(context);
    final total = items.length + (booking == null || day.needsChoice ? 0 : 1);
    final done = day.saved.length;
    final heading = isToday ? 'Сегодня' : _weekdays[date(d).weekday - 1];
    final canBook = d >= day.today && booking == null;
    final canLog = d <= day.today && day.draft == null;
    final mainPlan =
        day.canStartPlan || (session != null && !day.planDone && !day.paused);
    final addLabel = !isToday
        ? 'Записать за этот день'
        : day.saved.isNotEmpty
        ? 'Начать ещё одну'
        : 'Начать тренировку';
    final more = <String, VoidCallback>{
      if (canLog && (mainPlan || booking != null))
        addLabel: () => open(context),
      if (canBook && mainPlan)
        'Запланировать тренировку': () => open(context, schedule: true),
    };
    return Material(
      color: const Color(0xFF111216),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: Color(0xFF393A42)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 16),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: const ShapeDecoration(
                    shape: StadiumBorder(),
                    color: Colors.white30,
                  ),
                ),
              ),
              gap(8),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    gap(4),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (c, b) {
                          final dateLabel = _dateText(
                            day,
                          ).replaceFirst(' ', '\u00a0');
                          const style = TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                          );
                          final full = '$heading, $dateLabel';
                          final short =
                              '${isToday ? heading : week[date(d).weekday - 1]}, $dateLabel';
                          return Text(
                            textWidth(c, full, style) <= b.maxWidth
                                ? full
                                : textWidth(c, short, style) <= b.maxWidth
                                ? short
                                : '${isToday ? heading : week[date(d).weekday - 1]}\n$dateLabel',
                            style: style,
                            semanticsLabel:
                                '${_weekdays[date(d).weekday - 1]}, ${_dateText(day)}${isToday ? ", сегодня" : ""}',
                          );
                        },
                      ),
                    ),
                    if (more.isNotEmpty)
                      PopupMenuButton<String>(
                        tooltip: 'Действия на день',
                        onSelected: (name) => more[name]!(),
                        itemBuilder: (_) => [
                          for (final name in more.keys)
                            PopupMenuItem(value: name, child: Text(name)),
                        ],
                      ),
                  ],
                ),
              ),
              if (total > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 3, 4, 4),
                  child: label(
                    done == 1
                        ? '1 тренировка из $total завершена'
                        : 'Завершено тренировок · $done из $total',
                  ),
                ),
              gap(items.isEmpty && booking != null ? 10 : 16),
              if (day.paused) ...[
                label(
                  'Пауза · ${breakLabel(diary.breaks.entries.firstWhere((e) => e.key <= d && e.value >= d))} · без очков и штрафов',
                  color: orange,
                ),
                gap(),
              ],
              if (day.movedTo case final to?) ...[
                label('Перенесено на ${stamp(to)}'),
                gap(),
              ],
              if (slot != null && slot.source != d) ...[
                label('Перенесено с ${stamp(slot.source)}'),
                gap(),
              ],
              if (items.isNotEmpty)
                box(
                  Column(
                    children: [
                      for (final (i, row) in items.indexed) ...[
                        if (i > 0)
                          const Divider(height: 1, indent: 16, endIndent: 16),
                        row,
                      ],
                    ],
                  ),
                  padding: 0,
                )
              else if (booking == null && day.movedTo == null && !day.paused)
                label(
                  diary.active(d) == null
                      ? 'Плана на этот день нет'
                      : 'День отдыха',
                ),
              if (booking != null && !day.needsChoice) ...[
                if (items.isNotEmpty) gap(),
                bookingCard(context, booking),
                if (canLog)
                  action(
                    'Открыть тренировку',
                    () => open(context, initial: booking),
                    accent: !mainPlan,
                  ),
              ],
              if (day.hasPlan) ...[gap(), planCard(context, slot!)],
              season(),
              if (canBook && !mainPlan) ...[
                gap(),
                action(
                  day.hasPlan
                      ? 'Добавить вторую тренировку'
                      : 'Запланировать тренировку',
                  () => open(context, schedule: true),
                  accent: d > day.today,
                ),
              ],
              if (d <= day.today) ...[
                gap(20),
                if (day.draft != null)
                  action(
                    'Продолжить тренировку',
                    () => open(context),
                    accent: true,
                  )
                else if (day.canStartPlan && !day.needsChoice)
                  action(
                    isToday ? 'Начать по плану' : 'Записать по плану',
                    () => open(context, planned: true),
                    accent: true,
                    height: 55,
                  )
                else if (session != null && !day.planDone && !day.paused)
                  action(
                    'Редактировать тренировку',
                    () {
                      close(context);
                      push(home, Workout(history: session));
                    },
                    accent: true,
                    height: 55,
                  )
                else if (booking == null)
                  action(
                    addLabel,
                    () => open(context),
                    accent: true,
                    height: 55,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _time(Session w) {
  final value = DateTime.fromMillisecondsSinceEpoch(
    w.start,
    isUtc: true,
  ).add(Duration(minutes: w.offset));
  return '${two(value.hour)}:${two(value.minute)}';
}

class _NameRow extends StatelessWidget {
  const _NameRow(
    this.name,
    this.trailing, {
    this.size = 17,
    this.color = AppColors.text,
  });
  final String name, trailing;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      label(name, size: size, bold: true, color: AppColors.text),
      if (trailing.isNotEmpty)
        label(trailing, color: color, size: size == 18 ? 16 : 14),
    ],
  );
}

class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow({
    required this.name,
    required this.time,
    required this.status,
    required this.planned,
    required this.filled,
    required this.onTap,
    this.trailing,
  });
  final Widget? trailing;
  final String name, time, status;
  final bool planned, filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stacked =
        MediaQuery.textScalerOf(context).scale(16) > 18 ||
        MediaQuery.sizeOf(context).width < 356;
    final heading = _NameRow(name, status, color: filled ? green : orange);
    final clock = label(time.isEmpty ? '—' : time, size: 16);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 78),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        alignment: Alignment.centerLeft,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!stacked && time.isNotEmpty) SizedBox(width: 68, child: clock),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (stacked && time.isNotEmpty) ...[clock, gap(4)],
                  heading,
                  gap(6),
                  WorkoutTypeLabel(planned: planned, filled: filled),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

String? transferConflict(Journal journal, Day to) {
  final d = date(to);
  final title = '${d.day} ${_monthNames[d.month - 1]}';
  if (journal.stopped(to)) return '$title действует пауза';
  if (journal.transfers.containsKey(to) ||
      journal.transfers.containsValue(to)) {
    return '$title уже занят переносом';
  }
  if (journal.slot(to) != null) return '$title уже есть занятие по плану';
  return null;
}

class _TransferDialog extends StatefulWidget {
  const _TransferDialog(this.from);
  final Day from;
  @override
  State<_TransferDialog> createState() => _TransferState();
}

class _TransferState extends State<_TransferDialog> {
  final input = TextEditingController();
  late Day? choice = Iterable.generate(
    365,
    (i) => widget.from + 1 + i,
  ).where((d) => transferConflict(diary, d) == null).firstOrNull;
  bool typing = false;
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Day? typedDay() {
    final parts = input.text.trim().split(RegExp(r'[./-]'));
    if (parts.length != 3) return null;
    final dd = int.tryParse(parts[0]),
        mm = int.tryParse(parts[1]),
        yyyy = int.tryParse(parts[2]);
    if (dd == null ||
        mm == null ||
        yyyy == null ||
        yyyy < 1970 ||
        yyyy > 2300 ||
        mm < 1 ||
        mm > 12 ||
        dd < 1 ||
        dd > DateUtils.getDaysInMonth(yyyy, mm)) {
      return null;
    }
    return civil(DateTime.utc(yyyy, mm, dd));
  }

  void apply() {
    final to = typing ? typedDay() : choice;
    if (to == null || to <= widget.from || to > widget.from + 365) {
      setState(
        () => error =
            'Введите дату от ${stamp(widget.from + 1)} до ${stamp(widget.from + 365)}',
      );
      return;
    }
    final reason = transferConflict(diary, to);
    if (reason != null) {
      setState(() => error = reason);
      return;
    }
    close(context, to);
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 20),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: title('Перенести занятие')),
              if (choice != null)
                IconButton(
                  tooltip: typing ? 'Показать календарь' : 'Ввести дату',
                  onPressed: () => setState(() {
                    typing = !typing;
                    error = null;
                  }),
                  icon: Icon(
                    typing
                        ? Icons.calendar_today_outlined
                        : Icons.edit_outlined,
                  ),
                ),
            ],
          ),
          if (choice == null)
            label(
              'В ближайшие 365 дней нет свободной даты. Проверьте расписание и паузы.',
            )
          else if (typing)
            TextField(
              controller: input,
              autofocus: true,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(labelText: 'Дата · ДД.ММ.ГГГГ'),
              onChanged: (_) {
                if (error != null) setState(() => error = null);
              },
              onSubmitted: (_) => apply(),
            )
          else
            CalendarDatePicker(
              initialDate: transferConflict(diary, choice!) == null
                  ? date(choice!)
                  : null,
              firstDate: date(widget.from + 1),
              lastDate: date(widget.from + 365),
              selectableDayPredicate: (d) =>
                  transferConflict(diary, civil(d)) == null,
              onDateChanged: (d) => setState(() {
                choice = civil(d);
                error = null;
              }),
            ),
          if (error != null)
            Semantics(liveRegion: true, child: label(error!, color: red)),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: () => close(context),
                child: const Text('Отмена'),
              ),
              if (choice != null)
                TextButton(
                  onPressed: error == null
                      ? apply
                      : () => setState(() {
                          error = null;
                          typing = false;
                        }),
                  child: Text(
                    error == null ? 'Перенести' : 'Выбрать другую дату',
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
