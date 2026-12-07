import 'package:drift/drift.dart';

import '../database/daos/profiles_dao.dart';
import '../database/kitsu_database.dart';
import '../models/profile_credentials.dart';
import '../security/secure_credential_store.dart';

/// Coordinates [ProfilesDao] and [SecureCredentialStore] so profile metadata in
/// SQLite stays consistent with encrypted secrets in secure storage.
class ProfileRepository {
  const ProfileRepository({
    required KitsuDatabase database,
    required SecureCredentialStore credentialStore,
  })  : _database = database,
        _credentialStore = credentialStore;

  final KitsuDatabase _database;
  final SecureCredentialStore _credentialStore;

  ProfilesDao get _profilesDao => _database.profilesDao;

  /// Reads credentials for [profile] if it has a `secureStorageKey`.
  Future<ProfileCredentials?> readCredentials(Profile profile) async {
    final key = profile.secureStorageKey;
    if (key == null || key.isEmpty) {
      return null;
    }
    return _credentialStore.readCredentials(key);
  }

  /// Writes [credentials] to [SecureCredentialStore] under [secureStorageKey]
  /// and links the key on the profile row in SQLite.
  ///
  /// If updating SQLite fails after writing credentials, compensates by
  /// restoring the prior credentials (or deleting the newly written key).
  Future<void> saveCredentials({
    required int profileId,
    required String secureStorageKey,
    required ProfileCredentials credentials,
  }) async {
    final previous = await _credentialStore.readCredentials(secureStorageKey);
    await _credentialStore.writeCredentials(secureStorageKey, credentials);
    try {
      final updatedCount = await _profilesDao.updateProfileById(
        profileId,
        ProfilesCompanion(
          secureStorageKey:
              credentials.isEmpty ? const Value(null) : Value(secureStorageKey),
        ),
      );
      if (updatedCount == 0) {
        throw StateError('Profile $profileId not found.');
      }
    } catch (_) {
      if (previous == null || previous.isEmpty) {
        await _credentialStore.deleteCredentials(secureStorageKey);
      } else {
        await _credentialStore.writeCredentials(secureStorageKey, previous);
      }
      rethrow;
    }
  }

  /// Deletes a profile from SQLite and removes its associated secret key from
  /// [SecureCredentialStore], if any.
  Future<void> deleteProfileWithCredentials(int profileId) async {
    final existing = await _profilesDao.getProfileById(profileId);
    if (existing == null) return;

    await _profilesDao.deleteProfile(profileId);

    final key = existing.secureStorageKey;
    if (key != null && key.isNotEmpty) {
      await _credentialStore.deleteCredentials(key);
    }
  }
}
