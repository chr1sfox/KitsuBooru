import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/security.dart';
import 'package:kitsu/features/backup_import/backup_import.dart';

import 'synthetic_fixtures.dart';

class _FakeBackupFilePicker implements BackupFilePicker {
  _FakeBackupFilePicker(this.result);

  PickedBackupFiles? result;

  @override
  Future<PickedBackupFiles?> pickBackupFiles() async => result;
}

void main() {
  late KitsuDatabase db;
  late InMemorySecureCredentialStore credentialStore;
  late BoorusamaBackupImporter importer;

  setUp(() {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    credentialStore = InMemorySecureCredentialStore();
    importer = BoorusamaBackupImporter(
      database: db,
      credentialStore: credentialStore,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> dumpAllSqliteRowsAsString(KitsuDatabase database) async {
    final tables = <String>[
      'servers',
      'profiles',
      'bookmarks',
      'blacklists',
      'blacklist_rules',
      'settings',
    ];
    final buffer = StringBuffer();
    for (final table in tables) {
      final rows = await database.customSelect('SELECT * FROM $table').get();
      for (final row in rows) {
        buffer.writeln('$table:${row.data}');
      }
    }
    return buffer.toString();
  }

  group('BoorusamaBackupImporter', () {
    test(
        'favorite-only import merges Kitsu favorites and preserves search settings',
        () async {
      await db.settingsDao.updateSettings(AppSettingsCompanion(
        searchSettingsJson: Value(jsonEncode({
          'favoriteTags': ['Existing_Tag', 'Shared_Tag'],
          'recentTags': ['recent_tag'],
          'options': {'synthetic': true},
        })),
      ));
      final preview = await importer.previewBytes(
        Uint8List.fromList(utf8.encode(jsonEncode({
          'version': 1,
          'data': [
            {'name': ' shared_tag '},
            {'query': 'new_tag   -lowres'},
            {'name': 'NEW_TAG -lowres'},
          ],
        }))),
        fileName: 'boorusama_favorite_tags_synthetic.json',
        useIsolate: false,
      );
      expect(preview.hasImportableData, isTrue);
      expect(preview.deferredSections, isEmpty);
      final progress = <ImportProgress>[];
      final report =
          await importer.importBundle(preview.bundle, onProgress: progress.add);
      expect(report.favoriteTagsImported, 1);
      expect(report.favoriteTagsDeferred, 0);
      expect(
          jsonDecode((await db.settingsDao.getSettings()).searchSettingsJson), {
        'favoriteTags': ['Existing_Tag', 'Shared_Tag', 'new_tag -lowres'],
        'recentTags': ['recent_tag'],
        'options': {'synthetic': true},
      });
      final favoritesProgress = progress.singleWhere(
          (p) => p.currentSection == BackupSectionKind.favoriteTags);
      expect(favoritesProgress.processedItems, 3);
      expect(favoritesProgress.totalItems, 3);
      expect((await importer.importBundle(preview.bundle)).favoriteTagsImported,
          0);
    });

    test('favorite imports respect the 200 query cap and count only additions',
        () async {
      await db.settingsDao.updateSettings(AppSettingsCompanion(
        searchSettingsJson: Value(jsonEncode({
          'favoriteTags': List.generate(199, (i) => 'synthetic_$i'),
          'recentTags': ['keep'],
        })),
      ));
      const bundle = BoorusamaBackupBundle(
        inputKind: ImportInputKind.standaloneJson,
        favoriteTags: [
          ParsedBoorusamaFavoriteTag(name: 'synthetic_0'),
          ParsedBoorusamaFavoriteTag(name: 'new_tag'),
          ParsedBoorusamaFavoriteTag(name: 'over_limit'),
        ],
      );
      expect((await importer.importBundle(bundle)).favoriteTagsImported, 1);
      final settings =
          jsonDecode((await db.settingsDao.getSettings()).searchSettingsJson);
      expect(settings['favoriteTags'], hasLength(200));
      expect((settings['favoriteTags'] as List).last, 'new_tag');
      expect(settings['recentTags'], ['keep']);
    });

    test(
        'previewBytes is strictly read-only and touches neither SQLite nor SecureStorage',
        () async {
      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes();

      final preview = await importer.previewBytes(
        zipBytes,
        fileName: 'synthetic_full.zip',
        useIsolate: false,
      );

      expect(preview.profileCount, 4);
      expect(preview.profilesWithCredentialsCount, 2);
      expect(preview.bookmarkCount, 5);
      expect(preview.globalBlacklistRuleCount, 2);
      expect(preview.profileBlacklistRuleCount, 3);
      expect(preview.favoriteTagCount, 2);
      expect(preview.hasSettings, isTrue);

      // Nothing persisted yet.
      expect(await db.serversDao.countServers(), 0);
      expect(await db.profilesDao.countProfiles(), 0);
      expect(await db.bookmarksDao.countBookmarks(), 0);
      expect(await db.blacklistsDao.countRules(), 0);
      expect(credentialStore.isEmpty, isTrue);
    });

    test(
        'imports full ZIP with zero secrets in SQLite, credentials in SecureStorage, '
        'profile-bookmark linking, blacklists, and settings mapping', () async {
      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes(
        profilesWithTrailingGarbage: true,
        currentBooruConfigId: 2,
      );

      final preview = await importer.previewBytes(
        zipBytes,
        fileName: 'synthetic_full.zip',
        useIsolate: false,
      );
      final report = await importer.importBundle(preview.bundle);

      // Servers: gelbooru.com, danbooru.donmai.us, sankaku.app + auto-stub e621.net = 4
      expect(report.serversCreated, 4);
      expect(report.serversReused, 0);
      expect(report.profilesCreated, 4);
      expect(report.profilesUpdated, 0);
      expect(report.stubProfilesCreated, 1);
      expect(report.credentialsStored, 2);
      expect(report.bookmarksImported, 5);
      expect(report.bookmarksSkippedDuplicate, 0);
      expect(report.globalBlacklistRulesImported, 2);
      expect(report.profileBlacklistRulesImported, 3);
      expect(report.settingsImported, isTrue);
      expect(report.favoriteTagsImported, 2);
      expect(report.favoriteTagsDeferred, 0);

      // Verify SQLite contains ZERO secrets across every table!
      final sqliteDump = await dumpAllSqliteRowsAsString(db);
      expect(
          sqliteDump, isNot(contains(SyntheticBoorusamaFixtures.fakeApiKey)));
      expect(
          sqliteDump, isNot(contains(SyntheticBoorusamaFixtures.fakePassHash)));
      expect(sqliteDump,
          isNot(contains(SyntheticBoorusamaFixtures.fakeProxyPass)));
      expect(sqliteDump,
          isNot(contains(SyntheticBoorusamaFixtures.fakeProxyUser)));
      expect(sqliteDump, isNot(contains(SyntheticBoorusamaFixtures.fakeLogin)));

      // Verify credentials live exclusively in SecureCredentialStore.
      final gelbooruAuthId = report.profileIdMapping[2]!;
      final gelbooruAuthProfile =
          await db.profilesDao.getProfileById(gelbooruAuthId);
      expect(gelbooruAuthProfile, isNotNull);
      expect(gelbooruAuthProfile!.username, isNull);
      expect(gelbooruAuthProfile.authType, AuthType.apiKey);
      expect(gelbooruAuthProfile.secureStorageKey, isNotNull);
      expect(gelbooruAuthProfile.customSettingsJson,
          contains('proxy.example.invalid'));

      final storedCreds = await credentialStore.readCredentials(
        gelbooruAuthProfile.secureStorageKey!,
      );
      expect(storedCreds, isNotNull);
      expect(storedCreds!.login, SyntheticBoorusamaFixtures.fakeLogin);
      expect(storedCreds.apiKey, SyntheticBoorusamaFixtures.fakeApiKey);
      expect(storedCreds.passHash, SyntheticBoorusamaFixtures.fakePassHash);
      expect(
          storedCreds.proxyUsername, SyntheticBoorusamaFixtures.fakeProxyUser);
      expect(
          storedCreds.proxyPassword, SyntheticBoorusamaFixtures.fakeProxyPass);

      // Verify multi-profile host tie-breaking: Gelbooru bookmarks link to active profile 2.
      final gelbooruBookmark = await db.bookmarksDao
          .getBookmarkByProfileAndPostId(gelbooruAuthId, '1001');
      expect(gelbooruBookmark, isNotNull);
      expect(gelbooruBookmark!.mediaFormat, 'png');
      final md5Bookmark = await db.bookmarksDao.getBookmarkByProfileAndPostId(
        gelbooruAuthId,
        'md5:deadbeef12345678',
      );
      expect(md5Bookmark, isNotNull);

      // Verify Sankaku alphanumeric bookmark linked to Sankaku profile.
      final sankakuProfileId = report.profileIdMapping[4]!;
      final sankakuBookmark = await db.bookmarksDao
          .getBookmarkByProfileAndPostId(sankakuProfileId, 'AbCdEf98765');
      expect(sankakuBookmark, isNotNull);

      // Verify e621 auto-stub server + profile + bookmark.
      final e621Server =
          await db.serversDao.getServerByBaseUrl('https://e621.net');
      expect(e621Server, isNotNull);
      expect(e621Server!.apiType, BooruApiType.e621);
      final e621Profiles =
          await db.profilesDao.getProfilesByServer(e621Server.id);
      expect(e621Profiles.length, 1);
      expect(e621Profiles.first.authType, AuthType.anonymous);
      final e621Bookmark = await db.bookmarksDao.getBookmarkByProfileAndPostId(
        e621Profiles.first.id,
        '4005',
      );
      expect(e621Bookmark, isNotNull);

      // Verify global & profile blacklists.
      final globalBlacklist = await db.blacklistsDao.getGlobalBlacklist();
      expect(globalBlacklist, isNotNull);
      final globalRules =
          await db.blacklistsDao.getRulesForBlacklist(globalBlacklist!.id);
      expect(globalRules.length, 2);
      expect(globalRules[0].expression, 'ai_generated');
      expect(globalRules[0].isEnabled, isTrue);
      expect(globalRules[1].expression, 'gore -medical');
      expect(globalRules[1].isEnabled, isFalse);

      final profileBlacklist =
          await db.blacklistsDao.getProfileBlacklist(gelbooruAuthId);
      expect(profileBlacklist, isNotNull);
      expect(profileBlacklist!.combinationMode, 'replace');
      final profileRules =
          await db.blacklistsDao.getRulesForBlacklist(profileBlacklist.id);
      expect(profileRules.map((r) => r.expression), <String>[
        'spoiler_tag',
        'lowres',
      ]);

      // Verify settings & active profile mapping.
      final settings = await db.settingsDao.getSettings();
      expect(settings.themeMode, 'amoled');
      expect(settings.localeCode, 'ru');
      expect(settings.activeProfileId, gelbooruAuthId);
      expect(settings.activeIconSkin, 'default');
      expect(jsonDecode(settings.feedSettingsJson)['postsPerPage'], 60);
    });

    test(
        'multi-profile host tie-breaking prefers active profile when sharing host',
        () async {
      // Active profile is anonymous Gelbooru profile (id=1) -> wins!
      final zipActiveAnon = SyntheticBoorusamaFixtures.buildFullZipBytes(
        currentBooruConfigId: 1,
      );
      final bundle1 = const BoorusamaBackupParser().parseBytes(
        zipActiveAnon,
        fileName: 'active_anon.zip',
      );
      final report1 = await importer.importBundle(bundle1);
      final anonId = report1.profileIdMapping[1]!;
      expect(
        await db.bookmarksDao.getBookmarkByProfileAndPostId(anonId, '1001'),
        isNotNull,
      );
    });

    test(
        'multi-profile host tie-breaking falls back to authenticated profile in order',
        () async {
      // Active profile is Danbooru (id=3) -> authenticated Gelbooru profile (id=2)
      // wins over anonymous Gelbooru profile (id=1)!
      final zipActiveDanbooru = SyntheticBoorusamaFixtures.buildFullZipBytes(
        currentBooruConfigId: 3,
      );
      final bundle2 = const BoorusamaBackupParser().parseBytes(
        zipActiveDanbooru,
        fileName: 'active_danbooru.zip',
      );
      final report2 = await importer.importBundle(bundle2);
      final authGelbooruId = report2.profileIdMapping[2]!;
      expect(
        await db.bookmarksDao
            .getBookmarkByProfileAndPostId(authGelbooruId, '1001'),
        isNotNull,
      );
    });

    test(
        're-importing the same backup is strictly idempotent (zero duplicates)',
        () async {
      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes();
      final bundle = const BoorusamaBackupParser().parseBytes(
        zipBytes,
        fileName: 'idempotent.zip',
      );

      final firstReport = await importer.importBundle(bundle);
      expect(firstReport.bookmarksImported, 5);
      expect(firstReport.profilesCreated, 4);
      expect(firstReport.favoriteTagsImported, 2);

      final serversBefore = await db.serversDao.countServers();
      final profilesBefore = await db.profilesDao.countProfiles();
      final bookmarksBefore = await db.bookmarksDao.countBookmarks();
      final rulesBefore = await db.blacklistsDao.countRules();
      final credKeysBefore = credentialStore.storedKeys;

      final secondReport = await importer.importBundle(bundle);
      expect(secondReport.serversCreated, 0);
      expect(secondReport.favoriteTagsImported, 0);
      expect(secondReport.favoriteTagsDeferred, 0);
      expect(secondReport.serversReused, serversBefore);
      expect(secondReport.profilesCreated, 0);
      expect(secondReport.profilesUpdated, 4);
      expect(secondReport.stubProfilesCreated, 0);
      expect(secondReport.bookmarksImported, 0);
      expect(secondReport.bookmarksSkippedDuplicate, 5);
      expect(secondReport.globalBlacklistRulesImported, 0);
      expect(secondReport.globalBlacklistRulesSkippedDuplicate, 2);
      expect(secondReport.profileBlacklistRulesImported, 0);
      expect(secondReport.profileBlacklistRulesSkippedDuplicate, 3);

      expect(await db.serversDao.countServers(), serversBefore);
      expect(await db.profilesDao.countProfiles(), profilesBefore);
      expect(await db.bookmarksDao.countBookmarks(), bookmarksBefore);
      expect(await db.blacklistsDao.countRules(), rulesBefore);
      expect(credentialStore.storedKeys, equals(credKeysBefore));
    });

    test(
        'importing two independent backups that reuse originalId=1 on different '
        'servers creates distinct profiles and preserves BOTH credentials',
        () async {
      const rule34ApiKey = 'SYNTHETIC_RULE34_KEY_A_001';
      const rule34Login = 'synthetic_rule34_user_a';
      const gelbooruApiKey = 'SYNTHETIC_GELBOORU_KEY_B_002';
      const gelbooruLogin = 'synthetic_gelbooru_user_b';

      final backupABytes = Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'version': 1,
            'exportVersion': '4.6.3',
            'date': '2026-01-15T12:00:00.000Z',
            'data': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 1,
                'booruId': 21,
                'url': 'https://rule34.xxx/',
                'name': 'Rule34 Main',
                'login': rule34Login,
                'apiKey': rule34ApiKey,
              },
            ],
          }),
        ),
      );

      final backupBBytes = Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'version': 1,
            'exportVersion': '4.6.3',
            'date': '2026-01-16T12:00:00.000Z',
            'data': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 1,
                'booruId': 21,
                'url': 'https://gelbooru.com/',
                'name': 'Gelbooru Main',
                'login': gelbooruLogin,
                'apiKey': gelbooruApiKey,
              },
            ],
          }),
        ),
      );

      const parser = BoorusamaBackupParser();
      final bundleA = parser.parseBytes(
        backupABytes,
        fileName: 'boorusama_profiles_a.json',
      );
      final bundleB = parser.parseBytes(
        backupBBytes,
        fileName: 'boorusama_profiles_b.json',
      );

      final reportA = await importer.importBundle(bundleA);
      final reportB = await importer.importBundle(bundleB);

      expect(reportA.profilesCreated, 1);
      expect(reportB.profilesCreated, 1);
      expect(reportB.profilesUpdated, 0);

      final profileAId = reportA.profileIdMapping[1]!;
      final profileBId = reportB.profileIdMapping[1]!;
      expect(profileAId, isNot(equals(profileBId)));
      expect(await db.profilesDao.countProfiles(), 2);

      final profileA = await db.profilesDao.getProfileById(profileAId);
      final profileB = await db.profilesDao.getProfileById(profileBId);
      expect(profileA, isNotNull);
      expect(profileB, isNotNull);
      expect(profileA!.name, 'Rule34 Main');
      expect(profileB!.name, 'Gelbooru Main');
      expect(profileA.serverId, isNot(equals(profileB.serverId)));
      expect(profileA.secureStorageKey, isNotNull);
      expect(profileB.secureStorageKey, isNotNull);
      expect(
          profileA.secureStorageKey, isNot(equals(profileB.secureStorageKey)));

      final credsA =
          await credentialStore.readCredentials(profileA.secureStorageKey!);
      final credsB =
          await credentialStore.readCredentials(profileB.secureStorageKey!);
      expect(credsA, isNotNull);
      expect(credsB, isNotNull);
      expect(credsA!.login, rule34Login);
      expect(credsA.apiKey, rule34ApiKey);
      expect(credsB!.login, gelbooruLogin);
      expect(credsB.apiKey, gelbooruApiKey);

      // Verify neither secret leaked into SQLite.
      final sqliteDump = await dumpAllSqliteRowsAsString(db);
      expect(sqliteDump, isNot(contains(rule34ApiKey)));
      expect(sqliteDump, isNot(contains(gelbooruApiKey)));

      // Re-importing Backup B updates only Gelbooru's profile and preserves Rule34.
      final reportB2 = await importer.importBundle(bundleB);
      expect(reportB2.profilesCreated, 0);
      expect(reportB2.profilesUpdated, 1);
      expect(reportB2.profileIdMapping[1], equals(profileBId));
      expect(
        (await credentialStore.readCredentials(profileA.secureStorageKey!))
            ?.apiKey,
        rule34ApiKey,
      );
      expect(
        (await credentialStore.readCredentials(profileB.secureStorageKey!))
            ?.apiKey,
        gelbooruApiKey,
      );
    });

    test('skips corrupted/incompatible records with accurate report counts',
        () async {
      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes(
        includeInvalidRecords: true,
        includeUnknownEngine: true,
      );
      final bundle = const BoorusamaBackupParser().parseBytes(
        zipBytes,
        fileName: 'partial_corrupt.zip',
      );

      final report = await importer.importBundle(bundle);
      expect(report.profilesCreated, 5);
      expect(report.bookmarksImported, 5);
      expect(report.globalBlacklistRulesImported, 2);

      // Broken URL profile + missing-identity bookmark + malformed bookmark +
      // empty blacklist rule + 2 deferred .db files = 6 skipped items.
      expect(
        report.skippedItems
            .where((s) => s.reason == ImportSkipReason.invalidUrl)
            .length,
        1,
      );
      expect(
        report.skippedItems
            .where((s) => s.reason == ImportSkipReason.missingPostIdentity)
            .length,
        1,
      );
      expect(
        report.skippedItems
            .where((s) => s.reason == ImportSkipReason.malformedRecord)
            .length,
        1,
      );
      expect(
        report.skippedItems
            .where((s) => s.reason == ImportSkipReason.emptyExpression)
            .length,
        1,
      );
    });

    test(
        'critical failure mid-import rolls back BOTH SQLite AND SecureCredentialStore '
        'leaving zero orphan secrets', () async {
      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes();
      final bundle = const BoorusamaBackupParser().parseBytes(
        zipBytes,
        fileName: 'rollback_fresh.zip',
      );

      // Fail on the 2nd credential write (profile 2 succeeded, profile 3 throws!).
      credentialStore.failOnWriteCallNumber = 2;

      await expectLater(
        () => importer.importBundle(bundle),
        throwsA(isA<SecureCredentialStoreException>()),
      );

      // SQLite transaction rolled back completely.
      expect(await db.serversDao.countServers(), 0);
      expect(await db.profilesDao.countProfiles(), 0);
      expect(await db.bookmarksDao.countBookmarks(), 0);
      expect(await db.blacklistsDao.countRules(), 0);
      expect((await db.settingsDao.getSettings()).activeProfileId, isNull);

      // SecureCredentialStore compensating rollback deleted the 1st profile's key!
      expect(credentialStore.isEmpty, isTrue);
    });

    test(
        'critical failure during re-import restores overwritten SecureStorage credentials '
        'and rolls back SQLite changes', () async {
      final initialZip = SyntheticBoorusamaFixtures.buildFullZipBytes();
      final initialBundle = const BoorusamaBackupParser().parseBytes(
        initialZip,
        fileName: 'initial.zip',
      );
      final initialReport = await importer.importBundle(initialBundle);

      final gelbooruAuthId = initialReport.profileIdMapping[2]!;
      final gelbooruKey = (await db.profilesDao.getProfileById(gelbooruAuthId))!
          .secureStorageKey!;
      expect(
        (await credentialStore.readCredentials(gelbooruKey))!.apiKey,
        SyntheticBoorusamaFixtures.fakeApiKey,
      );

      // Prepare an updated bundle with rotated API keys, and inject failure on 2nd write.
      final rotatedProfiles = initialBundle.profiles.map((p) {
        if (p.originalId == 2) {
          return ParsedBoorusamaProfile(
            originalId: p.originalId,
            booruId: p.booruId,
            url: p.url,
            normalizedBaseUrl: p.normalizedBaseUrl,
            host: p.host,
            name: 'Renamed Profile Should Rollback',
            login: p.login,
            apiKey: 'ROTATED_SYNTHETIC_KEY_SHOULD_ROLLBACK',
            passHash: p.passHash,
          );
        }
        return p;
      }).toList();

      final rotatedBundle = BoorusamaBackupBundle(
        inputKind: initialBundle.inputKind,
        profiles: rotatedProfiles,
        bookmarks: initialBundle.bookmarks,
        globalBlacklistRules: initialBundle.globalBlacklistRules,
        settings: initialBundle.settings,
      );

      credentialStore.resetFailureSimulation();
      credentialStore.failOnWriteCallNumber = 2;

      await expectLater(
        () => importer.importBundle(rotatedBundle),
        throwsA(isA<SecureCredentialStoreException>()),
      );

      // SQLite profile name rolled back to original.
      final afterProfile = await db.profilesDao.getProfileById(gelbooruAuthId);
      expect(afterProfile!.name, 'Gelbooru Main Auth');

      // SecureStorage restored original API key (not rotated key!).
      final restoredCreds = await credentialStore.readCredentials(gelbooruKey);
      expect(restoredCreds, isNotNull);
      expect(restoredCreds!.apiKey, SyntheticBoorusamaFixtures.fakeApiKey);
    });

    test(
        'imports 2,500 synthetic bookmarks in chunked batches accurately and quickly',
        () async {
      const totalBookmarks = 2500;
      final generatedBookmarks = List<Map<String, dynamic>>.generate(
        totalBookmarks,
        (i) => <String, dynamic>{
          'id': i + 1,
          'booruId': i.isEven ? 21 : 20,
          'createdAt': '2026-01-15T00:00:00.000Z',
          'updatedAt': '2026-01-15T00:00:00.000Z',
          'thumbnailUrl': 'https://cdn.example.invalid/t/$i.jpg',
          'sampleUrl': 'https://cdn.example.invalid/s/$i.jpg',
          'originalUrl': 'https://cdn.example.invalid/o/$i.png',
          'sourceUrl': i.isEven
              ? 'https://gelbooru.com/index.php?page=post&s=view&id=${100000 + i}'
              : 'https://danbooru.donmai.us/posts/${200000 + i}',
          'width': 1024,
          'height': 768,
          'md5': 'syntheticmd5_${i.toRadixString(16)}',
          'tags': <String>['tag_a', 'tag_${i % 25}'],
          'format': i % 3 == 0 ? '.PNG' : '.jpg',
          'postId': i.isEven ? null : 200000 + i,
          'sitePostId': null,
        },
      );

      final bigBookmarksJson = jsonEncode(<String, dynamic>{
        'version': 1,
        'exportVersion': '4.6.3',
        'date': '2026-01-15T12:00:00.000Z',
        'data': generatedBookmarks,
      });

      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes(
        overrideBookmarksJson: bigBookmarksJson,
      );

      final bundle = const BoorusamaBackupParser().parseBytes(
        zipBytes,
        fileName: 'batch_2500.zip',
      );
      expect(bundle.bookmarks.length, totalBookmarks);

      final progressUpdates = <ImportProgress>[];
      final report = await importer.importBundle(
        bundle,
        onProgress: progressUpdates.add,
      );

      expect(report.bookmarksImported, totalBookmarks);
      expect(report.bookmarksSkippedDuplicate, 0);
      expect(await db.bookmarksDao.countBookmarks(), totalBookmarks);
      expect(
        progressUpdates
            .where((p) => p.currentSection == BackupSectionKind.bookmarks)
            .length,
        greaterThanOrEqualTo(5),
      );

      // Second pass must skip all 2,500 cleanly with 0 duplicates added.
      final rerun = await importer.importBundle(bundle);
      expect(rerun.bookmarksImported, 0);
      expect(rerun.bookmarksSkippedDuplicate, totalBookmarks);
      expect(await db.bookmarksDao.countBookmarks(), totalBookmarks);
    });
  });

  group('BackupImportController (Riverpod)', () {
    test('orchestrates pick -> preview -> confirmImport -> reset cleanly',
        () async {
      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes();
      final fakePicker = _FakeBackupFilePicker(
        PickedBackupFiles(
          inMemoryFiles: <NamedBackupBytes>[
            NamedBackupBytes(
              fileName: 'synthetic_backup.zip',
              bytes: zipBytes,
            ),
          ],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          kitsuDatabaseProvider.overrideWithValue(db),
          secureCredentialStoreProvider.overrideWithValue(credentialStore),
          backupFilePickerProvider.overrideWithValue(fakePicker),
        ],
      );
      addTearDown(container.dispose);

      final controller =
          container.read(backupImportControllerProvider.notifier);

      expect(
        container.read(backupImportControllerProvider).stage,
        ImportStage.idle,
      );

      await controller.pickAndPreviewBackup(useIsolate: false);
      final previewState = container.read(backupImportControllerProvider);
      expect(previewState.stage, ImportStage.previewReady);
      expect(previewState.canConfirmImport, isTrue);
      expect(previewState.preview?.bookmarkCount, 5);
      expect(await db.bookmarksDao.countBookmarks(), 0);

      final report = await controller.confirmImport();
      expect(report, isNotNull);
      expect(report!.bookmarksImported, 5);

      final completedState = container.read(backupImportControllerProvider);
      expect(completedState.stage, ImportStage.completed);
      expect(completedState.report?.bookmarksImported, 5);
      expect(await db.bookmarksDao.countBookmarks(), 5);

      controller.reset();
      expect(
        container.read(backupImportControllerProvider).stage,
        ImportStage.idle,
      );
    });

    test('surfaces structured error code on corrupted backup input', () async {
      final container = ProviderContainer(
        overrides: [
          kitsuDatabaseProvider.overrideWithValue(db),
          secureCredentialStoreProvider.overrideWithValue(credentialStore),
        ],
      );
      addTearDown(container.dispose);

      final controller =
          container.read(backupImportControllerProvider.notifier);
      await controller.previewBytes(
        Uint8List.fromList(utf8.encode('{"broken": [')),
        fileName: 'broken.json',
        useIsolate: false,
      );

      final failedState = container.read(backupImportControllerProvider);
      expect(failedState.stage, ImportStage.failed);
      expect(failedState.errorCode, BackupImportErrorCode.invalidJson);
      expect(failedState.errorSourceFile, 'broken.json');
    });
  });
}
