import '../ui.dart';
import 'plans.dart' show Programs;

String disciplineText(int q) => '${numText(disciplinePercent(q))}%';

String planOutcome(Session session) {
  final slot = diary.slot(session.day);
  if (session.booking != null || slot == null || session.plan != slot.plan.id) {
    return 'Свободное занятие не входит в дисциплину.';
  }
  final done = slot.count(session);
  if (done < slot.requiredSets) {
    return 'План не зачтён · $done из ${slot.requiredSets} нужных подходов.';
  }
  if (slot.totalSets < 3) {
    return 'План выполнен для сезона. Короткий день не входит в дисциплину.';
  }
  if (done < 3) {
    return 'План выполнен для сезона. Для дисциплины нужно 3 зачтённых подхода, выполнено $done.';
  }
  return 'План выполнен для сезона и дисциплины.';
}

Widget disciplineCard(Discipline d, double? strength) {
  final current = d.current;
  if (current.planned == 0 && !d.weeks.any((w) => w.planned > 0)) {
    Day? next;
    if (diary.schedule.isNotEmpty) {
      for (var day = d.nextMonday; day <= d.nextMonday + 365; day++) {
        if (!diary.stopped(day) && (diary.slot(day)?.totalSets ?? 0) >= 3) {
          next = day;
          break;
        }
      }
    }
    return box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label('Для дисциплины нужен день программы от 3 подходов'),
          gap(Space.small),
          if (next != null)
            label(
              'Ближайший плановый день · ${stamp(next)}',
              color: AppColors.text,
            )
          else
            Builder(
              builder: (c) =>
                  action('К программам', () => push(c, const Programs())),
            ),
        ],
      ),
      colors: AppColors.calendarGradient,
    );
  }
  Widget forecast() => LayoutBuilder(
    builder: (c, bounds) {
      final rows = [
        ('Без новых занятий', d.lowQ),
        if (d.available > 0) ('Выполнить оставшиеся', d.highQ),
      ];
      String elo(int q) =>
          grouped(ratingV4(strength!, q).elo).replaceAll(' ', '\u00a0');
      if (bounds.maxWidth < 282 || MediaQuery.textScalerOf(c).scale(14) > 17) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (name, q) in rows)
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    gap(Space.small),
                    label(name, color: AppColors.text),
                    label(
                      'Дисциплина · ${disciplineText(q)}${strength == null ? '' : ' · ${elo(q)}\u00a0ELO'}',
                    ),
                  ],
                ),
              ),
          ],
        );
      }
      TableRow row(String name, String percentage, String points) => TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: label(name),
          ),
          label(percentage, align: TextAlign.end, color: AppColors.text),
          if (strength != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: label(points, align: TextAlign.end, color: AppColors.text),
            ),
        ],
      );
      return Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        columnWidths: const {
          1: IntrinsicColumnWidth(),
          2: IntrinsicColumnWidth(),
        },
        children: [
          row('План', 'Дисциплина', 'ELO'),
          for (final (name, q) in rows)
            row(name, disciplineText(q), strength == null ? '' : elo(q)),
        ],
      );
    },
  );
  return box(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        stat('Лучшие 24 недели', disciplineText(d.q), color: orange),
        gauge(d.q / 10080),
        gap(Space.field),
        label('Закрыто недель · ${d.closedCount} из 26'),
        label(
          d.q < 8064
              ? 'При дисциплине 80% сила учитывается полностью.'
              : d.q == 8064
              ? 'Вся сила учтена. Выше 80% начнётся премия.'
              : 'Действует премия за дисциплину выше 80%.',
        ),
        gap(),
        stat('На этой неделе', '${current.done} из ${current.planned}'),
        label(
          current.planned == 0
              ? 'Нет плановых дней с тремя и более подходами.'
              : 'Доступно до конца недели · ${d.available}',
        ),
        gap(),
        label(
          'Прогноз на ${stamp(d.nextMonday)}',
          bold: true,
          color: Colors.white,
        ),
        if (strength != null) label('При той же силе'),
        forecast(),
        if (d.lowQ == d.q && d.highQ == d.q)
          label(
            'Сумма лучших 24 недель останется прежней после замены самой старой недели.',
          ),
        gap(Space.small),
        ExpansionTile(
          key: const PageStorageKey('discipline-weeks'),
          tilePadding: EdgeInsets.zero,
          title: label('Все 26 недель', color: Colors.white, bold: true),
          children: [
            label(
              'Показаны зачтённые дни из назначенных. Две недели с самой низкой долей исключаются, при равенстве — более ранние.',
            ),
            for (final w in d.weeks.reversed)
              Semantics(
                container: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.small),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      stat(
                        '${stamp(w.start).substring(0, 5)} – ${stamp(w.start + 6)}',
                        '${numText(100 * w.units / 420)}%',
                        color: w.excluded ? muted : Colors.white,
                      ),
                      label(
                        '${w.done} из ${w.planned}${w.excluded ? ' · исключена' : ''}',
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
    colors: AppColors.calendarGradient,
  );
}
