import 'dart:math' as math;

import 'restore_diary.dart';
import '../domain/backup.dart';
import '../ui.dart';
import 'plans.dart';
import 'workout.dart';
import 'athlete.dart';
import 'sport_rating.dart';
import 'calculators.dart';
import 'glass_settings.dart';
import 'access.dart';

const avatars = [
  Icons.bolt,
  Icons.fitness_center,
  Icons.local_fire_department,
  Icons.landscape,
  Icons.rocket_launch,
  Icons.sports_martial_arts,
];
const _avatarNames = [
  'Молния',
  'Гантель',
  'Огонь',
  'Гора',
  'Ракета',
  'Единоборства',
];

Widget avatar(int i, {double radius = 26}) => CircleAvatar(
  radius: radius,
  backgroundColor: AppColors.yellow,
  child: Icon(avatars[i], color: Colors.black, size: 28),
);

// The SVG export uses sigma = Pixso radius / 3. Flutter converts a Shadow
// radius to sigma internally, so invert that conversion for the record text.
final _recordShadows = [
  for (final factor in [1, 2, 7, 14, 24, 42])
    Shadow(
      color: const Color(0xFF575757),
      blurRadius: (2.16410160065 * factor / 3 - .5) / .57735,
    ),
];

class _RecordText extends StatelessWidget {
  const _RecordText(this.text, {required this.size, this.isWeight = false});
  final String text;
  final double size;
  final bool isWeight;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final lineHeight = scaler.scale(size) * 1.2;
    // Measure the value on one line before IntrinsicHeight sizes the card.
    final fit = isWeight && scaler.scale(14) <= 16;
    final label = Text(
      text,
      textAlign: TextAlign.center,
      softWrap: !fit,
      style: TextStyle(
        fontSize: size,
        height: 1.2,
        fontWeight: isWeight ? FontWeight.w700 : FontWeight.w400,
        shadows: _recordShadows,
        foreground: Paint()
          ..shader = AppColors.value.createShader(
            Rect.fromLTWH(0, 0, 1, lineHeight),
          ),
      ),
    );
    return fit ? FittedBox(fit: BoxFit.scaleDown, child: label) : label;
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.peak, required this.onEdit});
  final WeightRecord? peak;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final sport = store.sport;
      final score = sport == null ? store.score : null;
      final rank = sport?.rank ?? score?.rank;
      final compact = MediaQuery.sizeOf(context).height < 840;
      final name =
          store.profile?.login ??
          (diary.name.isEmpty ? 'Мой профиль' : diary.name);
      final wide = constraints.maxWidth >= 360;
      final compactIdentity = !wide && score == null;
      final avatarSize = compactIdentity ? 42.0 : 52.0;
      final nameStyle = TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: compactIdentity
            ? 16
            : wide
            ? 20
            : 18,
      );
      final leading = score == null
          ? Space.small
          : wide
          ? 19.0
          : Space.field;
      final trailing = compactIdentity ? Space.inset : Space.small;
      final avatarGap = wide && score != null ? Space.field : Space.small;
      final ratingText = sport == null
          ? 'Включить рейтинг'
          : sport.elo == null
          ? 'Собрано ${sport.collected} из 4'
          : '${grouped(sport.elo!)} ELO';
      const detailStyle = TextStyle(fontSize: 14);
      // Allow the identity column to grow beyond 54% for wider names.
      final fixedWidth = leading + avatarSize + avatarGap + 4 + 19 + trailing;
      final nameWidth = textWidth(context, name, nameStyle).ceilToDouble();
      final actionWidth = score == null
          ? textWidth(context, ratingText, detailStyle) + 2 * Space.small
          : 0.0;
      final columns = constraints.maxWidth - 1;
      final recordWidth =
          textWidth(context, 'Последний рекорд', detailStyle) + 2 * Space.inset;
      final identityWidth = math.max(
        columns * .54,
        math.max(fixedWidth + nameWidth, actionWidth),
      );
      final stacked =
          constraints.maxWidth < 320 ||
          identityWidth + recordWidth > columns ||
          MediaQuery.textScalerOf(context).scale(14) > 16;
      final details = Padding(
        padding: EdgeInsets.fromLTRB(
          leading,
          score == null ? trailing : 14,
          trailing,
          score == null ? 0 : 14,
        ),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                avatar(diary.avatar, radius: avatarSize / 2),
                if (rank != null)
                  Positioned(
                    left: -5,
                    top: -5,
                    child: levelIcon(rank, size: 22),
                  ),
              ],
            ),
            gap(avatarGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name, style: nameStyle),
                  if (score != null) ...[
                    gap(Space.inset),
                    label('${grouped(score.r)} ELO', size: 15),
                  ],
                ],
              ),
            ),

            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(Icons.edit_outlined, color: muted, size: 19),
            ),
          ],
        ),
      );
      final identity = score != null
          ? details
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(onTap: onEdit, child: details),
                InkWell(
                  onTap: () => push(context, const RatingPage()),
                  child: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(minHeight: Space.touch),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.small,
                    ),
                    child: label(
                      ratingText,
                      color: orange,
                      align: TextAlign.center,
                    ),
                  ),
                ),
              ],
            );
      final record = peak;
      final recordContent = record == null
          ? Padding(
              padding: const EdgeInsets.all(10),
              child: label(
                'Завершите тренировку с весом для первого рекорда',
                align: TextAlign.center,
              ),
            )
          : _record(record, compact);
      final right = score == null
          ? InkWell(onTap: onEdit, child: recordContent)
          : recordContent;
      return box(
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: compact ? 96 : 118),
          child: stacked
              ? Column(children: [identity, const Divider(), right])
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: identityWidth,
                        child: Center(child: identity),
                      ),
                      const VerticalDivider(
                        width: 1,
                        indent: 20,
                        endIndent: 20,
                      ),
                      Expanded(
                        child: record == null ? Center(child: right) : right,
                      ),
                    ],
                  ),
                ),
        ),
        padding: 0,
        tap: score == null ? null : onEdit,
        radius: 20,
        colors: AppColors.ratingGradient,
      );
    },
  );

  Widget _record(WeightRecord record, bool compact) => Stack(
    alignment: Alignment.center,
    clipBehavior: Clip.none,
    children: [
      // Centre the visible artwork, excluding the transparent export margins.
      Positioned(
        bottom: 0,
        width: 240,
        child: Transform.translate(
          offset: const Offset(-22, 0),
          child: Image.asset(
            'design/assets/profile/pedestal.png',
            width: 240,
            excludeFromSemantics: true,
          ),
        ),
      ),
      Positioned(
        bottom: compact ? 8 : 15.58,
        width: compact ? 150 : 180,
        child: Image.asset(
          'design/assets/profile/laurel.png',
          excludeFromSemantics: true,
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(4, 9, 4, compact ? 12 : 25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            label('Последний рекорд', size: 14, align: TextAlign.center),
            gap(compact ? 4 : 9),
            _RecordText(diary.weight(record.grams), size: 23, isWeight: true),
            gap(compact ? 2 : 6),
            _RecordText(record.exercise.name, size: 13),
          ],
        ),
      ),
    ],
  );
}

