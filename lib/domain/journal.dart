import 'dart:math';
import 'dart:convert';

typedef Json = Map<String, dynamic>;
typedef Day = int; // Civil day number, independent of DST.
const millis = 86400000;
Day civil(DateTime t) =>
    DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/ millis;
DateTime date(Day d) =>
    DateTime.fromMillisecondsSinceEpoch(d * millis, isUtc: true);
int nowMs() => DateTime.now().millisecondsSinceEpoch;
Day today() => civil(DateTime.now());
String uid() => '${nowMs()}-${Random.secure().nextInt(1 << 32)}';
String two(int n) => n.toString().padLeft(2, '0');
String plural(int n, String one, String few, String many) =>
    n % 100 >= 11 && n % 100 <= 14
    ? many
    : switch (n % 10) {
        1 => one,
        2 || 3 || 4 => few,
        _ => many,
      };
String workingSets(int n) =>
    '$n ${plural(n, 'рабочий подход', 'рабочих подхода', 'рабочих подходов')}';

String stamp(Day d) =>
    '${two(date(d).day)}.${two(date(d).month)}.${date(d).year}';
String clock(int seconds) =>
    '${two(seconds ~/ 3600)}:${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}';
String numText(num value, [int digits = 2]) => value
    .toStringAsFixed(digits)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');
double? parse(String s) {
  final n = double.tryParse(s.trim().replaceAll(',', '.'));
  return n != null && n.isFinite && n >= 0 && n <= 1000000 ? n : null;
}

const pound = 453.59237;
int? grams(String text, bool lb) {
  final v = parse(text);
  if (v == null) return null;
  final g = (v * (lb ? pound : 1000)).round();
  return g <= 2000000 ? g : null;
}

String mass(int g, bool lb) => numText(g / (lb ? pound : 1000), 3);
int? estimate(int g, int reps) => g <= 0 || reps < 1 || reps > 10
    ? null
    : reps == 1
    ? g
    : (g * (30 + reps) + 15) ~/ 30;
const categories = [50, 60, 70, 80, 90, 100, 110, 120, 130];
int category(int g) =>
    categories.firstWhere((kg) => g <= kg * 1000, orElse: () => 130);
String categoryText(int n) => n == 130 ? 'свыше 120 кг' : 'до $n кг';
void require(bool ok, [String why = 'Повреждённые или несовместимые данные']) {
  if (!ok) throw FormatException(why);
}

List<T> rows<T>(dynamic list, T Function(Json) read) =>
    (list as List).map((v) => read(v as Json)).toList();

enum Format {
  weight,
  body,
  assist,
  time,
  carry;

  bool get timed => this == time || this == carry;
  String get title => [
    'Вес × повторы',
    'Свой вес + груз',
    'Противовес',
    'Время',
    'Вес × время',
  ][index];
}

class Exercise {
  final String id, name, muscle, gear, info;
  final Format kind;
  const Exercise(
    this.id,
    this.name,
    this.muscle,
    this.gear,
    this.kind,
    this.info,
  );
  Json toJson() => {
    'id': id,
    'name': name,
    'muscle': muscle,
    'gear': gear,
    'kind': kind.name,
    'info': info,
  };
  factory Exercise.read(Json j) => Exercise(
    j['id'],
    j['name'],
    j['muscle'],
    j['gear'],
    Format.values.byName(j['kind']),
    j['info'],
  );
}

enum Effort {
  low('Низкое'),
  medium('Среднее'),
  high('Высокое'),
  maximum('Максимальное');

  const Effort(this.title);
  final String title;
}

enum Cable {
  unknown('Не знаю', null),
  handle('На рукояти', 1),
  one('Плиты 1:1', 1),
  two('Плиты 2:1', 2),
  four('Плиты 4:1', 4);

  const Cable(this.title, this.divisor);
  final String title;
  final int? divisor;
}

// A catalogue ID alone does not identify a machine or how its load was read.
const legNames = {
  'legpress': 'Жим ногами под 45°',
  'hack': 'Гакк-приседания',
  'bridge': 'Ягодичный мост на полу',
  'legcurl': 'Сгибание ног лёжа',
  'atlas168': 'Сгибание ног сидя',
};
const legVariants = {
  'legpress': ['press45Plates'],
  'hack': ['hackSledPlates'],
  'bridge': ['floorExternal', 'floorBar20'],
  'legcurl': ['proneBilateralStack'],
  'atlas168': ['seatedBilateralStack'],
};
const legVariantLabels = {
  'press45Plates': '45° · блины с двух сторон',
  'hackSledPlates': 'Наклонная каретка · только блины',
  'floorExternal': 'Диск или гантель',
  'floorBar20': 'Штанга 20 кг',
  'proneBilateralStack': 'Лёжа · общий стек',
  'seatedBilateralStack': 'Сидя · общий стек',
  'other': 'Другой вариант',
  'plateNumber': 'Номер плиты',
};
bool isLegStack(String id) => id == 'legcurl' || id == 'atlas168';

class Entry {
  final Cable cable;
  final bool bothSides;
  final String equipment;
  // Keep unknown future variants intact. Only confirmed IDs earn points.
  final String? loadVariant, inputWeight;
  final bool? inputLb;
  final int? stackMax;
  final Effort? effort;
  final String? suggestionId;
  final int g, reps, seconds, at;
  final bool warm, control, assisted;
  final String note;
  Entry({
    this.cable = Cable.unknown,
    this.bothSides = false,
    this.equipment = '',
    this.loadVariant,
    this.inputWeight,
    this.inputLb,
    this.stackMax,
    this.effort,
    this.suggestionId,
    this.g = 0,
    this.reps = 0,
    this.seconds = 0,
    this.warm = false,
    this.control = false,
    this.assisted = false,
    this.note = '',
    int? at,
  }) : at = at ?? nowMs();

