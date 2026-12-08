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
import 'package:kitsu/features/kitsu_backup/service/kitsu_backup_crypto.dart';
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

  for (final encrypted in [false, true]) {
    test(
        'round trips all portable data without credentials (encrypted=$encrypted)',
        () async {
      final output = await KitsuBackupExporter(
              database: source,
              credentialStore: sourceSecrets,
              outputDirectory: temp,
              crypto: const KitsuBackupCrypto(
                  params: Argon2idParams(
                      memoryKiB: 1024, iterations: 1, parallelism: 1)))
          .exportBackup(
              encryptBackup: encrypted, password: 'Synthetic-password-42');
      expect(isEncryptedKitsuBackup(output.bytes), encrypted);
      expect(
          output.fileName, endsWith(encrypted ? '.kitsu.enc' : '.kitsu.zip'));
      final zip = encrypted
          ? await const KitsuBackupCrypto()
              .decrypt(output.bytes, 'Synthetic-password-42')
          : output.bytes;
      final archive = ZipDecoder().decodeBytes(zip);
      expect(archive.findFile('credentials.json'), isNull);
      for (final entry in archive.files.where((file) => file.isFile)) {
        final contents = utf8.decode(entry.content as List<int>);
        expect(contents, isNot(contains('synthetic-api-key')));
        expect(contents, isNot(contains('synthetic-password')));
      }
      final importer =
          KitsuBackupImporter(database: target, credentialStore: targetSecrets);
      final preview = await importer.previewBytes(output.bytes,
          password: 'Synthetic-password-42');
      expect(preview.bookmarks, 1);
      expect(preview.includesCredentials, isFalse);
      final result = await importer.importBytes(output.bytes,
          password: 'Synthetic-password-42');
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
      expect(
          await target.select(target.bookmarkFolderItems).get(), hasLength(1));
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

      final second = await importer.importBytes(output.bytes,
          password: 'Synthetic-password-42');
      expect(second.servers, 0);
      expect(second.profiles, 0);
      expect(second.bookmarks, 0);
      expect(await target.select(target.bookmarks).get(), hasLength(1));
      expect(await target.select(target.blacklistRules).get(), hasLength(3));
    });
  }

  for (final encrypted in [false, true]) {
    test(
        'opt-in credentials restore only to secure storage (encrypted=$encrypted)',
        () async {
      final output = await KitsuBackupExporter(
              database: source,
              credentialStore: sourceSecrets,
              outputDirectory: temp,
              crypto: const KitsuBackupCrypto(
                  params: Argon2idParams(
                      memoryKiB: 1024, iterations: 1, parallelism: 1)))
          .exportBackup(
              includeCredentials: true,
              encryptBackup: encrypted,
              password: 'Synthetic-password-42',
              authorizeCredentials: () async {});
      final zip = encrypted
          ? await const KitsuBackupCrypto()
              .decrypt(output.bytes, 'Synthetic-password-42')
          : output.bytes;
      final archive = ZipDecoder().decodeBytes(zip);
      final credentialsEntry = archive.findFile('credentials.json')!;
      expect(utf8.decode(credentialsEntry.content as List<int>),
          contains('synthetic-api-key'));
      final result = await KitsuBackupImporter(
              database: target, credentialStore: targetSecrets)
          .importBytes(output.bytes, password: 'Synthetic-password-42');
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

  test('encrypted exports only ever write ciphertext to the output directory',
      () async {
    final events = <FileSystemEvent>[];
    final watcher = temp.watch().listen(events.add);
    try {
      final output = await KitsuBackupExporter(
              database: source,
              credentialStore: sourceSecrets,
              outputDirectory: temp,
              crypto: const KitsuBackupCrypto(
                  params: Argon2idParams(
                      memoryKiB: 1024, iterations: 1, parallelism: 1)))
          .exportBackup(
              includeCredentials: true,
              encryptBackup: true,
              password: 'Synthetic-password-42',
              authorizeCredentials: () async {});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(events, isNotEmpty);
      expect(
          events.every((event) => event.path.endsWith('.kitsu.enc')), isTrue);
      final files = await temp.list().toList();
      expect(files, hasLength(1));
      expect(await File(output.fileName).readAsBytes(), output.bytes);
      expect(isEncryptedKitsuBackup(await File(output.fileName).readAsBytes()),
          isTrue);
    } finally {
      await watcher.cancel();
    }
  });

  test('wrong password and tampering leave SQLite and secure storage untouched',
      () async {
    final output = await KitsuBackupExporter(
            database: source,
            credentialStore: sourceSecrets,
            outputDirectory: temp,
            crypto: const KitsuBackupCrypto(
                params: Argon2idParams(
                    memoryKiB: 1024, iterations: 1, parallelism: 1)))
        .exportBackup(
            encryptBackup: true,
            includeCredentials: true,
            password: 'Synthetic-password-42',
            authorizeCredentials: () async {});
    final importer =
        KitsuBackupImporter(database: target, credentialStore: targetSecrets);
    for (final (bytes, password) in [
      (output.bytes, 'synthetic-wrong-password'),
      (
        Uint8List.fromList(output.bytes)..[output.bytes.length - 1] ^= 1,
        'Synthetic-password-42'
      ),
    ]) {
      await expectLater(
          importer.importBytes(bytes, password: password),
          throwsA(isA<KitsuBackupException>()
              .having((e) => e.code, 'code', BackupErrorCode.wrongPassword)));
      expect(await target.select(target.servers).get(), isEmpty);
      expect(await target.select(target.profiles).get(), isEmpty);
      expect(targetSecrets.isEmpty, isTrue);
    }
    expect(
        (await importer.importBytes(output.bytes,
                password: 'Synthetic-password-42'))
            .credentials,
        1);
  });

  test('single kitsu_backup.json ZIP is previewed and imported', () async {
    final output = await KitsuBackupExporter(
            database: source,
            credentialStore: sourceSecrets,
            outputDirectory: temp)
        .exportBackup();
    final entries = ZipDecoder().decodeBytes(output.bytes);
    final combined = {
      for (final entry in entries.files)
        entry.name.replaceFirst('.json', ''):
            jsonDecode(utf8.decode(entry.content)),
    };
    final zip = Uint8List.fromList(ZipEncoder().encode(Archive()
      ..addFile(
          ArchiveFile.string('kitsu_backup.json', jsonEncode(combined)))));
    final importer =
        KitsuBackupImporter(database: target, credentialStore: targetSecrets);
    expect((await importer.previewBytes(zip)).bookmarks, 1);
    expect((await importer.importBytes(zip)).bookmarks, 1);
  });

  for (final localFlags in [
    <String, dynamic>{},
    {
      'appLockEnabled': true,
      'biometricUnlockEnabled': true,
      'pinRecoveryEnabled': true,
      'appLockTimeoutSeconds': 300,
    },
    {
      'appLockEnabled': false,
      'biometricUnlockEnabled': false,
      'pinRecoveryEnabled': false,
      'appLockTimeoutSeconds': 0,
    }
  ]) {
    test('exports no local lock data and preserves receiving flags $localFlags',
        () async {
      await source.settingsDao.updateSettings(AppSettingsCompanion(
          cacheSettingsJson: Value(jsonEncode({
        'appLockEnabled': true,
        'biometricUnlockEnabled': true,
        'pinRecoveryEnabled': true,
        'appLockTimeoutSeconds': 60,
        'pinHash': 'synthetic-hash',
        'lockoutState': 'synthetic-state',
        'cacheBudget': 123,
      }))));
      await target.settingsDao.updateSettings(AppSettingsCompanion(
          cacheSettingsJson: Value(jsonEncode(localFlags))));
      final output = await KitsuBackupExporter(
              database: source,
              credentialStore: sourceSecrets,
              outputDirectory: temp)
          .exportBackup();
      final archive = ZipDecoder().decodeBytes(output.bytes);
      final settingsEntry = archive.findFile('settings.json')!;
      final settings = jsonDecode(utf8.decode(settingsEntry.content)) as Map;
      expect(jsonDecode(settings['cacheSettingsJson'] as String),
          {'cacheBudget': 123});
      // Simulate an older/hostile archive attempting to toggle every flag.
      settings['cacheSettingsJson'] = jsonEncode({
        'appLockEnabled': localFlags['appLockEnabled'] != true,
        'biometricUnlockEnabled': localFlags['biometricUnlockEnabled'] != true,
        'pinRecoveryEnabled': localFlags['pinRecoveryEnabled'] != true,
        'appLockTimeoutSeconds': 30,
        'pinHash': 'synthetic-imported-hash',
        'lockoutState': 'synthetic-imported-lockout',
        'cacheBudget': 456,
      });
      final rewritten = Archive();
      for (final file in archive.files) {
        rewritten.addFile(file.name == 'settings.json'
            ? ArchiveFile.string('settings.json', jsonEncode(settings))
            : file);
      }
      await KitsuBackupImporter(
              database: target, credentialStore: targetSecrets)
          .importBytes(Uint8List.fromList(ZipEncoder().encode(rewritten)));
      final restored = await target.settingsDao.getSettings();
      expect(jsonDecode(restored.cacheSettingsJson),
          {...localFlags, 'cacheBudget': 456});
    });
  }
}
