import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:peakit/accounts.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/registration.dart';
import 'package:peakit/ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Two offline identities isolate sessions, protective copies and guest history',
    (t) async {
      final db = DiaryStore();
      await db.open();
      expect(db.error, isNull);
      expect(
        db.profile,
        isNull,
        reason: 'Use a signed-out disposable emulator.',
      );
      final accounts = db.accounts;
      final id = DateTime.now().microsecondsSinceEpoch;
      final a = 'A_$id', b = 'B_$id', password = ' test 🏔 $id ';
      Future<void> enter(
        PendingProfile user, {
        RegistrationLevel? level,
      }) async {
        expect(
          await db.enter(
            user,
            level: level,
            stillHere: () => true,
            committing: () {},
          ),
          isTrue,
        );
        expect(db.profile!.id, user.profile.id);
      }

      Future<void> leave() async {
        expect(await db.signOut(), isTrue);
        expect(db.data.draft, isNull);
        expect(db.pulse?.isActive, isNot(true));
      }

      await enter(accounts.guest());
      final original = jsonEncode(db.data);
      await leave();
      final alice = await accounts.authenticate(a, password, create: true);
      final stale = await accounts.authenticate(a, password, create: true);
      await enter(
        alice,
        level: const RegistrationLevel(78500, 'F', adult: true),
      );
      expect(db.data.body.single.value, 78500);
      expect(db.data.periods.single.key, 'F80');
      final workout = Session(today(), [
        Move(catalog.first, sets: [Entry(g: 40000, reps: 5)]),
      ]);
      expect(
        await db.change((j) {
          j.name = 'Алиса';
          j.background = AppBackground.mountain;
          j.draft = workout;
        }),
        isTrue,
      );
      final archive = backup(db.data);
      expect(await db.change((_) {}, replace: restore(archive)), isTrue);
      await db.open();
      expect(db.profile!.login, a);
      expect(db.data.draft!.id, workout.id);
      await leave();

      // Both requests cleared the login check before either was activated.
      // The UNIQUE constraint now fails inside the attached transaction.
      await expectLater(
        db.enter(
          stale,
          level: const RegistrationLevel(80100, 'M', adult: true),
          stillHere: () => true,
          committing: () {},
        ),
        throwsA(isA<PlatformException>()),
      );
      expect(db.profile, isNull);
      expect(await accounts.restore(), isNull);
      expect(await local.invokeMethod('open', stale.profile.id), isNull);

      await expectLater(
        accounts.authenticate(a.toLowerCase(), password, create: true),
        throwsA(
          isA<AccessFailure>().having(
            (e) => e.problem,
            'problem',
            AccessProblem.taken,
          ),
        ),
      );
      await expectLater(
        accounts.authenticate(a, password.trim(), create: false),
        throwsA(
          isA<AccessFailure>().having(
            (e) => e.problem,
            'problem',
            AccessProblem.denied,
          ),
        ),
      );
      expect(await accounts.restore(), isNull);
      await expectLater(
        local.invokeMethod('open', alice.profile.id),
        throwsA(isA<PlatformException>()),
      );

      const shortPassword = 'Summit42';
      await expectLater(
        accounts.authenticate(b, 'Summit4', create: true),
        throwsFormatException,
      );
      final bob = await accounts.authenticate(b, shortPassword, create: true);
      await enter(bob, level: const RegistrationLevel(80100, 'M', adult: true));
      expect(db.data.body.single.value, 80100);
      expect(db.data.periods.single.key, 'M90');
      expect(db.data.draft, isNull);
      expect(db.data.background, AppBackground.black);
      expect(await local.invokeMethod('previous', bob.profile.id), isNull);
      await expectLater(
        local.invokeMethod('open', alice.profile.id),
        throwsA(isA<PlatformException>()),
      );
      await expectLater(
        local.invokeMethod('previous', alice.profile.id),
        throwsA(isA<PlatformException>()),
      );
      expect(await db.change((j) => j.name = 'Борис'), isTrue);
      await leave();

      await enter(
        await accounts.authenticate(a.toLowerCase(), password, create: false),
      );
      expect(db.profile!.login, a);
      expect(db.data.name, 'Алиса');
      expect(db.data.body.single.value, 78500);
      expect(db.data.periods.single.key, 'F80');
      expect(db.data.background, AppBackground.mountain);
      expect(db.data.draft!.id, workout.id);
      final previous = await local.invokeMapMethod<String, dynamic>(
        'previous',
        alice.profile.id,
      );
      expect(
        db
            .decode(previous!['meta'], List<String>.from(previous['sessions']))
            .draft!
            .id,
        workout.id,
      );
      final owner = db.profile!;
      expect(await db.deleteAccount(bob.profile, shortPassword), isFalse);
      await expectLater(
        db.deleteAccount(owner, password.trim()),
        throwsA(isA<AccessFailure>()),
      );
      await db.open();
      expect(db.profile!.id, owner.id);
      expect(db.data.draft!.id, workout.id);
      expect(await local.invokeMethod('previous', owner.id), isNotNull);
      expect(await db.deleteAccount(db.profile!, password), isTrue);
      await db.open();
      expect(db.profile, isNull);
      expect(db.data.draft, isNull);
      expect(await accounts.suggestedLogin(a), isNull);
      await expectLater(
        accounts.authenticate(a, password, create: false),
        throwsA(isA<AccessFailure>()),
      );
      await expectLater(
        local.invokeMethod('previous', owner.id),
        throwsA(isA<PlatformException>()),
      );
      await expectLater(
        local.invokeMethod('save', {
          'owner': owner.id,
          'meta': '{}',
          'changed': [],
          'removed': [],
          'replace': false,
          'reset': false,
        }),
        throwsA(isA<PlatformException>()),
      );
      expect(await local.invokeMethod('open', owner.id), isNull);
      final fresh = await accounts.authenticate(a, shortPassword, create: true);
      await enter(fresh);
      expect(db.profile!.id, isNot(owner.id));
      expect(db.data.name, isEmpty);
      expect(db.data.body, isEmpty);
      expect(db.data.draft, isNull);
      expect(await local.invokeMethod('previous', fresh.profile.id), isNull);
      expect(restore(archive).draft!.id, workout.id);
      expect(await db.deleteAccount(fresh.profile, shortPassword), isTrue);
      await enter(await accounts.authenticate(b, shortPassword, create: false));
      expect(db.data.name, 'Борис');
      expect(db.data.periods.single.key, 'M90');
      expect(await db.change((_) {}, replace: Journal(), reset: true), isTrue);
      await leave();
      await enter(await accounts.authenticate(b, shortPassword, create: false));
      expect(db.data.name, isEmpty);
      expect(db.data.periods, isEmpty);
      expect(await db.deleteAccount(db.profile!, shortPassword), isTrue);
      await enter(accounts.guest());
      expect(await db.deleteAccount(Profile.guest, password), isFalse);
      expect(jsonEncode(db.data), original);
      await leave();
    },
  );
}
