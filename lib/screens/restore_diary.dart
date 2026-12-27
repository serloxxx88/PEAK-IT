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
      imported = restore(bytes);
    }
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
      return null;
    }
    replay(imported, store.groups, today());
    if (imported.sportVersion == 3) sportReplay(imported, today());
    if (!await confirm(
      context,
      'Профиль: ${imported.name.isEmpty ? "Без имени" : imported.name}\nТренировок: ${imported.history.length}\nЗамеров: ${imported.body.length}\nПрограмм: ${imported.visiblePlans.length}\nЧерновиков программ: ${imported.planDrafts.length}\nЧерновик тренировки: ${imported.draft == null ? "нет" : "есть"}\n\nЗаменить дневник ${owner.login ?? 'гостя'} целиком? Предыдущая версия сохранится на устройстве до следующего восстановления.',
      yes: 'Заменить',
    )) {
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
