import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/security/app_lock_service.dart';

class ThrowingPrivacySecretStore implements PrivacySecretStore {
  @override
  Future<String?> read(String key) => Future.error(StateError('Keystore error'));

  @override
  Future<void> write(String key, String value) =>
      Future.error(StateError('Keystore error'));

  @override
  Future<void> delete(String key) => Future.error(StateError('Keystore error'));
}

String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  const fastTestArgon2 = Argon2idParams(
    memoryKiB: 1024,
    iterations: 1,
    parallelism: 1,
  );

  test('library PBKDF2-HMAC-SHA256 matches RFC 8018 known vectors', () async {
    final password = utf8.encode('password');
    final salt = utf8.encode('salt');
    expect(
      hex(await derivePbkdf2Sha256InIsolate(
          secretBytes: password, salt: salt, iterations: 1)),
      '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
    );
    expect(
      hex(await derivePbkdf2Sha256InIsolate(
          secretBytes: password, salt: salt, iterations: 2)),
      'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
    );
  });

  test('validates, salts with CSPRNG, hashes with Argon2id v2, verifies and clears PINs',
      () async {
    final store = InMemoryPrivacySecretStore();
    final service = AppLockService(
      secretStore: store,
      argon2Params: fastTestArgon2,
    );
    expect(await service.hasPin(), isFalse);
    for (final pin in ['123', '1234567', '12a4', '１２３４', '1234\n']) {
      expect(AppLockService.isValidPinFormat(pin), isFalse);
      await expectLater(service.setPin(pin), throwsArgumentError);
    }
    for (final pin in ['1234', '12345', '123456']) {
      expect(AppLockService.isValidPinFormat(pin), isTrue);
    }
    for (final pin in ['12345', '123456']) {
      await service.setPin(pin);
      expect(await service.verifyPin(pin), isTrue);
    }

    await service.setPin('1234');
    final first = await store.read(AppLockService.pinStorageKey);
    final firstJson = jsonDecode(first!) as Map<String, dynamic>;
    expect(first, isNot(contains('1234')));
    expect(firstJson['v'], 2);
    expect(firstJson['alg'], 'argon2id');
    expect(firstJson['m'], fastTestArgon2.memoryKiB);
    expect(firstJson['t'], fastTestArgon2.iterations);
    expect(firstJson['p'], fastTestArgon2.parallelism);
    expect(base64Decode(firstJson['salt'] as String), hasLength(16));
    expect(base64Decode(firstJson['hash'] as String), hasLength(32));

    expect(await service.hasPin(), isTrue);
    expect(await service.verifyPin('1234'), isTrue);
    expect(await service.verifyPin('4321'), isFalse);

    await service.setPin('1234');
    final second = jsonDecode((await store.read(AppLockService.pinStorageKey))!)
        as Map<String, dynamic>;
    expect(second['salt'], isNot(firstJson['salt']));
    expect(second['hash'], isNot(firstJson['hash']));

    await service.clearPin();
    expect(await service.verifyPin('1234'), isFalse);
    expect(await service.hasPin(), isFalse);
  });

  test('verifies legacy v1 PBKDF2 record via library KDF and auto-migrates to Argon2id v2',
      () async {
    final store = InMemoryPrivacySecretStore();
    final salt = Uint8List.fromList(List<int>.generate(16, (i) => i + 1));
    final legacyHash = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: AppLockService.legacyPbkdf2Iterations,
      bits: 256,
    )
        .deriveKey(secretKey: SecretKey(utf8.encode('2468')), nonce: salt)
        .then((k) => k.extractBytes());

    await store.write(
      AppLockService.pinStorageKey,
      jsonEncode({
        'v': 1,
        'iter': AppLockService.legacyPbkdf2Iterations,
        'salt': base64Encode(salt),
        'hash': base64Encode(legacyHash),
      }),
    );

    final service = AppLockService(
      secretStore: store,
      argon2Params: fastTestArgon2,
    );
    expect(await service.hasPin(), isTrue);
    expect(await service.readRecord(), isA<LegacyPbkdf2PinRecord>());

    // Wrong PIN must fail and leave legacy record untouched.
    expect(await service.verifyPin('9999'), isFalse);
    expect(await service.readRecord(), isA<LegacyPbkdf2PinRecord>());

    // Correct PIN must succeed and auto-migrate to Argon2id v2 with a fresh salt.
    expect(await service.verifyPin('2468'), isTrue);
    final migrated = await service.readRecord();
    expect(migrated, isA<Argon2idPinRecord>());
    final rawMigrated =
        jsonDecode((await store.read(AppLockService.pinStorageKey))!)
            as Map<String, dynamic>;
    expect(rawMigrated['v'], 2);
    expect(rawMigrated['alg'], 'argon2id');
    expect(rawMigrated['salt'], isNot(base64Encode(salt)));

    // Subsequent verification uses the migrated Argon2id v2 record.
    expect(await service.verifyPin('2468'), isTrue);
    expect(await service.verifyPin('0000'), isFalse);
  });

  test('default production Argon2id parameters work end-to-end', () async {
    final store = InMemoryPrivacySecretStore();
    final service = AppLockService(secretStore: store);
    await service.setPin('1357');
    expect(await service.verifyPin('1357'), isTrue);
    expect(await service.verifyPin('7531'), isFalse);
  });

  test('persistent escalating backoff survives restart and resists backward clock skew',
      () async {
    final store = InMemoryPrivacySecretStore();
    var service = AppLockService(
      secretStore: store,
      argon2Params: fastTestArgon2,
    );
    await service.setPin('1234');
    var now = DateTime.utc(2026, 6, 1, 12, 0, 0);

    // 4 wrong attempts -> no cooldown yet
    for (var i = 1; i <= 4; i++) {
      final res = await service.verifyPinAttempt('9999', now: now);
      expect(res.status, PinVerificationStatus.wrongPin);
      expect(res.lockout.failedAttempts, i);
      expect(res.lockout.isLockedOut, isFalse);
    }

    // 5th wrong attempt -> 30s lockout
    final fifth = await service.verifyPinAttempt('9999', now: now);
    expect(fifth.status, PinVerificationStatus.lockedOut);
    expect(fifth.lockout.failedAttempts, 5);
    expect(fifth.lockout.remaining, const Duration(seconds: 30));

    // Simulate app restart (new AppLockService instance reading same secure store)
    service = AppLockService(secretStore: store, argon2Params: fastTestArgon2);
    final persisted = await service.readLockoutStatus(
        now: now.add(const Duration(seconds: 10)));
    expect(persisted.isLockedOut, isTrue);
    expect(persisted.remaining, const Duration(seconds: 20));

    // Even the correct PIN is rejected while locked out
    final duringLockout = await service.verifyPinAttempt(
      '1234',
      now: now.add(const Duration(seconds: 15)),
    );
    expect(duringLockout.status, PinVerificationStatus.lockedOut);

    // Turning clock backward cannot bypass lockout
    final backwardClock = await service.readLockoutStatus(
      now: now.subtract(const Duration(hours: 1)),
    );
    expect(backwardClock.isLockedOut, isTrue);
    expect(backwardClock.remaining, const Duration(seconds: 30));

    // After 30s, 6th wrong attempt -> 60s lockout
    now = now.add(const Duration(seconds: 31));
    final sixth = await service.verifyPinAttempt('9999', now: now);
    expect(sixth.status, PinVerificationStatus.lockedOut);
    expect(sixth.lockout.failedAttempts, 6);
    expect(sixth.lockout.remaining, const Duration(seconds: 60));

    // After 60s, 7th wrong attempt -> 5m lockout
    now = now.add(const Duration(seconds: 61));
    final seventh = await service.verifyPinAttempt('9999', now: now);
    expect(seventh.status, PinVerificationStatus.lockedOut);
    expect(seventh.lockout.remaining, const Duration(minutes: 5));

    // After 5m, 8th wrong attempt -> 15m lockout
    now = now.add(const Duration(minutes: 5, seconds: 1));
    final eighth = await service.verifyPinAttempt('9999', now: now);
    expect(eighth.status, PinVerificationStatus.lockedOut);
    expect(eighth.lockout.remaining, const Duration(minutes: 15));

    // After 15m, correct PIN succeeds and resets lockout completely
    now = now.add(const Duration(minutes: 15, seconds: 1));
    final success = await service.verifyPinAttempt('1234', now: now);
    expect(success.status, PinVerificationStatus.verified);
    expect(success.lockout.failedAttempts, 0);
    expect((await service.readLockoutStatus(now: now)).isLockedOut, isFalse);
  });

  test('checkPinHealth reports missingOrCorrupted and storageError fail-closed',
      () async {
    final store = InMemoryPrivacySecretStore();
    final service = AppLockService(
      secretStore: store,
      argon2Params: fastTestArgon2,
    );
    expect(await service.checkPinHealth(), PinStorageHealth.missingOrCorrupted);
    await store.write(AppLockService.pinStorageKey, '{bad-json');
    expect(await service.checkPinHealth(), PinStorageHealth.missingOrCorrupted);
    final res = await service.verifyPinAttempt('1234');
    expect(res.status, PinVerificationStatus.pinUnavailable);

    final brokenService = AppLockService(
      secretStore: ThrowingPrivacySecretStore(),
      argon2Params: fastTestArgon2,
    );
    expect(await brokenService.checkPinHealth(), PinStorageHealth.storageError);
    final errRes = await brokenService.verifyPinAttempt('1234');
    expect(errRes.status, PinVerificationStatus.storageError);
  });

  test('rejects malformed or out-of-bounds stored records', () async {
    final store = InMemoryPrivacySecretStore();
    final service = AppLockService(
      secretStore: store,
      argon2Params: fastTestArgon2,
    );
    final validSalt = base64Encode(List<int>.filled(16, 7));
    final validHash = base64Encode(List<int>.filled(32, 9));
    for (final payload in [
      '',
      '{',
      '[]',
      '{}',
      '{"v":1,"iter":999999999,"salt":"$validSalt","hash":"$validHash"}',
      '{"v":2,"alg":"scrypt","m":1024,"t":1,"p":1,"salt":"$validSalt","hash":"$validHash"}',
      '{"v":2,"alg":"argon2id","m":999999,"t":2,"p":1,"salt":"$validSalt","hash":"$validHash"}',
      '{"v":2,"alg":"argon2id","m":1024,"t":99,"p":1,"salt":"$validSalt","hash":"$validHash"}',
      '{"v":2,"alg":"argon2id","m":1024,"t":1,"p":8,"salt":"$validSalt","hash":"$validHash"}',
      '{"v":2,"alg":"argon2id","m":1024,"t":1,"p":1,"salt":"AA==","hash":"$validHash"}',
      '{"v":99,"alg":"argon2id","m":1024,"t":1,"p":1,"salt":"$validSalt","hash":"$validHash"}',
    ]) {
      await store.write(AppLockService.pinStorageKey, payload);
      expect(await service.hasPin(), isFalse);
      expect(await service.verifyPin('1234'), isFalse);
    }
  });

  test('background timeout and clock skew', () {
    final now = DateTime.utc(2026, 1, 1);
    bool locks(DateTime? at, int timeout) =>
        AppLockService.shouldLockAfterBackground(
          backgroundedAt: at,
          now: now,
          timeoutSeconds: timeout,
        );
    expect(locks(null, 0), isFalse);
    expect(locks(now, 0), isTrue);
    for (final timeout in [30, 60, 300]) {
      expect(
        locks(now.subtract(Duration(seconds: timeout - 1)), timeout),
        isFalse,
      );
      expect(
        locks(now.subtract(Duration(seconds: timeout)), timeout),
        isTrue,
      );
    }
    expect(locks(now.add(const Duration(seconds: 10)), 0), isFalse);
  });
}