Widget _rowGroup(List<Widget> rows, {double indent = Space.page}) =>
    groupRows(rows, indent: indent);

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  void edit(BuildContext context) {
    final login = store.profile?.login;
    var name = diary.name;
    var index = diary.avatar;
    sheet<void>(
      context,
      'Мой профиль',
      (c, update) => [
        if (login == null)
          TextFormField(
            initialValue: name,
            decoration: const InputDecoration(labelText: 'Имя'),
            onChanged: (value) => name = value,
          )
        else ...[
          label('Ник и логин', size: 13),
          gap(4),
          title(login),
        ],
        gap(18),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 10,
          children: [
            for (var i = 0; i < avatars.length; i++)
              Semantics(
                label: _avatarNames[i],
                selected: index == i,
                button: true,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    index = i;
                    update();
                  },
                  child: Opacity(
                    opacity: i == index ? 1 : .4,
                    child: avatar(i),
                  ),
                ),
              ),
          ],
        ),
        gap(20),
        action('Сохранить', () async {
          if (await store.change((j) {
                if (login == null) j.name = name.trim();
                j.avatar = index;
              }) &&
              c.mounted) {
            close(c);
          }
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => live(() {
    final peak = heaviestLift(diary.history);
    return tab(
      'Профиль',
      [
        _ProfileCard(peak: peak, onEdit: () => edit(context)),
        for (final (heading, links) in const [
          (
            'Тренировки',
            [
              ('Программы', Icons.layers_outlined, Programs()),
              ('Каталог упражнений', Icons.fitness_center_rounded, Library()),
              ('История', Icons.history, History()),
            ],
          ),
          (
            'Прогресс',
            [
              ('Замеры', Icons.straighten, Measurements()),
              ('Рейтинг', Icons.workspace_premium_outlined, RatingPage()),
              (
                'Рекорды и достижения',
                Icons.emoji_events_outlined,
                Achievements(),
              ),
            ],
          ),
        ]) ...[
          section(heading),
          groupRows([
            for (final (name, icon, screen) in links)
              actionRow(
                name,
                () => push(context, screen),
                height: 48,
                leading: Icon(icon, color: muted, size: 21),
              ),
          ], indent: 55),
        ],
        gap(18),
        const _ProfileTools(),
        gap(20),
        if (store.profile case final profile?) ...[
          gap(8),
          box(
            padding: 0,
            item(
              profile.login == null
                  ? 'Войти или создать аккаунт'
                  : 'Выйти из аккаунта',
              () => switchProfile(context),
              icon: profile.login == null ? Icons.login : Icons.logout,
              sub: profile.login ?? 'Дневник без аккаунта',
            ),
          ),
        ],
      ],
      footer: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Text(
          store.appVersion ?? 'PEAK-IT',
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, fontSize: 12, letterSpacing: .5),
        ),
      ),
    );
  });
}