  // Repeat the load exactly, even when the displayed unit has changed.
  // Effort, notes and rating confirmations belong to the original attempt.
  Entry repeat(String id) => Entry(
    g: g,
    reps: reps,
    seconds: seconds,
    warm: warm,
    assisted: assisted,
    equipment: equipment,
    cable: cable,
    loadVariant: loadVariant,
    stackMax: stackMax,
    inputWeight: inputWeight,
    inputLb: inputLb,
    suggestionId: id,
  );

  String? get plateLabel =>
      loadVariant == 'plateNumber' ? 'Плита №$inputWeight' : null;
  Iterable<String> get conditions sync* {
    final variant = loadVariant;
    if (variant != null && variant != 'plateNumber') {
      yield legVariantLabels[variant] ?? 'Неизвестный вариант';
    }
    if (cable != Cable.unknown) yield cable.title;
    if (bothSides) yield 'Обе стороны';
    if (equipment.isNotEmpty) yield equipment;
  }

  int? get best => warm || assisted ? null : estimate(g, reps);
  bool valid(Format f) =>
      (!warm || effort == null) &&
      g >= 0 &&
      g <= 2000000 &&
      (f == Format.body ||
          f == Format.time ||
          g > 0 ||
          f == Format.weight && loadVariant == 'plateNumber') &&
      (f != Format.time || g == 0) &&
      (f.timed
          ? seconds > 0 && seconds <= 86400 && reps == 0
          : reps > 0 && reps <= 10000 && seconds == 0) &&
      (!control || (!warm && !assisted && reps > 0));
  Json toJson() => {
    'g': g,
    'reps': reps,
    'sec': seconds,
    'warm': warm,
    if (effort != null) 'effort': effort!.name,
    if (suggestionId != null) 'suggestionId': suggestionId,
    'control': control,
    if (cable != Cable.unknown) 'cable': cable.name,
    if (bothSides) 'bothSides': true,
    if (equipment.isNotEmpty) 'equipment': equipment,
    if (loadVariant != null) 'loadVariant': loadVariant,
    if (stackMax != null) 'stackMax': stackMax,
    if (inputWeight != null) 'inputWeight': inputWeight,
    if (inputLb != null) 'inputLb': inputLb,
    'assisted': assisted,
    'note': note,
    'at': at,
  };
  factory Entry.read(Json j) => Entry(
    cable: j['cable'] == null ? Cable.unknown : Cable.values.byName(j['cable']),
    bothSides: j['bothSides'] ?? false,
    equipment: j['equipment'] ?? '',
    loadVariant: j['loadVariant'],
    stackMax: j['stackMax'],
    inputWeight: j['inputWeight'],
    inputLb: j['inputLb'],
    g: j['g'],
    reps: j['reps'],
    seconds: j['sec'],
    warm: j['warm'],
    suggestionId: j['suggestionId'],
    effort: j['effort'] == null ? null : Effort.values.byName(j['effort']),
    control: j['control'],
    assisted: j['assisted'],
    note: j['note'],
    at: j['at'] as int,
  );
}

enum Marker { none, silver, green, yellow, orange, red }

/// Per-exercise overrides. Null follows the diary setting, zero disables rest.
class SetPlan {
  final int step;
  final int? warm, work, finish;
  final Marker marker;
  const SetPlan({
    this.step = 0,
    this.warm,
    this.work,
    this.finish,
    this.marker = Marker.none,
  });
  Json toJson() => {
    'step': step,
    'warm': warm,
    'work': work,
    'finish': finish,
    'marker': marker.name,
  };
  factory SetPlan.read(Json j) => SetPlan(
    step: j['step'],
    warm: j['warm'],
    work: j['work'],
    finish: j['finish'],
    marker: Marker.values.byName(j['marker']),
  );
}

class Move {
  String note;
  bool finished;
  final Exercise ex;
  int target, goal;
  final List<Entry> sets;
  final String? original;
  final SetPlan settings;
  Move(
    this.ex, {
    this.note = '',
    this.finished = false,
    this.settings = const SetPlan(),
    this.target = 0,
    this.goal = 0,
    this.original,
    List<Entry>? sets,
  }) : sets = sets ?? [];
  Iterable<Entry> get work => sets.where((s) => !s.warm);
  int goalAt(int index) =>
      goal + settings.step * index.clamp(0, max(0, target - 1));
  String get prescription {
    if (target == 0) return '';
    if (goal == 0) return workingSets(target);
    final end = settings.step == 0 ? '' : ' – ${goalAt(target - 1)}';
    return '$target × $goal$end${ex.kind.timed ? " с" : ""}';
  }

  // Called after inserting a set. Warm-ups do not advance the plan.
  int? restAfter(Entry entry, Journal journal) {
    final last = target > 0 && work.length == target;
    final override = entry.warm
        ? settings.warm
        : last
        ? settings.finish
        : settings.work;
    if (override != null) return override;
    return !entry.warm && journal.auto ? journal.rest : null;
  }

  Move copy({SetPlan? withSettings}) => Move(
    ex,
    target: target,
    goal: goal,
    original: original,
    settings: withSettings ?? settings,
    sets: [...sets],
    note: note,
    finished: finished,
  );
  Json toJson() => {
    'ex': ex,
    if (note.isNotEmpty) 'note': note,
    if (finished) 'finished': true,
    'target': target,
    'goal': goal,
    'original': original,
    if (settings != const SetPlan()) 'settings': settings,
    'sets': sets,
  };
  factory Move.read(Json j) => Move(
    Exercise.read(j['ex']),
    note: j['note'] ?? '',
    finished: j['finished'] ?? false,
    target: j['target'],
    goal: j['goal'],
    original: j['original'],
    settings: j['settings'] == null
        ? const SetPlan()
        : SetPlan.read(j['settings']),
    sets: rows(j['sets'], Entry.read),
  );
}

