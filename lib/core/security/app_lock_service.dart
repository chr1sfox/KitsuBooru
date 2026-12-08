import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class PrivacySecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecurePrivacySecretStore implements PrivacySecretStore {
  FlutterSecurePrivacySecretStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(storageNamespace: 'kitsu_credentials'),
            );
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class InMemoryPrivacySecretStore implements PrivacySecretStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

/// Parameters for Argon2id PIN hashing.
class Argon2idParams {
  const Argon2idParams({
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
    this.hashLength = 32,
  });

  /// OWASP baseline starting point: 19 MiB (19456 KiB), 2 iterations, p = 1.
  static const Argon2idParams owaspBaseline = Argon2idParams(
    memoryKiB: 19 * 1024,
    iterations: 2,
    parallelism: 1,
    hashLength: 32,
  );

  /// Conservative safety bounds when parsing stored records to prevent DoS/OOM.
  static const int minMemoryKiB = 1024;
  static const int maxMemoryKiB = 64 * 1024;
  static const int minIterations = 1;
  static const int maxIterations = 16;
  static const int minParallelism = 1;
  static const int maxParallelism = 4;

  final int memoryKiB;
  final int iterations;
  final int parallelism;
  final int hashLength;

  bool get isValid =>
      memoryKiB >= minMemoryKiB &&
      memoryKiB <= maxMemoryKiB &&
      iterations >= minIterations &&
      iterations <= maxIterations &&
      parallelism >= minParallelism &&
      parallelism <= maxParallelism &&
      hashLength == 32;
}

/// Parsed representation of a stored PIN hash record.
sealed class StoredPinRecord {
  const StoredPinRecord({required this.salt, required this.hash});
  final Uint8List salt;
  final Uint8List hash;
}

/// Legacy v1 PBKDF2-HMAC-SHA256 record (migrated to Argon2id on successful unlock).
class LegacyPbkdf2PinRecord extends StoredPinRecord {
  const LegacyPbkdf2PinRecord({
    required super.salt,
    required super.hash,
    required this.iterations,
  });
  final int iterations;
}

/// Version 2 Argon2id record with explicit algorithm & KDF parameters.
class Argon2idPinRecord extends StoredPinRecord {
  const Argon2idPinRecord({
    required super.salt,
    required super.hash,
    required this.params,
  });
  final Argon2idParams params;
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  var difference = a.length ^ b.length;
  final length = max(a.length, b.length);
  for (var i = 0; i < length; i++) {
    difference |= (i < a.length ? a[i] : 0) ^ (i < b.length ? b[i] : 0);
  }
  return difference == 0;
}

/// Runs Argon2id key derivation inside a background isolate to avoid blocking UI.
Future<Uint8List> deriveArgon2idInIsolate({
  required List<int> secretBytes,
  required List<int> salt,
  required Argon2idParams params,
}) {
  final secretCopy = Uint8List.fromList(secretBytes);
  final saltCopy = Uint8List.fromList(salt);
  final memory = params.memoryKiB;
  final iterations = params.iterations;
  final parallelism = params.parallelism;
  final hashLength = params.hashLength;
  return Isolate.run(() async {
    final algorithm = Argon2id(
      memory: memory,
      parallelism: parallelism,
      iterations: iterations,
      hashLength: hashLength,
    );
    final key = await algorithm.deriveKey(
      secretKey: SecretKey(secretCopy),
      nonce: saltCopy,
    );
    final bytes = await key.extractBytes();
    return Uint8List.fromList(bytes);
  });
}

/// Runs library PBKDF2-HMAC-SHA256 inside a background isolate (legacy v1 verification only).
Future<Uint8List> derivePbkdf2Sha256InIsolate({
  required List<int> secretBytes,
  required List<int> salt,
  required int iterations,
  int bits = 256,
}) {
  final secretCopy = Uint8List.fromList(secretBytes);
  final saltCopy = Uint8List.fromList(salt);
  return Isolate.run(() async {
    final algorithm = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: bits,
    );
    final key = await algorithm.deriveKey(
      secretKey: SecretKey(secretCopy),
      nonce: saltCopy,
    );
    final bytes = await key.extractBytes();
    return Uint8List.fromList(bytes);
  });
}

class AppLockService {
  AppLockService({
    PrivacySecretStore? secretStore,
    Argon2idParams argon2Params = defaultArgon2Params,
  })  : _store = secretStore ?? FlutterSecurePrivacySecretStore(),
        _argon2Params = argon2Params {
    if (!argon2Params.isValid) {
      throw ArgumentError('Invalid Argon2id parameters');
    }
  }

