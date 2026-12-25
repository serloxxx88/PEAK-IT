import 'dart:typed_data';
import '../domain/backup.dart';
import '../ui.dart';
import 'plans.dart';
import 'workout.dart';
import 'athlete.dart';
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

Widget avatar(int i) => CircleAvatar(
  radius: 26,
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
  const _RecordText(this.text, {required this.size, this.bold = false});
  final String text;
  final double size;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final lineHeight = MediaQuery.textScalerOf(context).scale(size) * 1.2;
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: size,
        height: 1.2,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        shadows: _recordShadows,
        foreground: Paint()
          ..shader = AppColors.value.createShader(
            Rect.fromLTWH(0, 0, 1, lineHeight),
          ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.peak, required this.onEdit});
  final WeightRecord? peak;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final score = store.score;
      final login = store.profile?.login;
      final stacked =
          (constraints.maxWidth < 338 ||
          (login?.length ?? 0) > 11 ||
          MediaQuery.textScalerOf(context).scale(14) > 16);
      final identity = Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                avatar(diary.avatar),
                if (score != null)
                  Positioned(
                    left: -5,
                    top: -5,
                    child: levelIcon(score.rank, size: 22),
                  ),
              ],
            ),
            gap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    login ?? (diary.name.isEmpty ? 'Мой профиль' : diary.name),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  gap(4),
                  if (score == null)
                    InkWell(
                      onTap: () => push(context, const RatingPage()),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Включить рейтинг',
                          style: TextStyle(color: orange),
                        ),
                      ),
                    )
                  else
                    label('${grouped(score.r)} ELO', size: 15),
                ],
              ),
            ),

            const Padding(
              padding: EdgeInsets.only(left: 8),
              child: Icon(Icons.edit_outlined, color: muted, size: 19),
            ),
          ],
        ),
      );
      final record = peak;
      final right = record == null
          ? Padding(
              padding: const EdgeInsets.all(10),
              child: label(
                'Завершите тренировку с весом для первого рекорда',
                align: TextAlign.center,
              ),
            )
          : _record(record);
      return box(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 118),
          child: stacked
              ? Column(children: [identity, const Divider(), right])
              : IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(flex: 54, child: identity),
                      const VerticalDivider(
                        width: 1,
                        indent: 20,
                        endIndent: 20,
                      ),
                      Expanded(flex: 46, child: right),
                    ],
                  ),
                ),
        ),
        padding: 0,
        tap: onEdit,
        colors: AppColors.elevated,
      );
    },
  );

  Widget _record(WeightRecord record) => Stack(
    alignment: Alignment.center,
    clipBehavior: Clip.none,
    children: [
      // Pixso exports preserve the 75% opacity. The pedestal
      // is already cropped at the right edge of the mask.
      Positioned(
        bottom: 0,
        width: 156,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Image.asset(
            'design/assets/profile/pedestal.png',
            width: 240,
            excludeFromSemantics: true,
          ),
        ),
      ),
      Positioned(
        bottom: 15.58,
        width: 98,
        child: Image.asset(
          'design/assets/profile/laurel.png',
          excludeFromSemantics: true,
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            label(
              'Последний рекорд',
              size: 12,
              bold: true,
              align: TextAlign.center,
            ),
            gap(5),
            _RecordText(diary.weight(record.grams), size: 22, bold: true),
            _RecordText(record.exercise.name, size: 13),
          ],
        ),
      ),
    ],
  );
}