enum PlanGoal {
  strength('Сила и объём'),
  definition('Рельеф и похудение'),
  general('Общая физическая подготовка'),
  endurance('Выносливость'),
  mobility('Мобильность и гибкость'),
  competition('Подготовка к соревнованиям'),
  recovery('Восстановление');

  const PlanGoal(this.title);
  final String title;
}

class PlanInfo {
  String name, description, comment;
  Marker marker;
  PlanInfo(
    this.name, {
    this.description = '',
    this.comment = '',
    this.marker = Marker.none,
  });
  PlanInfo copy() => PlanInfo(
    name,
    description: description,
    comment: comment,
    marker: marker,
  );
  Json toJson() => {
    'name': name,
    'description': description,
    'comment': comment,
    'marker': marker.name,
  };
  factory PlanInfo.read(Json j) => PlanInfo(
    j['name'],
    description: j['description'] ?? '',
    comment: j['comment'] ?? '',
    marker: Marker.values.byName(j['marker'] ?? 'none'),
  );
}

/// A cycle runs in the same order as the program editor, including sparse
/// day keys from a weekly plan. Only full days *between* workouts are rest.
class TrainingCycle {
  final Map<int, int> rest;
  final bool uniform;
  late final Map<int, int> _offsets;
  late final int length;

  TrainingCycle.after(Map<int, int> days) : this._(days, false);
  TrainingCycle.every(Iterable<int> keys, int interval)
    : this._({for (final key in keys) key: interval - 1}, true);

  TrainingCycle._(Map<int, int> days, this.uniform)
    : rest = Map.unmodifiable({
        for (final k in days.keys.toList()..sort()) k: days[k]!,
      }) {
    require(rest.isNotEmpty && rest.keys.every((k) => k >= 1 && k <= 7));
    require(rest.values.every((n) => n >= 0 && n < 100000));
    require(!uniform || rest.values.toSet().length == 1);
    var offset = 0;
    _offsets = {};
    for (final e in rest.entries) {
      _offsets[offset] = e.key;
      offset += e.value + 1;
    }
    length = offset;
  }

  int get interval => rest.values.first + 1;
  int? keyAt(int elapsed) => elapsed < 0 ? null : _offsets[elapsed % length];

  Iterable<({Day day, int key})> upcoming(Day start) sync* {
    for (var base = start; base <= 100000; base += length) {
      for (final e in _offsets.entries) {
        if (base + e.key > 100000) return;
        yield (day: base + e.key, key: e.value);
      }
    }
  }

  bool matches(Iterable<int> keys) =>
      rest.length == keys.length && keys.every(rest.containsKey);
  bool sameAs(TrainingCycle? other) =>
      other != null &&
      uniform == other.uniform &&
      matches(other.rest.keys) &&
      rest.entries.every((e) => other.rest[e.key] == e.value);

  Json toJson() => {
    'uniform': uniform,
    'rest': rest.map((k, v) => MapEntry('$k', v)),
  };
  factory TrainingCycle.read(Json j) => TrainingCycle._(
    (j['rest'] as Json).map((k, v) => MapEntry(int.parse(k), v as int)),
    j['uniform'] as bool,
  );
}

class Plan {
  final String id;
  // Sessions and calendar entries keep the exact revision they started with.
  // An edit draft and saved revisions share the first plan's identity.
  String? _origin;
  String get programId => _origin ?? id;
  final PlanInfo info;
  String get name => info.name;
  set name(String value) => info.name = value;
  PlanGoal? goal;
  int? createdAt;
  TrainingCycle? cycle;
  final Map<int, PlanInfo> dayInfo;
  final Map<int, List<Move>> days;
  Plan(String name, this.days, {String? id})
    : id = id ?? uid(),
      info = PlanInfo(name),
      dayInfo = {};
  Plan._(
    this.id,
    this.info,
    this.days,
    this.dayInfo,
    this.goal,
    this.createdAt,
    this.cycle,
  );
  bool get ready =>
      days.isNotEmpty && days.values.every((day) => day.isNotEmpty);
  void setDay(int weekday, PlanInfo details, {int? previous}) {
    require(
      weekday >= 1 &&
          weekday <= 7 &&
          (previous == weekday || !days.containsKey(weekday)),
      'Выберите свободный день недели',
    );
    final moves = previous == null ? <Move>[] : days.remove(previous)!;
    dayInfo.remove(previous);
    days[weekday] = moves;
    dayInfo[weekday] = details;
    if (cycle case final c?) {
      cycle = c.uniform
          ? TrainingCycle.every(days.keys, c.interval)
          : TrainingCycle.after({
              for (final key in days.keys)
                key: c.rest[key == weekday ? previous : key] ?? 1,
            });
    }
  }

  void removeDay(int key) {
    days.remove(key);
    dayInfo.remove(key);
    if (cycle case final c?) {
      cycle = days.isEmpty
          ? null
          : TrainingCycle._({...c.rest}..remove(key), c.uniform);
    }
  }

