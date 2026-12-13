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
String workingSets(int count) {
  final teen = count % 100 >= 11 && count % 100 <= 14;
  final word = teen
      ? 'рабочих подходов'
      : switch (count % 10) {
          1 => 'рабочий подход',
          2 || 3 || 4 => 'рабочих подхода',
          _ => 'рабочих подходов',
        };
  return '$count $word';
}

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
  bool get rated => ['bench', 'deadlift', 'squat'].contains(id);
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

class Entry {
  final int g, reps, seconds, at;
  final bool warm, control, assisted;
  final String note;
  Entry({
    this.g = 0,
    this.reps = 0,
    this.seconds = 0,
    this.warm = false,
    this.control = false,
    this.assisted = false,
    this.note = '',
    int? at,
  }) : at = at ?? nowMs();
  int? get best => warm || assisted ? null : estimate(g, reps);
  bool valid(Format f) =>
      g >= 0 &&
      g <= 2000000 &&
      (f == Format.body || f == Format.time || g > 0) &&
      (f != Format.time || g == 0) &&
      (f.timed
          ? seconds > 0 && seconds <= 86400 && reps == 0
          : reps > 0 && reps <= 10000 && seconds == 0) &&
      (!control || (!warm && !assisted && best != null));
  Json toJson() => {
    'g': g,
    'reps': reps,
    'sec': seconds,
    'warm': warm,
    'control': control,
    'assisted': assisted,
    'note': note,
    'at': at,
  };
  factory Entry.read(Json j) => Entry(
    g: j['g'],
    reps: j['reps'],
    seconds: j['sec'],
    warm: j['warm'],
    control: j['control'],
    assisted: j['assisted'],
    note: j['note'],
    at: j['at'] as int,
  );
}

class Move {
  final Exercise ex;
  int target, goal;
  final List<Entry> sets;
  final String? original;
  Move(
    this.ex, {
    this.target = 0,
    this.goal = 0,
    this.original,
    List<Entry>? sets,
  }) : sets = sets ?? [];
  Iterable<Entry> get work => sets.where((s) => !s.warm);
  Move copy() =>
      Move(ex, target: target, goal: goal, original: original, sets: [...sets]);
  Json toJson() => {
    'ex': ex,
    'target': target,
    'goal': goal,
    'original': original,
    'sets': sets,
  };
  factory Move.read(Json j) => Move(
    Exercise.read(j['ex']),
    target: j['target'],
    goal: j['goal'],
    original: j['original'],
    sets: rows(j['sets'], Entry.read),
  );
}

class Plan {
  final String id;
  String name;
  final Map<int, List<Move>> days;
  Plan(this.name, this.days, {String? id}) : id = id ?? uid();
  Json toJson() => {
    'id': id,
    'name': name,
    'days': days.map((k, v) => MapEntry('$k', v)),
  };
  factory Plan.read(Json j) => Plan(
    j['name'],
    (j['days'] as Json).map(
      (k, v) => MapEntry(int.parse(k), rows(v, Move.read)),
    ),
    id: j['id'] as String,
  );
  Plan version() => Plan(
    name,
    days.map((k, v) => MapEntry(k, [for (final m in v) m.copy()])),
  );
}

class Session {
  final String id;
  final int start, offset;
  Day day;
  final String? plan;
  final List<Move> moves;
  String note;
  int? end, paused, restEnd, restLeft, completedAt;
  int pausedMs;
  Session(
    this.day,
    this.moves, {
    this.plan,
    this.note = '',
    this.end,
    this.completedAt,
    this.paused,
    this.pausedMs = 0,
    this.restEnd,
    this.restLeft,
    String? id,
    int? start,
    int? offset,
  }) : id = id ?? uid(),
       start = start ?? nowMs(),
       offset = offset ?? DateTime.now().timeZoneOffset.inMinutes;
  int seconds(int now) =>
      max(0, ((end ?? paused ?? now) - start - pausedMs) ~/ 1000);
  Iterable<Entry> get work => moves.expand((m) => m.work);
  void togglePause(int t) {
    if (paused == null) {
      paused = t;
    } else {
      pausedMs += max(0, t - paused!);
      paused = null;
    }
  }

