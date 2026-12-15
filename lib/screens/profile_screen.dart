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
          peak != null &&
          (constraints.maxWidth < 320 ||
              (login?.length ?? 0) > 11 ||
              MediaQuery.textScalerOf(context).scale(14) > 16);
      final identity = Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                avatar(diary.avatar),
                if (score != null) levelIcon(score.rank, size: 17),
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
                    maxLines: login == null ? 2 : null,
                    overflow: login == null
                        ? TextOverflow.ellipsis
                        : TextOverflow.visible,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  gap(4),
                  label(
                    score != null
                        ? '${score.r} ELO'
                        : login == null
                        ? 'Изменить профиль'
                        : 'Изменить аватар',
                    size: 13,
                  ),
                ],
              ),
            ),
            if (peak == null || stacked)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.edit_outlined, color: muted, size: 19),
              ),
          ],
        ),
      );
      final record = peak;
      return GlassPanel(
        radius: 14,
        raised: true,
        onTap: onEdit,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: record == null
            ? identity
            : stacked
            ? Column(children: [identity, const Divider(), _record(record)])
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: Center(child: identity)),
                    gap(8),
                    SizedBox(width: 124, child: _record(record)),
                  ],
                ),
              ),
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
        width: 284.35,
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
        width: 120.3,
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
            _RecordText(diary.weight(record.grams), size: 20, bold: true),
            _RecordText(record.exercise.name, size: 11),
          ],
        ),
      ),
    ],
  );
}

Widget _rowGroup(List<Widget> rows, {double indent = 18}) => GlassPanel(
  radius: 14,
  child: Column(
    children: [
      for (final (index, row) in rows.indexed) ...[
        if (index > 0)
          Divider(height: 1, indent: indent, endIndent: 18, thickness: .6),
        row,
      ],
    ],
  ),
);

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
        const Divider(height: 20, color: line),
        for (final (name, screen) in const <(String, Widget)>[
          ('Программы', Programs()),
          ('Упражнения', Library()),
          ('История', History()),
          ('Замеры', Measurements()),
          ('Рейтинг', RatingPage()),
          ('Рекорды и достижения', Achievements()),
          ('Справочник', Guide()),
          ('Калькуляторы', Calculators()),
          ('Настройки', Settings()),
        ]) ...[
          GlassPanel(
            radius: 14,
            onTap: () => push(context, screen),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Center(
                  child: label(name, size: 18, align: TextAlign.center),
                ),
              ),
            ),
          ),
          gap(6),
        ],
        if (store.profile case final profile?) ...[
          gap(8),
          GlassPanel(
            child: item(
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
      section('Оформление'),
      _rowGroup([
        item(
          'Фон',
          () => push(context, const BackgroundSettings()),
          sub: diary.background.title,
          icon: Icons.wallpaper_rounded,
        ),
        item(
          'Liquid Glass',
          () => push(context, const GlassSettings()),
          sub: 'Яркость, прозрачность и размытие',
          icon: Icons.blur_on_rounded,
        ),
      ]),
      section('Единицы массы'),
      choices(
        {false: 'Килограммы', true: 'Фунты'},
        diary.lb,
        (v) => store.change((j) => j.lb = v),
      ),
      section('Таймер отдыха'),
      _rowGroup([
        SwitchListTile(
          title: const Text('После рабочего подхода'),
          value: diary.auto,
          onChanged: (v) => store.change((j) => j.auto = v),
        ),
        item('Длительность', () {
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
        }, sub: '${diary.rest} с'),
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
        'Контроль и восстановление':
            'Контрольный подход отмечайте только при сопоставимых условиях. Обычная лёгкая работа не создаёт отрицательный сигнал. Временную паузу можно оформить в настройках.',
        'Данные и источники':
            'Локальный дневник. Шаблоны программ и описания составлены для PEAK-IT. Ориентиры: ACE Exercise Library, ACSM 2026. Соревновательные данные: OpenPowerlifting, public domain, data.openpowerlifting.org. Игровые коэффициенты PEAK-IT находятся на проверке.',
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
