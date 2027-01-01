import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import 'domain/journal.dart' show plural;

const local = MethodChannel('peakit/local');

class Profile {
  const Profile(this.id, this.login);
  static const guest = Profile('guest', null);
  final String id;
  final String? login;
}

enum AccessProblem { taken, denied, offline, storage }

class AccessFailure implements Exception {
  const AccessFailure(this.problem, [this.suggestion]);
  final AccessProblem problem;
  final String? suggestion;
}

String? loginError(String login) {
  if (login.isEmpty) return 'Введите логин';
  if (login.contains(RegExp(r'\s'))) return 'Уберите пробел в логине';
  if (RegExp(r'[а-яА-ЯёЁ]').hasMatch(login)) return 'Переключитесь на латиницу';
  if (!RegExp(r'^[A-Za-z0-9_]+$').hasMatch(login)) {
    return 'Используйте латинские буквы, цифры и _';
  }
  if (login.length < 3) return _remaining(3 - login.length);
  if (login.length > 24) return _remaining(login.length - 24, shorten: true);
  return null;
}

String _remaining(int n, {bool shorten = false}) =>
    '${shorten ? 'Сократите на' : 'Добавьте ещё'} $n ${plural(n, "символ", "символа", "символов")}';

const minimumPasswordLength = 8;
String? passwordError(String password) => password.isEmpty
    ? 'Введите пароль'
    : password.characters.length < minimumPasswordLength
    ? _remaining(minimumPasswordLength - password.characters.length)
    : null;

/// Authentication can finish after Back. Do not persist a session until
/// the caller is still current and the selected journal has passed validation.
class PendingProfile {
  const PendingProfile(this.profile, this.commit, {this.register});
  final Profile profile;
  final Future<void> Function() commit;
  final Future<void> Function(String meta)? register;
}

abstract interface class AccountRepository {
  Future<Profile?> restore();
  Future<String?> suggestedLogin(String login);
  PendingProfile guest();
  Future<PendingProfile> authenticate(
    String login,
    String password, {
    required bool create,
  });
  Future<void> signOut(Profile profile);
  Future<void> deleteAccount(Profile profile, String password);
}

class LocalAccounts implements AccountRepository {
  const LocalAccounts();

  @override
  Future<Profile?> restore() async {
    final row = await local.invokeMapMethod<String, String?>('currentProfile');
    if (row == null) return null;
    return Profile(row['id']!, row['login']);
  }

  @override
  PendingProfile guest() => _existing(Profile.guest);

  PendingProfile _existing(Profile profile) => PendingProfile(
    profile,
    () => local.invokeMethod<void>('activateProfile', {'id': profile.id}),
  );

  Future<Uint8List?> _salt(String login) =>
      local.invokeMethod<Uint8List>('profileSalt', login);

  @override
  Future<String?> suggestedLogin(String login) async =>
      await _salt(login) == null ? null : _suggest(login);

  Future<String> _suggest(String login) async {
    for (var n = 2; ; n++) {
      final suffix = '_$n';
      final next =
          login.substring(0, min(login.length, 24 - suffix.length)) + suffix;
      if (await _salt(next) == null) return next;
    }
  }

  @override
  Future<PendingProfile> authenticate(
    String login,
    String password, {
    required bool create,
  }) async {
    if (create &&
        (loginError(login) != null || passwordError(password) != null)) {
      throw const FormatException('Проверьте логин и пароль');
    }
    final existing = await _salt(login);
    if (create && existing != null) {
      throw AccessFailure(AccessProblem.taken, await _suggest(login));
    }

    // Unknown logins have the same KDF cost as a wrong password.
    final salt = existing ?? _randomBytes();
    final verifier = await _derive(password, salt);
    if (create) {
      final id = _randomBytes()
          .map((n) => n.toRadixString(16).padLeft(2, '0'))
          .join();
      Future<void> activate([String? meta]) =>
          local.invokeMethod<void>('activateProfile', {
            'id': id,
            'login': login,
            'salt': salt,
            'verifier': verifier,
            'initialMeta': ?meta,
          });
      return PendingProfile(Profile(id, login), activate, register: activate);
    }
    final row = await local.invokeMapMethod<String, String>('verifyProfile', {
      'login': login,
      'verifier': verifier,
    });
    if (row == null) throw const AccessFailure(AccessProblem.denied);
    return _existing(Profile(row['id']!, row['login']!));
  }

  @override
  Future<void> signOut(Profile profile) =>
      local.invokeMethod<void>('signOut', profile.id);

  @override
  Future<void> deleteAccount(Profile profile, String password) async {
    final login = profile.login;
    if (login == null || password.isEmpty) {
      throw const AccessFailure(AccessProblem.denied);
    }
    final salt = await _salt(login);
    if (salt == null) throw const AccessFailure(AccessProblem.denied);
    final deleted = await local.invokeMethod<bool>('deleteAccount', {
      'id': profile.id,
      'verifier': await _derive(password, salt),
    });
    if (deleted != true) throw const AccessFailure(AccessProblem.denied);
  }

  static Uint8List _randomBytes() {
    final rng = Random.secure();
    return Uint8List.fromList(List.generate(16, (_) => rng.nextInt(256)));
  }

  // Stored as kdf=1. Keep the parameters stable across app upgrades.
  static Future<Uint8List> _derive(String password, Uint8List salt) =>
      Isolate.run(() async {
        final key = await Argon2id(
          memory: 19 * 1024,
          iterations: 2,
          parallelism: 1,
          hashLength: 32,
        ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
        return Uint8List.fromList(await key.extractBytes());
      });
}