  Json toJson() => {
    'id': id,
    'day': day,
    'moves': moves,
    'plan': plan,
    'note': note,
    'start': start,
    'offset': offset,
    'end': end,
    'completedAt': completedAt,
    'paused': paused,
    'pausedMs': pausedMs,
    'restEnd': restEnd,
    'restLeft': restLeft,
  };
  factory Session.read(Json j) => Session(
    j['day'],
    rows(j['moves'], Move.read),
    id: j['id'] as String,
    plan: j['plan'],
    note: j['note'],
    start: j['start'] as int,
    offset: j['offset'] as int,
    end: j['end'],
    completedAt: j['completedAt'],
    paused: j['paused'],
    pausedMs: j['pausedMs'],
    restEnd: j['restEnd'],
    restLeft: j['restLeft'],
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

const maxElo = 2100;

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
  List<Move> get moves => plan.days[date(source).weekday]!;
  Slot(this.source, this.day, this.plan);
  int get requiredSets =>
      (moves.fold<int>(0, (n, m) => n + m.target) * 3 + 4) ~/ 5;
  int count(Session w) {
    final available = <String, int>{};
    for (final m in w.moves) {
      final key = m.original ?? m.ex.id;
      available[key] = (available[key] ?? 0) + m.work.length;
    }
    var count = 0;
    for (final m in moves) {
      final done = min(available[m.ex.id] ?? 0, m.target);
      available[m.ex.id] = (available[m.ex.id] ?? 0) - done;
      count += done;
    }
    return count;
  }
}

class Journal {
  String name = '';
  int avatar = 0, rest = 90, lastClock = 0;
  bool lb = false, sound = true, vibrate = true, auto = true;
  List<Exercise> custom = [];
  Set<String> favorites = {}, archived = {};
  List<Plan> plans = [];
  Map<Day, String> schedule = {};
  Map<Day, Day> transfers = {};
  Map<Day, Day> breaks = {};
  List<Session> history = [];
  Session? draft;
  List<Measure> body = [];
  List<Period> periods = [];
  String get unit => lb ? 'фунт.' : 'кг';
  String weight(int g) => '${mass(g, lb)} $unit';
  Period? get current => periods.lastOrNull;
  bool stopped(Day d) => breaks.entries.any((e) => d >= e.key && d <= e.value);
  Plan? active(Day d) {
    final start = schedule.keys.where((v) => v <= d).fold(-1, max);
    return plans.where((p) => p.id == schedule[start]).firstOrNull;
  }

  Slot? slot(Day d) {
    if (transfers.containsKey(d)) return null;
    final src =
        transfers.entries.where((e) => e.value == d).firstOrNull?.key ?? d;
    final p = active(src);
    if (p == null || !p.days.containsKey(date(src).weekday)) return null;
    return Slot(src, d, p);
  }

  void activate(Plan? p, Day d) {
    final start =
        active(d) == null &&
            !schedule.containsKey(d) &&
            !transfers.containsValue(d)
        ? d
        : d + 1;
    if (p != null && !plans.contains(p)) plans.add(p);
    schedule[start] = p?.id ?? '';
    transfers.removeWhere(
      (k, v) =>
          k >= start ||
          (v >= start && (p?.days.containsKey(date(v).weekday) ?? false)),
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
    history.add(w);
    draft = null;
  }

  Json meta() => {
    'name': name,
    'avatar': avatar,
    'lb': lb,
    'sound': sound,
    'vibrate': vibrate,
    'rest': rest,
    'auto': auto,
    'lastClock': lastClock,
    'custom': custom,
    'favorites': favorites.toList(),
    'archived': archived.toList(),
    'plans': plans,
    'schedule': schedule.map((k, v) => MapEntry('$k', v)),
    'transfers': transfers.map((k, v) => MapEntry('$k', v)),
    'breaks': breaks.map((k, v) => MapEntry('$k', v)),
    'body': body,
    'periods': periods,
  };
  Json toJson() => {...meta(), 'history': history, 'draft': draft};
  factory Journal.read(Json j) {
    final data = Journal()
      ..name = j['name']
      ..avatar = j['avatar']
      ..lb = j['lb']
      ..sound = j['sound']
      ..vibrate = j['vibrate']
      ..rest = j['rest']
      ..auto = j['auto']
      ..lastClock = j['lastClock']
      ..custom = rows(j['custom'], Exercise.read)
      ..favorites = Set<String>.from(j['favorites'])
      ..archived = Set<String>.from(j['archived'])
      ..plans = rows(j['plans'], Plan.read)
      ..body = rows(j['body'], Measure.read)
      ..periods = rows(j['periods'], Period.read)
      ..history = rows(j['history'], Session.read)
      ..draft = j['draft'] == null ? null : Session.read(j['draft']);
    for (final e in (j['schedule'] as Json).entries) {
      data.schedule[int.parse(e.key)] = e.value;
    }
    for (final e in (j['transfers'] as Json).entries) {
      data.transfers[int.parse(e.key)] = e.value;
    }
    for (final e in (j['breaks'] as Json).entries) {
      data.breaks[int.parse(e.key)] = e.value;
    }
    data.sort();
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
