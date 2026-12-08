import 'dart:convert';
import 'dart:isolate';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/kitsu_database.dart';
import '../../../core/security/secure_credential_store.dart';
import '../models/kitsu_backup_models.dart';
import 'kitsu_backup_crypto.dart';
import 'kitsu_backup_safety.dart';

class KitsuBackupExporter {
  const KitsuBackupExporter(
      {required this.database,
      required this.credentialStore,
      this.outputDirectory,
      this.crypto = const KitsuBackupCrypto()});

  final KitsuDatabase database;
  final SecureCredentialStore credentialStore;
  final Directory? outputDirectory;
  final KitsuBackupCrypto crypto;

  Future<KitsuBackupArchive> exportBackup(
      {bool includeCredentials = false,
      bool encryptBackup = false,
      String? password,
      Future<void> Function()? authorizeCredentials}) async {
    if (encryptBackup && (password == null || password.isEmpty)) {
      throw const KitsuBackupException(BackupErrorCode.passwordRequired);
    }
    // Fail closed even for callers bypassing the UI/controller. Authorization
    // must finish before reading any data, in particular SecureStorage.
    if (includeCredentials) {
      if (authorizeCredentials == null) {
        throw const KitsuBackupException(
            BackupErrorCode.authenticationRequired);
      }
      await authorizeCredentials();
    }
    final serverRows = await database.serversDao.getAllServers();
    final profileRows = await database.profilesDao.getAllProfiles();
    final serverById = {for (final row in serverRows) row.id: row};
    final profileKeyById = {
      for (final row in profileRows) row.id: 'profile:${row.id}'
    };

    final servers = serverRows
        .map((row) => <String, dynamic>{
              'name': row.name,
              'apiType': row.apiType.storageKey,
              'baseUrl': row.baseUrl,
              'apiUrl': row.apiUrl,
              'customSettingsJson': row.extraConfigJson,
              'createdAt': row.createdAt.toUtc().toIso8601String(),
              'updatedAt': row.updatedAt.toUtc().toIso8601String(),
            })
        .toList();
    final profiles = profileRows
        .map((row) => <String, dynamic>{
              'backupProfileKey': profileKeyById[row.id],
              'serverBaseUrl': serverById[row.serverId]?.baseUrl,
              'name': row.name,
              'username': includeCredentials ? row.username : null,
              'authType': row.authType.storageKey,
              'sortOrder': row.sortOrder,
              'alwaysIncludeTagsJson': row.alwaysIncludeTagsJson,
              'customSettingsJson': row.customSettingsJson,
              'sourceProfileId': row.sourceProfileId,
              'createdAt': row.createdAt.toUtc().toIso8601String(),
              'updatedAt': row.updatedAt.toUtc().toIso8601String(),
            })
        .toList();

    final bookmarks = <Map<String, dynamic>>[];
    final bookmarkIdKey = <int, String>{};
    const chunkSize = 1000;
    for (var offset = 0;; offset += chunkSize) {
      final page = await (database.select(database.bookmarks)
            ..orderBy([(t) => OrderingTerm.asc(t.id)])
            ..limit(chunkSize, offset: offset))
          .get();
      for (final row in page) {
        final key = profileKeyById[row.profileId];
        if (key == null) continue;
        bookmarkIdKey[row.id] = '$key\u0000${row.postId}';
        bookmarks.add({
          'backupProfileKey': key,
          'postId': row.postId,
          'md5': row.md5,
          'sourceUrl': row.sourceUrl,
          'realSourceUrl': row.realSourceUrl,
          'mediaFormat': row.mediaFormat,
          'width': row.width,
          'height': row.height,
          'tagsJson': row.tagsJson,
          'metadataJson': row.metadataJson,
          'cachedThumbnailUrl': row.cachedThumbnailUrl,
          'cachedSampleUrl': row.cachedSampleUrl,
          'cachedOriginalUrl': row.cachedOriginalUrl,
          'addedAt': row.addedAt.toUtc().toIso8601String(),
          'updatedAt': row.updatedAt.toUtc().toIso8601String(),
        });
      }
      if (page.length < chunkSize) break;
    }

    final folderRows = await database.select(database.bookmarkFolders).get();
    final folderKeyById = {for (final row in folderRows) row.id: row.name};
    final folders = folderRows
        .map((row) => <String, dynamic>{
              'name': row.name,
              'sortOrder': row.sortOrder,
              'createdAt': row.createdAt.toUtc().toIso8601String(),
              'updatedAt': row.updatedAt.toUtc().toIso8601String(),
            })
        .toList();
    final membershipRows =
        await database.select(database.bookmarkFolderItems).get();
    final folderItems = <Map<String, dynamic>>[];
    for (final row in membershipRows) {
      final bookmarkKey = bookmarkIdKey[row.bookmarkId];
      final folderName = folderKeyById[row.folderId];
      if (bookmarkKey == null || folderName == null) continue;
      final parts = bookmarkKey.split('\u0000');
      folderItems.add({
        'folderName': folderName,
        'backupProfileKey': parts.first,
        'postId': parts.last,
        'addedAt': row.addedAt.toUtc().toIso8601String(),
      });
    }

    final blacklistRows = await database.blacklistsDao.getAllBlacklists();
    final blacklistKeyById = <int, String>{};
    final blacklists = <Map<String, dynamic>>[];
    for (final row in blacklistRows) {
      final serverUrl =
          row.serverId == null ? null : serverById[row.serverId]?.baseUrl;
      final profileKey =
          row.profileId == null ? null : profileKeyById[row.profileId];
      final key =
          'blacklist:${row.scope.storageKey}:${serverUrl ?? ''}:${profileKey ?? ''}:${row.name}';
      blacklistKeyById[row.id] = key;
      blacklists.add({
        'backupBlacklistKey': key,
        'scope': row.scope.storageKey,
        'serverBaseUrl': serverUrl,
        'backupProfileKey': profileKey,
        'name': row.name,
        'isEnabled': row.isEnabled,
        'combinationMode': row.combinationMode,
        'createdAt': row.createdAt.toUtc().toIso8601String(),
        'updatedAt': row.updatedAt.toUtc().toIso8601String(),
      });
    }
    final ruleRows = <dynamic>[];
    for (final row in blacklistRows) {
      ruleRows
          .addAll(await database.blacklistsDao.getRulesForBlacklist(row.id));
    }
    final blacklistRules = ruleRows
        .map((row) => <String, dynamic>{
              'backupBlacklistKey': blacklistKeyById[row.blacklistId],
              'expression': row.expression,
              'isEnabled': row.isEnabled,
              'sortOrder': row.sortOrder,
              'createdAt': row.createdAt.toUtc().toIso8601String(),
              'updatedAt': row.updatedAt.toUtc().toIso8601String(),
            })
        .toList();

    final setting = await database.settingsDao.getSettings();
    final settings = <String, dynamic>{
      'themeMode': setting.themeMode,
      'colorPalette': setting.colorPalette,
      'activeIconSkin': setting.activeIconSkin,
      'localeCode': setting.localeCode,
      'feedSettingsJson': _stripDeviceUris(setting.feedSettingsJson),
      'viewerSettingsJson': _stripDeviceUris(setting.viewerSettingsJson),
      'searchSettingsJson': _stripDeviceUris(setting.searchSettingsJson),
      'cacheSettingsJson': portableSettingsJson(setting.cacheSettingsJson),
      'downloadSettingsJson': _stripDeviceUris(setting.downloadSettingsJson),
      'activeBackupProfileKey': profileKeyById[setting.activeProfileId],
    };

    final credentials = <String, Map<String, dynamic>>{};
    if (includeCredentials) {
      for (final profile in profileRows) {
        final key = profile.secureStorageKey;
        if (key == null || key.isEmpty) continue;
        final value = await credentialStore.readCredentials(key);
        if (value != null && value.isNotEmpty) {
          credentials[profileKeyById[profile.id]!] = value.toJson();
        }
      }
    }

    final data = KitsuBackupData(
      manifest: KitsuBackupManifest(
        createdAt: DateTime.now().toUtc(),
        includesCredentials: includeCredentials,
        counts: {
          'servers': servers.length,
          'profiles': profiles.length,
          'bookmarks': bookmarks.length,
          'folders': folders.length,
          'blacklists': blacklists.length,
          'blacklistRules': blacklistRules.length,
        },
      ),
      servers: servers,
      profiles: profiles,
      bookmarks: bookmarks,
      folders: folders,
      folderItems: folderItems,
      blacklists: blacklists,
      blacklistRules: blacklistRules,
      settings: settings,
      credentials: credentials,
    );
    final zip = await Isolate.run(() => _encodeArchive(data));
    final bytes = encryptBackup ? await crypto.encrypt(zip, password!) : zip;
    checkBackupFileSize(bytes.length);
    final extension = encryptBackup ? 'enc' : 'zip';
    final fileName =
        'kitsu_backup_${_timestamp(DateTime.now())}_${DateTime.now().microsecondsSinceEpoch}.kitsu.$extension';
    final directory = outputDirectory ?? await getTemporaryDirectory();
    final file = File(p.join(directory.path, fileName));
    try {
      // This is the first disk write. Encrypted exports write only ciphertext.
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    }
    return KitsuBackupArchive(bytes: bytes, fileName: file.path);
  }

  static String _stripDeviceUris(String value) => portableSettingsJson(value);

  static Uint8List _encodeArchive(KitsuBackupData data) {
    final archive = Archive();
    var total = 0;
    void add(String name, Object? value) {
      final bytes = utf8.encode(jsonEncode(value));
      total += bytes.length;
      if (total > maxBackupPayloadBytes) {
        throw const KitsuBackupException(BackupErrorCode.fileTooLarge);
      }
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add('manifest.json', data.manifest.toJson());
    add('servers.json', data.servers);
    add('profiles.json', data.profiles);
    add('bookmarks.json', data.bookmarks);
    add('folders.json', data.folders);
    add('folder_items.json', data.folderItems);
    add('blacklists.json', data.blacklists);
    add('blacklist_rules.json', data.blacklistRules);
    add('settings.json', data.settings);
    if (data.manifest.includesCredentials) {
      add('credentials.json', data.credentials);
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _timestamp(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}${value.month.toString().padLeft(2, '0')}${value.day.toString().padLeft(2, '0')}_${value.hour.toString().padLeft(2, '0')}${value.minute.toString().padLeft(2, '0')}${value.second.toString().padLeft(2, '0')}';
}