  Json toJson() => {
    'id': id,
    if (_origin != null) 'origin': _origin,
    ...info.toJson(),
    'goal': goal?.name,
    'createdAt': createdAt,
    'dayInfo': dayInfo.map((k, v) => MapEntry('$k', v)),
    'days': days.map((k, v) => MapEntry('$k', v)),
    if (cycle != null) 'cycle': cycle,
  };
  factory Plan.read(Json j) => Plan._(
    j['id'] as String,
    PlanInfo.read(j),
    (j['days'] as Json).map(
      (k, v) => MapEntry(int.parse(k), rows(v, Move.read)),
    ),
    (j['dayInfo'] as Json? ?? {}).map(
      (k, v) => MapEntry(int.parse(k), PlanInfo.read(v)),
    ),
    j['goal'] == null ? null : PlanGoal.values.byName(j['goal']),
    j['createdAt'],
    j['cycle'] == null ? null : TrainingCycle.read(j['cycle']),
  ).._origin = j['origin'];
  Plan copy({bool newVersion = false, String? id}) => Plan._(
    newVersion ? uid() : id ?? this.id,
    info.copy(),
    days.map((k, v) => MapEntry(k, [for (final m in v) m.copy()])),
    dayInfo.map((k, v) => MapEntry(k, v.copy())),
    goal,
    newVersion ? nowMs() : createdAt,
    cycle,
  ).._origin = newVersion ? null : _origin;
  Plan version() => copy(newVersion: true);
  Plan editDraft({String? id}) => copy(id: id ?? uid()).._origin = programId;
  String dayName(int key) =>
      dayInfo[key]?.name ??
      'День №${(days.keys.toList()..sort()).indexOf(key) + 1}';

  /// Remap in one pass so swapping two days cannot overwrite a workout.
  Plan scheduled(Map<int, int> weekdays, {TrainingCycle? cycle}) {
    if (cycle != null) {
      require(ready && cycle.matches(days.keys), 'Проверьте дни цикла');
      return copy()..cycle = cycle;
    }
    require(
      ready &&
          weekdays.keys.toSet().containsAll(days.keys) &&
          weekdays.length == days.length &&
          weekdays.values.toSet().length == days.length &&
          weekdays.values.every((day) => day >= 1 && day <= 7),
      'Выберите отдельный день недели для каждой тренировки',
    );
    return Plan._(
      id,
      info.copy(),
      days.map(
        (key, moves) =>
            MapEntry(weekdays[key]!, [for (final m in moves) m.copy()]),
      ),
      days.map(
        (key, _) => MapEntry(
          weekdays[key]!,
          dayInfo[key]?.copy() ?? PlanInfo(dayName(key)),
        ),
      ),
      goal,
      createdAt,
      null,
    );
  }
}

/// The selected program is independent of the schedule slot used for credit.
class WorkoutSeed {
  final Day day;
  // The persisted 'weekday' field identifies a program day in both modes.
  final int? minute, weekday;
  final String name, goal;
  final String? source;
  final Marker marker;
  const WorkoutSeed({
    required this.day,
    this.minute,
    this.name = '',
    this.goal = '',
    this.marker = Marker.none,
    this.source,
    this.weekday,
  });
  bool countsForPlan(Journal diary) {
    final slot = diary.slot(day);
    return slot != null &&
        slot.plan.id == source &&
        slot.dayKey == weekday &&
        !diary.stopped(day) &&
        diary.linked(day) == null;
  }

  Session begin(
    Journal diary,
    Plan? selected, {
    required bool logged,
    Day? booking,
  }) {
    require(diary.draft == null, 'Сначала завершите текущую тренировку');
    require(
      day <= today() && (logged || day == today()),
      'Проверьте дату тренировки',
    );
    require(
      source == selected?.id &&
          (source == null || selected?.days[weekday]?.isNotEmpty == true),
      'Выберите программу и тренировочный день',
    );
    final d = date(day);
    final at = minute == null
        ? DateTime.now()
        : DateTime(d.year, d.month, d.day, minute! ~/ 60, minute! % 60);
    require(
      !at.isAfter(DateTime.now()),
      'Начало занятия не может быть в будущем',
    );
    return Session(
      day,
      [
        if (selected != null)
          for (final m in selected.days[weekday]!)
            diary.prepareMove(m, day, at.millisecondsSinceEpoch),
      ],
      start: at.millisecondsSinceEpoch,
      offset: at.timeZoneOffset.inMinutes,
      setup: this,
      logged: logged,
      booking: booking,
      plan: booking == null && countsForPlan(diary) ? source : null,
    );
  }

  String get time =>
      minute == null ? '' : '${two(minute! ~/ 60)}:${two(minute! % 60)}';
  Json toJson() => {
    'day': day,
    'minute': minute,
    'name': name,
    'goal': goal,
    'marker': marker.name,
    'source': source,
    'weekday': weekday,
  };
  factory WorkoutSeed.read(Json j) => WorkoutSeed(
    day: j['day'],
    minute: j['minute'],
    name: j['name'],
    goal: j['goal'],
    marker: Marker.values.byName(j['marker']),
    source: j['source'],
    weekday: j['weekday'],
  );
}

class Session {
  WorkoutSeed? setup;
  final bool logged;
  final Day? booking;
  // Older bookings may carry a plan ID. Preserve the source in storage
  // without letting a one-off session occupy a scheduled workout.
  String? get source => setup?.source ?? _plan;
  String? get plan => booking == null ? _plan : null;
  final String id;
  int start;
  final int offset;
  Day day;
  final String? _plan;
  final List<Move> moves;
  String note;
  int? end, paused, restEnd, restLeft, completedAt;
  bool restAlerted;
  int pausedMs;
  Session(
    this.day,
    this.moves, {
    this._plan,
    this.setup,
    this.logged = false,
    this.booking,
    this.note = '',
    this.end,
    this.completedAt,
    this.paused,
    this.pausedMs = 0,
    this.restEnd,
    this.restLeft,
    this.restAlerted = false,
    String? id,
    int? start,
    int? offset,
  }) : id = id ?? uid(),
       start = start ?? nowMs(),
       offset = offset ?? DateTime.now().timeZoneOffset.inMinutes;
  int seconds(int now) => logged && end == null
      ? 0
      : max(0, ((end ?? paused ?? now) - start - pausedMs) ~/ 1000);
  Iterable<Entry> get work => moves.expand((m) => m.work);
  void changeDay(Day next) {
    require(plan == null && end != null && next >= 0 && next <= today());
    final shift = (next - day) * millis;
    start += shift;
    end = end! + shift;
    day = next;
    if (setup case final seed?) {
      setup = WorkoutSeed(
        day: next,
        minute: seed.minute,
        name: seed.name,
        goal: seed.goal,
        marker: seed.marker,
        source: seed.source,
        weekday: seed.weekday,
      );
    }
  }

