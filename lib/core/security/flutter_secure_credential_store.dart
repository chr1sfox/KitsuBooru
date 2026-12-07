import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/profile_credentials.dart';
import 'secure_credential_store.dart';

/// Production [SecureCredentialStore] backed by [FlutterSecureStorage]
/// (Android Keystore with RSA OAEP SHA-256 + AES-GCM in `flutter_secure_storage` v10).
class FlutterSecureCredentialStore implements SecureCredentialStore {
  FlutterSecureCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                storageNamespace: 'kitsu_credentials',
              ),
            );

  final FlutterSecureStorage _storage;

  @override
  String buildKey(String profileLocalUuid) =>
      buildSecureCredentialKey(profileLocalUuid);

  @override
  Future<void> writeCredentials(
    String key,
    ProfileCredentials credentials,
  ) async {
    _validateKey(key);
    if (credentials.isEmpty) {
      await deleteCredentials(key);
      return;
    }
    try {
      final encoded = jsonEncode(credentials.toJson());
      await _storage.write(key: key, value: encoded);
    } catch (error) {
      throw SecureCredentialStoreException(
        'Failed to write credentials for key "$key".',
        cause: error,
      );
    }
  }

  @override
  Future<ProfileCredentials?> readCredentials(String key) async {
    _validateKey(key);
    String? raw;
    try {
      raw = await _storage.read(key: key);
    } catch (error) {
      throw SecureCredentialStoreException(
        'Failed to read credentials for key "$key".',
        cause: error,
      );
    }

    if (raw == null || raw.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected JSON object');
      }
      final credentials = ProfileCredentials.fromJson(decoded);
      return credentials.isEmpty ? null : credentials;
    } catch (error) {
      throw SecureCredentialStoreException(
        'Failed to decode credentials for key "$key".',
        cause: error,
      );
    }
  }

  @override
  Future<void> deleteCredentials(String key) async {
    _validateKey(key);
    try {
      await _storage.delete(key: key);
    } catch (error) {
      throw SecureCredentialStoreException(
        'Failed to delete credentials for key "$key".',
        cause: error,
      );
    }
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
      if (firstError is SecureCredentialStoreException) {
        throw firstError;
      }
      throw SecureCredentialStoreException(
        'Failed to delete one or more credential keys.',
        cause: firstError,
      );
    }
  }

  void _validateKey(String key) {
    if (key.trim().isEmpty) {
      throw ArgumentError.value(key, 'key', 'Credential key must not be empty');
    }
  }
}
