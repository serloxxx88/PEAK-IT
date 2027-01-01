import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/accounts.dart';
import 'package:peakit/domain/journal.dart';
import 'package:peakit/store.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const accounts = LocalAccounts();
  const pass = ' Строка с пробелами 🌄 ';
  tearDown(() => messenger.setMockMethodCallHandler(local, null));

  test(
    'Argon2id, unique salts, significant whitespace and local login case',
    () async {
      final users = <String, Map>{};
      messenger.setMockMethodCallHandler(local, (call) async {
        final args = call.arguments;
        expect(args.toString(), isNot(contains(pass.trim())));
        switch (call.method) {
          case 'profileSalt':
            return users[(args as String).toLowerCase()]?['salt'];
          case 'activateProfile':
            users[(args['login'] as String).toLowerCase()] = args as Map;
            return null;
          case 'verifyProfile':
            final row = users[(args['login'] as String).toLowerCase()];
            if (row == null ||
                !listEquals<int>(row['verifier'], args['verifier'])) {
              return null;
            }
            return {'id': row['id'], 'login': row['login']};
          case 'deleteAccount':
            final row = users['mike']!;
            expect(args.keys, unorderedEquals(['id', 'verifier']));
            if (args['id'] != row['id'] ||
                !listEquals<int>(row['verifier'], args['verifier'])) {
              return false;
            }
            users.remove('mike');
            return true;
        }
        fail(call.method);
      });
      final first = await accounts.authenticate('Mike', pass, create: true);
      expect(users, isEmpty);
      await first.commit();
      await (await accounts.authenticate(
        'Mike_2',
        pass,
        create: true,
      )).commit();
      expect(users['mike']!['verifier'], hasLength(32));
      expect(users['mike']!['salt'], hasLength(16));
      expect(
        users['mike']!['verifier'],
        isNot(equals(users['mike_2']!['verifier'])),
      );
      await expectLater(
        accounts.authenticate('MIKE', pass, create: true),
        throwsA(
          isA<AccessFailure>().having(
            (e) => e.suggestion,
            'suggestion',
            'MIKE_3',
          ),
        ),
      );
      await expectLater(
        accounts.authenticate('Mike', pass.trim(), create: false),
        throwsA(
          isA<AccessFailure>().having(
            (e) => e.problem,
            'problem',
            AccessProblem.denied,
          ),
        ),
      );
      final login = await accounts.authenticate('mike', pass, create: false);
      expect(login.profile.id, first.profile.id);
      expect(login.profile.login, 'Mike');
      await expectLater(
        accounts.deleteAccount(login.profile, pass.trim()),
        throwsA(isA<AccessFailure>()),
      );
      expect(users, hasLength(2));
      await accounts.deleteAccount(login.profile, pass);
      expect(users.keys, ['mike_2']);
      expect(await accounts.suggestedLogin('MIKE'), isNull);
      final fresh = await accounts.authenticate('Mike', pass, create: true);
      expect(fresh.profile.id, isNot(first.profile.id));
    },
  );

  test(
    'A cancelled, corrupt or failed activation never replaces the current data',
    () async {
      final db = DiaryStore()..profile = null;
      var ready = false, commits = 0;
      var corrupt = false;
      messenger.setMockMethodCallHandler(local, (call) async {
        expect(call.method, 'open');
        return {
          'meta': corrupt
              ? '!'
              : jsonEncode((Journal()..name = 'Hidden').meta()),
          'sessions': <String>[],
        };
      });
      Future<bool> attempt() => db.enter(
        PendingProfile(const Profile('test', 'user'), () async {
          commits++;
          throw PlatformException(code: 'disk-full');
        }),
        stillHere: () => ready,
        committing: () {},
      );
      expect(await attempt(), false);
      ready = true;
      corrupt = true;
      await expectLater(attempt(), throwsFormatException);
      expect(commits, 0);
      corrupt = false;
      await expectLater(attempt(), throwsA(isA<PlatformException>()));
      expect(commits, 1);
      expect(db.profile, isNull);
      expect(db.data.name, isEmpty);
      expect(await db.change((j) => j.name = 'Stale'), false);
      expect(db.pulse, isNull);
    },
  );
}
