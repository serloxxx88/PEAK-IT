import 'dart:typed_data';

import '../accounts.dart';
import '../domain/backup.dart';
import '../ui.dart';

Future<void> restoreDiary(BuildContext context, {bool previous = false}) async {
  final owner = store.backupOwner;
  if (owner == null || store.saving) return;
  final imported = await _pickBackup(context, owner, previous: previous);
  if (imported != null &&
      context.mounted &&
      owner == store.backupOwner &&
      await store.change((_) {}, replace: imported)) {
    hint('Дневник восстановлен');
  }
}

Future<Journal?> recoverAtLogin(BuildContext context, Profile owner) async {
  if (!await confirm(
        context,
        'Не удалось прочитать дневник. Восстановить его из резервной копии ZIP?',
        yes: 'Выбрать копию',
      ) ||
      !context.mounted) {
    return null;
  }
  return _pickBackup(context, owner);
}

Future<Journal?> _pickBackup(
  BuildContext context,
  Profile owner, {
  bool previous = false,
}) async {
  try {
    final Journal imported;
    DateTime? created;
    final initialOwner = store.backupOwner;
    final active = diary;
    if (previous) {
      final db = await local.invokeMapMethod<String, dynamic>(
        'previous',
        owner.id,
      );
      if (db == null) {
        hint('Защитной копии пока нет');
        return null;
      }
      imported = store.decode(db['meta'], List<String>.from(db['sessions']));
    } else {
      final bytes = await local.invokeMethod<Uint8List>('file');
      if (bytes == null) return null;
      final contents = readBackup(bytes);
      imported = contents.journal;
      created = contents.created;
    }
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
      return null;
    }
    replay(imported, store.groups, today());
    if (imported.usesSport) sportReplay(imported, today());
    if (initialOwner != store.backupOwner || active != diary) return null;
    final current = owner == store.profile && store.error == null
        ? diary
        : null;
    final replaced = await sheet<bool>(
      context,
      'Заменить дневник?',
      (c, _) => [
        ..._comparison(owner, current, imported, created, previous),
        gap(),
        label(
          'Текущий дневник будет заменён целиком. Предыдущая версия сохранится на устройстве до следующего восстановления.',
        ),
        gap(),
        action('Отмена', () => close(c, false)),
        gap(Space.small),
        action(
          'Заменить дневник',
          () => close(c, true),
          background: const Color(0xff9a2427),
        ),
      ],
    );
    if (replaced != true ||
        initialOwner != store.backupOwner ||
        active != diary) {
      return null;
    }
    return imported;
  } catch (_) {
    hint(
      'Не удалось прочитать копию. Проверьте формат, версию и целостность ZIP.',
    );
    return null;
  }
}

List<Widget> _comparison(
  Profile owner,
  Journal? current,
  Journal imported,
  DateTime? created,
  bool previous,
) {
  String last(Journal j) => j.history.isEmpty ? '—' : stamp(j.history.last.day);
  final when = created == null ? null : stamp(civil(created));
  final name = imported.name.trim().isNotEmpty
      ? imported.name
      : previous
      ? 'Предыдущий дневник'
      : when ?? 'Без имени';
  Widget row(
    String title,
    String Function(Journal) value, {
    bool highlight = false,
  }) {
    final before = current == null ? '—' : value(current);
    final after = value(imported);
    final color = highlight && current != null && before != after
        ? orange
        : AppColors.text;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: Space.small),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            label(title),
            gap(Space.inset),
            Row(
              children: [
                Expanded(child: label(before, color: AppColors.text)),
                gap(Space.small),
                Expanded(
                  child: label(after, color: color, bold: color == orange),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  return [
    label(
      'Аккаунт на этом телефоне · ${owner.login ?? "Гость"}',
      color: AppColors.text,
    ),
    if (owner.login != null) label('Логин не изменится'),
    label('Дневник из копии · $name', color: AppColors.text),
    if (when != null && name != when) label('Копия создана $when'),
    if (current == null) label('Текущий дневник не читается', color: orange),
    gap(),
    Row(
      children: [
        Expanded(child: label('Сейчас', bold: true, color: AppColors.text)),
        gap(Space.small),
        Expanded(child: label('В копии', bold: true, color: AppColors.text)),
      ],
    ),
    row('Тренировки', (j) => '${j.history.length}'),
    row('Дата последней тренировки', last),
    row('Замеры', (j) => '${j.body.length}'),
    row('Программы', (j) => '${j.visiblePlans.length}'),
    row('Черновики программ', (j) => '${j.planDrafts.length}', highlight: true),
    row(
      'Черновик тренировки',
      (j) => j.draft == null ? 'Нет' : 'Есть',
      highlight: true,
    ),
    row('Единицы веса', (j) => j.lb ? 'Фунты' : 'Килограммы', highlight: true),
  ];
}
