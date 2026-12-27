import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'accounts.dart';
import 'domain/journal.dart';
import 'domain/progress.dart';
import 'domain/sport.dart';
import 'domain/registration.dart';
import 'domain/backup.dart';

export 'accounts.dart' show local;

final messages = GlobalKey<ScaffoldMessengerState>();
void hint(String text) {
  messages.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
}

final store = DiaryStore();

class DiaryStore extends ChangeNotifier {
  DiaryStore({this.accounts = const LocalAccounts()});
  AccountRepository accounts;
  // An in-memory journal starts in guest mode. open() restores the real
  // session (including an explicit sign-out) before the app is mounted.
  Profile? profile = Profile.guest;
  // Only an already authenticated session can be recovered at startup.
  Profile? _failedProfile;
  Profile? get backupOwner => _failedProfile ?? profile;
  bool _switching = false;
  String? appVersion;

  Future<void> loadVersion() async {
    try {
      appVersion = await local.invokeMethod<String>('appVersion');
    } on MissingPluginException {
      appVersion = null;
    } on PlatformException {
      appVersion = null;
    }
  }

  Journal data = Journal();
  Json groups = {};
  List<Score> scores = [];
  Score? get score => scores.lastOrNull;
  SportScore? sport;
  Day get scoreDay => _day;
  Map<int, Day> _awards(Journal journal, List<Score> old, SportScore? current) {
    if (current == null) return badges(journal, old);
    final result = badges(journal, const []);
    for (final entry in [
      ...?journal.priorAwards?.entries,
      ...current.awards.entries,
    ]) {
      if (entry.value < (result[entry.key] ?? 100001)) {
        result[entry.key] = entry.value;
      }
    }
    return result;
  }

  Map<int, Day> earned = {};
  Map<String, String> _saved = {};
  // Completed sessions are edited on a copy. Only a draft changes in place.
  Map<String, Session> _completed = {};
  String? _progressInputs;
  // The other inputs to replay and badges are the completed sessions and
  // the scoring day. Compare values, since period credits can mutate in place.
  String _inputs(Json meta) => jsonEncode([
    meta['sportVersion'],
    meta['priorAwards'],
    meta['periods'],
    meta['body'],
    meta['plans'],
    meta['schedule'],
    meta['transfers'],
    meta['breaks'],
  ]);
  String _meta = jsonEncode(Journal().meta());
  bool saving = false;
  bool persistent = false;
  bool get clockError => nowMs() + 300000 < data.lastClock;
  int _day = today();
  Timer? pulse;
  String? error;
  Journal decode(String meta, Iterable<String> sessions) {
    final raw = jsonDecode(meta) as Json;
    final workouts = sessions.map((s) => jsonDecode(s) as Json).toList();
    raw['history'] = workouts.where((w) => w['end'] != null).toList();
    raw['draft'] = workouts.where((w) => w['end'] == null).singleOrNull;
    require(workouts.where((w) => w['end'] == null).length <= 1);
    final j = Journal.read(raw);
    validate(j);
    return j;
  }

  Future<void> open() async {
    Profile? current;
    try {
      groups = jsonDecode(
        await rootBundle.loadString('assets/rating_rules_v1.json'),
      )['groups'];
      current = await accounts.restore();
      await _load(current);
    } catch (e) {
      await _load(null);
      _failedProfile = current;
      error =
          'Не удалось открыть дневник. Проверьте свободное место и повторите попытку.';
      debugPrint('Ошибка открытия: ${e.runtimeType}');
    }
  }

  Future<bool> enter(
    PendingProfile candidate, {
    RegistrationLevel? level,
    Future<Journal?> Function()? recover,
    required bool Function() stillHere,
    required VoidCallback committing,
  }) async {
    if (_switching || saving || profile != null || error != null) return false;
    _switching = true;
    try {
      if (level != null &&
          (candidate.register == null || candidate.profile.login == null)) {
        throw StateError('Initial measurements require a new account');
      }
      final initial = level?.initialJournal();
      if (initial != null) validate(initial);
      return await _load(
        candidate.profile,
        initial: initial,
        recover: candidate.register == null && recover != null
            ? () async => stillHere() ? await recover() : null
            : null,
        commit: () async {
          if (!stillHere()) return false;
          committing();
          if (initial == null) {
            await candidate.commit();
          } else {
            await candidate.register!(jsonEncode(initial.meta()));
          }
          return true;
        },
      );
    } finally {
      _switching = false;
    }
  }

  Future<bool> signOut() async {
    final current = backupOwner;
    if (current == null || saving || _switching) return false;
    _switching = true;
    try {
      await accounts.signOut(current);
      messages.currentState?.clearSnackBars();
      await _load(null);
      return true;
    } finally {
      _switching = false;
    }
  }

