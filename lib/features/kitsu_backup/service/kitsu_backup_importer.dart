import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../../core/database/kitsu_database.dart';
import '../../../core/models/auth_type.dart';
import '../../../core/models/blacklist_scope.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/models/profile_credentials.dart';
import '../../../core/security/secure_credential_store.dart';
import '../models/kitsu_backup_models.dart';
import 'kitsu_backup_crypto.dart';
import 'kitsu_backup_safety.dart';

class KitsuBackupImporter {
  const KitsuBackupImporter(
      {required this.database,
      required this.credentialStore,
      this.crypto = const KitsuBackupCrypto()});

  final KitsuDatabase database;
  final SecureCredentialStore credentialStore;
  final KitsuBackupCrypto crypto;

  Future<Uint8List> _plaintext(Uint8List bytes, String? password) async {
    checkBackupFileSize(bytes.length);
    if (!isEncryptedKitsuBackup(bytes)) return bytes;
    if (password == null) {
      throw const KitsuBackupException(BackupErrorCode.passwordRequired);
    }
    return crypto.decrypt(bytes, password);
  }

  Future<KitsuBackupPreview> previewBytes(Uint8List bytes,
      {bool useIsolate = true, String? password}) async {
    bytes = await _plaintext(bytes, password);
    final map = useIsolate
        ? await Isolate.run(() => _decodeArchive(bytes))
        : _decodeArchive(bytes);
    return KitsuBackupPreview(KitsuBackupManifest.fromJson(
        map['manifest.json']! as Map<String, dynamic>));
  }

  Future<KitsuBackupImportResult> importBytes(Uint8List bytes,
      {bool useIsolate = true, String? password}) async {
    bytes = await _plaintext(bytes, password);
    final data = useIsolate
        ? await Isolate.run(() => _decodeArchive(bytes))
        : _decodeArchive(bytes);
    return importData(_dataFromMap(data));
  }

