import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data' show BytesBuilder;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../backup_import/backup_import.dart';
import '../../privacy/providers/privacy_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../models/kitsu_backup_models.dart';
import '../service/kitsu_backup_exporter.dart';
import '../service/kitsu_backup_importer.dart';
import '../service/kitsu_backup_crypto.dart';
import '../service/kitsu_backup_safety.dart';

enum DetectedBackupKind { kitsu, boorusama }

/// UI callbacks are invoked anew for every credential export; no remembered
/// authorization or password is stored in provider state.
class BackupExportPrompts {
  const BackupExportPrompts(
      {required this.localizations,
      this.verifyKitsuLock,
      this.confirmPlaintextCredentials});
  final AppLocalizations localizations;
  final Future<bool> Function()? verifyKitsuLock;
  final Future<bool> Function()? confirmPlaintextCredentials;
}

class KitsuBackupState {
  const KitsuBackupState(
      {this.isBusy = false,
      this.preview,
      this.result,
      this.error,
      this.detectedKind,
      this.needsPassword = false,
      this.isEncrypted = false});
  final DetectedBackupKind? detectedKind;
  final bool isBusy;
  final KitsuBackupPreview? preview;
  final KitsuBackupImportResult? result;
  final KitsuBackupException? error;
  final bool needsPassword;
  final bool isEncrypted;
}

class KitsuBackupController extends Notifier<KitsuBackupState> {
  @override
  KitsuBackupState build() => const KitsuBackupState();

  Future<KitsuBackupArchive> export(
      {bool includeCredentials = false,
      bool encryptBackup = false,
      String? password,
      BackupExportPrompts? prompts}) async {
    if (state.isBusy) {
      throw const KitsuBackupException(BackupErrorCode.authenticationRequired);
    }
    state = const KitsuBackupState(isBusy: true);
    try {
      final output = await ref.read(kitsuBackupExporterProvider).exportBackup(
            includeCredentials: includeCredentials,
            encryptBackup: encryptBackup,
            password: password,
            authorizeCredentials: () => _authorizeCredentials(
                encryptBackup: encryptBackup, prompts: prompts),
          );
      state = const KitsuBackupState();
      return output;
    } catch (error) {
      state = KitsuBackupState(error: _safeError(error));
      rethrow;
    }
  }

  Uint8List? _pendingBytes;
  Uint8List? _pendingEncryptedBytes;
  BoorusamaBackupBundle? _pendingBoorusama;

  Future<void> _authorizeCredentials(
      {required bool encryptBackup, BackupExportPrompts? prompts}) async {
    final settings =
        await ref.read(kitsuDatabaseProvider).settingsDao.getSettings();
    final cache = jsonDecode(settings.cacheSettingsJson);
    var hasKitsuLock = false;
    if (cache is Map && cache['appLockEnabled'] == true) {
      try {
        hasKitsuLock = await ref.read(appLockServiceProvider).hasPin();
      } catch (_) {
        hasKitsuLock = false;
      }
    }
    final bool authenticated;
    if (hasKitsuLock) {
      authenticated = await prompts?.verifyKitsuLock?.call() ?? false;
    } else {
      final deviceAvailable =
          await ref.read(deviceCredentialAvailableProvider.future);
      if (!deviceAvailable) {
        throw const KitsuBackupException(BackupErrorCode.authUnavailable);
      }
      final l =
          prompts?.localizations ?? lookupAppLocalizations(const Locale('en'));
      authenticated = await ref
          .read(appLockControllerProvider.notifier)
          .authenticateWithDeviceCredential(
              title: l.backupCredentialsAuthRequiredTitle,
              subtitle: l.backupCredentialsAuthReason);
    }
    if (!authenticated) {
      throw const KitsuBackupException(BackupErrorCode.authenticationRequired);
    }
    if (!encryptBackup &&
        !(await prompts?.confirmPlaintextCredentials?.call() ?? false)) {
      throw const KitsuBackupException(
          BackupErrorCode.plaintextConfirmationRequired);
    }
  }

  Future<void> pickBackup() async {
    if (state.isBusy) return;
    _pendingBytes = null;
    _pendingEncryptedBytes = null;
    _pendingBoorusama = null;
    state = const KitsuBackupState(isBusy: true);
    try {
      final result = await ref
          .read(appLockControllerProvider.notifier)
          .runWithoutAutoLock(
              () => FilePicker.pickFiles(type: FileType.any, withData: false));
      if (result == null || result.files.isEmpty) {
        state = const KitsuBackupState();
        return;
      }
      final file = result.files.first;
      checkBackupFileSize(file.size);
      if (file.path != null) {
        checkBackupFileSize(await File(file.path!).length());
      }
      final bytes = file.bytes ??
          (file.path == null ? null : await _readBoundedFile(File(file.path!)));
      if (bytes == null) throw const FormatException();
      await _inspect(bytes, file.name);
    } catch (error) {
      state = KitsuBackupState(error: _safeError(error));
    }
  }

