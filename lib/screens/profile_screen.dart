import 'dart:typed_data';
import '../domain/backup.dart';
import '../ui.dart';
import 'plans.dart';
import 'workout.dart';
import 'athlete.dart';

const appVersion = '0.1-beta';

const avatars = [
  Icons.bolt,
  Icons.fitness_center,
  Icons.local_fire_department,
  Icons.landscape,
  Icons.rocket_launch,
  Icons.sports_martial_arts,
];
Widget avatar(int i) => CircleAvatar(
  backgroundColor: AppColors.yellow,
  radius: 26,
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
  final Peak? peak;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(4),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: const BoxDecoration(gradient: AppColors.card),
      child: InkWell(
        onTap: onEdit,
        child: Container(
          constraints: const BoxConstraints(minHeight: 96),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: avatar(diary.avatar)),
                gap(),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        title(diary.name.isEmpty ? 'Мой профиль' : diary.name),
                        label(
                          store.score == null
                              ? 'Изменить профиль'
                              : '${store.score!.r} ELO · Уровень ${store.score!.rank}',
                          size: 12,
                        ),
                      ],
                    ),
                  ),
                ),
                if (peak case final record?)
                  Expanded(child: _record(record))
                else
                  const Icon(Icons.edit_outlined, color: muted),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _record(Peak record) => Stack(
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
            gradientText(
              'Рекорд · ${record.type}',
              size: 11,
              gradient: AppColors.recordTitle,
              align: TextAlign.center,
            ),
            gap(5),
            _RecordText(
              record.unit == 'g'
                  ? diary.weight(record.value)
                  : '${record.value} ${record.unit}',
              size: 18,
              bold: true,
            ),
            _RecordText(record.ex.name, size: 10),
          ],
        ),
      ),
    ],
  );
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  void edit(BuildContext context) {
    final name = TextEditingController(text: diary.name);
    var index = diary.avatar;
    sheet<void>(
      context,
      'Мой профиль',
      (c, update) => [
        field(name, 'Имя'),
        gap(18),
        Wrap(
          spacing: 6,
          runSpacing: 10,
          children: [
            for (var i = 0; i < avatars.length; i++)
              InkWell(
                onTap: () {
                  index = i;
                  update();
                },
                child: Opacity(opacity: i == index ? 1 : .4, child: avatar(i)),
              ),
          ],
        ),
        gap(20),
        action('Сохранить', () async {
          if (await store.change((j) {
                j.name = name.text.trim();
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
    final peak = records(diary.history).lastOrNull;
    return tab(
      'Профиль',
      [
        _ProfileCard(peak: peak, onEdit: () => edit(context)),
        gap(22),
        const Divider(),
        gap(8),
        for (final entry in <(String, Widget)>[
          ('Программы', const Programs()),
          ('Упражнения', const Library()),
          ('История', const History()),
          ('Замеры', const Measurements()),
          ('Рейтинг', const RatingPage()),
          ('Рекорды и достижения', const Achievements()),
          ('Справочник', const Guide()),
          ('Калькуляторы', const Calculators()),
          ('Настройки', const Settings()),
        ]) ...[
          gap(12),
          action(
            entry.$1,
            () => push(context, entry.$2),
            primary: false,
            profileMenu: true,
          ),
        ],
      ],
      footer: const Center(
        child: Text(appVersion, style: TextStyle(color: muted, fontSize: 12)),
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
          final db = await local.invokeMapMethod<String, dynamic>('previous');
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
          'Профиль: ${imported.name.isEmpty ? "Без имени" : imported.name}\nТренировок: ${imported.history.length}\nЗамеров: ${imported.body.length}\nПрограмм: ${imported.plans.length}\nЧерновик: ${imported.draft == null ? "нет" : "есть"}\n\nПолностью заменить текущий дневник? Предыдущая версия сохранится на устройстве до следующего восстановления.',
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
      section('Единицы массы'),
      choices(
        {false: 'Килограммы', true: 'Фунты'},
        diary.lb,
        (v) => store.change((j) => j.lb = v),
      ),
      section('Таймер отдыха'),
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
        value: diary.vibrate,
        onChanged: (v) => store.change((j) => j.vibrate = v),
      ),
      label(
        'Отсчёт сохраняется при выходе. Сигнал звучит при активном приложении.',
      ),
      section('Пауза в тренировках'),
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
      section('Личные данные'),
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
      gap(),
      item(
        'PEAK-IT $appVersion',
        () => showLicensePage(context: context, applicationName: 'PEAK-IT'),
        sub: 'Лицензии компонентов',
      ),
    ]);
  });
}

class Guide extends StatelessWidget {
  const Guide({super.key});
  @override
  Widget build(BuildContext context) => page('Справочник', [
    item(
      'Упражнения и оборудование',
      () => push(context, const Library()),
      icon: Icons.fitness_center,
    ),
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
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: label(e.value, size: 16),
          ),
        ],
      ),
    item('Как устроен рейтинг', () => push(context, const RatingPage())),
  ]);
}

Map<double, int> plates(double goal, double bar) {
  var side = ((goal - bar) * 1000).round() ~/ 2;
  final result = <double, int>{};
  for (final size in [25000, 20000, 15000, 10000, 5000, 2500, 1250, 500, 250]) {
    if (side >= size) {
      result[size / 1000] = side ~/ size;
      side %= size;
    }
  }
  return result;
}

class Calculators extends StatefulWidget {
  const Calculators({super.key});
  @override
  State<Calculators> createState() => _CalculatorsState();
}

class _CalculatorsState extends State<Calculators> {
  int mode = 0;
  final input = TextEditingController(), second = TextEditingController();
  @override
  void dispose() {
    input.dispose();
    second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lb = diary.lb;
    final n = parse(input.text);
    final value = grams(input.text, lb);
    final reps = int.tryParse(second.text) ?? 0;
    final maxWeight = estimate(value ?? 0, reps);
    final bar = parse(second.text);
    String result = 'Введите значения';
    if (input.text.isNotEmpty) {
      result = 'Проверьте значения';
      if (mode == 0 && maxWeight != null) {
        result = '≈ ${diary.weight(maxWeight)}';
      }
      if (mode == 1 &&
          n != null &&
          bar != null &&
          bar > 0 &&
          n >= bar &&
          n <= 2000) {
        final discs = plates(n, bar);
        final actual =
            bar +
            discs.entries.fold<double>(
              0,
              (sum, e) => sum + 2 * e.key * e.value,
            );
        result =
            'На сторону\n${discs.entries.map((e) => "${numText(e.key)} кг × ${e.value}").join("\n")}\nИтого ${numText(actual)} кг${(actual - n).abs() > 0.00001 ? " · ближайший меньший вес" : ""}';
      }
      if (mode == 2 && n != null) {
        result =
            '${numText(n)} кг = ${numText(n * 1000 / pound, 3)} фунт.\n${numText(n)} фунт. = ${numText(n * pound / 1000, 3)} кг';
      }
    }
    return page('Калькуляторы', [
      choices(
        {0: '1ПМ', 1: 'Диски', 2: 'Кг ↔ фунты'},
        mode,
        (v) => setState(() {
          mode = v;
          input.clear();
          second.text = v == 1 ? '20' : '';
        }),
      ),
      gap(20),
      field(
        input,
        ['Вес, ${diary.unit}', 'Общий вес, кг', 'Масса'][mode],
        number: true,
        onChange: (_) => setState(() {}),
      ),
      gap(),
      if (mode != 2)
        field(
          second,
          mode == 0 ? 'Повторы · 1–10' : 'Гриф, кг',
          number: true,
          onChange: (_) => setState(() {}),
        ),
      gap(20),
      box(label(result, color: orange, size: 20, bold: true)),
      gap(),
      label(
        [
          '1 повтор — введённый вес. Для 2–10 повторов: вес × (1 + повторы / 30). Это оценка, а не вес для попытки.',
          'Симметрично, без замков. Диски 25, 20, 15, 10, 5, 2,5, 1,25, 0,5 и 0,25 кг. Количество пар не ограничено.',
          '1 фунт = 0,45359237 кг.',
        ][mode],
      ),
    ]);
  }
}