  Future<KitsuBackupImportResult> importData(KitsuBackupData data) async {
    final priorCredentials = <String, ProfileCredentials?>{};
    final newlyWritten = <String>[];
    var serverCount = 0, profileCount = 0, bookmarkCount = 0;
    var folderCount = 0, blacklistCount = 0, ruleCount = 0, credentialCount = 0;
    try {
      await database.transaction(() async {
        final serverIds = <String, int>{};
        for (final row in data.servers) {
          final url = _str(row, 'baseUrl');
          if (url == null) continue;
          final result = await database.serversDao.upsertByBaseUrlWithStatus(
            ServersCompanion.insert(
              name: _str(row, 'name') ?? Uri.tryParse(url)?.host ?? url,
              apiType: BooruApiType.fromStorageKey(_str(row, 'apiType')),
              baseUrl: url,
              apiUrl: Value(_str(row, 'apiUrl')),
              extraConfigJson: Value(_str(row, 'customSettingsJson')),
              createdAt:
                  Value(_date(row, 'createdAt') ?? DateTime.now().toUtc()),
              updatedAt:
                  Value(_date(row, 'updatedAt') ?? DateTime.now().toUtc()),
            ),
          );
          serverIds[url] = result.server.id;
          if (result.inserted) serverCount++;
        }

        final profileIds = <String, int>{};
        for (final row in data.profiles) {
          final key = _str(row, 'backupProfileKey');
          final serverUrl = _str(row, 'serverBaseUrl');
          final serverId = serverUrl == null ? null : serverIds[serverUrl];
          if (key == null || serverId == null) continue;
          final result = await database.profilesDao.upsertImportedProfile(
            ProfilesCompanion.insert(
              serverId: serverId,
              name: _str(row, 'name') ?? 'Imported profile',
              username: Value(_str(row, 'username')),
              authType: Value(AuthType.fromStorageKey(_str(row, 'authType'))),
              secureStorageKey: const Value.absent(),
              sortOrder: Value(_int(row, 'sortOrder') ?? 0),
              alwaysIncludeTagsJson: Value(_str(row, 'alwaysIncludeTagsJson')),
              customSettingsJson: Value(_str(row, 'customSettingsJson')),
              sourceProfileId: Value(_int(row, 'sourceProfileId')),
              createdAt:
                  Value(_date(row, 'createdAt') ?? DateTime.now().toUtc()),
              updatedAt:
                  Value(_date(row, 'updatedAt') ?? DateTime.now().toUtc()),
            ),
          );
          profileIds[key] = result.profile.id;
          if (result.inserted) profileCount++;
        }

        final bookmarkIds = <String, int>{};
        const batchSize = 500;
        final companions = <BookmarksCompanion>[];
        final companionKeys = <String>[];
        for (final row in data.bookmarks) {
          final key = _str(row, 'backupProfileKey');
          final profileId = key == null ? null : profileIds[key];
          final postId = _str(row, 'postId');
          if (profileId == null || postId == null) continue;
          final companion = BookmarksCompanion.insert(
            profileId: profileId,
            postId: postId,
            md5: Value(_str(row, 'md5')),
            sourceUrl: Value(_str(row, 'sourceUrl')),
            realSourceUrl: Value(_str(row, 'realSourceUrl')),
            mediaFormat: Value(_str(row, 'mediaFormat')),
            width: Value(_double(row, 'width')),
            height: Value(_double(row, 'height')),
            tagsJson: Value(_str(row, 'tagsJson') ?? '[]'),
            metadataJson: Value(_str(row, 'metadataJson')),
            cachedThumbnailUrl: Value(_str(row, 'cachedThumbnailUrl')),
            cachedSampleUrl: Value(_str(row, 'cachedSampleUrl')),
            cachedOriginalUrl: Value(_str(row, 'cachedOriginalUrl')),
            addedAt: Value(_date(row, 'addedAt') ?? DateTime.now().toUtc()),
            updatedAt: Value(_date(row, 'updatedAt') ?? DateTime.now().toUtc()),
          );
          companions.add(companion);
          companionKeys.add('$key\u0000$postId');
          if (companions.length == batchSize) {
            bookmarkCount += await database.bookmarksDao
                .insertBookmarksBatchIgnore(companions);
            await _cacheBookmarkIds(
              companions: companionKeys,
              profileIds: profileIds,
              destination: bookmarkIds,
            );
            companions.clear();
            companionKeys.clear();
          }
        }
        if (companions.isNotEmpty) {
          bookmarkCount += await database.bookmarksDao
              .insertBookmarksBatchIgnore(companions);
          await _cacheBookmarkIds(
            companions: companionKeys,
            profileIds: profileIds,
            destination: bookmarkIds,
          );
        }

        final folderIds = <String, int>{};
        for (final row in data.folders) {
          final name = _str(row, 'name');
          if (name == null) continue;
          final existing = await database.bookmarksDao.getFolderByName(name);
          if (existing != null) {
            folderIds[name] = existing.id;
          } else {
            final id = await database.into(database.bookmarkFolders).insert(
                  BookmarkFoldersCompanion.insert(
                    name: name,
                    sortOrder: Value(_int(row, 'sortOrder') ?? 0),
                    createdAt: Value(
                        _date(row, 'createdAt') ?? DateTime.now().toUtc()),
                    updatedAt: Value(
                        _date(row, 'updatedAt') ?? DateTime.now().toUtc()),
                  ),
                );
            folderIds[name] = id;
            folderCount++;
          }
        }
        for (final row in data.folderItems) {
          final folderId = folderIds[_str(row, 'folderName')];
          final profileKey = _str(row, 'backupProfileKey');
          final postId = _str(row, 'postId');
          final profileId = profileKey == null ? null : profileIds[profileKey];
          if (folderId == null || profileId == null || postId == null) continue;
          final bookmarkId = bookmarkIds['$profileKey\u0000$postId'] ??
              (await database.bookmarksDao
                      .getBookmarkByProfileAndPostId(profileId, postId))
                  ?.id;
          if (bookmarkId == null) continue;
          await database.into(database.bookmarkFolderItems).insert(
                BookmarkFolderItemsCompanion.insert(
                  folderId: folderId,
                  bookmarkId: bookmarkId,
                  addedAt:
                      Value(_date(row, 'addedAt') ?? DateTime.now().toUtc()),
                ),
                mode: InsertMode.insertOrIgnore,
              );
        }

        final blacklistIds = <String, int>{};
        final existingBlacklists =
            await database.blacklistsDao.getAllBlacklists();
        for (final row in data.blacklists) {
          final key = _str(row, 'backupBlacklistKey');
          final scope = BlacklistScope.fromStorageKey(_str(row, 'scope'));
          final serverUrl = _str(row, 'serverBaseUrl');
          final profileKey = _str(row, 'backupProfileKey');
          final serverId = serverUrl == null ? null : serverIds[serverUrl];
          final profileId = profileKey == null ? null : profileIds[profileKey];
          if (key == null ||
              (scope == BlacklistScope.server && serverId == null) ||
              (scope == BlacklistScope.profile && profileId == null)) continue;
          final name = _str(row, 'name') ?? 'Imported blacklist';
          Blacklist? existing;
          for (final candidate in existingBlacklists) {
            if (candidate.scope == scope &&
                candidate.name == name &&
                (scope != BlacklistScope.server ||
                    candidate.serverId == serverId) &&
                (scope != BlacklistScope.profile ||
                    candidate.profileId == profileId)) {
              existing = candidate;
              break;
            }
          }
          if (existing != null) {
            blacklistIds[key] = existing.id;
            continue;
          }
          final id = await database
              .into(database.blacklists)
              .insert(BlacklistsCompanion.insert(
                scope: scope,
                serverId: Value(serverId),
                profileId: Value(profileId),
                name: name,
                isEnabled: Value(row['isEnabled'] != false),
                combinationMode: Value(_str(row, 'combinationMode') ?? 'merge'),
                createdAt:
                    Value(_date(row, 'createdAt') ?? DateTime.now().toUtc()),
                updatedAt:
                    Value(_date(row, 'updatedAt') ?? DateTime.now().toUtc()),
              ));
          blacklistIds[key] = id;
          blacklistCount++;
        }
        final ruleCompanions = <BlacklistRulesCompanion>[];
        for (final row in data.blacklistRules) {
          final blacklistId = blacklistIds[_str(row, 'backupBlacklistKey')];
          final expression = _str(row, 'expression');
          if (blacklistId == null || expression == null) continue;
          ruleCompanions.add(BlacklistRulesCompanion.insert(
            blacklistId: blacklistId,
            expression: expression,
            isEnabled: Value(row['isEnabled'] != false),
            sortOrder: Value(_int(row, 'sortOrder') ?? 0),
            createdAt: Value(_date(row, 'createdAt') ?? DateTime.now().toUtc()),
            updatedAt: Value(_date(row, 'updatedAt') ?? DateTime.now().toUtc()),
          ));
        }
        ruleCount =
            await database.blacklistsDao.insertRulesBatchIgnore(ruleCompanions);

        final activeKey = _str(data.settings, 'activeBackupProfileKey');
        final localSettings = await database.settingsDao.getSettings();
        await database.settingsDao.updateSettings(AppSettingsCompanion(
          themeMode: Value(_str(data.settings, 'themeMode') ?? 'system'),
          colorPalette:
              Value(_str(data.settings, 'colorPalette') ?? 'fox_orange'),
          activeIconSkin:
              Value(_str(data.settings, 'activeIconSkin') ?? 'default'),
          localeCode: Value(_str(data.settings, 'localeCode')),
          activeProfileId:
              Value(activeKey == null ? null : profileIds[activeKey]),
          feedSettingsJson: Value(_stripDeviceUris(
              _str(data.settings, 'feedSettingsJson') ?? '{}')),
          viewerSettingsJson: Value(_stripDeviceUris(
              _str(data.settings, 'viewerSettingsJson') ?? '{}')),
          searchSettingsJson: Value(_stripDeviceUris(
              _str(data.settings, 'searchSettingsJson') ?? '{}')),
          cacheSettingsJson: Value(restorePortableCacheSettings(
              _str(data.settings, 'cacheSettingsJson') ?? '{}',
              localSettings.cacheSettingsJson)),
          downloadSettingsJson: Value(_stripDeviceUris(
              _str(data.settings, 'downloadSettingsJson') ?? '{}')),
        ));

        if (data.manifest.includesCredentials) {
          for (final entry in data.credentials.entries) {
            final profileId = profileIds[entry.key];
            if (profileId == null) continue;
            final profile =
                await database.profilesDao.getProfileById(profileId);
            if (profile == null) continue;
            final storageKey = profile.secureStorageKey ??
                credentialStore.buildKey(
                    'restore_${DateTime.now().microsecondsSinceEpoch}_$profileId');
            priorCredentials.putIfAbsent(storageKey, () => null);
            priorCredentials[storageKey] =
                await credentialStore.readCredentials(storageKey);
            final credentials = ProfileCredentials.fromJson(entry.value);
            if (!newlyWritten.contains(storageKey)) {
              newlyWritten.add(storageKey);
            }
            await credentialStore.writeCredentials(storageKey, credentials);
            await database.profilesDao.updateProfileById(
                profileId,
                ProfilesCompanion(
                    secureStorageKey:
                        Value(credentials.isEmpty ? null : storageKey)));
            if (credentials.isNotEmpty) credentialCount++;
          }
        }
      });
    } catch (_) {
      for (final key in newlyWritten) {
        final prior = priorCredentials[key];
        try {
          if (prior == null || prior.isEmpty) {
            await credentialStore.deleteCredentials(key);
          } else {
            await credentialStore.writeCredentials(key, prior);
          }
        } catch (_) {}
      }
      rethrow;
    }
    return KitsuBackupImportResult(
      servers: serverCount,
      profiles: profileCount,
      bookmarks: bookmarkCount,
      folders: folderCount,
      blacklists: blacklistCount,
      blacklistRules: ruleCount,
      credentials: credentialCount,
    );
  }