  void togglePause(int t) {
    if (paused == null) {
      paused = t;
    } else {
      pausedMs += max(0, t - paused!);
      paused = null;
    }
  }

  // Null means stopped. A running or paused timer can be zero or overdue.
  int? restSeconds(int now) =>
      restEnd == null ? restLeft : ((restEnd! - now) / 1000).ceil();

  void startRest(int seconds, int now) {
    restAlerted = false;
    restLeft = null;
    restEnd = seconds == 0 ? null : now + seconds * 1000;
  }

  void toggleRest(int now, int duration) {
    if (restEnd != null) {
      restLeft = restSeconds(now);
      restEnd = null;
    } else if (restLeft != null) {
      restEnd = now + restLeft! * 1000;
      restLeft = null;
    } else {
      startRest(duration, now);
    }
  }

  void extendRest(int now) {
    if (restLeft != null) {
      restLeft = restLeft! + 15;
    } else {
      restEnd = (restEnd ?? now) + 15000;
    }
    if (restSeconds(now)! > 0) restAlerted = false;
  }

  Json toJson() => {
    'id': id,
    'day': day,
    'moves': moves,
    'plan': plan,
    if (booking != null && _plan != null) 'source': _plan,
    if (setup != null) 'setup': setup,
    if (logged) 'logged': true,
    if (booking != null) 'booking': booking,
    'note': note,
    'start': start,
    'offset': offset,
    'end': end,
    'completedAt': completedAt,
    'paused': paused,
    'pausedMs': pausedMs,
    'restEnd': restEnd,
    'restLeft': restLeft,
    if (restAlerted && end == null) 'restAlerted': true,
  };
  factory Session.read(Json j) => Session(
    j['day'],
    rows(j['moves'], Move.read),
    id: j['id'] as String,
    plan: j['booking'] == null ? j['plan'] : j['source'] ?? j['plan'],
    setup: j['setup'] == null ? null : WorkoutSeed.read(j['setup']),
    logged: j['logged'] ?? false,
    booking: j['booking'],
    note: j['note'],
    start: j['start'] as int,
    offset: j['offset'] as int,
    end: j['end'],
    completedAt: j['completedAt'],
    paused: j['paused'],
    pausedMs: j['pausedMs'],
    restEnd: j['restEnd'],
    restLeft: j['restLeft'],
    restAlerted: j['restAlerted'] ?? false,
  );
  Session clone() => Session.read(jsonDecode(jsonEncode(this)));
}

const measures = [
  'Масса тела',
  'Талия',
  'Грудь',
  'Бёдра',
  'Бицепс',
  'Бедро',
  'Голень',
];

class Measure {
  final Day day;
  final int type, value;
  Measure(this.day, this.type, this.value);
  Json toJson() => {'day': day, 'type': type, 'value': value};
  factory Measure.read(Json j) => Measure(j['day'], j['type'], j['value']);
}

class EloCredit {
  final String id, note;
  final Day day;
  final int points;
  EloCredit(this.id, this.day, this.points, this.note);

  Json toJson() => {'id': id, 'day': day, 'points': points, 'note': note};
  factory EloCredit.read(Json j) =>
      EloCredit(j['id'], j['day'], j['points'], j['note']);
}

class Period {
  final Day day;
  final int at, kg;
  final String group;
  final List<int> evidence;
  final List<EloCredit> credits;
  Period(
    this.day,
    this.at,
    this.kg,
    this.group,
    this.evidence, {
    List<EloCredit>? credits,
  }) : credits = credits ?? [];
  String get key => '$group$kg';
  Json toJson() => {
    'day': day,
    'at': at,
    'kg': kg,
    'group': group,
    'evidence': evidence,
    if (credits.isNotEmpty) 'credits': credits,
  };
  factory Period.read(Json j) => Period(
    j['day'],
    j['at'],
    j['kg'],
    j['group'],
    List<int>.from(j['evidence']),
    credits: rows(j['credits'] ?? [], EloCredit.read),
  );
}

class Slot {
  final Day source, day;
  final Plan plan;
  final int dayKey;
  List<Move> get moves => plan.days[dayKey]!;
  Slot(this.source, this.day, this.plan, this.dayKey);
  // An exercise with no prescription counts once, on its first working set.
  static int _limit(Move m) => max(1, m.target);
  static int total(Iterable<Move> moves) =>
      moves.fold<int>(0, (n, m) => n + _limit(m));
  static int requiredFor(int total) => (total * 3 + 4) ~/ 5;
  int get totalSets => total(moves);
  int get requiredSets => requiredFor(totalSets);
  int count(Session w) {
    final available = <String, int>{};
    for (final m in w.moves) {
      final key = m.original ?? m.ex.id;
      available[key] = (available[key] ?? 0) + m.work.length;
    }
    var count = 0;
    for (final m in moves) {
      final done = min(available[m.ex.id] ?? 0, _limit(m));
      available[m.ex.id] = (available[m.ex.id] ?? 0) - done;
      count += done;
    }
    return count;
  }
}

enum AppBackground {
  // The enum name is persisted in journals and exported backups.
  black('Графит'),
  mountain('Скала');

  const AppBackground(this.title);
  final String title;
}

typedef GlassPreferences = ({int brightness, int transparency, int blur});

const defaultGlass = (brightness: 50, transparency: 75, blur: 50);

GlassPreferences _readGlass(Json? settings) => settings == null
    ? defaultGlass
    : (
        brightness: settings['brightness'] as int,
        transparency: settings['transparency'] as int,
        blur: settings['blur'] as int,
      );

