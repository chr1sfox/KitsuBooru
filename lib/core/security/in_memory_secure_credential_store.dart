import 'dart:convert';

import '../models/profile_credentials.dart';
import 'secure_credential_store.dart';

/// Deterministic in-memory [SecureCredentialStore] for unit and integration
/// tests.
///
/// Performs the exact same JSON serialization round-trip as
/// [FlutterSecureCredentialStore] and exposes failure-injection hooks so
/// rollback tests can prove SQLite <-> SecureStorage consistency.
class InMemorySecureCredentialStore implements SecureCredentialStore {
  InMemorySecureCredentialStore({
    this.failOnWriteKey,
    this.failOnWriteCallNumber,
    this.failOnReadKey,
    this.failOnDeleteKey,
    this.failureFactory,
  });

  final Map<String, String> _storage = <String, String>{};

  /// If set, [writeCredentials] throws when called with this exact key.
  String? failOnWriteKey;

  /// If set (1-based), [writeCredentials] throws on this call number.
  int? failOnWriteCallNumber;

  /// If set, [readCredentials] throws when called with this exact key.
  String? failOnReadKey;

  /// If set, [deleteCredentials] throws when called with this exact key.
  String? failOnDeleteKey;

  /// Optional factory to customize simulated exceptions.
  Exception Function(String operation, String key)? failureFactory;

  int _writeCallCount = 0;

  /// Number of [writeCredentials] invocations since creation or reset.
  int get writeCallCount => _writeCallCount;

  /// Unmodifiable snapshot of keys currently stored.
  Set<String> get storedKeys => Set<String>.unmodifiable(_storage.keys);

  /// Number of stored credential entries.
  int get length => _storage.length;

  /// Whether no credentials are currently stored.
  bool get isEmpty => _storage.isEmpty;

  /// Returns whether [key] currently exists in the in-memory store.
  bool containsKey(String key) => _storage.containsKey(key);

  /// Clears all stored entries (does not alter failure configuration).
  void clear() => _storage.clear();

  /// Resets failure simulation fields and counters.
  void resetFailureSimulation() {
    failOnWriteKey = null;
    failOnWriteCallNumber = null;
    failOnReadKey = null;
    failOnDeleteKey = null;
    failureFactory = null;
    _writeCallCount = 0;
  }

  @override
  String buildKey(String profileLocalUuid) =>
      buildSecureCredentialKey(profileLocalUuid);

  @override
  Future<void> writeCredentials(
    String key,
    ProfileCredentials credentials,
  ) async {
    _validateKey(key);
    _writeCallCount += 1;

    if (failOnWriteKey == key || failOnWriteCallNumber == _writeCallCount) {
      throw _buildFailure('write', key);
    }

    if (credentials.isEmpty) {
      _storage.remove(key);
      return;
    }

    _storage[key] = jsonEncode(credentials.toJson());
  }

  @override
  Future<ProfileCredentials?> readCredentials(String key) async {
    _validateKey(key);
    if (failOnReadKey == key) {
      throw _buildFailure('read', key);
    }

    final raw = _storage[key];
    if (raw == null || raw.isEmpty) {
      return null;
    }

    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw SecureCredentialStoreException(
        'Corrupted credential payload for key "$key".',
      );
    }
    final credentials = ProfileCredentials.fromJson(decoded);
    return credentials.isEmpty ? null : credentials;
  }

  @override
  Future<void> deleteCredentials(String key) async {
    _validateKey(key);
    if (failOnDeleteKey == key) {
      throw _buildFailure('delete', key);
    }
    _storage.remove(key);
  }

  @override
  Future<void> deleteAll(Iterable<String> keys) async {
    Object? firstError;
    for (final key in keys.toSet()) {
      try {
        await deleteCredentials(key);
      } catch (error) {
        firstError ??= error;
      }
    }
    if (firstError != null) {
      throw firstError;
    }
  }

  Exception _buildFailure(String operation, String key) {
    if (failureFactory != null) {
      return failureFactory!(operation, key);
    }
    return SecureCredentialStoreException(
      'Simulated secure storage $operation failure for key "$key".',
    );
  }

  void _validateKey(String key) {
    if (key.trim().isEmpty) {
      throw ArgumentError.value(key, 'key', 'Credential key must not be empty');
    }
  }
}
