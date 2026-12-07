import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/auth_type.dart';
import '../models/blacklist_scope.dart';
import '../models/booru_api_type.dart';
import 'converters.dart';
import 'daos/blacklists_dao.dart';
import 'daos/bookmarks_dao.dart';
import 'daos/feed_sessions_dao.dart';
import 'daos/profiles_dao.dart';
import 'daos/servers_dao.dart';
import 'daos/settings_dao.dart';
import 'tables/app_settings_table.dart';
import 'tables/blacklist_rules_table.dart';
import 'tables/blacklists_table.dart';
import 'tables/bookmark_folder_items_table.dart';
import 'tables/bookmark_folders_table.dart';
import 'tables/bookmarks_table.dart';
import 'tables/feed_sessions_table.dart';
import 'tables/profiles_table.dart';
import 'tables/servers_table.dart';

part 'kitsu_database.g.dart';

/// Local-only Drift SQLite database for Kitsu (Schema v1).
///
/// Secrets MUST NEVER be stored in this database; `Profiles.secureStorageKey`
/// references encrypted credentials in `SecureCredentialStore`.
@DriftDatabase(
  tables: [
    Servers,
    Profiles,
    Bookmarks,
    BookmarkFolders,
    BookmarkFolderItems,
    AppSettings,
    Blacklists,
    BlacklistRules,
    FeedSessions,
  ],
  daos: [
    ServersDao,
    ProfilesDao,
    BookmarksDao,
    BlacklistsDao,
    SettingsDao,
    FeedSessionsDao,
  ],
)
class KitsuDatabase extends _$KitsuDatabase {
  /// Creates a production database in the app documents directory, or uses the
  /// provided [executor] (e.g. `NativeDatabase.memory()` in tests).
  KitsuDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  /// Convenience constructor for injecting an in-memory or custom test
  /// [QueryExecutor].
  KitsuDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await into(appSettings).insert(
            const AppSettingsCompanion(id: Value(1)),
            mode: InsertMode.insertOrIgnore,
          );
        },
        beforeOpen: (OpeningDetails details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
        },
      );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File(p.join(directory.path, 'kitsu.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