class Journal {
  AppBackground background = AppBackground.black;
  bool cardOutlines = false;
  GlassPreferences glass = defaultGlass;
  String name = '';
  int? heightCm;
  int avatar = 0, rest = 90, lastClock = 0;
  bool lb = false, sound = true, vibrate = true, auto = true;
  List<Exercise> custom = [];
  Set<String> favorites = {}, archived = {};
  List<Plan> plans = [];
  Set<String> deletedPlans = {};
  List<Plan> get latestPlans =>
      {for (final p in plans) p.programId: p}.values.toList();
  List<Plan> get visiblePlans =>
      latestPlans.where((p) => !deletedPlans.contains(p.id)).toList();
  Map<String, String> get programIds => {
    for (final p in plans) p.id: p.programId,
  };

  Plan? currentPlan(String? id) {
    final ref = plans.where((p) => p.id == id).firstOrNull;
    if (ref == null || deletedPlans.contains(id)) return null;
    return plans.lastWhere((p) => p.programId == ref.programId);
  }

  Plan _savedPlan(String id) {
    final p = currentPlan(id);
    if (p == null || p.id != id) {
      throw const FormatException('Программа не найдена');
    }
    return p;
  }

  bool hasSchedule(Plan p) => schedule.containsValue(p.id);

  Day? pendingStart(String? id, Day day) {
    if (id == null) return null;
    final starts = schedule.keys.where((d) => d > day && schedule[d] == id);
    return starts.isEmpty ? null : starts.reduce(min);
  }

  // Cancelling a future start lets the preceding program continue. Only its
  // restored slots can now collide with transfers from a different program.
  void _cancelStarts(Set<String> ids, Day day) {
    transfers.removeWhere(
      (from, _) => from > day && ids.contains(active(from)?.id),
    );
    _removeStarts((from, plan) => from > day && ids.contains(plan));
    if (deletedPlans.contains(active(day + 1)?.id)) {
      schedule.putIfAbsent(day + 1, () => '');
    }
    transfers.removeWhere((_, to) => to > day && scheduledSlot(to) != null);
  }

  bool _referenced(String id, {Day? before}) =>
      schedule.entries.any(
        (e) => e.value == id && (before == null || e.key < before),
      ) ||
      draft?.source == id ||
      bookings.values.any((b) => b.source == id) ||
      history.any((w) => w.source == id);

  void deletePlan(String id, Day day) {
    final original = _savedPlan(id);
    final revisions = plans.where((p) => p.programId == original.programId);
    final ids = revisions.map((p) => p.id).toSet();
    planDrafts.removeWhere((d) => d.programId == original.programId);
    // Keep previous slots, one-off bookings and today's workout intact.
    deletedPlans.addAll(ids);
    _cancelStarts(ids, day);
    if (!ids.any(_referenced)) {
      plans.removeWhere((p) => ids.contains(p.id));
      deletedPlans.removeAll(ids);
    }
  }

  Plan _replace(Plan original, Plan edited, Day from) {
    final keep = _referenced(original.id, before: from);
    final next = edited.copy(id: keep ? uid() : original.id)
      .._origin = keep ? original.programId : original._origin;
    if (keep) {
      plans.add(next);
    } else {
      plans[plans.indexOf(original)] = next;
    }
    planDrafts.removeWhere((d) => d.programId == original.programId);
    return next;
  }

  Day _planEditStart(Day day) {
    final locked =
        (draft?.plan != null && draft?.day == day) ||
        linked(day) != null ||
        transfers.containsKey(day) ||
        transfers.containsValue(day);
    return locked ? day + 1 : day;
  }

  // Preview only the calendar. No diary entries or workouts are copied.
  List<Day> conflictingTransfers(Plan original, Plan edited, Day day) {
    final from = _planEditStart(day);
    if (!transfers.values.any((d) => d >= from)) return const [];
    final preview = Journal()
      ..plans = [...plans, edited]
      ..schedule = {...schedule}
      ..cycleOrigins.addAll(cycleOrigins)
      ..transfers = {...transfers};
    preview._updateSchedule(original, edited, from);
    return [
      for (final e in transfers.entries)
        if (!preview.transfers.containsKey(e.key)) e.value,
    ]..sort();
  }

  /// A normal save changes only this program. Preserve the start of the
  /// current round, future switches and any workout already in progress.
  Plan updatePlan(String id, Plan edited, Day day) {
    final original = _savedPlan(id);
    require(edited.ready, 'Добавьте упражнение в каждый тренировочный день');
    final from = _planEditStart(day);
    final next = _replace(original, edited, from);
    _updateSchedule(original, next, from);
    return next;
  }

  void _updateSchedule(Plan original, Plan next, Day from) {
    final id = original.id;
    final start = _startAt(from);
    if (schedule[start] == id && start < from) {
      schedule[from] = next.id;
      final cycle = original.cycle;
      if (cycle != null && next.cycle != null) {
        final origin = cycleOrigins[start] ?? start;
        cycleOrigins[from] = from - (from - origin) % cycle.length;
      }
    }
    schedule.updateAll((d, plan) => d >= from && plan == id ? next.id : plan);
    if (next.cycle == null) {
      cycleOrigins.removeWhere((d, _) => d >= from && schedule[d] == next.id);
    }
    transfers.removeWhere(
      (src, dst) =>
          dst >= from &&
          (scheduledSlot(src) == null || scheduledSlot(dst) != null),
    );
  }