  static Future<Uint8List> _readBoundedFile(File file) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in file.openRead()) {
      checkBackupFileSize(builder.length + chunk.length);
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<void> inspectPickedBytes(Uint8List bytes,
      {String sourceName = 'backup.zip'}) async {
    if (state.isBusy) return;
    _pendingBytes = null;
    _pendingEncryptedBytes = null;
    _pendingBoorusama = null;
    state = const KitsuBackupState(isBusy: true);
    await _inspect(bytes, sourceName);
  }

  Future<void> _inspect(Uint8List bytes, String sourceName,
      {bool decrypted = false}) async {
    try {
      checkBackupFileSize(bytes.length);
      if (isEncryptedKitsuBackup(bytes)) {
        const KitsuBackupCrypto().inspect(bytes);
        _pendingEncryptedBytes = bytes;
        state = const KitsuBackupState(needsPassword: true, isEncrypted: true);
        return;
      }
      if (await Isolate.run(() => _hasNativeManifest(bytes))) {
        final preview =
            await ref.read(kitsuBackupImporterProvider).previewBytes(bytes);
        _pendingBytes = bytes;
        state = KitsuBackupState(
            detectedKind: DetectedBackupKind.kitsu,
            preview: preview,
            isEncrypted: decrypted);
      } else {
        // ZIP detection must depend on content, not the default source name.
        if (decrypted) throw const FormatException();
        final name = isBackupZip(bytes) ? 'backup.zip' : 'backup.json';
        final bundle = await ref
            .read(boorusamaBackupParserProvider)
            .parseBytesInIsolate(bytes, fileName: name);
        if (bundle.detectedSections.isEmpty || bundle.isEmpty) {
          throw const FormatException();
        }
        final preview = KitsuBackupPreview(KitsuBackupManifest(
          createdAt: bundle.exportDate ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          includesCredentials: bundle.profiles.any((p) => p.hasAnyCredentials),
          counts: {
            'servers':
                bundle.profiles.map((p) => p.normalizedBaseUrl).toSet().length,
            'profiles': bundle.profiles.length,
            'bookmarks': bundle.bookmarks.length,
            'folders': 0,
            'blacklists': (bundle.globalBlacklistRules.isEmpty ? 0 : 1) +
                bundle.profiles
                    .where((p) => p.blacklistedTags.isNotEmpty)
                    .length,
            'blacklistRules': bundle.globalBlacklistRules.length +
                bundle.profileBlacklistRuleCount,
          },
        ));
        _pendingBoorusama = bundle;
        state = KitsuBackupState(
            detectedKind: DetectedBackupKind.boorusama, preview: preview);
      }
    } catch (error) {
      _pendingBytes = null;
      _pendingBoorusama = null;
      state = KitsuBackupState(error: _safeError(error));
    }
  }

  static bool _hasNativeManifest(Uint8List bytes) {
    if (!isBackupZip(bytes)) return false;
    final archive = decodeBackupZip(bytes);
    for (final entry in archive.files.where((f) => f.isFile)) {
      final name = entry.name.replaceAll('\\', '/').split('/').last;
      if (name == 'kitsu_backup.json') return true;
      if (name != 'manifest.json') continue;
      try {
        final manifest = jsonDecode(utf8.decode(entry.content as List<int>));
        if (manifest is Map && manifest['format'] == 'kitsu_backup') {
          return true;
        }
      } on FormatException {
        // Boorusama's parser supports trailing garbage recovery in manifests.
      }
    }
    return false;
  }

  Future<void> decryptPending(String password) async {
    final bytes = _pendingEncryptedBytes;
    if (state.isBusy || bytes == null) return;
    state = const KitsuBackupState(
        isBusy: true, needsPassword: true, isEncrypted: true);
    try {
      final zip = await const KitsuBackupCrypto().decrypt(bytes, password);
      await _inspect(zip, 'backup.zip', decrypted: true);
      _pendingEncryptedBytes = null;
    } catch (error) {
      state = KitsuBackupState(
          needsPassword: true, isEncrypted: true, error: _safeError(error));
    }
  }

  void cancelDecryption() {
    if (state.isBusy || !state.needsPassword) return;
    _pendingEncryptedBytes = null;
    state = const KitsuBackupState();
  }

  Future<void> restore() async {
    final kind = state.detectedKind;
    final encrypted = state.isEncrypted;
    final preview = state.preview;
    if (state.isBusy || preview == null || kind == null) return;
    if (kind == DetectedBackupKind.kitsu && _pendingBytes == null ||
        kind == DetectedBackupKind.boorusama && _pendingBoorusama == null) {
      return;
    }
    state = KitsuBackupState(
        isBusy: true,
        preview: preview,
        detectedKind: kind,
        isEncrypted: encrypted);
    try {
      final KitsuBackupImportResult result;
      if (kind == DetectedBackupKind.kitsu) {
        result = await ref
            .read(kitsuBackupImporterProvider)
            .importBytes(_pendingBytes!);
      } else {
        final database = ref.read(kitsuDatabaseProvider);
        final before =
            (await database.select(database.blacklists).get()).length;
        final report = await ref
            .read(boorusamaBackupImporterProvider)
            .importBundle(_pendingBoorusama!);
        final after = (await database.select(database.blacklists).get()).length;
        result = KitsuBackupImportResult(
          servers: report.serversCreated,
          profiles: report.profilesCreated + report.stubProfilesCreated,
          bookmarks: report.bookmarksImported,
          folders: 0,
          blacklists: after - before,
          blacklistRules: report.totalBlacklistRulesImported,
          credentials: report.credentialsStored,
        );
      }
      _pendingBytes = null;
      _pendingBoorusama = null;
      state = KitsuBackupState(
          preview: preview,
          detectedKind: kind,
          result: result,
          isEncrypted: encrypted);
    } catch (error) {
      state = KitsuBackupState(
          preview: preview,
          detectedKind: kind,
          isEncrypted: encrypted,
          error: _safeError(error));
    }
  }

  static const _mediaStoreChannel =
      MethodChannel('com.kitsubooru.kitsu/media_store');
  static const backupsRelativeFolder = 'Download/Kitsu/Backups';

  /// Saves a `.kitsu.zip` backup directly into `Downloads/Kitsu/Backups` via
  /// Android MediaStore (zero broad storage permissions required), falling back
  /// to the system file picker on unsupported platforms.
  Future<String?> saveToBackupsFolder(
      {bool includeCredentials = false,
      bool encryptBackup = false,
      String? password,
      BackupExportPrompts? prompts}) async {
    final output = await export(
        includeCredentials: includeCredentials,
        encryptBackup: encryptBackup,
        password: password,
        prompts: prompts);
    final baseName = output.fileName.split(RegExp(r'[/\\]')).last;
    try {
      if (Platform.isAndroid &&
          !Platform.environment.containsKey('FLUTTER_TEST')) {
        try {
          final uri = await _mediaStoreChannel.invokeMethod<String>(
            'saveFileToMediaStore',
            <String, dynamic>{
              'tempFilePath': output.fileName,
              'relativeFolder': backupsRelativeFolder,
              'fileName': baseName,
              'mimeType': encryptBackup
                  ? 'application/octet-stream'
                  : 'application/zip',
            },
          );
          if (uri != null && uri.isNotEmpty) {
            return uri;
          }
        } on MissingPluginException {
          // Fall through to system file picker.
        }
      }
      return await ref
          .read(appLockControllerProvider.notifier)
          .runWithoutAutoLock(() => FilePicker.saveFile(
                fileName: baseName,
                type: FileType.any,
                bytes: output.bytes,
              ));
    } finally {
      await deleteTemporaryArchive(output);
    }
  }

  Future<String?> saveToFile(
      {bool includeCredentials = false,
      bool encryptBackup = false,
      String? password,
      BackupExportPrompts? prompts}) async {
    final output = await export(
        includeCredentials: includeCredentials,
        encryptBackup: encryptBackup,
        password: password,
        prompts: prompts);
    try {
      return await ref
          .read(appLockControllerProvider.notifier)
          .runWithoutAutoLock(() => FilePicker.saveFile(
                fileName: output.fileName.split(RegExp(r'[/\\]')).last,
                type: FileType.any,
                bytes: output.bytes,
              ));
    } finally {
      await deleteTemporaryArchive(output);
    }
  }

  static KitsuBackupException _safeError(Object error) =>
      error is KitsuBackupException
          ? error
          : const KitsuBackupException(BackupErrorCode.invalidBackup);
}

Future<void> deleteTemporaryArchive(KitsuBackupArchive output) async {
  final temp = File(output.fileName);
  if (await temp.exists()) await temp.delete();
}

final kitsuBackupExporterProvider =
    Provider<KitsuBackupExporter>((ref) => KitsuBackupExporter(
          database: ref.watch(kitsuDatabaseProvider),
          credentialStore: ref.watch(secureCredentialStoreProvider),
        ));

final kitsuBackupImporterProvider =
    Provider<KitsuBackupImporter>((ref) => KitsuBackupImporter(
          database: ref.watch(kitsuDatabaseProvider),
          credentialStore: ref.watch(secureCredentialStoreProvider),
        ));

final kitsuBackupControllerProvider =
    NotifierProvider<KitsuBackupController, KitsuBackupState>(
  KitsuBackupController.new,
);