Widget _rowGroup(List<Widget> rows, {double indent = 18}) =>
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
      if (kind == 'restore' || kind == 'previous') {
        final Journal imported;
        if (kind == 'previous') {
          final db = await local.invokeMapMethod<String, dynamic>(
            'previous',
            store.profile!.id,
          );
          if (db == null) {
            hint('Защитной копии пока нет');
            return;
          }
          imported = store.decode(
            db['meta'],
            List<String>.from(db['sessions']),
          );
        } else {
          final bytes = await local.invokeMethod<Uint8List>('file');
          if (bytes == null) return;
          imported = restore(bytes);
        }
        if (!context.mounted) return;
        replay(imported, store.groups, today());
        if (!await confirm(
          context,
          'Профиль: ${imported.name.isEmpty ? "Без имени" : imported.name}\nТренировок: ${imported.history.length}\nЗамеров: ${imported.body.length}\nПрограмм: ${imported.visiblePlans.length}\nЧерновиков программ: ${imported.planDrafts.length}\nЧерновик тренировки: ${imported.draft == null ? "нет" : "есть"}\n\nПолностью заменить текущий дневник? Предыдущая версия сохранится на устройстве до следующего восстановления.',
          yes: 'Заменить',
        )) {
          return;
        }
        if (await store.change((_) {}, replace: imported)) {
          hint('Дневник восстановлен');
        }
        return;
      }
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
      hint(
        kind == 'restore' || kind == 'previous'
            ? 'Не удалось прочитать копию. Проверьте формат, версию и целостность ZIP.'
            : 'Не удалось сохранить файл. Проверьте место и доступ к папке.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => live(() {
    final day = today(), paused = diary.stopped(day);
    return page('Настройки', [
      gap(4),
      title('Оформление'),
      gap(12),
      _rowGroup([
        actionRow(
          'Фон',
          () => push(context, const BackgroundSettings()),
          height: 57,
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
          height: 57,
          leading: const Icon(Icons.water_drop_outlined, color: muted),
        ),
      ], indent: 56),
      gap(5),
      section('Единицы массы'),
      Row(
        children: [
          for (final lb in [false, true]) ...[
            if (lb) gap(8),
            Expanded(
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
                    foregroundColor: diary.lb == lb ? orange : AppColors.text,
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
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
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
      gap(12),
      section('Таймер отдыха'),
      _rowGroup([
        SwitchListTile(
          title: const Text('После рабочего подхода'),
          value: diary.auto,
          onChanged: (v) => store.change((j) => j.auto = v),
        ),
        item(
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
          tail: label(
            diary.rest < 3600
                ? clock(diary.rest).substring(3)
                : clock(diary.rest),
          ),
        ),
        SwitchListTile(
          title: const Text('Звук'),
          value: diary.sound,
          onChanged: (v) => store.change((j) => j.sound = v),
        ),
        SwitchListTile(
          title: const Text('Вибрация'),
          subtitle: store.profile?.login == null
              ? null
              : const Text('При входе и в конце отдыха'),
          value: diary.vibrate,
          onChanged: (v) async {
            final profile = store.profile;
            if (await store.change((j) => j.vibrate = v) &&
                profile?.login != null &&
                profile == store.profile &&
                context.mounted &&
                ModalRoute.of(context)?.isCurrent == true) {
              await sunriseHaptics(v);
            }
          },
        ),
      ]),
      gap(10),
      label(
        'Отсчёт сохраняется при выходе. Сигнал звучит при активном приложении.',
      ),
      section('Пауза в тренировках'),
      _rowGroup([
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
        ),
      ]),
      section('Личные данные'),
      _rowGroup([
        item(
          'Резервная копия',
          () => file(context, 'backup'),
          sub: 'Весь дневник · ZIP',
          icon: Icons.save_outlined,
        ),
        item(
          'Восстановить из копии',
          () => file(context, 'restore'),
          icon: Icons.settings_backup_restore,
        ),
        item(
          'Вернуть предыдущий дневник',
          () => file(context, 'previous'),
          sub: 'Защитная копия перед последним восстановлением',
          icon: Icons.undo,
        ),
        item(
          'Экспорт в CSV',
          () => file(context, 'csv'),
          sub: 'Тренировки, подходы и замеры · ZIP',
          icon: Icons.table_chart_outlined,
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
    ]);
  });
}

class Guide extends StatelessWidget {
  const Guide({super.key});
  @override
  Widget build(BuildContext context) => page('Справочник', [
    _rowGroup([
      item('Упражнения и оборудование', () => push(context, const Library())),
      item('Как устроен рейтинг', () => push(context, const RatingPage())),
    ]),
    gap(16),
    _rowGroup([
      for (final e in const {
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
        'Упражнения и рейтинг':
            'Новые подходы учитываются в статистике и рекордах. Силовые очки за них пока не начисляются.',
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
