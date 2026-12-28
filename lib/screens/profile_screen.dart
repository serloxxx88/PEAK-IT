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
      final ratingText = switch (sport) {
        null => score == null ? 'Включить рейтинг' : null,
        SportScore(elo: final elo?) => '${grouped(elo)} ELO',
        SportScore(collected: 0) => null,
        _ => 'Собрано ${sport.collected} из 4',
      };
      const detailStyle = TextStyle(fontSize: 14);
      // Allow the identity column to grow beyond 54% for wider names.
      final fixedWidth = leading + avatarSize + avatarGap + 4 + 19 + trailing;
      final nameWidth = textWidth(context, name, nameStyle).ceilToDouble();
      final actionWidth = ratingText != null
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
          ratingText != null ? trailing : 14,
          trailing,
          ratingText != null ? 0 : 14,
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
      final identity = ratingText == null
          ? InkWell(onTap: onEdit, child: details)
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
      final right = record == null
          ? recordContent
          : Semantics(
              label: 'Открыть тренировку с рекордом',
              button: true,
              child: InkWell(
                onTap: () => push(
                  context,
                  Summary(record.session.id, source: record.entry),
                ),
                child: recordContent,
              ),
            );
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

        radius: 20,
        gradient: AppColors.softLight,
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

String _pauseNotice(Day day, Day until) {
  final next = store.previewPause(day, until);
  final current = store.sport;
  final elo = current == null ? store.score?.r : current.elo;
  final count = current?.collected;
  final days = current?.days;
  return [
    'Пауза с ${stamp(day)} по ${stamp(until)} включительно.',
    'Учёт возобновится ${stamp(until + 1)}. Тренировки сохранятся.',
    if (diary.usesV4)
      'В эти дни нет наград и штрафов за занятия. Сроки силы приостановятся. Дисциплина и кварталы продолжат меняться по календарю.'
    else if (diary.current != null)
      'На время паузы очки и сроки будут заморожены.',
    if (count != next.collected)
      'Направления $count из 4 → ${next.collected} из 4',
    if (elo != next.elo) 'ELO · ${elo ?? "—"} → ${next.elo ?? "—"}',
    if (days?.season != next.season) 'Сезон · ${days!.season} → ${next.season}',
    if (days?.personal != next.personal)
      'Личный баланс · ${days!.personal} → ${next.personal}',
    if (days?.streak != next.streak) 'Серия · ${days!.streak} → ${next.streak}',
    for (final id in next.lost) 'Будет отозвано достижение „${awards[id]}“',
  ].join('\n');
}

Future<void> _togglePause(BuildContext context) async {
  final owner = store.profile;
  final day = today();
  if (diary.stopped(day)) {
    if (await confirm(context, 'Возобновить учёт с сегодняшнего дня?') &&
        owner == store.profile &&
        today() == day &&
        diary.stopped(day)) {
      await store.change((j) {
        j.breaks.remove(day);
        j.breaks.updateAll((k, v) => k < day && v >= day ? day - 1 : v);
      });
    }
    return;
  }
  final until = await pickDay(
    context,
    day + 6,
    min: day,
    max: day + 365,
    prompt: 'До какого дня включительно?',
  );
  if (until == null) return;
  while (context.mounted && owner == store.profile && !diary.stopped(today())) {
    final start = today();
    if (until < start || until > start + 365) {
      hint('Дата изменилась. Выберите последний день паузы заново.');
      return;
    }
    final notice = _pauseNotice(start, until);
    if (!context.mounted ||
        !await confirm(context, notice, yes: 'Включить паузу') ||
        owner != store.profile ||
        !context.mounted ||
        diary.stopped(today())) {
      return;
    }
    if (today() != start || notice != _pauseNotice(start, until)) continue;
    if (!await store.change((j) => j.breaks[start] = until) ||
        owner != store.profile) {
      return;
    }
    // Only undo this exact pause. Keep later edits to sessions and measurements.
    final active = diary;
    messages.currentState
      ?..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Пауза включена'),
          action: SnackBarAction(
            label: 'Отменить',
            onPressed: () {
              if (owner == store.profile &&
                  active == diary &&
                  today() == start &&
                  diary.breaks[start] == until) {
                store.change((j) => j.breaks.remove(start));
              }
            },
          ),
        ),
      );
    return;
  }
}

