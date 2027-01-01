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

final appNavigator = GlobalKey<NavigatorState>();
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
  SportScore? sport;
  Day get scoreDay => _day;
  Map<int, Day> _awards(Journal journal, SportScore? current) {
    final result = badges(journal);
    for (final entry in [
      ...?journal.priorAwards?.entries,
      ...?current?.awards.entries,
    ]) {
      if (entry.value < (result[entry.key] ?? 100001)) {
        result[entry.key] = entry.value;
      }
    }
    return result;
  }

  Map<int, Day> earned = {};
  Map<String, String> _saved = {};
  // Old one-off bookings can still occupy a unique SQLite schedule slot.
  // Reindex them on save, before inserting a planned session on the same day.
  Set<String> _oldSlots = {};
  // Completed sessions are edited on a copy. Only a draft changes in place.
  Map<String, Session> _completed = {};
  String? _progressInputs;
  // The other inputs to replay and badges are the completed sessions and
  // the scoring day. Compare values, since period credits can mutate in place.
  String _inputs(Json meta) => jsonEncode([
    meta['priorAwards'],
    meta['periods'],
    meta['body'],
    meta['plans'],
    meta['schedule'],
    meta['cycleOrigins'],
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

  Future<bool> signOut() => _leave(backupOwner, accounts.signOut);

  Future<bool> deleteAccount(Profile owner, String password) {
    if (owner != profile || owner.login == null || password.isEmpty) {
      return Future.value(false);
    }
    return _leave(
      owner,
      (current) => accounts.deleteAccount(current, password),
    );
  }

  Future<bool> _leave(
    Profile? current,
    Future<void> Function(Profile) finish,
  ) async {
    if (current == null || saving || _switching) return false;
    _switching = true;
    try {
      await finish(current);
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
      sportReplay(copy, _scoreDay(copy));
      if (!await commit()) return false;
      try {
        await _write(copy, next, replace: true);
        return await _load(next);
      } catch (_) {
        await accounts.signOut(next);
        rethrow;
      }
    }
    final saved = <String, String>{};
    final oldSlots = <String>{};
    for (final row in sessions) {
      final raw = jsonDecode(row);
      final id = raw['id'] as String;
      saved[id] = row;
      if (raw['booking'] != null && raw['plan'] != null) oldSlots.add(id);
    }
    final day = _scoreDay(journal);
    final newSport = sportReplay(journal, day);
    final newEarned = _awards(journal, newSport);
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
    _oldSlots = oldSlots;
    _day = day;
    _progressInputs = _inputs(journal.meta());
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
    sport = sportReplay(data, _day);
    earned = _awards(data, sport);
    notifyListeners();
  }

  /// Reuse the normal replay and badge paths without writing or touching a live
  /// draft. Completed sessions are immutable during replay.
  ({
    int? elo,
    int? collected,
    int? season,
    int? personal,
    int? streak,
    Set<int> lost,
  })
  previewPause(Day from, Day through) {
    final preview =
        Journal.read(jsonDecode(jsonEncode({...data.meta(), 'history': []})))
          ..history = data.history
          ..breaks[from] = through;
    final day = _scoreDay(preview);
    final next = sportReplay(preview, day);
    final projected = _awards(preview, next);
    return (
      elo: next?.elo,
      collected: next?.collected,
      season: next?.days.season,
      personal: next?.days.personal,
      streak: next?.days.streak,
      lost: earned.keys.toSet().difference(projected.keys.toSet()),
    );
  }

  Set<int> lostForWorkout(Session session, {bool deleting = false}) {
    if (earned.isEmpty) return {};
    final preview =
        Journal.read(jsonDecode(jsonEncode({...data.meta(), 'history': []})))
          ..history = [
            for (final saved in data.history)
              if (saved.id != session.id) saved,
            if (!deleting) session,
          ]
          ..sort();
    _checkPriorAwards(preview);
    final day = _scoreDay(preview);
    final projected = _awards(preview, sportReplay(preview, day));
    return earned.keys.toSet().difference(projected.keys.toSet());
  }

  void tick() {
    if (saving || _switching || profile == null) return;
    if (_day != _scoreDay(data)) refresh();
    final w = data.draft;
    if (w == null || w.restAlerted) return;
    final remaining = w.restSeconds(nowMs());
    if (remaining != null && remaining <= 0) {
      change((_) => w.restAlerted = true).then((ok) {
        if (!ok) return;
        if (data.sound && persistent) local.invokeMethod('tone');
        if (data.vibrate) HapticFeedback.vibrate();
        hint('Отдых завершён');
      });
    }
  }

  // A corrected workout can invalidate a previously saved milestone.
  void _checkPriorAwards(Journal journal) {
    final saved = journal.priorAwards;
    if (saved == null || saved.isEmpty) return;
    final current = {for (final w in journal.history) w.id: w};
    // The editor always saves a copy. Compare normalized workouts, not
    // obsolete fields from the raw rows or a change to the session note.
    Day? earliest;
    for (final old in _completed.values) {
      final next = current[old.id];
      if (identical(old, next)) continue;
      if (next != null &&
          jsonEncode(old.toJson()..remove('note')) ==
              jsonEncode(next.toJson()..remove('note'))) {
        continue;
      }
      if (earliest == null || old.day < earliest) earliest = old.day;
    }
    if (earliest == null) return;
    final until = _scoreDay(journal);
    final awards = sportReplay(journal, until)?.awards ?? const <int, Day>{};
    saved.removeWhere(
      (id, day) =>
          earliest! <= day && (awards[id] == null || awards[id]! > day),
    );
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
    if (!replace) _checkPriorAwards(data);
    final meta = jsonEncode(data.meta());
    require(
      utf8.encode(meta).length < 1500000,
      'Достигнут лимит профиля. Создайте резервную копию.',
    );
    final updated = <String, String>{};
    final changed = <Json>[], reindexed = <Json>[];
    var historyChanged = replace || _completed.length != data.history.length;
    for (final w in [...data.history, ?data.draft]) {
      final reindex = !replace && _oldSlots.contains(w.id);
      if (!replace && !reindex && identical(_completed[w.id], w)) {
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
        (reindex ? reindexed : changed).add({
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
        'changed': [...reindexed, ...changed],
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
      _oldSlots.clear();
      if (historyChanged) _completed = {for (final w in data.history) w.id: w};
      if (!historyChanged &&
          _day == _scoreDay(data) &&
          _progressInputs == _inputs(data.meta())) {
        notifyListeners();
        return true;
      }
      refresh();
      if (replace == null) {
        final gained = earned.keys.toSet().difference(before.keys.toSet());
        final lost = before.keys.toSet().difference(earned.keys.toSet());
        if (gained.isNotEmpty || lost.isNotEmpty) {
          final text = [
            if (gained.isNotEmpty)
              gained.length == 1
                  ? earnedTitle(gained.single)
                  : 'Получено достижений · ${gained.length}',
            if (lost.isNotEmpty) 'Отозвано достижений · ${lost.length}',
          ].join('\n');
          messages.currentState
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(text),
                action: lost.isEmpty && gained.length == 1
                    ? null
                    : SnackBarAction(
                        label: lost.isEmpty ? 'Посмотреть' : 'Подробнее',
                        onPressed: () {
                          final nav = appNavigator.currentState;
                          final overlay = nav?.overlay?.context;
                          if (overlay == null) return;
                          showDialog<void>(
                            context: overlay,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Достижения'),
                              content: SingleChildScrollView(
                                child: Text(
                                  [
                                    for (final id in gained)
                                      'Получено · ${earnedTitle(id)}',
                                    for (final id in lost)
                                      'Отозвано · ${earnedTitle(id)}',
                                  ].join('\n'),
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Закрыть'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            );
        }
      }
      return true;
    } catch (e) {
      data = decode(_meta, _saved.values);
      _completed = {for (final w in data.history) w.id: w};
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
