import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:peakit/main.dart' as app;
import 'package:peakit/ui.dart';
import 'package:peakit/domain/backup.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Offline save, reopen SQLite, finish, restore archive and reject duplicate',
    (t) async {
      await app.main();
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(store.persistent, true);
      final original = backup(diary);
      expect(
        diary.draft,
        isNull,
        reason: 'Run only on a dedicated test emulator',
      );
      expect(
        diary.history,
        isEmpty,
        reason: 'Run only on a dedicated test emulator',
      );
      final todayId = today();
      final w = Session(todayId, [
        Move(catalog.first, sets: [Entry(g: 60000, reps: 5)]),
      ]);
      final first = store.change((j) => j.draft = w);
      expect(await store.change((j) => j.draft = null), false);
      expect(await first, true);
      await store.open();
      expect(diary.draft!.work.single.g, 60000);
      // Force a UNIQUE violation after the state row has been changed.
      await expectLater(
        local.invokeMethod('save', {
          'meta': '{}',
          'changed': [
            {
              'id': 'duplicate',
              'day': todayId,
              'payload': '{}',
              'draft': true,
              'planned': false,
            },
          ],
          'removed': <String>[],
          'replace': false,
          'reset': false,
        }),
        throwsA(isA<PlatformException>()),
      );
      final afterFailure = await local.invokeMapMethod<String, dynamic>('open');
      expect(
        store
            .decode(
              afterFailure!['meta'],
              List<String>.from(afterFailure['sessions']),
            )
            .draft!
            .id,
        w.id,
      );
      final saved = backup(diary);
      expect(
        await store.change((j) => j.finish(j.draft!, 2400, nowMs())),
        true,
      );
      await store.open();
      expect(diary.history.single.seconds(0), 2400);
      expect(Totals(diary.history).volume, 300000);
      expect(await store.change((_) {}, replace: restore(saved)), true);
      await store.open();
      expect(diary.history, isEmpty);
      expect(diary.draft!.id, w.id);
      final previous = await local.invokeMapMethod<String, dynamic>('previous');
      expect(
        store
            .decode(previous!['meta'], List<String>.from(previous['sessions']))
            .history
            .single
            .id,
        w.id,
      );
      final bad = backup(diary);
      bad[100] ^= 1;
      expect(() => restore(bad), throwsA(anything));
      expect(diary.draft!.id, w.id);
      expect(
        await store.change((_) {}, replace: restore(original), reset: true),
        true,
      );
      await store.open();
      expect(jsonEncode(diary), jsonEncode(restore(original)));
      expect(await local.invokeMethod('previous'), isNull);
      store.pulse?.cancel();
    },
  );
}