  static Map<String, dynamic> _decodeArchive(Uint8List bytes) {
    final archive = decodeBackupZip(bytes);
    final entries = <String, dynamic>{};
    for (final file in archive.files.where((f) => f.isFile)) {
      final name = file.name.replaceAll('\\', '/').split('/').last;
      if (!name.endsWith('.json')) continue;
      try {
        entries[name] = jsonDecode(utf8.decode(file.content as List<int>));
      } catch (_) {
        throw const FormatException('Invalid Kitsu backup archive.');
      }
    }
    final combined = entries['kitsu_backup.json'];
    if (combined is Map<String, dynamic>) {
      for (final section in const [
        'manifest',
        'servers',
        'profiles',
        'bookmarks',
        'folders',
        'folder_items',
        'blacklists',
        'blacklist_rules',
        'settings',
        'credentials'
      ]) {
        entries.putIfAbsent('$section.json',
            () => combined['$section.json'] ?? combined[section]);
      }
      if (entries['manifest.json'] == null &&
          combined['format'] == 'kitsu_backup') {
        entries['manifest.json'] = combined;
      }
    }
    if (entries['manifest.json'] is! Map<String, dynamic>) {
      throw const FormatException('Missing backup manifest.');
    }
    KitsuBackupManifest.fromJson(
        entries['manifest.json'] as Map<String, dynamic>);
    for (final name in const [
      'servers.json',
      'profiles.json',
      'bookmarks.json',
      'folders.json',
      'folder_items.json',
      'blacklists.json',
      'blacklist_rules.json'
    ]) {
      if (entries[name] is! List) {
        throw FormatException('Missing or invalid $name.');
      }
    }
    if (entries['settings.json'] is! Map<String, dynamic>) {
      throw const FormatException('Missing settings.');
    }
    final manifest = entries['manifest.json'] as Map<String, dynamic>;
    if (manifest['includesCredentials'] == true &&
        entries['credentials.json'] is! Map<String, dynamic>) {
      throw const FormatException('Missing credentials section.');
    }
    return entries;
  }

