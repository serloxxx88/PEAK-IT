import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'accounts.dart';
import 'domain/journal.dart';
import 'domain/progress.dart';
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
  Map<int, Day> earned = {};
  Map<String, String> _saved = {};
  // Completed sessions are edited on a copy. Only a draft changes in place.
  Map<String, Session> _completed = {};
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
    try {
      groups = jsonDecode(
        await rootBundle.loadString('assets/rating_rules_v1.json'),
      )['groups'];
      final current = await accounts.restore();
      await _load(current);
      error = null;
    } catch (e) {
      error =
          'Не удалось открыть дневник. Проверьте свободное место и повторите попытку.';
      debugPrint('Ошибка открытия: ${e.runtimeType}');
    }
  }

  Future<bool> enter(
    PendingProfile candidate, {
    RegistrationLevel? level,
    required bool Function() stillHere,
    required VoidCallback committing,
  }) async {
    if (_switching || saving || profile != null) return false;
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
    final current = profile;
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
    final journal = db == null
        ? initial ?? Journal()
        : decode(db['meta'], sessions);
    final saved = {
      for (final row in sessions) jsonDecode(row)['id'] as String: row,
    };
    final newScores = replay(journal, groups, _scoreDay(journal));
    final newEarned = badges(journal, newScores);
    if (commit != null && !await commit()) return false;
    pulse?.cancel();
    profile = next;
    persistent = next != null;
    data = journal;
    _meta = db?['meta'] ?? jsonEncode(journal.meta());
    _completed = {for (final w in data.history) w.id: w};
    _saved = saved;
    _day = today();
    scores = newScores;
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
    _day = today();
    scores = replay(data, groups, _scoreDay(data));
    earned = badges(data, scores);
    notifyListeners();
  }

  void tick() {
    if (saving || _switching || profile == null) return;
    if (_day != today()) refresh();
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

  Future<bool> change(
    void Function(Journal) edit, {
    Journal? replace,
    bool reset = false,
  }) async {
    if (saving || _switching || profile == null) return false;
    saving = true;
    final before = earned;
    try {
      if (replace != null) data = replace;
      edit(data);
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
      for (final w in [...data.history, ?data.draft]) {
        if (replace == null && identical(_completed[w.id], w)) {
          updated[w.id] = _saved[w.id]!;
          continue;
        }
        final payload = jsonEncode(w);
        require(
          utf8.encode(payload).length < 1500000,
          'Превышен размер одной тренировки',
        );
        updated[w.id] = payload;
        if (replace != null || payload != _saved[w.id]) {
          changed.add({
            'id': w.id,
            'payload': payload,
            'draft': w.end == null,
            'planned': w.plan != null,
            'day': w.day,
          });
        }
      }
      if (persistent) {
        await local.invokeMethod('save', {
          'owner': profile!.id,
          'meta': meta,
          'changed': changed,
          'removed': _saved.keys
              .where((id) => !updated.containsKey(id))
              .toList(),
          'replace': replace != null && !reset,
          'reset': reset,
        });
      }
      _meta = meta;
      _saved = updated;
      _completed = {for (final w in data.history) w.id: w};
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
