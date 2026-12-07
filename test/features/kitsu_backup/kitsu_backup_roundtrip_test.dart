import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/auth_type.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/models/profile_credentials.dart';
import 'package:kitsu/core/security/in_memory_secure_credential_store.dart';
import 'package:kitsu/features/kitsu_backup/service/kitsu_backup_exporter.dart';
import 'package:kitsu/features/kitsu_backup/service/kitsu_backup_importer.dart';
import 'package:drift/native.dart';

void main() {
  late Directory temp;
  late KitsuDatabase source;
  late KitsuDatabase target;
  late InMemorySecureCredentialStore sourceSecrets;
  late InMemorySecureCredentialStore targetSecrets;
  late int profileId;
  late int bookmarkId;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('kitsu_backup_test_');
    source = KitsuDatabase.forTesting(NativeDatabase.memory());
    target = KitsuDatabase.forTesting(NativeDatabase.memory());
    sourceSecrets = InMemorySecureCredentialStore();
    targetSecrets = InMemorySecureCredentialStore();
    final serverId =
        await source.serversDao.insertServer(ServersCompanion.insert(
      name: 'Synthetic Danbooru',
      apiType: BooruApiType.danbooru,
      baseUrl: 'https://backup.example.test',
      apiUrl: const Value('https://backup.example.test/posts.json'),
      extraConfigJson: const Value('{"fixture":true}'),
    ));
    profileId = await source.profilesDao.insertProfile(ProfilesCompanion.insert(
      serverId: serverId,
      name: 'Synthetic profile',
      authType: const Value(AuthType.apiKey),
      secureStorageKey: const Value('kitsu.profile.synthetic.creds'),
      sortOrder: const Value(2),
      alwaysIncludeTagsJson: const Value('["synthetic_tag"]'),
      customSettingsJson: const Value('{"rating":"safe"}'),
      sourceProfileId: const Value(77),
    ));
    await sourceSecrets.writeCredentials(
        'kitsu.profile.synthetic.creds',
        const ProfileCredentials(
          login: 'synthetic-user',
          apiKey: 'synthetic-api-key',
          password: 'synthetic-password',
        ));
    bookmarkId =
        await source.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
      profileId: profileId,
      postId: 'post-synthetic-001',
      md5: const Value('0123456789abcdef0123456789abcdef'),
      sourceUrl: const Value('https://backup.example.test/posts/1'),
      realSourceUrl: const Value('https://backup.example.test/posts/1'),
      mediaFormat: const Value('jpg'),
      width: const Value(1200),
      height: const Value(800),
      tagsJson: const Value('["synthetic_tag","rating:general"]'),
      metadataJson: const Value('{"score":12}'),
      cachedThumbnailUrl: const Value('https://cdn.example.test/thumb.jpg'),
      cachedSampleUrl: const Value('https://cdn.example.test/sample.jpg'),
      cachedOriginalUrl: const Value('https://cdn.example.test/original.jpg'),
    ));
    final folderId = await source.bookmarksDao
        .upsertFolderByName('Synthetic folder', sortOrder: 3)
        .then((f) => f.id);
    await source.into(source.bookmarkFolderItems).insert(
        BookmarkFolderItemsCompanion.insert(
            folderId: folderId, bookmarkId: bookmarkId));
    final global = await source.blacklistsDao
        .ensureGlobalBlacklist(name: 'Global synthetic');
    final serverBlacklist = await source.blacklistsDao
        .ensureServerBlacklist(serverId, name: 'Server synthetic');
    final profileBlacklist = await source.blacklistsDao
        .ensureProfileBlacklist(profileId, name: 'Profile synthetic');
    for (final entry in [
      (global.id, 'global_tag'),
      (serverBlacklist.id, 'server_tag'),
      (profileBlacklist.id, 'profile_tag')
    ]) {
      await source.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
          blacklistId: entry.$1, expression: entry.$2));
    }
    await source.settingsDao.updateSettings(AppSettingsCompanion(
      themeMode: const Value('dark'),
      colorPalette: const Value('fox_orange'),
      localeCode: const Value('ru'),
      activeProfileId: Value(profileId),
      downloadSettingsJson: const Value(
          '{"customDownloadTreeUri":"content://device/tree/secret","quality":"original"}'),
      feedSettingsJson: const Value('{"columns":3}'),
      viewerSettingsJson: const Value('{"showTags":true}'),
      searchSettingsJson: const Value(
          '{"favoriteTags":["Synthetic_Tag -lowres","rating:general"],"recentTags":["recent_tag"]}'),
    ));
  });

  tearDown(() async {
    await source.close();
    await target.close();
    await temp.delete(recursive: true);
  });

  test('round trips all portable data and excludes secrets by default',
      () async {
    final output = await KitsuBackupExporter(
            database: source,
            credentialStore: sourceSecrets,
            outputDirectory: temp)
        .exportBackup();
    final archive = ZipDecoder().decodeBytes(output.bytes);
    expect(archive.findFile('credentials.json'), isNull);
    for (final entry in archive.files.where((file) => file.isFile)) {
      final contents = utf8.decode(entry.content as List<int>);
      expect(contents, isNot(contains('synthetic-api-key')));
      expect(contents, isNot(contains('synthetic-password')));
    }
    final importer =
        KitsuBackupImporter(database: target, credentialStore: targetSecrets);
    final preview = await importer.previewBytes(output.bytes);
    expect(preview.bookmarks, 1);
    expect(preview.includesCredentials, isFalse);
    final result = await importer.importBytes(output.bytes);
    expect(result.servers, 1);
    expect(result.profiles, 1);
    expect(result.bookmarks, 1);
    expect(result.folders, 1);
    expect(result.blacklists, 3);
    expect(result.blacklistRules, 3);
    expect(targetSecrets.isEmpty, isTrue);

    final servers = await target.serversDao.getAllServers();
    final profiles = await target.profilesDao.getAllProfiles();
    final bookmarks = await target.select(target.bookmarks).get();
    final folders = await target.bookmarksDao.getAllFolders();
    expect(servers.single.baseUrl, 'https://backup.example.test');
    expect(profiles.single.secureStorageKey, isNull);
    expect(profiles.single.alwaysIncludeTagsJson, '["synthetic_tag"]');
    expect(bookmarks.single.postId, 'post-synthetic-001');
    expect(bookmarks.single.metadataJson, '{"score":12}');
    expect(await target.select(target.bookmarkFolderItems).get(), hasLength(1));
    expect(folders.single.name, 'Synthetic folder');
    final rules = await target.select(target.blacklistRules).get();
    expect(rules.map((r) => r.expression).toSet(),
        {'global_tag', 'server_tag', 'profile_tag'});
    final settings = await target.settingsDao.getSettings();
    expect(settings.themeMode, 'dark');
    expect(settings.localeCode, 'ru');
    expect(settings.activeProfileId, profiles.single.id);
    expect(settings.downloadSettingsJson, '{"quality":"original"}');
    expect(jsonDecode(settings.searchSettingsJson), {
      'favoriteTags': ['Synthetic_Tag -lowres', 'rating:general'],
      'recentTags': ['recent_tag'],
    });

    final second = await importer.importBytes(output.bytes);
    expect(second.servers, 0);
    expect(second.profiles, 0);
    expect(second.bookmarks, 0);
    expect(await target.select(target.bookmarks).get(), hasLength(1));
    expect(await target.select(target.blacklistRules).get(), hasLength(3));
  });

  test('opt-in credentials restore only to secure storage, never SQLite',
      () async {
    final output = await KitsuBackupExporter(
            database: source,
            credentialStore: sourceSecrets,
            outputDirectory: temp)
        .exportBackup(includeCredentials: true);
    final archive = ZipDecoder().decodeBytes(output.bytes);
    final credentialsEntry = archive.findFile('credentials.json')!;
    expect(utf8.decode(credentialsEntry.content as List<int>),
        contains('synthetic-api-key'));
    final result = await KitsuBackupImporter(
            database: target, credentialStore: targetSecrets)
        .importBytes(output.bytes);
    expect(result.credentials, 1);
    expect(targetSecrets.length, 1);
    final profile = (await target.profilesDao.getAllProfiles()).single;
    expect(profile.secureStorageKey, isNotNull);
    expect(profile.secureStorageKey, isNot(contains('synthetic-api-key')));
    expect(
        await targetSecrets.readCredentials(profile.secureStorageKey!),
        const ProfileCredentials(
            login: 'synthetic-user',
            apiKey: 'synthetic-api-key',
            password: 'synthetic-password'));
    expect(profile.secureStorageKey, isNot(contains('synthetic-api-key')));
    expect(profile.customSettingsJson, isNot(contains('synthetic-api-key')));
  });
}
