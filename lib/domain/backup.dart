import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'catalog.dart';
import 'elo_scale.dart';
import 'journal.dart';
import 'progress.dart' show creditsFit;

const maxBackup = 32 * 1024 * 1024;
bool _validLoad(String id, Entry set) {
  final variant = set.loadVariant;
  final choices = legVariants[id];
  if (variant != null) {
    if (choices == null || variant.trim().isEmpty) return false;
    if (legVariantLabels.containsKey(variant) &&
        variant != 'other' &&
        variant != 'plateNumber' &&
        !choices.contains(variant)) {
      return false;
    }
  }
  if (set.stackMax case final limit?) {
    if (!isLegStack(id) || limit < 1 || limit > 2000000 || limit < set.g) {
      return false;
    }
  }
  final input = set.inputWeight;
  if (variant == 'plateNumber') {
    return isLegStack(id) &&
        set.g == 0 &&
        set.inputLb == null &&
        input != null &&
        RegExp(r'^\d{1,9}$').hasMatch(input) &&
        int.parse(input) > 0;
  }
  if (input == null) return set.inputLb == null;
  return choices != null &&
      set.inputLb != null &&
      grams(input, set.inputLb!) == set.g;
}

void validate(Journal data) {
  bool day(int d) => d >= 0 && d <= 100000;
  require(
    data.priorAwards?.entries.every(
          (e) => e.key >= 7 && e.key <= 9 && day(e.value),
        ) ??
        true,
  );
  final height = data.heightCm;
  require(height == null || (height > 0 && height <= 300));
  require(
    data.avatar >= 0 &&
        data.avatar < 6 &&
        data.rest >= 5 &&
        data.rest <= 3600 &&
        data.lastClock >= 0 &&
        data.lastClock < 100000 * millis,
  );
  final glass = data.glass;
  require(
    [
      glass.brightness,
      glass.transparency,
      glass.blur,
    ].every((value) => value >= 0 && value <= 100),
  );
  final exercises = {...knownExercises, for (final e in data.custom) e.id: e};
  require(
    exercises.length == knownExercises.length + data.custom.length &&
        data.archived.every((id) => data.custom.any((e) => e.id == id)) &&
        data.favorites.every(exercises.containsKey),
  );
  for (final e in exercises.values) {
    require(e.id.isNotEmpty && e.name.trim().isNotEmpty);
  }
  final ids = data.plans.map((p) => p.id).toSet();
  require(!ids.contains('') && ids.length == data.plans.length);
  require(ids.containsAll(data.deletedPlans));
  final drafts = data.planDrafts.map((p) => p.id).toSet();
  require(
    !drafts.contains('') &&
        drafts.length == data.planDrafts.length &&
        drafts.intersection(ids).isEmpty,
  );
  final programsSeen = <String>{};
  for (final p in data.plans) {
    if (p.id == p.programId) programsSeen.add(p.id);
    require(
      programsSeen.contains(p.programId) &&
          data.deletedPlans.contains(p.id) ==
              data.deletedPlans.contains(p.programId),
    );
  }
  final edits = <String>{};
  for (final d in data.planDrafts) {
    if (d.id == d.programId) continue;
    require(
      programsSeen.contains(d.programId) &&
          !data.deletedPlans.contains(d.programId) &&
          edits.add(d.programId),
    );
  }
  for (final e in data.schedule.entries) {
    require(day(e.key) && (e.value.isEmpty || ids.contains(e.value)));
  }
  for (final e in data.cycleOrigins.entries) {
    require(
      day(e.value) &&
          e.value <= e.key &&
          data.schedule.containsKey(e.key) &&
          data.active(e.key)?.cycle != null,
    );
  }
  for (final e in data.breaks.entries) {
    require(day(e.key) && day(e.value) && e.key <= e.value);
  }
  void checkMove(Move m, bool planned) {
    final settings = m.settings;
    require(settings.step.abs() <= 1);
    for (final rest in [settings.warm, settings.work, settings.finish]) {
      require(rest == null || rest == 0 || (rest >= 5 && rest <= 3600));
    }
    if (settings.step != 0) {
      final limit = m.ex.kind.timed ? 86400 : 10000;
      require(
        m.target > 0 &&
            m.target <= 100 &&
            m.goal >= 1 &&
            m.goal <= limit &&
            m.goalAt(m.target - 1) >= 1 &&
            m.goalAt(m.target - 1) <= limit,
      );
    }
    require(
      exercises[m.ex.id]?.kind == m.ex.kind && m.ex.name.trim().isNotEmpty,
    );
    require(m.original == null || exercises.containsKey(m.original));
    require(!planned || m.original == null);
    final rule = eloExercises[m.ex.id];
    require(
      m.sets.every(
        (a) =>
            a.valid(m.ex.kind) &&
            a.at >= 0 &&
            _validLoad(m.ex.id, a) &&
            (a.cable == Cable.unknown || rule?.cable == true) &&
            (!a.bothSides || rule?.perSide == true) &&
            (!a.control ||
                (legVariants.containsKey(m.ex.id) &&
                    a.loadVariant != null &&
                    a.loadVariant != 'other' &&
                    a.g > 0 &&
                    (a.loadVariant != 'floorBar20' || a.g >= 20000)) ||
                (rule != null &&
                    (!rule.cable || a.cable.divisor != null) &&
                    (!rule.perSide || a.bothSides))),
      ),
    );
    if (planned) {
      require(
        m.sets.isEmpty &&
            ((m.target == 0 && m.goal == 0) ||
                (m.target > 0 &&
                    m.target <= 100 &&
                    m.goal > 0 &&
                    m.goal <= 86400)),
      );
    }
  }

  for (final p in [...data.plans, ...data.planDrafts]) {
    require(p.name.trim().isNotEmpty && (drafts.contains(p.id) || p.ready));
    require(p.cycle == null || p.cycle!.matches(p.days.keys));
    require(
      p.createdAt == null ||
          (p.createdAt! >= 0 && p.createdAt! < 100000 * millis),
    );
    require(
      p.dayInfo.entries.every(
        (e) => p.days.containsKey(e.key) && e.value.name.trim().isNotEmpty,
      ),
    );
    for (final e in p.days.entries) {
      require(e.key >= 1 && e.key <= 7);
      for (final m in e.value) {
        checkMove(m, true);
      }
    }
  }
  require(data.transfers.values.toSet().length == data.transfers.length);
  for (final e in data.transfers.entries) {
    require(
      day(e.key) &&
          day(e.value) &&
          e.key < e.value &&
          !data.transfers.containsKey(e.value) &&
          data.scheduledSlot(e.value) == null &&
          data.slot(e.value) != null,
    );
  }
  // Match workout setup: saved versions, including archived plans, take
  // precedence over built-in templates. Older free sessions have no seed.
  final programs = {
    for (final p in [...templates, ...data.plans]) p.id: p,
  };
  void checkSeed(WorkoutSeed seed) {
    require(
      day(seed.day) &&
          (seed.minute == null || seed.minute! >= 0 && seed.minute! < 1440),
    );
    require(
      seed.source == null
          ? seed.weekday == null
          : programs[seed.source]?.days[seed.weekday]?.isNotEmpty == true,
    );
  }

  for (final entry in data.bookings.entries) {
    checkSeed(entry.value);
    require(entry.key == entry.value.day);
  }
  final workouts = <String>{}, slots = <int>{};
  for (final w in [...data.history, ?data.draft]) {
    require(
      day(w.day) &&
          workouts.add(w.id) &&
          w.id.isNotEmpty &&
          w.start >= 0 &&
          w.pausedMs >= 0,
    );
    require(
      w == data.draft
          ? w.end == null
          : w.end != null && w.seconds(0) > 0 && w.work.isNotEmpty,
    );
    if (w.setup case final setup?) {
      checkSeed(setup);
      require(w.plan == null || w.plan == setup.source);
    }
    if (w.booking != null) {
      require(
        day(w.booking!) && (w.source == null || programs.containsKey(w.source)),
      );
    }
    if (w.plan != null) {
      require(slots.add(w.day) && data.slot(w.day)?.plan.id == w.plan);
    }
    for (final m in w.moves) {
      checkMove(m, false);
    }
  }
  final readings = <String>{};
  for (final m in data.body) {
    require(
      day(m.day) &&
          m.type >= 0 &&
          m.type < measures.length &&
          m.value > 0 &&
          m.value <= 2000000 &&
          readings.add('${m.day}/${m.type}'),
    );
  }
  var previous = -1;
  int? lastCategory;
  int previousTime = 0;
  final creditIds = <String>{};
  for (final p in data.periods) {
    require(creditsFit(p));
    for (final credit in p.credits) {
      require(
        credit.id.isNotEmpty &&
            creditIds.add(credit.id) &&
            day(credit.day) &&
            credit.day >= p.day &&
            credit.points != 0 &&
            credit.points >= -0x7fffffffffffffff &&
            credit.note.runes.length <= 120,
      );
    }
    require(
      day(p.day) &&
          p.day >= previous &&
          p.at > previousTime &&
          ['M', 'F'].contains(p.group) &&
          categories.contains(p.kg),
    );
    require(
      p.evidence.isNotEmpty &&
          p.evidence.every(
            (d) =>
                d <= p.day &&
                data.body.any(
                  (m) => m.type == 0 && m.day == d && category(m.value) == p.kg,
                ),
          ),
    );
    if (lastCategory != null && p.kg != lastCategory) {
      final dates = p.evidence.toSet().toList()..sort();
      require(
        dates.length == 3 &&
            dates.last - dates.first >= 7 &&
            dates.first > p.day - 14 &&
            dates.first >= previous,
      );
      for (final d in dates) {
        final value = data.body
            .firstWhere((m) => m.type == 0 && m.day == d)
            .value;
        require(
          p.kg > lastCategory
              ? value >= lastCategory * 1000 + 500
              : value <= (lastCategory - 10) * 1000 - 500,
        );
      }
    }
    previousTime = p.at;
    lastCategory = p.kg;
    previous = p.day;
  }
}