  Future<bool> _load(
    Profile? next, {
    Journal? initial,
    Future<Journal?> Function()? recover,
    Future<bool> Function()? commit,
  }) async {
    final db = next == null
        ? null
        : await local.invokeMapMethod<String, dynamic>('open', next.id);
    final sessions = db == null
        ? <String>[]
        : List<String>.from(db['sessions']);
    if (initial != null && db != null) {
      throw StateError('Journal already exists');
    }
    final Journal journal;
    try {
      journal = db == null
          ? initial ?? Journal()
          : decode(db['meta'], sessions);
    } catch (_) {
      // Signed-out profiles have no access to the private SQLite snapshot.
      // Only a confirmed, valid ZIP can re-activate a damaged diary.
      if (recover == null || commit == null || next == null) rethrow;
      final copy = await recover();
      if (copy == null) return false;
      validate(copy);
      replay(copy, groups, _scoreDay(copy));
      if (copy.sportVersion == 3) sportReplay(copy, _scoreDay(copy));
      if (!await commit()) return false;
      try {
        await _write(copy, next, replace: true);
        return await _load(next);
      } catch (_) {
        await accounts.signOut(next);
        rethrow;
      }
    }
    final saved = {
      for (final row in sessions) jsonDecode(row)['id'] as String: row,
    };
    final day = _scoreDay(journal);
    final newScores = replay(journal, groups, day);
    final newSport = journal.sportVersion == 3
        ? sportReplay(journal, day)
        : null;
    final newEarned = _awards(journal, newScores, newSport);
    if (commit != null && !await commit()) return false;
    pulse?.cancel();
    error = null;
    _failedProfile = null;
    profile = next;
    persistent = next != null;
    data = journal;
    _meta = db?['meta'] ?? jsonEncode(journal.meta());
    _completed = {for (final w in data.history) w.id: w};
    _saved = saved;
    _day = day;
    _progressInputs = _inputs(journal.meta());
    scores = newScores;
    sport = newSport;
    earned = newEarned;
    if (persistent) {
      pulse = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    }
    notifyListeners();
    return true;
  }

  Day _scoreDay(Journal j) => nowMs() + 300000 < j.lastClock
      ? civil(DateTime.fromMillisecondsSinceEpoch(j.lastClock))
      : today();

  void refresh() {
    _day = _scoreDay(data);
    _progressInputs = _inputs(data.meta());
    scores = replay(data, groups, _day);
    sport = data.sportVersion == 3 ? sportReplay(data, _day) : null;
    earned = _awards(data, scores, sport);
    notifyListeners();
  }

  void tick() {
    if (saving || _switching || profile == null) return;
    if (_day != _scoreDay(data)) refresh();
    final w = data.draft;
    if (w?.restEnd != null && w!.restEnd! <= nowMs()) {
      change((_) => w.restEnd = null).then((ok) {
        if (!ok) return;
        if (data.sound && persistent) local.invokeMethod('tone');
        if (data.vibrate) HapticFeedback.vibrate();
        hint('Отдых завершён');
      });
    }
  }

  Future<({String meta, Map<String, String> updated, bool historyChanged})>
  _write(
    Journal data,
    Profile? owner, {
    required bool replace,
    bool reset = false,
  }) async {
    data.sort();
    if (!reset) data.lastClock = maxClock(data.lastClock);
    validate(data);
    final meta = jsonEncode(data.meta());
    require(
      utf8.encode(meta).length < 1500000,
      'Достигнут лимит профиля. Создайте резервную копию.',
    );
    final updated = <String, String>{};
    final changed = <Json>[];
    var historyChanged = replace || _completed.length != data.history.length;
    for (final w in [...data.history, ?data.draft]) {
      if (!replace && identical(_completed[w.id], w)) {
        updated[w.id] = _saved[w.id]!;
        continue;
      }
      if (w.end != null) historyChanged = true;
      final payload = jsonEncode(w);
      require(
        utf8.encode(payload).length < 1500000,
        'Превышен размер одной тренировки',
      );
      updated[w.id] = payload;
      if (replace || payload != _saved[w.id]) {
        changed.add({
          'id': w.id,
          'payload': payload,
          'draft': w.end == null,
          'planned': w.plan != null,
          'day': w.day,
        });
      }
    }
    if (owner != null) {
      await local.invokeMethod('save', {
        'owner': owner.id,
        'meta': meta,
        'changed': changed,
        'removed': _saved.keys.where((id) => !updated.containsKey(id)).toList(),
        'replace': replace && !reset,
        'reset': reset,
      });
    }
    return (meta: meta, updated: updated, historyChanged: historyChanged);
  }

  Future<bool> change(
    void Function(Journal) edit, {
    Journal? replace,
    bool reset = false,
  }) async {
    final recovering = _failedProfile != null && replace != null && !reset;
    final owner = recovering ? _failedProfile : profile;
    if (saving || _switching || owner == null) return false;
    saving = true;
    final before = earned;
    try {
      if (replace != null) data = replace;
      edit(data);
      final (:meta, :updated, :historyChanged) = await _write(
        data,
        persistent || recovering ? owner : null,
        replace: replace != null,
        reset: reset,
      );
      if (recovering) {
        await open();
        return error == null;
      }
      _meta = meta;
      _saved = updated;
      if (historyChanged) _completed = {for (final w in data.history) w.id: w};
      if (!historyChanged &&
          _day == _scoreDay(data) &&
          _progressInputs == _inputs(data.meta())) {
        notifyListeners();
        return true;
      }
      refresh();
      if (replace == null) {
        final newAwards = earned.keys.where((id) => !before.containsKey(id));
        if (newAwards.isNotEmpty) {
          hint('Получено: ${newAwards.map((id) => awards[id]).join(" · ")}');
        } else if (before.length > earned.length) {
          hint('После изменения истории часть достижений отозвана');
        }
      }
      return true;
    } catch (e) {
      data = decode(_meta, _saved.values);
      refresh();
      hint(
        e is FormatException
            ? e.message
            : 'Запись не удалась. Проверьте место и повторите операцию.',
      );
      return false;
    } finally {
      saving = false;
    }
  }

  int maxClock(int last) => last > nowMs() ? last : nowMs();
}
