import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/security/app_lock_service.dart';

String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('FIPS SHA-256 and RFC HMAC-SHA256 vectors', () {
    expect(hex(sha256(utf8.encode('abc'))),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    expect(hex(sha256([])),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    expect(hex(hmacSha256(List.filled(20, 0x0b), utf8.encode('Hi There'))),
        'b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7');
  });
  test('PBKDF2-HMAC-SHA256 known vectors', () {
    final password = utf8.encode('password'), salt = utf8.encode('salt');
    expect(hex(pbkdf2HmacSha256(password, salt, 1)),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b');
    expect(hex(pbkdf2HmacSha256(password, salt, 2)),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
  });
  test('validates, salts, verifies and clears PINs', () async {
    final store = InMemoryPrivacySecretStore();
    final service = AppLockService(secretStore: store);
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
    expect(firstJson['v'], 1);
    expect(firstJson['iter'], 20000);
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
  test('rejects malformed or unsupported stored records', () async {
    final store = InMemoryPrivacySecretStore();
    final service = AppLockService(secretStore: store);
    for (final payload in [
      '',
      '{',
      '[]',
      '{}',
      '{"v":1,"iter":999999999,"salt":"AA==","hash":"AA=="}'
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
            backgroundedAt: at, now: now, timeoutSeconds: timeout);
    expect(locks(null, 0), isFalse);
    expect(locks(now, 0), isTrue);
    for (final timeout in [30, 60, 300]) {
      expect(locks(now.subtract(Duration(seconds: timeout - 1)), timeout),
          isFalse);
      expect(locks(now.subtract(Duration(seconds: timeout)), timeout), isTrue);
    }
    expect(locks(now.add(const Duration(seconds: 10)), 0), isFalse);
  });
}