  static KitsuBackupData _dataFromMap(Map<String, dynamic> map) {
    List<Map<String, dynamic>> list(String name) => (map[name] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final manifest = KitsuBackupManifest.fromJson(
        map['manifest.json'] as Map<String, dynamic>);
    final credsRaw =
        manifest.includesCredentials && map['credentials.json'] is Map
            ? map['credentials.json'] as Map
            : const {};
    return KitsuBackupData(
      manifest: manifest,
      servers: list('servers.json'),
      profiles: list('profiles.json'),
      bookmarks: list('bookmarks.json'),
      folders: list('folders.json'),
      folderItems: list('folder_items.json'),
      blacklists: list('blacklists.json'),
      blacklistRules: list('blacklist_rules.json'),
      settings: Map<String, dynamic>.from(map['settings.json'] as Map),
      credentials: credsRaw.map((k, v) =>
          MapEntry(k.toString(), Map<String, dynamic>.from(v as Map))),
    );
  }

  static String? _str(Map<String, dynamic> map, String key) =>
      map[key] is String ? map[key] as String : null;
  static int? _int(Map<String, dynamic> map, String key) =>
      map[key] is num ? (map[key] as num).toInt() : null;
  static double? _double(Map<String, dynamic> map, String key) =>
      map[key] is num ? (map[key] as num).toDouble() : null;
  static DateTime? _date(Map<String, dynamic> map, String key) =>
      DateTime.tryParse(_str(map, key) ?? '')?.toUtc();

  Future<void> _cacheBookmarkIds({
    required List<String> companions,
    required Map<String, int> profileIds,
    required Map<String, int> destination,
  }) async {
    final byProfile = <String, Set<String>>{};
    for (final value in companions) {
      final parts = value.split('\u0000');
      byProfile.putIfAbsent(parts[0], () => <String>{}).add(parts[1]);
    }
    for (final entry in byProfile.entries) {
      final profileId = profileIds[entry.key];
      if (profileId == null) continue;
      final rows = await (database.select(database.bookmarks)
            ..where((row) =>
                row.profileId.equals(profileId) & row.postId.isIn(entry.value)))
          .get();
      for (final row in rows) {
        destination['${entry.key}\u0000${row.postId}'] = row.id;
      }
    }
  }

  static String _stripDeviceUris(String value) => portableSettingsJson(value);
}