Uint8List pack(Map<String, List<int>> files) {
  final zip = Archive();
  files.forEach((name, bytes) {
    zip.addFile(
      ArchiveFile(name, bytes.length, bytes)
        ..compression = CompressionType.none,
    );
  });
  final bytes = ZipEncoder().encodeBytes(zip);
  require(bytes.length <= maxBackup, 'Размер файла превышает 32 МБ');
  return bytes;
}

Uint8List backup(Journal data) {
  validate(data);
  final content = utf8.encode(jsonEncode(data));
  return pack({
    'manifest.json': utf8.encode(
      jsonEncode({
        'format': 1,
        'schema': 1,
        'rules': Journal.ratingVersion,
        'created': DateTime.now().toUtc().toIso8601String(),
        'files': {'journal.json': sha256.convert(content).toString()},
      }),
    ),
    'journal.json': content,
  });
}

Journal restore(Uint8List bytes) => readBackup(bytes).journal;
({Journal journal, DateTime? created}) readBackup(Uint8List bytes) {
  final payload = backupPayload(bytes);
  final data = Journal.read(payload.raw);
  validate(data);
  return (journal: data, created: payload.created);
}

// Keep the original fields for migration checks before Journal.read normalises them.
({Json raw, DateTime? created}) backupPayload(Uint8List bytes) {
  require(bytes.length <= maxBackup && bytes.length > 100);
  // Only accept our two stored entries. Never inflate an untrusted stream.
  final header = ByteData.sublistView(bytes);
  int u16(int at) => header.getUint16(at, Endian.little);
  int u32(int at) => header.getUint32(at, Endian.little);
  final tail = bytes.length - 22;
  require(
    u32(tail) == 0x06054b50 && u16(tail + 10) == 2 && u16(tail + 20) == 0,
  );
  var dir = u32(tail + 16), offset = 0;
  Uint8List read(String name) {
    require(
      u32(offset) == 0x04034b50 &&
          u32(dir) == 0x02014b50 &&
          u32(dir + 42) == offset,
    );
    require(
      u16(offset + 8) == 0 && u16(dir + 10) == 0 && u16(offset + 6) & 1 == 0,
    );
    final length = u32(offset + 18);
    require(
      length == u32(offset + 22) &&
          length == u32(dir + 20) &&
          length == u32(dir + 24),
    );
    require(u16(offset + 26) == name.length && u16(dir + 28) == name.length);
    require(
      utf8.decode(bytes.sublist(offset + 30, offset + 30 + name.length)) ==
              name &&
          utf8.decode(bytes.sublist(dir + 46, dir + 46 + name.length)) == name,
    );
    final start = offset + 30 + name.length + u16(offset + 28);
    final result = Uint8List.sublistView(bytes, start, start + length);
    require(
      getCrc32(result) == u32(offset + 14) && u32(dir + 16) == u32(offset + 14),
    );
    offset = start + length;
    dir += 46 + name.length + u16(dir + 30) + u16(dir + 32);
    return result;
  }

  final meta = jsonDecode(utf8.decode(read('manifest.json'))) as Json;
  require(
    meta['format'] == 1 &&
        meta['schema'] == 1 &&
        meta['rules'] is int &&
        meta['rules'] >= 1 &&
        meta['rules'] <= Journal.ratingVersion,
  );
  final source = read('journal.json');
  require(
    dir == tail &&
        offset == u32(tail + 16) &&
        meta['files']['journal.json'] == sha256.convert(source).toString(),
  );
  final raw = jsonDecode(utf8.decode(source)) as Json;
  require(
    Journal.storedRatingVersion(raw) ==
        (meta['rules'] == 1 ? 2 : meta['rules']),
  );
  final created = meta['created'];
  return (
    raw: raw,
    created: created is String ? DateTime.tryParse(created)?.toLocal() : null,
  );
}