class _ProfileTools extends StatelessWidget {
  const _ProfileTools();

  static const links = [
    ('Справочник', Icons.menu_book_outlined, Guide()),
    ('Калькуляторы', Icons.calculate_outlined, Calculators()),
    ('Настройки', Icons.tune, Settings()),
  ];

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14);
    if (scale > 16 && scale * 24 > MediaQuery.sizeOf(context).width) {
      return groupRows([
        for (final (name, icon, screen) in links)
          actionRow(
            name,
            () => push(context, screen),
            leading: Icon(icon, size: 22, color: muted),
          ),
      ], indent: 55);
    }
    return box(
      Row(
        children: [
          for (final (i, (name, icon, screen)) in links.indexed) ...[
            if (i > 0)
              const SizedBox(height: 40, child: VerticalDivider(width: 1)),
            Expanded(
              child: InkWell(
                onTap: () => push(context, screen),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 3,
                  ),
                  child: Column(
                    children: [
                      Icon(icon, color: muted, size: 22),
                      gap(5),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: label(
                          name,
                          size: 14,
                          color: AppColors.text,
                          align: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      padding: 0,
    );
  }
}

class Settings extends StatelessWidget {
  const Settings({super.key});
  Future<void> file(BuildContext context, String kind) async {
    try {
      if (!await confirm(
        context,
        'Файл содержит личные данные без шифрования. Сохраните его в надёжном месте.',
        yes: 'Выбрать папку',
      )) {
        return;
      }
      final bytes = kind == 'csv' ? exportCsv(diary) : backup(diary);
      final ok = await local.invokeMethod<bool>('file', {
        'bytes': bytes,
        'name': 'PEAK-IT-${stamp(today())}-$kind.zip',
      });
      if (ok == true) hint('Файл сохранён');
    } catch (e) {
      hint('Не удалось сохранить файл. Проверьте место и доступ к папке.');
    }
  }

  @override
  Widget build(BuildContext context) => live(() {
    final day = today(), paused = diary.stopped(day);
    final compact = MediaQuery.sizeOf(context).height < 850;
    Widget timerSwitch(
      String name,
      bool enabled,
      ValueChanged<bool> change, {
      String? detail,
    }) => SwitchListTile(
      title: Text(
        name,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
      subtitle: detail == null ? null : label(detail, size: 13),
      contentPadding: const EdgeInsets.only(left: 16, right: 10),
      visualDensity: compact ? VisualDensity.compact : null,
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
            : null,
      ),
      value: enabled,
      onChanged: change,
    );
    return page('Настройки', [
      section('Оформление', top: 0, bottom: compact ? Space.small : 11),
      groupRows(
        [
          actionRow(
            'Фон',
            () => push(context, const BackgroundSettings()),
            height: compact ? 50 : 57,
            leading: const Icon(Icons.landscape_outlined, color: muted),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                label(diary.background.title),
                gap(8),
                const Icon(Icons.chevron_right_rounded, color: muted),
              ],
            ),
          ),
          actionRow(
            'Liquid Glass',
            () => push(context, const GlassSettings()),
            height: compact ? 50 : 57,
            leading: const Icon(Icons.water_drop_outlined, color: muted),
          ),
        ],
        indent: 56,
        colors: AppColors.calendarGradient,
      ),
      section('Единицы массы', top: compact ? 18 : 26),
      LayoutBuilder(
        builder: (context, constraints) {
          final half = (constraints.maxWidth - 8) / 2;
          const style = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
          // Both options must fit with the checkmark, gap and button padding.
          final stacked =
              textWidth(context, 'Килограммы', style) + 19 + 8 + 12 > half;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final lb in [false, true])
                SizedBox(
                  width: stacked ? constraints.maxWidth : half,
                  child: Semantics(
                    selected: lb == diary.lb,
                    child: OutlinedButton(
                      onPressed: () => store.change((j) => j.lb = lb),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                        side: BorderSide(color: diary.lb == lb ? orange : line),
                        foregroundColor: diary.lb == lb
                            ? orange
                            : AppColors.text,
                        backgroundColor: diary.lb == lb
                            ? const Color(0xff3d2418)
                            : AppColors.field,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (lb == diary.lb) ...[
                            const Icon(Icons.check, size: 19),
                            gap(8),
                          ],
                          Flexible(
                            child: Text(
                              lb ? 'Фунты' : 'Килограммы',
                              style: style,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      section('Таймер отдыха', top: compact ? 18 : 31),
      groupRows([
        timerSwitch(
          'После рабочего подхода',
          diary.auto,
          (v) => store.change((j) => j.auto = v),
        ),
        actionRow(
          'Длительность',
          () {
            final input = TextEditingController(text: '${diary.rest}');
            String? error;
            sheet<void>(
              context,
              'Время отдыха',
              (c, update) => [
                field(input, 'Секунды', number: true),
                if (error != null) label(error!, color: red),
                gap(),
                action('Сохранить', () async {
                  final sec = int.tryParse(input.text) ?? 0;
                  if (sec < 5 || sec > 3600) {
                    error = 'От 5 до 3600 секунд';
                    update();
                    return;
                  }
                  if (await store.change((j) => j.rest = sec) && c.mounted) {
                    close(c);
                  }
                }),
              ],
            );
          },
          height: compact ? 48 : 55,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              label(
                diary.rest < 3600
                    ? clock(diary.rest).substring(3)
                    : clock(diary.rest),
                size: 15,
              ),
              gap(12),
              const Icon(Icons.chevron_right_rounded, size: 19, color: muted),
            ],
          ),
        ),
        timerSwitch(
          'Звук',
          diary.sound,
          (v) => store.change((j) => j.sound = v),
        ),
        timerSwitch(
          'Вибрация',
          diary.vibrate,
          (v) async {
            final profile = store.profile;
            if (await store.change((j) => j.vibrate = v) &&
                profile?.login != null &&
                profile == store.profile &&
                context.mounted &&
                ModalRoute.of(context)?.isCurrent == true) {
              await sunriseHaptics(v);
            }
          },
          detail: store.profile?.login == null
              ? null
              : 'При входе и в конце отдыха',
        ),
      ], colors: AppColors.calendarGradient),
      gap(10),
      label(
        'Отсчёт сохраняется при выходе. Сигнал звучит при активном приложении.',
      ),
      heading('Пауза в тренировках', '', top: compact ? 10 : 18),
      groupRows([
        item(
          paused ? 'Закончить паузу' : 'Приостановить рейтинг',
          () async {
            if (paused) {
              if (await confirm(
                context,
                'Возобновить учёт с сегодняшнего дня?',
              )) {
                await store.change((j) {
                  j.breaks.removeWhere((k, v) => k == day);
                  j.breaks.updateAll((k, v) => v >= day ? day - 1 : v);
                });
              }
              return;
            }
            final until = await pickDay(
              context,
              day + 6,
              min: day,
              max: day + 365,
            );
            if (until == null || !context.mounted) return;
            if (await confirm(
              context,
              'Заморозить очки и сроки с сегодняшнего дня по ${stamp(until)} включительно? Записи в дневнике останутся доступны.',
            )) {
              await store.change((j) => j.breaks[day] = until);
            }
          },
          sub: paused
              ? 'До ${stamp(diary.breaks.values.firstWhere((v) => v >= day))} включительно'
              : 'Отдых, болезнь или поездка',
          icon: Icons.pause_circle_outline,
          horizontalPadding: Space.page,
        ),
      ], colors: AppColors.calendarGradient),
      section('Личные данные'),
      _rowGroup([
        item(
          'Резервная копия',
          () => file(context, 'backup'),
          sub: 'Весь дневник · ZIP',
          icon: Icons.save_outlined,
          horizontalPadding: Space.page,
        ),
        item(
          'Восстановить из копии',
          () => restoreDiary(context),
          icon: Icons.settings_backup_restore,
          horizontalPadding: Space.page,
        ),
        item(
          'Вернуть предыдущий дневник',
          () => restoreDiary(context, previous: true),
          sub: 'Защитная копия перед последним восстановлением',
          icon: Icons.undo,
          horizontalPadding: Space.page,
        ),
        item(
          'Экспорт в CSV',
          () => file(context, 'csv'),
          sub: 'Тренировки, подходы и замеры · ZIP',
          icon: Icons.table_chart_outlined,
          horizontalPadding: Space.page,
        ),
      ], indent: 56),
      gap(18),
      _rowGroup([
        item(
          'Удалить все данные',
          () async {
            if (await confirm(
                  context,
                  'Профиль, история, черновик, замеры, программы и внутренняя защитная копия будут удалены. Чтобы сохранить их, отмените действие и создайте резервную копию.',
                  yes: 'Удалить всё',
                ) &&
                await store.change((_) {}, replace: Journal(), reset: true)) {
              hint('Локальные данные удалены');
            }
          },
          color: red,
          icon: Icons.delete_outline,
          horizontalPadding: Space.page,
        ),
      ], indent: 56),
      gap(),
      item(
        ['PEAK-IT', ?store.appVersion].join(' '),
        () => showLicensePage(
          context: context,
          applicationName: 'PEAK-IT',
          applicationVersion: store.appVersion,
        ),
        sub: 'Лицензии компонентов',
      ),
    ], topPadding: compact ? 6 : Space.top);
  });
}

class Guide extends StatelessWidget {
  const Guide({super.key});
  @override
  Widget build(BuildContext context) => page('Справочник', [
    _rowGroup([
      item(
        'Упражнения и оборудование',
        () => push(context, const Library()),
        horizontalPadding: Space.page,
      ),
      item(
        'Как устроен рейтинг',
        () => push(context, const RatingPage()),
        horizontalPadding: Space.page,
      ),
    ]),
    gap(16),
    _rowGroup([
      for (final e in {
        'Как начать':
            'Нажмите «Начать тренировку» на главной или выберите программу в профиле. Укажите рабочие подходы и завершите запись. Черновик сохраняется после подтверждения действий.',
        'План и отдых':
            'В программе задайте дни, упражнения и цели. Зачёт — от 60% запланированных подходов с округлением вверх. Лишние подходы одного упражнения не заменяют другое. Будущий день можно перенести через календарь.',
        'Рабочий подход':
            'Группа повторов с выбранной нагрузкой. Отмечайте разминку отдельно. Записывайте суммарный вес гантелей в парных упражнениях и вес одной гантели в односторонних.',
        'Свой вес и помощь':
            'В отжиманиях и подтягиваниях введите только дополнительный груз. В гравитроне укажите противовес. Эти форматы не входят в тоннаж.',
        'Расчётный 1ПМ':
            'Оценка максимума на одно повторение по формуле Эпли для 2–10 повторов. Зависит от техники и запаса повторов. Не требует проверки максимальным весом.',
        'Тоннаж и плотность':
            'Тоннаж — сумма произведений внешнего веса на повторения. Плотность делит этот объём на минуты занятий с внешней нагрузкой. Это не оценка роста мышц.',
        if (diary.usesSport)
          'Очки за тренировки': sportTrainingRules
        else
          'ELO за тренировки': eloTrainingRules,
        'Упражнения и рейтинг':
            '${diary.usesSport ? sportStrengthRules : eloStrengthRules}\n\nУчитывается фактический вес хотя бы одного полного рабочего повтора без помощи. Цели и сроки подтверждения смотрите в разделе «Рейтинг».',
        'Данные и источники':
            'Локальный дневник. Иллюстрации и описания взяты из атласа PEAK-IT. Источник данных для прежних силовых порогов — OpenPowerlifting, data.openpowerlifting.org.',
      }.entries)
        ExpansionTile(
          title: Text(e.key),
          shape: const Border(),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
              child: label(e.value, size: 15),
            ),
          ],
        ),
    ]),
  ]);
}
