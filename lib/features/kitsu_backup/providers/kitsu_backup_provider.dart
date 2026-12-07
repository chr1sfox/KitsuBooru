import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../backup_import/backup_import.dart';
import '../models/kitsu_backup_models.dart';
import '../service/kitsu_backup_exporter.dart';
import '../service/kitsu_backup_importer.dart';

enum DetectedBackupKind { kitsu, boorusama }

class KitsuBackupState {
  const KitsuBackupState(
      {this.isBusy = false,
      this.preview,
      this.result,
      this.error,
      this.detectedKind});
  final DetectedBackupKind? detectedKind;
  final bool isBusy;
  final KitsuBackupPreview? preview;
  final KitsuBackupImportResult? result;
  final String? error;
}

class KitsuBackupController extends Notifier<KitsuBackupState> {
  @override
  KitsuBackupState build() => const KitsuBackupState();

  Future<KitsuBackupArchive> export({bool includeCredentials = false}) async {
    state = const KitsuBackupState(isBusy: true);
    try {
      final output = await ref.read(kitsuBackupExporterProvider).exportBackup(
            includeCredentials: includeCredentials,
          );
      state = const KitsuBackupState();
      return output;
    } catch (error) {
      state = KitsuBackupState(error: _safeError(error));
      rethrow;
    }
  }

  Uint8List? _pendingBytes;
  BoorusamaBackupBundle? _pendingBoorusama;

  Future<void> pickBackup() async {
    if (state.isBusy) return;
    _pendingBytes = null;
    _pendingBoorusama = null;
    state = const KitsuBackupState(isBusy: true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['zip', 'json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        state = const KitsuBackupState();
        return;
      }
      final file = result.files.first;
      final bytes = file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) throw const FormatException();
      await _inspect(bytes, file.name);
    } catch (_) {
      state = const KitsuBackupState(error: _invalidBackup);
    }
  }

  Future<void> inspectPickedBytes(Uint8List bytes,
      {String sourceName = 'backup.zip'}) async {
    if (state.isBusy) return;
    _pendingBytes = null;
    _pendingBoorusama = null;
    state = const KitsuBackupState(isBusy: true);
    await _inspect(bytes, sourceName);
  }

  Future<void> _inspect(Uint8List bytes, String sourceName) async {
    try {
      if (await Isolate.run(() => _hasNativeManifest(bytes))) {
        final preview =
            await ref.read(kitsuBackupImporterProvider).previewBytes(bytes);
        _pendingBytes = bytes;
        state = KitsuBackupState(
            detectedKind: DetectedBackupKind.kitsu, preview: preview);
      } else {
        // ZIP detection must depend on content, not the default source name.
        final isZip = bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4b;
        final name = isZip
            ? 'backup.zip'
            : (sourceName.toLowerCase().endsWith('.json')
                ? sourceName
                : 'backup.json');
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
    } catch (_) {
      _pendingBytes = null;
      _pendingBoorusama = null;
      state = const KitsuBackupState(error: _invalidBackup);
    }
  }

  static bool _hasNativeManifest(Uint8List bytes) {
    if (bytes.length < 2 || bytes[0] != 0x50 || bytes[1] != 0x4b) return false;
    try {
      final archive = ZipDecoder().decodeBytes(bytes, throwOnError: true);
      for (final entry in archive.files.where((f) => f.isFile)) {
        final name = entry.name.replaceAll('\\', '/').split('/').last;
        if (name != 'manifest.json') continue;
        final manifest = jsonDecode(utf8.decode(entry.content as List<int>));
        if (manifest is Map && manifest['format'] == 'kitsu_backup') {
          return true;
        }
      }
    } catch (_) {
      // The selected format's parser will reject malformed archives.
    }
    return false;
  }

  Future<void> restore() async {
    final kind = state.detectedKind;
    final preview = state.preview;
    if (state.isBusy || preview == null || kind == null) return;
    if (kind == DetectedBackupKind.kitsu && _pendingBytes == null ||
        kind == DetectedBackupKind.boorusama && _pendingBoorusama == null) {
      return;
    }
    state =
        KitsuBackupState(isBusy: true, preview: preview, detectedKind: kind);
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
          preview: preview, detectedKind: kind, result: result);
    } catch (_) {
      state = KitsuBackupState(
          preview: preview,
          detectedKind: kind,
          error:
              'Backup operation failed. Please check the file and available storage.');
    }
  }

  static const _invalidBackup = 'Could not read this backup file.';

  static const _mediaStoreChannel =
      MethodChannel('com.kitsubooru.kitsu/media_store');
  static const backupsRelativeFolder = 'Download/Kitsu/Backups';

  /// Saves a `.kitsu.zip` backup directly into `Downloads/Kitsu/Backups` via
  /// Android MediaStore (zero broad storage permissions required), falling back
  /// to the system file picker on unsupported platforms.
  Future<String?> saveToBackupsFolder({bool includeCredentials = false}) async {
    final output = await export(includeCredentials: includeCredentials);
    final baseName = output.fileName.split(RegExp(r'[/\\]')).last;
    if (Platform.isAndroid && !Platform.environment.containsKey('FLUTTER_TEST')) {
      try {
        final uri = await _mediaStoreChannel.invokeMethod<String>(
          'saveFileToMediaStore',
          <String, dynamic>{
            'tempFilePath': output.fileName,
            'relativeFolder': backupsRelativeFolder,
            'fileName': baseName,
            'mimeType': 'application/zip',
          },
        );
        if (uri != null && uri.isNotEmpty) {
          return uri;
        }
      } on MissingPluginException {
        // Fall through to system file picker.
      } finally {
        try {
          final temp = File(output.fileName);
          if (await temp.exists()) await temp.delete();
        } catch (_) {
          // Best-effort temp cleanup.
        }
      }
    }
    return FilePicker.saveFile(
      dialogTitle: 'Save Kitsu backup',
      fileName: baseName,
      type: FileType.custom,
      allowedExtensions: const ['zip'],
      bytes: output.bytes,
    );
  }

  Future<String?> saveToFile({bool includeCredentials = false}) async {
    final output = await export(includeCredentials: includeCredentials);
    try {
      return await FilePicker.saveFile(
        dialogTitle: 'Save Kitsu backup',
        fileName: output.fileName.split(RegExp(r'[/\\]')).last,
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        bytes: output.bytes,
      );
    } finally {
      try {
        final temp = File(output.fileName);
        if (await temp.exists()) await temp.delete();
      } catch (_) {
        // Best-effort temp cleanup.
      }
    }
  }

  static String _safeError(Object error) => error is FormatException
      ? error.message
      : 'Backup operation failed. Please check the file and available storage.';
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