  Plan activateSavedPlan(
    String id,
    Map<int, int> weekdays,
    Day day, {
    TrainingCycle? cycle,
    Day? start,
    Plan? edited,
  }) {
    final original = _savedPlan(id);
    final scheduled = (edited ?? original).scheduled(weekdays, cycle: cycle);
    final from = _checkedStart(day, start);
    final pending = pendingStart(id, day);
    if (pending != null && pending < from) _cancelStarts({id}, day);
    final changed = cycle != null
        ? !cycle.sameAs(original.cycle)
        : original.cycle != null ||
              weekdays.entries.any((e) => e.key != e.value);
    final selected = changed || edited != null
        ? _replace(original, scheduled, from)
        : original;
    activate(selected, day, start: from);
    return selected;
  }

  List<Plan> planDrafts = [];
  List<Plan> get newPlanDrafts =>
      planDrafts.where((d) => d.programId == d.id).toList();
  Plan? editFor(Plan plan) =>
      planDrafts.where((d) => d.programId == plan.programId).firstOrNull;
  void savePlanDraft(Plan draft) {
    planDrafts.removeWhere((p) => p.id == draft.id);
    planDrafts.add(draft);
  }

  void finishPlan(Plan plan, Day day, {required bool select, Day? start}) {
    require(plan.ready, 'Добавьте упражнение в каждый тренировочный день');
    if (select) {
      activate(plan, day, start: start);
    } else {
      plans.add(plan);
    }
    plan._origin = null;
    planDrafts.removeWhere((p) => p.id == plan.id);
  }

  Map<Day, String> schedule = {};
  // Only edits that split an ongoing cycle need a separate time origin.
  final Map<Day, Day> cycleOrigins = {};
  void _removeStarts(bool Function(Day, String) remove) {
    schedule.removeWhere(remove);
    cycleOrigins.removeWhere((d, _) => !schedule.containsKey(d));
  }

  Map<Day, Day> transfers = {};
  Map<Day, Day> breaks = {};
  final bookings = <Day, WorkoutSeed>{};
  List<Session> history = [];
  Session? draft;
  List<Measure> body = [];
  List<Period> periods = [];
  // Backups before version 3 usually omitted the tag. Validate the source
  // before normalizing it, but never let stored metadata select the engine.
  static const ratingVersion = 4;
  static int storedRatingVersion(Json raw) {
    if (!raw.containsKey('sportVersion')) return 2;
    final value = raw['sportVersion'];
    require(value is int && value >= 2 && value <= ratingVersion);
    return value as int;
  }

  // Previously saved achievement dates remain part of the diary.
  Map<int, Day>? priorAwards;

  String get unit => lb ? 'фунт.' : 'кг';
  String weight(int g) => '${mass(g, lb)} $unit';
  Period? get current => periods.lastOrNull;
  bool stopped(Day d) => breaks.entries.any((e) => d >= e.key && d <= e.value);

  /// Only completed, earlier sessions can supply suggestions. Never copy a
  /// row into the current session until it has been confirmed.
  Iterable<({Session session, Move move})> previousMoves(
    Exercise ex,
    Day day,
    int start, {
    String? exclude,
  }) sync* {
    for (final s in history.reversed) {
      if (s.id == exclude ||
          s.day > day ||
          (s.day == day && s.start >= start)) {
        continue;
      }
      for (final move in s.moves.reversed) {
        if (move.ex.id == ex.id &&
            move.ex.kind == ex.kind &&
            move.sets.isNotEmpty) {
          yield (session: s, move: move);
        }
      }
    }
  }

  Move prepareMove(Move move, Day day, int start, {String? exclude}) {
    final old = previousMoves(
      move.ex,
      day,
      start,
      exclude: exclude,
    ).firstOrNull?.move.settings;
    if (old == null) return move.copy();
    final own = move.settings;
    return move.copy(
      withSettings: SetPlan(
        step: own.step,
        marker: own.marker,
        warm: own.warm ?? old.warm,
        work: own.work ?? old.work,
        finish: own.finish ?? old.finish,
      ),
    );
  }

  Day _startAt(Day d) => schedule.keys.where((v) => v <= d).fold(-1, max);

  Plan? active(Day d) => _planAtStart(_startAt(d));
  Plan? _planAtStart(Day start) {
    final id = schedule[start];
    return plans.where((p) => p.id == id).firstOrNull;
  }

  /// Always resolve a transfer by its original date and activation. Even
  /// reusing the same version on a new date starts a fresh cycle.
  Slot? scheduledSlot(Day source, {Day? movedTo}) {
    final start = _startAt(source);
    final p = _planAtStart(start);
    if (p == null) return null;
    final cycle = p.cycle;
    final key = cycle == null
        ? date(source).weekday
        : cycle.keyAt(source - (cycleOrigins[start] ?? start));
    if (key == null || !p.days.containsKey(key)) return null;
    return Slot(source, movedTo ?? source, p, key);
  }

  Slot? slot(Day d) {
    if (transfers.containsKey(d)) return null;
    final src =
        transfers.entries.where((e) => e.value == d).firstOrNull?.key ?? d;
    return scheduledSlot(src, movedTo: d);
  }

  Day earliestStart(Day d) =>
      active(d) == null &&
          !schedule.containsKey(d) &&
          !transfers.containsValue(d)
      ? d
      : d + 1;

  Day _checkedStart(Day d, Day? start) {
    final earliest = earliestStart(d);
    final from = start ?? earliest;
    require(
      from >= earliest && from <= 100000,
      'Проверьте дату начала программы',
    );
    return from;
  }

  void activate(Plan? p, Day d, {Day? start}) {
    final from = _checkedStart(d, start);
    if (p != null && !plans.contains(p)) plans.add(p);
    _removeStarts((date, _) => date >= from);
    if (p != null || active(d) != null) schedule[from] = p?.id ?? '';
    transfers.removeWhere(
      (k, v) => k >= from || (v >= from && scheduledSlot(v) != null),
    );
  }

  Session? linked(Day d) =>
      history.where((w) => w.day == d && w.plan != null).firstOrNull;