String csvRow(List<Object?> items) => items
    .map((v) {
      var s = v?.toString() ?? '';
      if (v is String && RegExp(r'^\s*[=+@\-\t\r]').hasMatch(s)) s = "'$s";
      return '"${s.replaceAll('"', '""')}"';
    })
    .join(';');
Uint8List exportCsv(Journal j) {
  final sessions = [
    'id;дата;программа_id;секунды;заметка;название;цель;источник_id;день_программы',
  ];
  final sets = [
    'тренировка_id;упражнение_id;название;формат;номер;разминка;граммы;повторы;секунды;контроль;помощь_или_неполный;заметка;усилие;комментарий_упражнения;маркировка_блока;обе_стороны;техника_и_инвентарь;вариант_нагрузки;введено;единица_ввода;предел_стека_г',
  ];
  for (final w in j.history) {
    sessions.add(
      csvRow([
        w.id,
        stamp(w.day),
        w.plan,
        w.seconds(0),
        w.note,
        w.setup?.name,
        w.setup?.goal,
        w.source,
        w.setup?.weekday,
      ]),
    );
    for (final m in w.moves) {
      for (final (i, a) in m.sets.indexed) {
        sets.add(
          csvRow([
            w.id,
            m.ex.id,
            m.ex.name,
            m.ex.kind.name,
            i + 1,
            a.warm,
            a.g,
            a.reps,
            a.seconds,
            a.control,
            a.assisted,
            a.note,
            a.effort?.title,
            m.note,
            if (eloExercises[m.ex.id]?.cable == true) a.cable.title else null,
            if (eloExercises[m.ex.id]?.perSide == true) a.bothSides else null,
            a.equipment,
            a.loadVariant,
            a.inputWeight,
            if (a.loadVariant == 'plateNumber')
              'номер плиты'
            else if (a.inputLb case final lb?)
              lb ? 'lb' : 'кг'
            else
              null,
            a.stackMax,
          ]),
        );
      }
    }
  }
  final body = [
    'дата;замер;значение;единица',
    for (final m in j.body)
      csvRow([
        stamp(m.day),
        measures[m.type],
        m.value,
        m.type == 0 ? 'г' : 'мм',
      ]),
  ];
  return pack(
    {'workouts.csv': sessions, 'sets.csv': sets, 'measurements.csv': body}.map(
      (name, lines) =>
          MapEntry(name, utf8.encode('\uFEFF${lines.join("\r\n")}')),
    ),
  );
}
