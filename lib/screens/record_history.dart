import '../ui.dart';
import '../widgets/exercise_photo.dart';
import 'workout.dart';

String peakValue(Peak p, {bool exact = false}) {
  if (p.unit != 'g') return '${p.value} ${p.unit}';
  if (!exact && p.metric == 'Расчётный 1ПМ') {
    return '≈ ${numText(p.value / (diary.lb ? pound : 1000), 1)} ${diary.unit}';
  }
  return diary.weight(p.value).replaceAll(' ', ' ');
}

List<List<Peak>> recordGroups(Iterable<Peak> peaks) {
  final groups = <Object, List<Peak>>{};
  for (final p in peaks) {
    (groups[p.group] ??= []).add(p);
  }
  return groups.values.toList();
}

String recordHeadline(List<Peak> group) {
  final changes = group.where((p) => p.improved);
  final p = changes.firstOrNull ?? group.first;
  if (p.ex.kind == Format.body && p.entry.g == 0) {
    final reps = group.map((p) => p.entry.reps).reduce((a, b) => a > b ? a : b);
    return 'Свой вес · $reps ${plural(reps, "повторение", "повторения", "повторений")}';
  }
  if (changes.isNotEmpty) return '${p.label} · ${peakValue(p)}';
  final top = group.reduce(
    (a, b) => (a.entry.best ?? a.entry.g) > (b.entry.best ?? b.entry.g) ? a : b,
  );
  return 'Лучшая попытка · ${setText(p.ex, top.entry)}';
}

Widget recordDetails(
  BuildContext context,
  List<Peak> group, {
  bool links = false,
}) {
  final seen = <Entry>{};
  return Column(
    children: [
      for (final p in [
        ...group.where((v) => v.improved),
        ...group.where((v) => !v.improved),
      ])
        if (p.ex.kind != Format.body || p.entry.g != 0 || seen.add(p.entry))
          actionRow(
            p.ex.kind == Format.body && p.entry.g == 0
                ? [
                    'Свой вес · ${p.entry.reps} ${plural(p.entry.reps, "повторение", "повторения", "повторений")}',
                    ...p.entry.conditions,
                  ].join(' · ')
                : p.label,
            links
                ? () => push(
                    context,
                    Summary(p.session.id, source: p.entry, record: p),
                  )
                : null,
            sub: [
              if (p.improved)
                'Улучшение · ${p.label} · +${p.unit == "g" ? diary.weight(p.value - p.previous!) : "${p.value - p.previous!} ${p.unit}"}',
              if (p.metric == 'Расчётный 1ПМ') peakValue(p),
              if (p.ex.kind != Format.body || p.entry.g != 0)
                peakValue(p, exact: true),
            ].join('\n'),
            horizontalPadding: 6,
            trailing: links ? null : const SizedBox.shrink(),
          ),
    ],
  );
}

class RecordHistory extends StatefulWidget {
  const RecordHistory({super.key, this.initial});
  final String? initial;
  @override
  State<RecordHistory> createState() => _RecordHistoryState();
}

class _RecordHistoryState extends State<RecordHistory> {
  late String? exercise = widget.initial;
  int? period;
  DateTimeRange? range;
  @override
  Widget build(BuildContext context) => live(() {
    final all = records(diary.history, weight: diary.weight);
    final names = {for (final p in all) p.ex.id: p.ex.name};
    final end = range == null ? today() : civil(range!.end);
    final start = range != null
        ? civil(range!.start)
        : period == null
        ? 0
        : end - period! + 1;
    final list = all.where(
      (p) =>
          (exercise == null || p.ex.id == exercise) &&
          p.session.day >= start &&
          p.session.day <= end,
    );
    final best = <Object, Peak>{};
    if (exercise != null) {
      for (final p in list) {
        best[p.comparisonKey] = p;
      }
    }
    String dayOf(Peak p) {
      final d = date(p.session.day);
      final day = d.year == date(today()).year
          ? MaterialLocalizations.of(context).formatShortMonthDay(d)
          : stamp(p.session.day);
      final minute = (p.session.start ~/ 60000 + p.session.offset) % 1440;
      return '${day.replaceAll(" ", " ")} · ${two(minute ~/ 60)}:${two(minute % 60)}';
    }

    Future<void> choose() async {
      final result = await sheet<String>(
        context,
        'Упражнение',
        (c, _) => [
          item('Все упражнения', () => close(c, '')),
          for (final e in names.entries) item(e.value, () => close(c, e.key)),
        ],
      );
      if (result != null && mounted) {
        setState(() => exercise = result.isEmpty ? null : result);
      }
    }

    Future<void> dates() async {
      final result = await sheet<int>(
        context,
        'Период',
        (c, _) => [
          item('За всё время', () => close(c, 0)),
          for (final n in [7, 30, 90, 365]) item('$n дней', () => close(c, n)),
          item('Свой период', () => close(c, -1)),
        ],
      );
      if (result == null || !context.mounted) return;
      DateTimeRange? picked;
      if (result == -1) {
        picked = await pickJournalPeriod(context, range);
        if (!mounted || picked == null) return;
      }
      setState(() {
        range = picked;
        period = result > 0 ? result : null;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (all.isNotEmpty)
          groupRows([
            item(
              'Упражнение',
              choose,
              sub: names[exercise] ?? 'Все упражнения',
            ),
            item(
              'Период',
              dates,
              sub: range != null
                  ? '${stamp(start)} — ${stamp(end)}'
                  : period == null
                  ? 'За всё время'
                  : '$period дней',
            ),
          ]),
        if (list.isEmpty) ...[
          label(
            all.isEmpty
                ? 'Завершите тренировку с рабочим подходом.'
                : 'Нет рекордов за выбранный период.',
          ),
          if (exercise != null || period != null || range != null)
            TextButton(
              onPressed: () => setState(() {
                exercise = null;
                period = null;
                range = null;
              }),
              child: const Text('Сбросить фильтры'),
            ),
        ],
        if (best.isNotEmpty)
          ExpansionTile(
            title: const Text('Лучшие за период'),
            subtitle: Text(recordHeadline(best.values.toList())),
            children: [
              for (final p in best.values)
                if (p.ex.kind != Format.body ||
                    p.entry.g != 0 ||
                    p.metric != 'Груз')
                  item(
                    p.label,
                    () => push(
                      context,
                      Summary(p.session.id, source: p.entry, record: p),
                    ),
                    sub: '${peakValue(p)} · ${dayOf(p)}',
                  ),
            ],
          ),
        for (final group in recordGroups(list).reversed) ...[
          gap(Space.small),
          box(
            ExpansionTile(
              key: PageStorageKey(group.first.group),
              shape: const Border(),
              leading: MediaQuery.textScalerOf(context).scale(16) > 20
                  ? null
                  : ExercisePhoto(group.first.ex, size: 40),
              title: Text(group.first.ex.name),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label(dayOf(group.first)),
                  if (!group.any((p) => p.improved)) label('Первый результат'),
                  label(recordHeadline(group), color: green),
                ],
              ),
              childrenPadding: const EdgeInsets.symmetric(horizontal: 10),
              children: [recordDetails(context, group, links: true)],
            ),
            padding: 0,
          ),
        ],
      ],
    );
  });
}
