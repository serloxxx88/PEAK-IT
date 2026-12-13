import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'domain/journal.dart';
import 'domain/progress.dart';
import 'domain/backup.dart';

const local = MethodChannel('peakit/local');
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
      final db = await local.invokeMapMethod<String, dynamic>('open');
      if (db != null) {
        _meta = db['meta'];
        final sessions = List<String>.from(db['sessions']);
        data = decode(_meta, sessions);
        _completed = {for (final w in data.history) w.id: w};
        _saved = {
          for (final row in sessions) jsonDecode(row)['id'] as String: row,
        };
      } else {
        data = Journal();
        _meta = jsonEncode(data.meta());
        _saved = {};
        _completed = {};
      }
      persistent = true;
      error = null;
      refresh();
      pulse?.cancel();
      pulse = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    } catch (e) {
      error =
          'Не удалось открыть дневник. Проверьте свободное место и повторите попытку.';
      debugPrint('Ошибка открытия: ${e.runtimeType}');
    }
  }

  void refresh() {
    _day = today();
    scores = replay(
      data,
      groups,
      clockError
          ? civil(DateTime.fromMillisecondsSinceEpoch(data.lastClock))
          : _day,
    );
    earned = badges(data, scores);
    notifyListeners();
  }

  void tick() {
    if (saving) return;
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
    if (saving) return false;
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