  bool passed(Session w) {
    final s = slot(w.day);
    return w.plan != null &&
        s != null &&
        s.plan.id == w.plan &&
        s.count(w) >= s.requiredSets;
  }

  List<Measure> evidence(Day d) {
    final entries = body.where((m) => m.type == 0 && m.day <= d).toList()
      ..sort((a, b) => a.day.compareTo(b.day));
    if (entries.isEmpty) return [];
    final old = current?.kg;
    final next = category(entries.last.value);
    if (old == null || old == next) return [entries.last];
    final valid = entries
        .where(
          (m) =>
              m.day > d - 14 &&
              m.day >= current!.day &&
              category(m.value) == next &&
              (next > old
                  ? m.value >= old * 1000 + 500
                  : m.value <= (old - 10) * 1000 - 500),
        )
        .toList();
    if (valid.length < 3 || valid.last.day - valid.first.day < 7) return [];
    return [valid.first, valid[valid.length - 2], valid.last];
  }

  void finish(Session w, int seconds, int t) {
    require(w.work.isNotEmpty && seconds > 0 && draft?.id == w.id);
    require(!history.any((x) => x.id == w.id));
    w.end = w.start + seconds * 1000 + w.pausedMs;
    w.completedAt = t;
    w.paused = w.restEnd = w.restLeft = null;
    if (w.booking != null) bookings.remove(w.booking);
    history.add(w);
    draft = null;
  }

  Json meta() => {
    'name': name,
    'sportVersion': ratingVersion,
    if (priorAwards case final snapshot?)
      'priorAwards': snapshot.map((k, v) => MapEntry('$k', v)),
    if (heightCm != null) 'heightCm': heightCm,
    'avatar': avatar,
    'lb': lb,
    'background': background.name,
    'cardOutlines': cardOutlines,
    'glass': {
      'brightness': glass.brightness,
      'transparency': glass.transparency,
      'blur': glass.blur,
    },
    'sound': sound,
    'vibrate': vibrate,
    'rest': rest,
    'auto': auto,
    'lastClock': lastClock,
    'custom': custom,
    'favorites': favorites.toList(),
    'archived': archived.toList(),
    'plans': plans,
    if (deletedPlans.isNotEmpty) 'deletedPlans': deletedPlans.toList(),
    'planDrafts': planDrafts,
    'schedule': schedule.map((k, v) => MapEntry('$k', v)),
    if (cycleOrigins.isNotEmpty)
      'cycleOrigins': cycleOrigins.map((k, v) => MapEntry('$k', v)),
    'transfers': transfers.map((k, v) => MapEntry('$k', v)),
    if (bookings.isNotEmpty) 'bookings': bookings.values.toList(),
    'breaks': breaks.map((k, v) => MapEntry('$k', v)),
    'body': body,
    'periods': periods,
  };
  Json toJson() => {...meta(), 'history': history, 'draft': draft};
  factory Journal.read(Json j) {
    storedRatingVersion(j);
    final data = Journal()
      ..name = j['name']
      ..heightCm = j['heightCm']
      ..avatar = j['avatar']
      ..lb = j['lb']
      ..background =
          AppBackground.values
              .where((v) => v.name == j['background'])
              .firstOrNull ??
          AppBackground.black
      ..cardOutlines = j['cardOutlines'] ?? false
      ..glass = _readGlass(j['glass'])
      ..sound = j['sound']
      ..vibrate = j['vibrate']
      ..rest = j['rest']
      ..auto = j['auto']
      ..lastClock = j['lastClock']
      ..custom = rows(j['custom'], Exercise.read)
      ..favorites = Set<String>.from(j['favorites'])
      ..archived = Set<String>.from(j['archived'])
      ..plans = rows(j['plans'], Plan.read)
      ..deletedPlans = Set<String>.from(j['deletedPlans'] ?? [])
      ..planDrafts = rows(j['planDrafts'] ?? [], Plan.read)
      ..body = rows(j['body'], Measure.read)
      ..periods = rows(j['periods'], Period.read)
      ..history = rows(j['history'], Session.read)
      ..draft = j['draft'] == null ? null : Session.read(j['draft']);
    if (j.containsKey('priorAwards')) {
      data.priorAwards = {
        for (final e in (j['priorAwards'] as Map).entries)
          int.parse(e.key): e.value,
      };
    }
    for (final seed in rows(j['bookings'] ?? [], WorkoutSeed.read)) {
      require(!data.bookings.containsKey(seed.day));
      data.bookings[seed.day] = seed;
    }
    for (final e in (j['schedule'] as Json).entries) {
      data.schedule[int.parse(e.key)] = e.value;
    }
    for (final e in (j['cycleOrigins'] as Json? ?? {}).entries) {
      data.cycleOrigins[int.parse(e.key)] = e.value;
    }
    for (final e in (j['transfers'] as Json).entries) {
      data.transfers[int.parse(e.key)] = e.value;
    }
    for (final e in (j['breaks'] as Json).entries) {
      data.breaks[int.parse(e.key)] = e.value;
    }
    data.sort();
    // Older versions could revive a hidden plan by cancelling its successor.
    // A clock rollback must never detach a recorded workout from its slot.
    final day = max(
      today(),
      max(data.history.lastOrNull?.day ?? 0, data.draft?.day ?? 0),
    );
    final tomorrow = data.active(day + 1);
    if (tomorrow != null && data.deletedPlans.contains(tomorrow.id)) {
      data._cancelStarts({tomorrow.id}, day);
    }
    return data;
  }
  void sort() {
    history.sort((a, b) {
      final day = a.day.compareTo(b.day);
      return day != 0
          ? day
          : a.start != b.start
          ? a.start.compareTo(b.start)
          : a.id.compareTo(b.id);
    });
    body.sort((a, b) => a.day.compareTo(b.day));
  }

  Journal();
}
