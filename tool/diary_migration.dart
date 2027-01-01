import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/domain/progress.dart';
import 'package:peakit/domain/sport.dart';

String digest(List<int> bytes) => sha256.convert(bytes).toString();

Uint8List load(File file) {
  if (file.lengthSync() > maxBackup) throw FormatException();
  return file.readAsBytesSync();
}

void save(File file, List<int> bytes) {
  file.createSync(exclusive: true);
  file.writeAsBytesSync(bytes, flush: true);
  if (digest(file.readAsBytesSync()) != digest(bytes)) {
    throw FileSystemException('Ошибка проверки записи');
  }
}

Object? ordered(Object? value) {
  if (value is List) return value.map(ordered).toList();
  if (value is Json) {
    return {for (final k in value.keys.toList()..sort()) k: ordered(value[k])};
  }
  return value;
}

Json inspect(Uint8List bytes, Day day) {
  final (:raw, :created) = backupPayload(bytes);
  if (created == null) throw FormatException();
  final j = Journal.read(raw);
  validate(j);
  final sport = sportReplay(j, day);
  final awards = badges(j);
  for (final item in [...?j.priorAwards?.entries, ...?sport?.awards.entries]) {
    if (item.value < (awards[item.key] ?? 100001)) {
      awards[item.key] = item.value;
    }
  }
  final clock = raw.remove('lastClock') as int;
  return {
    'sha256': digest(bytes),
    'created': created.toUtc().toIso8601String(),
    'clock': clock,
    'day': day,
    'fields': {
      for (final key in raw.keys.toList()..sort())
        key: digest(utf8.encode(jsonEncode(ordered(raw[key])))),
    },
    'summary': {
      'workouts': j.history.length,
      'sets': j.history
          .expand((w) => w.moves)
          .fold<int>(0, (n, m) => n + m.sets.length),
      'plans': j.visiblePlans.length,
      'planDrafts': j.planDrafts.length,
      'draft': j.draft != null,
      'measurements': j.body.length,
      'achievements': {
        for (final i in awards.keys.toList()..sort()) '$i': awards[i],
      },
      'elo': sport?.elo,
      'season': sport?.days.season,
      'personal': sport?.days.personal,
    },
  };
}

void prepare(File source, Directory folder) {
  final bytes = load(source);
  final before = inspect(bytes, today());
  if (folder.existsSync()) throw FileSystemException('Нужна новая папка');
  folder.createSync();
  save(File('${folder.path}/original.zip'), bytes);
  save(File('${folder.path}/before.json'), utf8.encode(jsonEncode(before)));
  stdout.writeln('Копия проверена. ${before["summary"]}');
}

void verify(Directory folder, File target) {
  final before =
      jsonDecode(File('${folder.path}/before.json').readAsStringSync()) as Json;
  final day = before['day'] as int;
  final source = inspect(load(File('${folder.path}/original.zip')), day);
  if (jsonEncode(before) != jsonEncode(source)) {
    throw StateError('Исходная копия или контрольный отчёт изменились.');
  }
  final after = inspect(load(target), day);
  if (after['sha256'] == before['sha256'] ||
      !DateTime.parse(
        after['created'],
      ).isAfter(DateTime.parse(before['created']))) {
    throw StateError('Нужен новый экспорт после перезапуска.');
  }
  final a = before['fields'] as Json;
  final b = after['fields'] as Json;
  final changes = {
    for (final k in {...a.keys, ...b.keys})
      if (a[k] != b[k]) k,
  };
  if (after['clock'] < before['clock']) changes.add('lastClock');
  if (jsonEncode(before['summary']) != jsonEncode(after['summary'])) {
    changes.add('summary');
  }
  if (changes.isNotEmpty) {
    throw StateError(
      'Расхождения в разделах: ${changes.join(", ")}. Сохраните обе установки.',
    );
  }
  save(
    File('${folder.path}/verified-${after["sha256"]}.json'),
    utf8.encode(jsonEncode(after)),
  );
  stdout.writeln('Дневники совпадают. ${after["summary"]}');
}

void main(List<String> args) {
  try {
    switch (args) {
      case ['prepare', final source, final dir]:
        prepare(File(source), Directory(dir));
      case ['verify', final dir, final target]:
        verify(Directory(dir), File(target));
      default:
        stderr.writeln(
          'prepare source.zip new-folder | verify folder fresh-export.zip',
        );
        exitCode = 64;
    }
  } on StateError catch (e) {
    stderr.writeln(e.message);
    exitCode = 1;
  } catch (_) {
    stderr.writeln(
      'Проверка не пройдена. Проверьте ZIP, версию и пути. Существующие файлы не перезаписываются.',
    );
    exitCode = 1;
  }
}
