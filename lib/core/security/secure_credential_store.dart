import '../models/profile_credentials.dart';

/// Exception thrown by [SecureCredentialStore] implementations.
///
/// Messages MUST NEVER contain secret values.
class SecureCredentialStoreException implements Exception {
  const SecureCredentialStoreException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'SecureCredentialStoreException: $message';
}

/// Abstract credential storage interface backed by platform Keystore / secure
/// storage in production and an in-memory store in tests.
///
/// Secrets MUST NEVER be persisted to plaintext SQLite or written to logs.
abstract interface class SecureCredentialStore {
  /// Prefix used for deterministic profile credential keys.
  static const String keyPrefix = 'kitsu.profile.';

  /// Suffix used for deterministic profile credential keys.
  static const String keySuffix = '.creds';

  /// Builds a deterministic key for a profile's local UUID.
  ///
  /// Example: `kitsu.profile.<uuid>.creds`.
  String buildKey(String profileLocalUuid);

  /// Encrypts and writes [credentials] under [key].
  ///
  /// Implementations delete [key] when [credentials.isEmpty] so empty credential
  /// payloads do not linger in secure storage.
  Future<void> writeCredentials(String key, ProfileCredentials credentials);

  /// Reads and decodes the [ProfileCredentials] stored under [key], or returns
  /// `null` if no credentials are stored for [key].
  Future<ProfileCredentials?> readCredentials(String key);

  /// Deletes the credentials stored under [key], if present.
  Future<void> deleteCredentials(String key);

  /// Deletes all credentials associated with [keys].
  ///
  /// Used for compensating rollback when a SQLite transaction fails after
  /// writing credentials.
  Future<void> deleteAll(Iterable<String> keys);
}

/// Shared key builder & validator for [SecureCredentialStore] implementations.
String buildSecureCredentialKey(String profileLocalUuid) {
  final trimmed = profileLocalUuid.trim();
  if (trimmed.isEmpty) {
    throw ArgumentError.value(
      profileLocalUuid,
      'profileLocalUuid',
      'Profile local UUID must not be empty',
    );
  }
  return '${SecureCredentialStore.keyPrefix}$trimmed${SecureCredentialStore.keySuffix}';
}
