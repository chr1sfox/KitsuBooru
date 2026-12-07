import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/repositories/repositories.dart';
import 'package:kitsu/core/security/security.dart';

void main() {
  late KitsuDatabase db;

  setUp(() {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<Server> insertSampleServer({
    String name = 'Gelbooru',
    BooruApiType apiType = BooruApiType.gelbooru,
    String baseUrl = 'https://gelbooru.com',
  }) async {
    return db.serversDao.upsertByBaseUrl(
      ServersCompanion.insert(
        name: name,
        apiType: apiType,
        baseUrl: baseUrl,
      ),
    );
  }

  Future<Profile> insertSampleProfile(
    int serverId, {
    String name = 'Default Profile',
    AuthType authType = AuthType.anonymous,
    String? secureStorageKey,
    int? sourceProfileId,
  }) async {
    final id = await db.profilesDao.insertProfile(
      ProfilesCompanion.insert(
        serverId: serverId,
        name: name,
        authType: Value(authType),
        secureStorageKey: Value(secureStorageKey),
        sourceProfileId: Value(sourceProfileId),
      ),
    );
    return (await db.profilesDao.getProfileById(id))!;
  }

  group('Schema v1 & PRAGMA checks', () {
    test('enables foreign keys and creates only Stage 1 tables', () async {
      expect(db.schemaVersion, equals(1));

      final fkRow =
          await db.customSelect('PRAGMA foreign_keys;').getSingle();
      expect(fkRow.data.values.first, equals(1));

      final tables = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%' ORDER BY name;",
          )
          .get();
      final tableNames = tables.map((r) => r.read<String>('name')).toSet();

      expect(
        tableNames,
        equals(<String>{
          'servers',
          'profiles',
          'bookmarks',
          'bookmark_folders',
          'bookmark_folder_items',
          'settings',
          'blacklists',
          'blacklist_rules',
          'feed_sessions',
        }),
      );

      // Explicitly verify deferred Section 23 tables are NOT created in v1.
      expect(tableNames, isNot(contains('search_history')));
      expect(tableNames, isNot(contains('favorite_tags')));
      expect(tableNames, isNot(contains('saved_queries')));
      expect(tableNames, isNot(contains('view_history')));
      expect(tableNames, isNot(contains('download_queue')));
    });
  });

  group('Settings singleton & active_icon_skin', () {
    test('initializes singleton row id=1 and persists activeIconSkin',
        () async {
      final initial = await db.settingsDao.getSettings();
      expect(initial.id, equals(1));
      expect(initial.themeMode, equals('system'));
      expect(initial.colorPalette, equals('fox_orange'));
      expect(initial.activeIconSkin, equals('default'));
      expect(initial.activeProfileId, isNull);
      expect(initial.localeCode, isNull);

      await db.settingsDao.setActiveIconSkin('amber_fox');
      await db.settingsDao.setThemeMode('amoled');
      await db.settingsDao.setLocaleCode('ru');

      final updated = await db.settingsDao.getSettings();
      expect(updated.id, equals(1));
      expect(updated.activeIconSkin, equals('amber_fox'));
      expect(updated.themeMode, equals('amoled'));
      expect(updated.localeCode, equals('ru'));

      // Attempting to insert a second settings row violates CHECK (id = 1).
      await expectLater(
        () => db.into(db.appSettings).insert(
              const AppSettingsCompanion(id: Value(2)),
            ),
        throwsA(isA<SqliteException>()),
      );
    });
  });

  group('Foreign key cascades & ON DELETE SET NULL', () {
    test('deleting a server cascades to profiles, bookmarks, blacklists, '
        'rules, folder items, and feed sessions', () async {
      final server = await insertSampleServer();
      final profile = await insertSampleProfile(server.id);

      final bookmarkId = await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(
          profileId: profile.id,
          postId: '123456',
          tagsJson: const Value('["fox","orange"]'),
        ),
      );

      final folder = await db.bookmarksDao.upsertFolderByName('Favorites');
      await db.bookmarksDao.addBookmarkToFolder(
        folderId: folder.id,
        bookmarkId: bookmarkId,
      );

      final serverBl = await db.blacklistsDao.ensureServerBlacklist(server.id);
      final profileBl =
          await db.blacklistsDao.ensureProfileBlacklist(profile.id);
      await db.blacklistsDao.insertRule(
        BlacklistRulesCompanion.insert(
          blacklistId: serverBl.id,
          expression: 'bad_tag_server',
        ),
      );
      await db.blacklistsDao.insertRule(
        BlacklistRulesCompanion.insert(
          blacklistId: profileBl.id,
          expression: 'bad_tag_profile',
        ),
      );

      await db.feedSessionsDao.upsertSession(
        FeedSessionsCompanion.insert(
          profileId: profile.id,
          searchQuery: const Value('fox'),
          paginationCursor: const Value('id:<123456'),
        ),
      );

      await db.settingsDao.setActiveProfileId(profile.id);
      expect((await db.settingsDao.getSettings()).activeProfileId, profile.id);

      // Delete the server -> everything owned by server/profile cascades.
      await db.serversDao.deleteServer(server.id);

      expect(await db.profilesDao.countProfiles(), equals(0));
      expect(await db.bookmarksDao.countBookmarks(), equals(0));
      expect(await db.bookmarksDao.getBookmarksInFolder(folder.id), isEmpty);
      expect(await db.blacklistsDao.getAllBlacklists(), isEmpty);
      expect(await db.blacklistsDao.countRules(), equals(0));
      expect(await db.feedSessionsDao.getSessionForProfile(profile.id), isNull);

      // Settings row remains intact with activeProfileId set to NULL.
      final settings = await db.settingsDao.getSettings();
      expect(settings.id, equals(1));
      expect(settings.activeProfileId, isNull);
    });

    test('deleting a folder cascades to BookmarkFolderItems without deleting '
        'bookmarks', () async {
      final server = await insertSampleServer();
      final profile = await insertSampleProfile(server.id);
      final bookmarkId = await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(profileId: profile.id, postId: '98765'),
      );
      final folder = await db.bookmarksDao.upsertFolderByName('Wallpaper');
      await db.bookmarksDao.addBookmarkToFolder(
        folderId: folder.id,
        bookmarkId: bookmarkId,
      );

      expect(
        (await db.bookmarksDao.getBookmarksInFolder(folder.id)).length,
        equals(1),
      );

      await db.bookmarksDao.deleteFolder(folder.id);

      expect(await db.bookmarksDao.getAllFolders(), isEmpty);
      expect(await db.bookmarksDao.countBookmarks(), equals(1));
    });

    test('deleting active profile triggers ON DELETE SET NULL on settings',
        () async {
      final server = await insertSampleServer();
      final profile = await insertSampleProfile(server.id);
      await db.settingsDao.setActiveProfileId(profile.id);

      await db.profilesDao.deleteProfile(profile.id);

      final settings = await db.settingsDao.getSettings();
      expect(settings.activeProfileId, isNull);
    });
  });

  group('Duplicate protection & constraints', () {
    test('UNIQUE(baseUrl) on Servers rejects raw duplicates and upserts cleanly',
        () async {
      final first = await db.serversDao.upsertByBaseUrlWithStatus(
        ServersCompanion.insert(
          name: 'Danbooru',
          apiType: BooruApiType.danbooru,
          baseUrl: 'https://danbooru.donmai.us',
        ),
      );
      expect(first.inserted, isTrue);

      await expectLater(
        () => db.serversDao.insertServer(
          ServersCompanion.insert(
            name: 'Duplicate',
            apiType: BooruApiType.danbooru,
            baseUrl: 'https://danbooru.donmai.us',
          ),
        ),
        throwsA(isA<SqliteException>()),
      );

      final updated = await db.serversDao.upsertByBaseUrlWithStatus(
        ServersCompanion.insert(
          name: 'Danbooru Main',
          apiType: BooruApiType.danbooru,
          baseUrl: 'https://danbooru.donmai.us',
        ),
      );
      expect(updated.inserted, isFalse);
      expect(updated.server.id, equals(first.server.id));
      expect(updated.server.name, equals('Danbooru Main'));
      expect(await db.serversDao.countServers(), equals(1));
    });

    test('UNIQUE(secureStorageKey) allows multiple nulls but rejects duplicate '
        'keys', () async {
      final server = await insertSampleServer();

      // Two anonymous profiles with NULL secureStorageKey are allowed.
      await insertSampleProfile(server.id, name: 'Anon 1');
      await insertSampleProfile(server.id, name: 'Anon 2');

      // Duplicate non-null secureStorageKey is rejected.
      await insertSampleProfile(
        server.id,
        name: 'Auth 1',
        authType: AuthType.apiKey,
        secureStorageKey: 'kitsu.profile.dup-uuid.creds',
      );
      await expectLater(
        () => insertSampleProfile(
          server.id,
          name: 'Auth 2',
          authType: AuthType.apiKey,
          secureStorageKey: 'kitsu.profile.dup-uuid.creds',
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('UNIQUE(profileId, postId) protects bookmarks and supports alphanumeric '
        'IDs and CDN URL refresh', () async {
      final server = await insertSampleServer(
        name: 'Sankaku',
        apiType: BooruApiType.sankaku,
        baseUrl: 'https://sankaku.app',
      );
      final profileA = await insertSampleProfile(server.id, name: 'Profile A');
      final profileB = await insertSampleProfile(server.id, name: 'Profile B');

      final bmId = await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(
          profileId: profileA.id,
          postId: 'AbCdEf123456',
          cachedThumbnailUrl: const Value('https://cdn.example/old-thumb.jpg'),
        ),
      );

      // Same (profileA, AbCdEf123456) rejected on raw insert.
      await expectLater(
        () => db.bookmarksDao.insertBookmark(
          BookmarksCompanion.insert(
            profileId: profileA.id,
            postId: 'AbCdEf123456',
          ),
        ),
        throwsA(isA<SqliteException>()),
      );

      // Same postId under different profile is allowed.
      await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(
          profileId: profileB.id,
          postId: 'AbCdEf123456',
        ),
      );

      // Refreshing cached CDN URLs updates in place without changing PK.
      final updatedRows = await db.bookmarksDao.updateCachedUrls(
        profileId: profileA.id,
        postId: 'AbCdEf123456',
        thumbnailUrl: 'https://cdn.example/new-thumb.jpg',
        originalUrl: 'https://cdn.example/new-orig.png',
      );
      expect(updatedRows, equals(1));

      final refreshed = await db.bookmarksDao
          .getBookmarkByProfileAndPostId(profileA.id, 'AbCdEf123456');
      expect(refreshed, isNotNull);
      expect(refreshed!.id, equals(bmId));
      expect(
        refreshed.cachedThumbnailUrl,
        equals('https://cdn.example/new-thumb.jpg'),
      );
      expect(
        refreshed.cachedOriginalUrl,
        equals('https://cdn.example/new-orig.png'),
      );
    });

    test('UNIQUE(blacklistId, expression) deduplicates blacklist rules',
        () async {
      final globalBl = await db.blacklistsDao.ensureGlobalBlacklist();

      final inserted1 = await db.blacklistsDao.insertRulesBatchIgnore([
        BlacklistRulesCompanion.insert(
          blacklistId: globalBl.id,
          expression: 'rating:explicit',
        ),
        BlacklistRulesCompanion.insert(
          blacklistId: globalBl.id,
          expression: 'tag_a tag_b',
        ),
        BlacklistRulesCompanion.insert(
          blacklistId: globalBl.id,
          expression: 'rating:explicit', // duplicate in same batch
        ),
      ]);
      expect(inserted1, equals(2));

      // Re-inserting existing + one new rule inserts only the new one.
      final inserted2 = await db.blacklistsDao.insertRulesBatchIgnore([
        BlacklistRulesCompanion.insert(
          blacklistId: globalBl.id,
          expression: 'rating:explicit',
        ),
        BlacklistRulesCompanion.insert(
          blacklistId: globalBl.id,
          expression: 'new_rule',
        ),
      ]);
      expect(inserted2, equals(1));
      expect(
        await db.blacklistsDao.countRules(blacklistId: globalBl.id),
        equals(3),
      );
    });

    test('FeedSessions enforces single active session per profile', () async {
      final server = await insertSampleServer();
      final profile = await insertSampleProfile(server.id);

      final s1 = await db.feedSessionsDao.upsertSession(
        FeedSessionsCompanion.insert(
          profileId: profile.id,
          searchQuery: const Value('fox'),
          scrollOffset: const Value(120.5),
        ),
      );
      final s2 = await db.feedSessionsDao.upsertSession(
        FeedSessionsCompanion.insert(
          profileId: profile.id,
          searchQuery: const Value('kitsune'),
          paginationCursor: const Value('id:<500'),
          scrollOffset: const Value(420.0),
        ),
      );

      expect(s2.id, equals(s1.id));
      expect(s2.searchQuery, equals('kitsune'));
      expect(s2.paginationCursor, equals('id:<500'));
      expect(s2.scrollOffset, equals(420.0));
    });
  });

  group('Batch bookmark insert & idempotent re-import', () {
    test('chunks 1,250 bookmarks and skips duplicates cleanly on re-insert',
        () async {
      final server = await insertSampleServer();
      final profile = await insertSampleProfile(server.id);

      List<BookmarksCompanion> buildBatch(int start, int count) {
        return List<BookmarksCompanion>.generate(count, (i) {
          final idx = start + i;
          return BookmarksCompanion.insert(
            profileId: profile.id,
            postId: '$idx',
            md5: Value('md5_synthetic_$idx'),
            mediaFormat: const Value('png'),
            width: const Value(1920),
            height: const Value(1080),
            tagsJson: Value('["tag_$idx","synthetic"]'),
          );
        });
      }

      final progressEvents = <int>[];
      final initialBatch = buildBatch(1, 1250);
      final insertedFirst = await db.transaction(() {
        return db.bookmarksDao.insertBookmarksBatchIgnore(
          initialBatch,
          chunkSize: 500,
          onChunkProcessed: (processed, total) => progressEvents.add(processed),
        );
      });

      expect(insertedFirst, equals(1250));
      expect(progressEvents, equals([500, 1000, 1250]));
      expect(
        await db.bookmarksDao.countBookmarks(profileId: profile.id),
        equals(1250),
      );

      // Re-import overlapping 1,250 + 100 new bookmarks.
      final overlappingBatch = buildBatch(1, 1350);
      final insertedSecond = await db.transaction(() {
        return db.bookmarksDao.insertBookmarksBatchIgnore(
          overlappingBatch,
          chunkSize: 500,
        );
      });

      expect(insertedSecond, equals(100));
      expect(
        await db.bookmarksDao.countBookmarks(profileId: profile.id),
        equals(1350),
      );
    });

    test('insertBookmarkOrIgnore and insertBookmarksBatchIgnore return exact '
        'counts when called outside an outer transaction and concurrently',
        () async {
      final server = await insertSampleServer();
      final profile = await insertSampleProfile(server.id);

      // Direct standalone calls outside an explicit transaction.
      final firstInsert = await db.bookmarksDao.insertBookmarkOrIgnore(
        BookmarksCompanion.insert(profileId: profile.id, postId: 'solo_1'),
      );
      final dupInsert = await db.bookmarksDao.insertBookmarkOrIgnore(
        BookmarksCompanion.insert(profileId: profile.id, postId: 'solo_1'),
      );
      expect(firstInsert, isTrue);
      expect(dupInsert, isFalse);

      // Concurrent standalone calls must each compute an exact atomic delta.
      final batchA = List<BookmarksCompanion>.generate(
        25,
        (i) => BookmarksCompanion.insert(
          profileId: profile.id,
          postId: 'concurrent_a_$i',
        ),
      );
      final batchB = List<BookmarksCompanion>.generate(
        25,
        (i) => BookmarksCompanion.insert(
          profileId: profile.id,
          postId: 'concurrent_b_$i',
        ),
      );

      final results = await Future.wait<Object>([
        db.bookmarksDao.insertBookmarksBatchIgnore(batchA, chunkSize: 10),
        db.bookmarksDao.insertBookmarksBatchIgnore(batchB, chunkSize: 10),
        db.bookmarksDao.insertBookmarkOrIgnore(
          BookmarksCompanion.insert(profileId: profile.id, postId: 'solo_2'),
        ),
        db.bookmarksDao.insertBookmarkOrIgnore(
          BookmarksCompanion.insert(profileId: profile.id, postId: 'solo_1'),
        ),
      ]);

      expect(results[0], equals(25));
      expect(results[1], equals(25));
      expect(results[2], isTrue);
      expect(results[3], isFalse);
      expect(
        await db.bookmarksDao.countBookmarks(profileId: profile.id),
        equals(52),
      );
    });
  });

  group('ProfilesDao server-scoped sourceProfileId matching', () {
    test('upsertImportedProfile scopes sourceProfileId lookup by serverId',
        () async {
      final rule34 = await insertSampleServer(
        name: 'Rule34',
        apiType: BooruApiType.gelbooru,
        baseUrl: 'https://rule34.xxx',
      );
      final gelbooru = await insertSampleServer(
        name: 'Gelbooru',
        apiType: BooruApiType.gelbooru,
        baseUrl: 'https://gelbooru.com',
      );

      final resA = await db.profilesDao.upsertImportedProfile(
        ProfilesCompanion(
          serverId: Value(rule34.id),
          name: const Value('Rule34 Profile 1'),
          authType: const Value(AuthType.apiKey),
          secureStorageKey: const Value('kitsu.profile.r34_1.creds'),
          sourceProfileId: const Value(1),
        ),
      );
      final resB = await db.profilesDao.upsertImportedProfile(
        ProfilesCompanion(
          serverId: Value(gelbooru.id),
          name: const Value('Gelbooru Profile 1'),
          authType: const Value(AuthType.apiKey),
          secureStorageKey: const Value('kitsu.profile.gel_1.creds'),
          sourceProfileId: const Value(1),
        ),
      );

      expect(resA.inserted, isTrue);
      expect(resB.inserted, isTrue);
      expect(resA.profile.id, isNot(equals(resB.profile.id)));
      expect(await db.profilesDao.countProfiles(), equals(2));

      final fetchedA = await db.profilesDao
          .getProfileByServerAndSourceProfileId(rule34.id, 1);
      final fetchedB = await db.profilesDao
          .getProfileByServerAndSourceProfileId(gelbooru.id, 1);
      expect(fetchedA?.id, equals(resA.profile.id));
      expect(fetchedA?.secureStorageKey, equals('kitsu.profile.r34_1.creds'));
      expect(fetchedB?.id, equals(resB.profile.id));
      expect(fetchedB?.secureStorageKey, equals('kitsu.profile.gel_1.creds'));

      // Unscoped lookup returns null cleanly when ambiguous across servers.
      expect(await db.profilesDao.getProfileBySourceProfileId(1), isNull);

      // Re-upserting on rule34 updates only rule34's profile in place.
      final resAUpdated = await db.profilesDao.upsertImportedProfile(
        ProfilesCompanion(
          serverId: Value(rule34.id),
          name: const Value('Rule34 Profile 1 Renamed'),
          authType: const Value(AuthType.apiKey),
          secureStorageKey: const Value('kitsu.profile.r34_1.creds'),
          sourceProfileId: const Value(1),
        ),
      );
      expect(resAUpdated.inserted, isFalse);
      expect(resAUpdated.profile.id, equals(resA.profile.id));
      expect(
        (await db.profilesDao.getProfileById(resB.profile.id))?.name,
        equals('Gelbooru Profile 1'),
      );
    });
  });

  group('ProfileRepository SQLite <-> SecureCredentialStore coordination', () {
    test('stores only key reference in SQLite and rolls back on DB failure',
        () async {
      final credStore = InMemorySecureCredentialStore();
      final repo = ProfileRepository(
        database: db,
        credentialStore: credStore,
      );

      final server = await insertSampleServer();
      final profile = await insertSampleProfile(
        server.id,
        name: 'Authenticated',
        authType: AuthType.apiKey,
      );

      final key = credStore.buildKey('profile-${profile.id}');
      const secretCreds = ProfileCredentials(
        login: 'synthetic_login',
        apiKey: 'SYNTHETIC_SUPER_SECRET_KEY',
      );

      await repo.saveCredentials(
        profileId: profile.id,
        secureStorageKey: key,
        credentials: secretCreds,
      );

      final persisted = (await db.profilesDao.getProfileById(profile.id))!;
      expect(persisted.secureStorageKey, equals(key));
      expect(await repo.readCredentials(persisted), equals(secretCreds));

      // Verify secret value does NOT exist anywhere in the profiles table.
      final rawRows = await db.customSelect('SELECT * FROM profiles;').get();
      for (final row in rawRows) {
        final joined = row.data.values.map((v) => '$v').join(' ');
        expect(joined, isNot(contains('SYNTHETIC_SUPER_SECRET_KEY')));
      }

      // Compensating rollback when saving to a nonexistent profileId.
      final orphanKey = credStore.buildKey('nonexistent-9999');
      await expectLater(
        () => repo.saveCredentials(
          profileId: 9999,
          secureStorageKey: orphanKey,
          credentials: const ProfileCredentials(apiKey: 'ORPHAN_SECRET'),
        ),
        throwsStateError,
      );
      expect(credStore.containsKey(orphanKey), isFalse);

      // Deleting profile cleans up both SQLite and SecureCredentialStore.
      await repo.deleteProfileWithCredentials(profile.id);
      expect(await db.profilesDao.getProfileById(profile.id), isNull);
      expect(credStore.containsKey(key), isFalse);
    });
  });
}