class Settings extends StatelessWidget {
  const Settings({super.key, this.showRest = false, this.showPause = false});
  final bool showRest, showPause;
  Future<void> file(BuildContext context, String kind) async {
    final owner = store.profile;
    final active = diary;
    try {
      if (!await confirm(
        context,
        '${kind == 'csv' ? 'Таблицы тренировок, подходов и замеров. ' : ''}Файл содержит личные данные без шифрования. Сохраните его в надёжном месте.',
        yes: 'Выбрать папку',
      )) {
        return;
      }
      if (store.profile != owner || diary != active || !context.mounted) return;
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
    final signals = [
      if (diary.sound) 'звук',
      if (diary.vibrate) 'вибрация',
    ].join(' и ');
    final compact = MediaQuery.sizeOf(context).height < 850;
    final appearanceHeight = compact ? 50.0 : 57.0;
    final highContrast = MediaQuery.highContrastOf(context);
    Widget settingSwitch(
      String name,
      bool enabled,
      ValueChanged<bool>? change, {
      IconData? icon,
      String? detail,
    }) => SwitchListTile(
      secondary: icon == null ? null : Icon(icon, color: muted),
      minTileHeight: icon == null ? null : appearanceHeight,
      minLeadingWidth: 24,
      title: Text(
        name,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
      subtitle: detail == null ? null : label(detail, size: 13),
      contentPadding: const EdgeInsets.only(left: 16, right: 10),
      visualDensity: compact && icon == null ? VisualDensity.compact : null,
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
            : null,
      ),
      value: enabled,
      onChanged: change,
    );
    return page('Настройки', [
      if (!showRest && !showPause) ...[
        section('Оформление', top: 0, bottom: compact ? Space.small : 11),
        groupRows(
          [
            actionRow(
              'Фон',
              () => push(context, const BackgroundSettings()),
              height: appearanceHeight,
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
              height: appearanceHeight,
              leading: const Icon(Icons.water_drop_outlined, color: muted),
            ),
            settingSwitch(
              'Обводка карточек',
              highContrast || diary.cardOutlines,
              highContrast
                  ? null
                  : (v) => store.change((j) => j.cardOutlines = v),
              icon: Icons.crop_square_rounded,
              detail: highContrast
                  ? 'Всегда видна при высокой контрастности'
                  : null,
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
                          side: BorderSide(
                            color: diary.lb == lb ? orange : line,
                          ),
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
      ],
      if (!showPause) ...[
        section('Таймер отдыха', top: compact ? 18 : 31),
        groupRows([
          settingSwitch(
            'После рабочего подхода',
            diary.auto,
            (v) => store.change((j) => j.auto = v),
          ),
          actionRow(
            'Длительность',
            () {
              final input = TextEditingController(text: '${diary.rest}');
              String? error;
              String? validateRest() {
                final s = input.text.trim();
                if (s.isEmpty) return 'Введите время отдыха в секундах';
                final sec = int.tryParse(s, radix: 10);
                if (sec == null) return 'Введите целое число секунд';
                if (sec == 0) {
                  return 'Чтобы отключить отдых, выключите «После рабочего подхода»';
                }
                return sec < 5 || sec > 3600 ? 'От 5 до 3 600 секунд' : null;
              }

              var submitted = false;
              sheet<void>(
                context,
                'Время отдыха',
                (c, update) => [
                  field(
                    input,
                    'Секунды',
                    number: true,
                    onChange: (_) {
                      if (submitted) {
                        error = validateRest();
                        update();
                      }
                    },
                  ),
                  if (error != null) label(error!, color: red),
                  gap(),
                  action('Сохранить', () async {
                    submitted = true;
                    error = validateRest();
                    if (error != null) {
                      update();
                      return;
                    }
                    final sec = int.parse(input.text.trim(), radix: 10);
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
          settingSwitch(
            'Звук',
            diary.sound,
            (v) => store.change((j) => j.sound = v),
          ),
          settingSwitch(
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
          'Отсчёт сохраняется при выходе. ${signals.isEmpty ? 'Без звука и вибрации' : 'В открытом приложении — $signals'}.',
        ),
      ],
      if (!showRest) ...[
        heading('Пауза в тренировках', '', top: compact ? 10 : 18),
        groupRows([
          item(
            paused
                ? 'Закончить паузу'
                : diary.usesV4
                ? 'Включить паузу'
                : 'Приостановить рейтинг',
            () => _togglePause(context),
            sub: paused
                ? 'До ${stamp(diary.breaks.entries.firstWhere((e) => e.key <= day && e.value >= day).value)} включительно'
                : 'С сегодняшнего дня, ${stamp(day)}',
            icon: Icons.pause_circle_outline,
            horizontalPadding: Space.page,
          ),
        ], colors: AppColors.calendarGradient),
      ],
      if (!showRest && !showPause) ...[
        section('Личные данные'),
        _rowGroup([
          item(
            'Резервная копия',
            () => file(context, 'backup'),
            sub: 'Весь дневник для восстановления',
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
            'Выгрузить таблицы',
            () => file(context, 'csv'),
            sub: 'CSV в архиве\u00a0ZIP',
            icon: Icons.table_chart_outlined,
            horizontalPadding: Space.page,
          ),
        ], indent: 56),
        gap(18),
        _rowGroup([
          item(
            'Удалить все данные',
            () async {
              final owner = store.profile;
              final active = diary;
              if (owner == null || store.saving) return;
              final name = owner.login == null ? 'гостя' : '„${owner.login}“';
              final selected = await sheet<String>(
                context,
                'Удалить данные дневника $name?',
                (c, _) => [
                  label(
                    'Будут удалены профиль дневника, история, замеры, программы, черновики и внутренняя защитная копия.',
                  ),
                  gap(Space.small),
                  label(
                    'Восстановить без внешней копии не получится',
                    color: red,
                    bold: true,
                  ),
                  gap(),
                  action('Создать резервную копию', () => close(c, 'backup')),
                  gap(Space.small),
                  action('Отмена', () => close(c)),
                  gap(Space.small),
                  action(
                    'Удалить всё',
                    () => close(c, 'delete'),
                    background: const Color(0xff9a2427),
                  ),
                ],
              );
              if (owner != store.profile ||
                  active != diary ||
                  !context.mounted) {
                return;
              }
              if (selected == 'backup') {
                await file(context, 'backup');
                return;
              }
              if (selected == 'delete' &&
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
      ],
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
        () => push(context, ratingRules()),
        horizontalPadding: Space.page,
      ),
    ]),
    gap(16),
    _rowGroup([
      item(
        'Таймер отдыха',
        () => push(context, const Settings(showRest: true)),
        horizontalPadding: Space.page,
      ),
      item(
        'Пауза в тренировках',
        () => push(context, const Settings(showPause: true)),
        horizontalPadding: Space.page,
      ),
      ExpansionTile(
        title: Text(
          diary.usesSport ? 'Очки за тренировки' : 'ELO за тренировки',
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: label(
              diary.usesSport
                  ? 'В первый свободный день 3 рабочих подхода дают 15 очков сезона.'
                  : 'В первый свободный день 3 рабочих подхода дают 15 ELO.',
            ),
          ),
          ExpansionTile(
            title: const Text('Условия и исключения'),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: label(
                  diary.usesSport ? sportTrainingRules : eloTrainingRules,
                ),
              ),
            ],
          ),
        ],
      ),
      for (final e in {
        'Как начать':
            'Нажмите «Начать тренировку» на главной или выберите программу в профиле. Укажите рабочие подходы и завершите запись. Черновик сохраняется после подтверждения действий.',
        'Когда засчитывается план':
            'В плане 8 подходов. Для зачёта нужно 5. Из 11 нужно 7. Минимум — 60% с округлением вверх. Замена упражнения в плане засчитывается. Дополнительные подходы одного упражнения не заменяют другое.',
        'Рабочий подход':
            'Группа повторов с выбранной нагрузкой. Отмечайте разминку отдельно. Записывайте суммарный вес гантелей в парных упражнениях и вес одной гантели в односторонних.',
        'Свой вес и помощь':
            'В отжиманиях и подтягиваниях введите только дополнительный груз. В гравитроне укажите противовес. Эти форматы не входят в тоннаж.',
        'Расчётный 1ПМ':
            'Оценка максимума на одно повторение по формуле Эпли для 2–10 повторов. Зависит от техники и запаса повторов. Не требует проверки максимальным весом.',
        'Тоннаж и плотность':
            'Тоннаж — сумма произведений внешнего веса на повторения. Плотность делит этот объём на минуты занятий с внешней нагрузкой. Это не оценка роста мышц.',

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