  static const String pinStorageKey = 'kitsu.privacy.pin.v1';
  static const int legacyPbkdf2Iterations = 20000;
  static const int saltLengthBytes = 16;
  static const int hashLengthBytes = 32;

  /// Default Argon2id parameters for new/migrated PIN hashes.
  /// Tuned based on real mobile benchmarks (starting from OWASP 19 MiB / t=2 / p=1).
  static const Argon2idParams defaultArgon2Params =
      Argon2idParams.owaspBaseline;

  final PrivacySecretStore _store;
  final Argon2idParams _argon2Params;

  static bool isValidPinFormat(String pin) =>
      RegExp(r'^[0-9]{4,6}$').hasMatch(pin);

  static StoredPinRecord? parseRecord(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return null;
      final version = data['v'];
      final saltRaw = data['salt'];
      final hashRaw = data['hash'];
      if (saltRaw is! String || hashRaw is! String) return null;
      final salt = base64Decode(saltRaw);
      final hash = base64Decode(hashRaw);
      if (salt.length != saltLengthBytes || hash.length != hashLengthBytes) {
        return null;
      }

      if (version == 2) {
        if (data['alg'] != 'argon2id') return null;
        final memory = data['m'];
        final iterations = data['t'];
        final parallelism = data['p'];
        if (memory is! int || iterations is! int || parallelism is! int) {
          return null;
        }
        final params = Argon2idParams(
          memoryKiB: memory,
          iterations: iterations,
          parallelism: parallelism,
          hashLength: hash.length,
        );
        if (!params.isValid) return null;
        return Argon2idPinRecord(salt: salt, hash: hash, params: params);
      }

      if (version == 1) {
        final iter = data['iter'];
        if (iter is! int || iter != legacyPbkdf2Iterations) return null;
        return LegacyPbkdf2PinRecord(
          salt: salt,
          hash: hash,
          iterations: iter,
        );
      }

      return null;
    } on FormatException {
      return null;
    }
  }

  static Uint8List _generateSalt() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(saltLengthBytes, (_) => random.nextInt(256)),
    );
  }

  Future<bool> hasPin() async =>
      parseRecord(await _store.read(pinStorageKey)) != null;

  Future<StoredPinRecord?> readRecord() async =>
      parseRecord(await _store.read(pinStorageKey));

  Future<void> setPin(String pin) async {
    if (!isValidPinFormat(pin)) {
      throw ArgumentError('PIN must contain 4 to 6 digits');
    }
    final salt = _generateSalt();
    final hash = await deriveArgon2idInIsolate(
      secretBytes: utf8.encode(pin),
      salt: salt,
      params: _argon2Params,
    );
    await _store.write(
      pinStorageKey,
      jsonEncode({
        'v': 2,
        'alg': 'argon2id',
        'm': _argon2Params.memoryKiB,
        't': _argon2Params.iterations,
        'p': _argon2Params.parallelism,
        'salt': base64Encode(salt),
        'hash': base64Encode(hash),
      }),
    );
  }

  /// Verifies [pin] against the stored record off the UI isolate.
  /// Automatically migrates legacy v1 PBKDF2-HMAC-SHA256 records to v2 Argon2id
  /// immediately after a successful verification.
  Future<bool> verifyPin(String pin) async {
    if (!isValidPinFormat(pin)) return false;
    final record = parseRecord(await _store.read(pinStorageKey));
    if (record == null) return false;

    final pinBytes = utf8.encode(pin);
    final Uint8List derived;
    switch (record) {
      case Argon2idPinRecord():
        derived = await deriveArgon2idInIsolate(
          secretBytes: pinBytes,
          salt: record.salt,
          params: record.params,
        );
        return _constantTimeEquals(derived, record.hash);
      case LegacyPbkdf2PinRecord():
        derived = await derivePbkdf2Sha256InIsolate(
          secretBytes: pinBytes,
          salt: record.salt,
          iterations: record.iterations,
          bits: record.hash.length * 8,
        );
        final matched = _constantTimeEquals(derived, record.hash);
        if (matched) {
          // Best-effort transparent upgrade to Argon2id v2.
          try {
            await setPin(pin);
          } catch (_) {
            // Keep unlock working even if migration write fails transiently.
          }
        }
        return matched;
    }
  }

  Future<void> clearPin() => _store.delete(pinStorageKey);

  static bool shouldLockAfterBackground({
    required DateTime? backgroundedAt,
    required DateTime now,
    required int timeoutSeconds,
  }) =>
      backgroundedAt != null &&
      now.difference(backgroundedAt).inSeconds >= timeoutSeconds;
}
