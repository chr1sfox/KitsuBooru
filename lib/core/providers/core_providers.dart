import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../booru/tag_category_cache.dart';
import '../database/daos/blacklists_dao.dart';
import '../database/daos/bookmarks_dao.dart';
import '../database/daos/feed_sessions_dao.dart';
import '../database/daos/profiles_dao.dart';
import '../database/daos/servers_dao.dart';
import '../database/daos/settings_dao.dart';
import '../database/kitsu_database.dart';
import '../repositories/profile_repository.dart';
import '../security/flutter_secure_credential_store.dart';
import '../security/secure_credential_store.dart';

/// Provides the local [KitsuDatabase] instance and closes it on dispose.
final kitsuDatabaseProvider = Provider<KitsuDatabase>((ref) {
  final database = KitsuDatabase();
  ref.onDispose(database.close);
  return database;
});

/// Provides the platform-backed [SecureCredentialStore].
///
/// Override with [InMemorySecureCredentialStore] in unit/integration tests.
final secureCredentialStoreProvider = Provider<SecureCredentialStore>((ref) {
  return FlutterSecureCredentialStore();
});

final serversDaoProvider = Provider<ServersDao>((ref) {
  return ref.watch(kitsuDatabaseProvider).serversDao;
});

final profilesDaoProvider = Provider<ProfilesDao>((ref) {
  return ref.watch(kitsuDatabaseProvider).profilesDao;
});

final bookmarksDaoProvider = Provider<BookmarksDao>((ref) {
  return ref.watch(kitsuDatabaseProvider).bookmarksDao;
});

final blacklistsDaoProvider = Provider<BlacklistsDao>((ref) {
  return ref.watch(kitsuDatabaseProvider).blacklistsDao;
});

final settingsDaoProvider = Provider<SettingsDao>((ref) {
  return ref.watch(kitsuDatabaseProvider).settingsDao;
});

final feedSessionsDaoProvider = Provider<FeedSessionsDao>((ref) {
  return ref.watch(kitsuDatabaseProvider).feedSessionsDao;
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(
    database: ref.watch(kitsuDatabaseProvider),
    credentialStore: ref.watch(secureCredentialStoreProvider),
  );
});

/// Persistent, server-scoped LRU + TTL cache for Booru tag categories.
final tagCategoryCacheProvider = Provider<PersistentTagCategoryCache>((ref) {
  final isTest = Platform.environment.containsKey('FLUTTER_TEST');
  final cache = PersistentTagCategoryCache(
    storage: isTest ? InMemoryTagCategoryCacheStorage() : null,
    flushDebounce: isTest ? Duration.zero : const Duration(milliseconds: 600),
  );
  ref.onDispose(cache.dispose);
  return cache;
});
