import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../models/models.dart';
import 'post_id_extractor.dart';
import 'tolerant_json_decoder.dart';

/// Verified Boorusama 4.6.3 engine IDs mapped in Kitsu.
const Set<int> kKnownBoorusamaEngineIds = <int>{
  20, // Danbooru
  21, // Gelbooru
  23, // Gelbooru V2 / Rule34
  24, // Moebooru
  25, // e621
  26, // Zerochan
  27, // Sankaku
  29, // Shimmie2
};

/// An in-memory named document used for multi-file standalone JSON imports.
class NamedBackupBytes {
  const NamedBackupBytes({
    required this.fileName,
    required this.bytes,
  });

  final String fileName;
  final Uint8List bytes;
}

/// Pure Dart parser for Boorusama 4.6.3 `.zip` archives and standalone `.json`
/// export files.
///
/// Read-only: never mutates source files on disk.
/// Heavy parsing can be offloaded off the UI thread via [parseFileInIsolate],
/// [parseFilesInIsolate], or [parseBytesInIsolate].
class BoorusamaBackupParser {
  const BoorusamaBackupParser();

  /// Parses a single `.zip` or `.json` file on a background [Isolate].
  Future<BoorusamaBackupBundle> parseFileInIsolate(String filePath) {
    return Isolate.run(
        () => const BoorusamaBackupParser().parseFileSync(filePath));
  }

  /// Parses one or more selected files (a `.zip` archive or multiple standalone
  /// `.json` files) on a background [Isolate].
  Future<BoorusamaBackupBundle> parseFilesInIsolate(List<String> filePaths) {
    final pathsCopy = List<String>.unmodifiable(filePaths);
    return Isolate.run(
      () => const BoorusamaBackupParser().parseFilesSync(pathsCopy),
    );
  }

  /// Parses raw `.zip` or `.json` bytes on a background [Isolate].
  Future<BoorusamaBackupBundle> parseBytesInIsolate(
    Uint8List bytes, {
    String? fileName,
  }) {
    return Isolate.run(
      () => const BoorusamaBackupParser().parseBytes(
        bytes,
        fileName: fileName,
      ),
    );
  }

  /// Parses multiple standalone `.json` documents on a background [Isolate].
  Future<BoorusamaBackupBundle> parseStandaloneJsonDocumentsInIsolate(
    List<NamedBackupBytes> documents, {
    String? sourceName,
  }) {
    final docsCopy = List<NamedBackupBytes>.unmodifiable(documents);
    return Isolate.run(
      () => const BoorusamaBackupParser().parseStandaloneJsonDocuments(
        docsCopy,
        sourceName: sourceName,
      ),
    );
  }

  /// Synchronously reads and parses a single `.zip` or `.json` file from disk.
  BoorusamaBackupBundle parseFileSync(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw BackupParseException(
        BackupParseErrorCode.fileNotFound,
        sourceFile: p.basename(filePath),
      );
    }

    final Uint8List bytes;
    try {
      bytes = file.readAsBytesSync();
    } on FileSystemException catch (e) {
      throw BackupParseException(
        BackupParseErrorCode.fileReadError,
        sourceFile: p.basename(filePath),
        detail: e.osError?.message ?? e.message,
      );
    }

    return parseBytes(bytes, fileName: p.basename(filePath));
  }

  /// Synchronously reads and parses one or more files from disk.
  BoorusamaBackupBundle parseFilesSync(List<String> filePaths) {
    if (filePaths.isEmpty) {
      throw const BackupParseException(BackupParseErrorCode.emptyInput);
    }
    if (filePaths.length == 1) {
      return parseFileSync(filePaths.first);
    }

    final docs = <NamedBackupBytes>[];
    for (final filePath in filePaths) {
      final file = File(filePath);
      if (!file.existsSync()) {
        throw BackupParseException(
          BackupParseErrorCode.fileNotFound,
          sourceFile: p.basename(filePath),
        );
      }
      try {
        docs.add(
          NamedBackupBytes(
            fileName: p.basename(filePath),
            bytes: file.readAsBytesSync(),
          ),
        );
      } on FileSystemException catch (e) {
        throw BackupParseException(
          BackupParseErrorCode.fileReadError,
          sourceFile: p.basename(filePath),
          detail: e.osError?.message ?? e.message,
        );
      }
    }

    return parseStandaloneJsonDocuments(docs);
  }

  /// Parses raw bytes as either a `.zip` archive or a standalone `.json` file.
  BoorusamaBackupBundle parseBytes(
    Uint8List bytes, {
    String? fileName,
  }) {
    if (bytes.isEmpty) {
      throw BackupParseException(
        BackupParseErrorCode.emptyInput,
        sourceFile: fileName,
      );
    }

    if (_looksLikeZip(bytes, fileName: fileName)) {
      return parseZipBytes(bytes, sourceName: fileName);
    }

    return parseStandaloneJsonDocuments(
      <NamedBackupBytes>[
        NamedBackupBytes(
          fileName: fileName ?? 'backup.json',
          bytes: bytes,
        ),
      ],
      sourceName: fileName,
    );
  }

  /// Parses a Boorusama `.zip` archive from raw bytes.
  BoorusamaBackupBundle parseZipBytes(
    Uint8List zipBytes, {
    String? sourceName,
  }) {
    if (zipBytes.isEmpty) {
      throw BackupParseException(
        BackupParseErrorCode.emptyInput,
        sourceFile: sourceName,
      );
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes, throwOnError: true);
    } catch (e) {
      throw BackupParseException(
        BackupParseErrorCode.invalidZipArchive,
        sourceFile: sourceName,
        detail: e.runtimeType.toString(),
      );
    }

    if (archive.files.isEmpty) {
      throw BackupParseException(
        BackupParseErrorCode.invalidZipArchive,
        sourceFile: sourceName,
        detail: 'empty_archive',
      );
    }

    final acc = _ParseAccumulator(
      inputKind: ImportInputKind.zipArchive,
      sourceName: sourceName,
    );

    // Index all file entries by normalized path and basename.
    final entriesByPath = <String, ArchiveFile>{};
    final entriesByBaseName = <String, ArchiveFile>{};
    for (final entry in archive.files) {
      if (!entry.isFile) {
        continue;
      }
      final normalizedPath = _normalizeArchivePath(entry.name);
      entriesByPath[normalizedPath.toLowerCase()] = entry;
      entriesByBaseName[p.basename(normalizedPath).toLowerCase()] = entry;
    }

    final consumedEntries = <ArchiveFile>{};

    // 1. Parse manifest.json if present.
    final manifestEntry = entriesByBaseName['manifest.json'];
    if (manifestEntry != null) {
      consumedEntries.add(manifestEntry);
      final manifestBytes = manifestEntry.readBytes();
      manifestEntry.clear();
      if (manifestBytes != null && manifestBytes.isNotEmpty) {
        acc.detectedSections.add(BackupSectionKind.manifest);
        _parseManifestBytes(
          manifestBytes,
          sourceFile: p.basename(manifestEntry.name),
          acc: acc,
        );
      }
    }

    // 2. Process files explicitly referenced by manifest.sourceFiles.
    final manifest = acc.manifest;
    if (manifest != null) {
      for (final failedEntry in manifest.failed) {
        acc.warnings.add(
          ImportWarning(
            code: ImportWarningCode.manifestReportedExportFailure,
            sourceFile: 'manifest.json',
            section: _sectionFromManifestKey(failedEntry),
            detailKey: failedEntry,
          ),
        );
      }

      for (final mapEntry in manifest.sourceFiles.entries) {
        final sectionKey = mapEntry.key;
        final targetFile = mapEntry.value;
        final section = _sectionFromManifestKey(sectionKey);
        final normalizedTarget =
            _normalizeArchivePath(targetFile).toLowerCase();
        final entry = entriesByPath[normalizedTarget] ??
            entriesByBaseName[p.basename(normalizedTarget).toLowerCase()];

        if (entry == null) {
          acc.warnings.add(
            ImportWarning(
              code: ImportWarningCode.manifestEntryMissingInArchive,
              sourceFile: targetFile,
              section: section,
              detailKey: sectionKey,
            ),
          );
          continue;
        }

        consumedEntries.add(entry);
        _processArchiveEntry(
          entry,
          hintSection: section,
          acc: acc,
        );
      }
    }

    // 3. Process any remaining files in the archive not listed in manifest.
    for (final entry in archive.files) {
      if (!entry.isFile || consumedEntries.contains(entry)) {
        continue;
      }
      _processArchiveEntry(
        entry,
        hintSection: _detectSectionFromFileName(p.basename(entry.name)),
        acc: acc,
      );
    }

    return acc.build();
  }

  /// Parses one or more standalone Boorusama `.json` documents.
  BoorusamaBackupBundle parseStandaloneJsonDocuments(
    List<NamedBackupBytes> documents, {
    String? sourceName,
  }) {
    if (documents.isEmpty) {
      throw const BackupParseException(BackupParseErrorCode.emptyInput);
    }

    final acc = _ParseAccumulator(
      inputKind: ImportInputKind.standaloneJson,
      sourceName:
          sourceName ?? documents.map((d) => p.basename(d.fileName)).join(', '),
    );

    for (final doc in documents) {
      final baseName = p.basename(doc.fileName);
      final ext = p.extension(baseName).toLowerCase();
      if (ext == '.db' || ext == '.sqlite' || ext == '.sqlite3') {
        final deferredSection = _detectSectionFromFileName(baseName);
        final effectiveSection = deferredSection == BackupSectionKind.unknown
            ? BackupSectionKind.unknown
            : deferredSection;
        acc.deferredSections.add(effectiveSection);
        acc.warnings.add(
          ImportWarning(
            code: ImportWarningCode.deferredSectionSkipped,
            sourceFile: baseName,
            section: effectiveSection,
          ),
        );
        acc.skippedItems.add(
          ImportSkippedItem(
            section: effectiveSection,
            reason: ImportSkipReason.deferredForFutureStage,
            sourceFile: baseName,
          ),
        );
        continue;
      }

      final hintSection = _detectSectionFromFileName(baseName);
      _parseJsonDocumentBytes(
        doc.bytes,
        sourceFile: baseName,
        hintSection: hintSection,
        acc: acc,
        strictUnknownRejection: documents.length == 1,
      );
    }

    return acc.build();
  }

  void _processArchiveEntry(
    ArchiveFile entry, {
    required BackupSectionKind hintSection,
    required _ParseAccumulator acc,
  }) {
    final baseName = p.basename(entry.name);
    final ext = p.extension(baseName).toLowerCase();

    // Deferred SQLite files (e.g., search_histories.db, downloads.db) in Stage 1.
    if (ext == '.db' ||
        ext == '.sqlite' ||
        ext == '.sqlite3' ||
        hintSection == BackupSectionKind.searchHistories ||
        hintSection == BackupSectionKind.downloads) {
      entry.clear();
      final section = hintSection != BackupSectionKind.unknown
          ? hintSection
          : _detectSectionFromFileName(baseName);
      acc.deferredSections.add(section);
      acc.warnings.add(
        ImportWarning(
          code: ImportWarningCode.deferredSectionSkipped,
          sourceFile: baseName,
          section: section,
        ),
      );
      acc.skippedItems.add(
        ImportSkippedItem(
          section: section,
          reason: ImportSkipReason.deferredForFutureStage,
          sourceFile: baseName,
        ),
      );
      return;
    }

    if (ext != '.json') {
      entry.clear();
      acc.warnings.add(
        ImportWarning(
          code: ImportWarningCode.unsupportedSectionFile,
          sourceFile: baseName,
          section: hintSection,
        ),
      );
      acc.skippedItems.add(
        ImportSkippedItem(
          section: hintSection,
          reason: ImportSkipReason.unsupportedFileType,
          sourceFile: baseName,
        ),
      );
      return;
    }

    final bytes = entry.readBytes();
    entry.clear();
    if (bytes == null || bytes.isEmpty) {
      acc.skippedItems.add(
        ImportSkippedItem(
          section: hintSection,
          reason: ImportSkipReason.malformedRecord,
          sourceFile: baseName,
        ),
      );
      return;
    }

    _parseJsonDocumentBytes(
      bytes,
      sourceFile: baseName,
      hintSection: hintSection,
      acc: acc,
      strictUnknownRejection: false,
    );
  }

  void _parseManifestBytes(
    Uint8List bytes, {
    required String sourceFile,
    required _ParseAccumulator acc,
  }) {
    final TolerantJsonResult decoded;
    try {
      decoded = tolerantJsonDecodeBytes(bytes);
    } on FormatException catch (e) {
      throw BackupParseException(
        BackupParseErrorCode.invalidJson,
        sourceFile: sourceFile,
        detail: e.message,
      );
    }

    if (decoded.recoveredTrailingBytes) {
      acc.warnings.add(
        ImportWarning(
          code: ImportWarningCode.trailingBytesRecovered,
          sourceFile: sourceFile,
          section: BackupSectionKind.manifest,
          byteCount: decoded.trailingByteCount,
        ),
      );
    }

    final root = decoded.data;
    if (root is! Map<String, dynamic>) {
      throw BackupParseException(
        BackupParseErrorCode.invalidJson,
        sourceFile: sourceFile,
        detail: 'manifest_not_object',
      );
    }

    final sourceFiles = <String, String>{};
    final rawSourceFiles = root['sourceFiles'];
    if (rawSourceFiles is Map) {
      for (final entry in rawSourceFiles.entries) {
        final key = entry.key?.toString();
        final value = entry.value?.toString();
        if (key != null &&
            key.isNotEmpty &&
            value != null &&
            value.isNotEmpty) {
          sourceFiles[key] = value;
        }
      }
    }

    final exportDate = _parseDateTime(
      root['exportDate'] ?? root['date'] ?? root['createdAt'],
    );
    final appVersion = _asNonEmptyString(root['appVersion']);
    final manifest = ParsedBoorusamaManifest(
      version: _asInt(root['version']),
      appVersion: appVersion,
      exportDate: exportDate,
      sourceFiles: Map<String, String>.unmodifiable(sourceFiles),
      failed: _parseStringList(root['failed']),
      skipped: _parseStringList(root['skipped']),
    );

    acc.manifest = manifest;
    acc.exportVersion ??= appVersion;
    acc.exportDate ??= exportDate;
  }

  void _parseJsonDocumentBytes(
    Uint8List bytes, {
    required String sourceFile,
    required BackupSectionKind hintSection,
    required _ParseAccumulator acc,
    required bool strictUnknownRejection,
  }) {
    final TolerantJsonResult decoded;
    try {
      decoded = tolerantJsonDecodeBytes(bytes);
    } on FormatException catch (e) {
      throw BackupParseException(
        BackupParseErrorCode.invalidJson,
        sourceFile: sourceFile,
        detail: e.message,
      );
    }

    final root = decoded.data;
    if (root is Map<String, dynamic> &&
        (hintSection == BackupSectionKind.manifest ||
            (hintSection == BackupSectionKind.unknown &&
                root.containsKey('sourceFiles')))) {
      if (decoded.recoveredTrailingBytes) {
        acc.warnings.add(
          ImportWarning(
            code: ImportWarningCode.trailingBytesRecovered,
            sourceFile: sourceFile,
            section: BackupSectionKind.manifest,
            byteCount: decoded.trailingByteCount,
          ),
        );
      }
      acc.detectedSections.add(BackupSectionKind.manifest);
      _parseManifestMap(root, acc: acc);
      return;
    }

    // Extract standard Boorusama envelope `{ version, exportVersion, date, data }`.
    dynamic payload = root;
    if (root is Map<String, dynamic> && root.containsKey('data')) {
      acc.exportVersion ??= _asNonEmptyString(root['exportVersion']);
      acc.exportDate ??= _parseDateTime(root['date'] ?? root['exportDate']);
      payload = root['data'];
    }

    final section = hintSection != BackupSectionKind.unknown
        ? hintSection
        : _detectSectionFromStructure(payload);

    if (decoded.recoveredTrailingBytes) {
      acc.warnings.add(
        ImportWarning(
          code: ImportWarningCode.trailingBytesRecovered,
          sourceFile: sourceFile,
          section: section,
          byteCount: decoded.trailingByteCount,
        ),
      );
    }

    if (section == BackupSectionKind.unknown) {
      if (strictUnknownRejection) {
        throw BackupParseException(
          BackupParseErrorCode.unsupportedFileFormat,
          sourceFile: sourceFile,
          detail: 'unrecognized_boorusama_json',
        );
      }
      acc.warnings.add(
        ImportWarning(
          code: ImportWarningCode.unsupportedSectionFile,
          sourceFile: sourceFile,
          section: BackupSectionKind.unknown,
        ),
      );
      acc.skippedItems.add(
        ImportSkippedItem(
          section: BackupSectionKind.unknown,
          reason: ImportSkipReason.unsupportedFileType,
          sourceFile: sourceFile,
        ),
      );
      return;
    }

    acc.detectedSections.add(section);

    switch (section) {
      case BackupSectionKind.profiles:
        _parseProfilesPayload(payload, sourceFile: sourceFile, acc: acc);
      case BackupSectionKind.bookmarks:
        _parseBookmarksPayload(payload, sourceFile: sourceFile, acc: acc);
      case BackupSectionKind.blacklistedTags:
        _parseBlacklistedTagsPayload(payload, sourceFile: sourceFile, acc: acc);
      case BackupSectionKind.settings:
        _parseSettingsPayload(payload, sourceFile: sourceFile, acc: acc);
      case BackupSectionKind.favoriteTags:
        _parseFavoriteTagsPayload(payload, sourceFile: sourceFile, acc: acc);
      case BackupSectionKind.manifest:
        if (root is Map<String, dynamic>) {
          _parseManifestMap(root, acc: acc);
        }
      case BackupSectionKind.searchHistories:
      case BackupSectionKind.downloads:
        acc.deferredSections.add(section);
        acc.warnings.add(
          ImportWarning(
            code: ImportWarningCode.deferredSectionSkipped,
            sourceFile: sourceFile,
            section: section,
          ),
        );
      case BackupSectionKind.unknown:
        break;
    }
  }

  void _parseManifestMap(
    Map<String, dynamic> root, {
    required _ParseAccumulator acc,
  }) {
    final sourceFiles = <String, String>{};
    final rawSourceFiles = root['sourceFiles'];
    if (rawSourceFiles is Map) {
      for (final entry in rawSourceFiles.entries) {
        final key = entry.key?.toString();
        final value = entry.value?.toString();
        if (key != null &&
            key.isNotEmpty &&
            value != null &&
            value.isNotEmpty) {
          sourceFiles[key] = value;
        }
      }
    }
    final exportDate = _parseDateTime(
      root['exportDate'] ?? root['date'] ?? root['createdAt'],
    );
    final appVersion = _asNonEmptyString(root['appVersion']);
    acc.manifest = ParsedBoorusamaManifest(
      version: _asInt(root['version']),
      appVersion: appVersion,
      exportDate: exportDate,
      sourceFiles: Map<String, String>.unmodifiable(sourceFiles),
      failed: _parseStringList(root['failed']),
      skipped: _parseStringList(root['skipped']),
    );
    acc.exportVersion ??= appVersion;
    acc.exportDate ??= exportDate;
  }

  void _parseProfilesPayload(
    dynamic payload, {
    required String sourceFile,
    required _ParseAccumulator acc,
  }) {
    if (payload is! List) {
      acc.skippedItems.add(
        ImportSkippedItem(
          section: BackupSectionKind.profiles,
          reason: ImportSkipReason.malformedRecord,
          sourceFile: sourceFile,
        ),
      );
      return;
    }

    for (var i = 0; i < payload.length; i++) {
      final raw = payload[i];
      if (raw is! Map) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.profiles,
            reason: ImportSkipReason.malformedRecord,
            sourceFile: sourceFile,
            recordIndex: i,
          ),
        );
        continue;
      }

      final map = Map<String, dynamic>.from(raw);
      final originalId = _asInt(map['id']);
      final booruId = _asInt(map['booruId']);
      final rawUrl = _asNonEmptyString(map['url']);
      final normalizedUrl = normalizeServerBaseUrl(rawUrl);
      final host = extractNormalizedHost(normalizedUrl ?? rawUrl);

      if (originalId == null || booruId == null) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.profiles,
            reason: ImportSkipReason.malformedRecord,
            sourceFile: sourceFile,
            recordIndex: i,
            itemReference: originalId?.toString(),
          ),
        );
        continue;
      }

      if (normalizedUrl == null || host == null) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.profiles,
            reason: ImportSkipReason.invalidUrl,
            sourceFile: sourceFile,
            recordIndex: i,
            itemReference: originalId.toString(),
          ),
        );
        continue;
      }

      if (!kKnownBoorusamaEngineIds.contains(booruId)) {
        acc.warnings.add(
          ImportWarning(
            code: ImportWarningCode.unknownBooruEngine,
            sourceFile: sourceFile,
            section: BackupSectionKind.profiles,
            recordIndex: i,
            booruId: booruId,
            detailKey: host,
          ),
        );
      }

      final name = _asNonEmptyString(map['name']) ?? host;

      // Parse proxySettings: split non-secret metadata from secret credentials.
      String? proxyType;
      String? proxyHost;
      int? proxyPort;
      bool? proxyEnabled;
      String? proxyUsername;
      String? proxyPassword;
      final rawProxy = map['proxySettings'];
      if (rawProxy is Map) {
        final proxyMap = Map<String, dynamic>.from(rawProxy);
        proxyType = _asNonEmptyString(proxyMap['type']?.toString());
        proxyHost = _asNonEmptyString(proxyMap['host']);
        proxyPort = _asInt(proxyMap['port']);
        proxyEnabled = _asBool(proxyMap['enable'] ?? proxyMap['enabled']);
        proxyUsername = _asNonEmptyString(proxyMap['username']);
        proxyPassword = _asNonEmptyString(proxyMap['password']);
      }

      // Parse alwaysIncludeTags (JSON-encoded array string or List).
      final alwaysIncludeTags = _parseJsonOrDirectStringList(
        map['alwaysIncludeTags'],
      );

      // Parse profile-level blacklistedTags object or legacy list/string.
      var blacklistEnabled = true;
      var blacklistMode = 'merge';
      var profileBlacklistTags = <String>[];
      final rawBlacklist = map['blacklistedTags'];
      if (rawBlacklist is Map) {
        final blMap = Map<String, dynamic>.from(rawBlacklist);
        blacklistEnabled = _asBool(blMap['enable'] ?? blMap['enabled']) ?? true;
        final modeStr =
            _asNonEmptyString(blMap['combinationMode'])?.toLowerCase();
        if (modeStr == 'merge' || modeStr == 'replace') {
          blacklistMode = modeStr!;
        }
        profileBlacklistTags = _parseJsonOrDirectStringList(
          blMap['blacklistedTags'],
        );
      } else if (rawBlacklist != null) {
        profileBlacklistTags = _parseJsonOrDirectStringList(rawBlacklist);
      }

      final postGestures = map['postGestures'] is Map
          ? Map<String, dynamic>.from(map['postGestures'] as Map)
          : null;
      final listing = map['listing'] is Map
          ? Map<String, dynamic>.from(map['listing'] as Map)
          : null;
      final thumbnailActions = map['thumbnailActions'] is List
          ? _parseStringList(map['thumbnailActions'])
          : null;
      final granularRatingFilters = map['granularRatingFilters'] is List
          ? List<dynamic>.from(map['granularRatingFilters'] as List)
          : null;
      final defaultListedTags = map.containsKey('defaultListedTags')
          ? _parseJsonOrDirectStringList(map['defaultListedTags'])
          : null;
      final imageDetailsQuality = map.containsKey('imageDetailsQuality')
          ? map['imageDetailsQuality']
          : map['imageDetaisQuality'];

      acc.profiles.add(
        ParsedBoorusamaProfile(
          originalId: originalId,
          booruId: booruId,
          booruIdHint: _asInt(map['booruIdHint']),
          url: rawUrl!,
          normalizedBaseUrl: normalizedUrl,
          host: host,
          name: name,
          login: _asNonEmptyString(map['login']),
          apiKey: _asNonEmptyString(map['apiKey']),
          passHash: _asNonEmptyString(map['passHash']),
          password: _asNonEmptyString(map['password']),
          token: _asNonEmptyString(map['token']),
          proxyUsername: proxyUsername,
          proxyPassword: proxyPassword,
          proxyType: proxyType,
          proxyHost: proxyHost,
          proxyPort: proxyPort,
          proxyEnabled: proxyEnabled,
          deletedItemBehavior: _asInt(map['deletedItemBehavior']),
          ratingFilter: _asInt(map['ratingFilter']),
          granularRatingFilters: granularRatingFilters,
          bannedPostVisibility: _asInt(map['bannedPostVisibility']),
          customDownloadFileNameFormat:
              _asNonEmptyString(map['customDownloadFileNameFormat']),
          customBulkDownloadFileNameFormat:
              _asNonEmptyString(map['customBulkDownloadFileNameFormat']),
          postGestures: postGestures,
          thumbnailActions: thumbnailActions,
          listing: listing,
          defaultListedTags: defaultListedTags,
          imageDetailsQuality: imageDetailsQuality,
          pageMode: map['pageMode'],
          alwaysIncludeTags: alwaysIncludeTags,
          blacklistedTagsEnabled: blacklistEnabled,
          blacklistedTagsCombinationMode: blacklistMode,
          blacklistedTags: profileBlacklistTags,
        ),
      );
    }
  }

  void _parseBookmarksPayload(
    dynamic payload, {
    required String sourceFile,
    required _ParseAccumulator acc,
  }) {
    if (payload is! List) {
      acc.skippedItems.add(
        ImportSkippedItem(
          section: BackupSectionKind.bookmarks,
          reason: ImportSkipReason.malformedRecord,
          sourceFile: sourceFile,
        ),
      );
      return;
    }

    var extractedFromSourceUrlCount = 0;
    var md5FallbackCount = 0;

    for (var i = 0; i < payload.length; i++) {
      final raw = payload[i];
      if (raw is! Map) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.bookmarks,
            reason: ImportSkipReason.malformedRecord,
            sourceFile: sourceFile,
            recordIndex: i,
          ),
        );
        continue;
      }

      final map = Map<String, dynamic>.from(raw);
      final sourceBookmarkId = _asInt(map['id']);
      final booruId = _asInt(map['booruId']);
      final sourceUrl = _asNonEmptyString(map['sourceUrl']);
      final booruUrl = _asNonEmptyString(map['booruUrl']);
      final md5 = _asNonEmptyString(map['md5'])?.toLowerCase();

      final extractedId = extractBookmarkPostId(
        sitePostId: map['sitePostId'],
        postId: map['postId'],
        sourceUrl: sourceUrl,
        md5: md5,
      );

      if (extractedId == null) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.bookmarks,
            reason: ImportSkipReason.missingPostIdentity,
            sourceFile: sourceFile,
            recordIndex: i,
            itemReference: sourceBookmarkId?.toString(),
          ),
        );
        continue;
      }

      if (extractedId.source == PostIdSource.sourceUrlQuery ||
          extractedId.source == PostIdSource.sourceUrlPath) {
        extractedFromSourceUrlCount++;
      } else if (extractedId.source == PostIdSource.md5Fallback) {
        md5FallbackCount++;
      }

      final host =
          extractNormalizedHost(sourceUrl) ?? extractNormalizedHost(booruUrl);

      final tags = _parseBookmarkTags(map['tags']);
      // Some exports omit rating entirely; retain an explicit rating wherever
      // it exists, without inventing a default for legacy bookmarks.
      final metadata = <String, dynamic>{
        if (map['metadata'] is Map)
          ...Map<String, dynamic>.from(map['metadata'] as Map),
        if (map['rating'] is String) 'rating': map['rating'],
        if (map['postRating'] is String) 'postRating': map['postRating'],
        if (map['rawMetadata'] is Map)
          'rawMetadata': {
            for (final key in ['rating', 'postRating'])
              if ((map['rawMetadata'] as Map)[key] is String)
                key: (map['rawMetadata'] as Map)[key],
          },
      };

      acc.bookmarks.add(
        ParsedBoorusamaBookmark(
          sourceBookmarkId: sourceBookmarkId,
          booruId: booruId,
          booruUrl: booruUrl,
          host: host,
          postId: extractedId.postId,
          postIdSource: extractedId.source,
          md5: md5,
          sourceUrl: sourceUrl,
          realSourceUrl: _asNonEmptyString(map['realSourceUrl']),
          thumbnailUrl: _asNonEmptyString(map['thumbnailUrl']),
          sampleUrl: _asNonEmptyString(map['sampleUrl']),
          originalUrl: _asNonEmptyString(map['originalUrl']),
          width: _asDouble(map['width']),
          height: _asDouble(map['height']),
          tags: tags,
          mediaFormat: normalizeMediaFormat(map['format']?.toString()),
          metadata: metadata.isEmpty ? null : metadata,
          createdAt: _parseDateTime(map['createdAt']),
          updatedAt: _parseDateTime(map['updatedAt']),
        ),
      );
    }

    if (extractedFromSourceUrlCount > 0) {
      acc.warnings.add(
        ImportWarning(
          code: ImportWarningCode.postIdExtractedFromSourceUrl,
          sourceFile: sourceFile,
          section: BackupSectionKind.bookmarks,
          count: extractedFromSourceUrlCount,
        ),
      );
    }
    if (md5FallbackCount > 0) {
      acc.warnings.add(
        ImportWarning(
          code: ImportWarningCode.postIdFallbackToMd5,
          sourceFile: sourceFile,
          section: BackupSectionKind.bookmarks,
          count: md5FallbackCount,
        ),
      );
    }
  }

  void _parseBlacklistedTagsPayload(
    dynamic payload, {
    required String sourceFile,
    required _ParseAccumulator acc,
  }) {
    if (payload is! List) {
      acc.skippedItems.add(
        ImportSkippedItem(
          section: BackupSectionKind.blacklistedTags,
          reason: ImportSkipReason.malformedRecord,
          sourceFile: sourceFile,
        ),
      );
      return;
    }

    for (var i = 0; i < payload.length; i++) {
      final raw = payload[i];
      if (raw is! Map) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.blacklistedTags,
            reason: ImportSkipReason.malformedRecord,
            sourceFile: sourceFile,
            recordIndex: i,
          ),
        );
        continue;
      }

      final map = Map<String, dynamic>.from(raw);
      final expression = _asNonEmptyString(map['name']);
      if (expression == null) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.blacklistedTags,
            reason: ImportSkipReason.emptyExpression,
            sourceFile: sourceFile,
            recordIndex: i,
            itemReference: _asInt(map['id'])?.toString(),
          ),
        );
        continue;
      }

      acc.globalBlacklistRules.add(
        ParsedBoorusamaBlacklistRule(
          sourceId: _asInt(map['id']),
          expression: expression,
          isEnabled: _asBool(map['isActive']) ?? true,
          createdAt: _parseDateTime(map['createdDate'] ?? map['createdAt']),
          updatedAt: _parseDateTime(map['updatedDate'] ?? map['updatedAt']),
        ),
      );
    }
  }

  void _parseSettingsPayload(
    dynamic payload, {
    required String sourceFile,
    required _ParseAccumulator acc,
  }) {
    Map<String, dynamic>? settingsMap;
    if (payload is Map) {
      settingsMap = Map<String, dynamic>.from(payload);
    } else if (payload is List && payload.isNotEmpty && payload.first is Map) {
      settingsMap = Map<String, dynamic>.from(payload.first as Map);
    }

    if (settingsMap == null) {
      acc.skippedItems.add(
        ImportSkippedItem(
          section: BackupSectionKind.settings,
          reason: ImportSkipReason.malformedRecord,
          sourceFile: sourceFile,
        ),
      );
      return;
    }

    acc.settings = ParsedBoorusamaSettings(
      themeMode: _normalizeThemeMode(
        settingsMap.containsKey('themeMode')
            ? settingsMap['themeMode']
            : settingsMap['theme'],
      ),
      language: _normalizeLanguageCode(settingsMap['language']),
      currentBooruConfigId: _asInt(settingsMap['currentBooruConfigId']),
      booruConfigIdOrders:
          _parseProfileOrderIds(settingsMap['booruConfigIdOrders']),
      imageListType:
          _asNonEmptyString(settingsMap['imageListType']?.toString()),
      gridSize: _asNonEmptyString(settingsMap['gridSize']?.toString()),
      imageQuality: _asNonEmptyString(settingsMap['imageQuality']?.toString()),
      imageQualityInFullView:
          _asNonEmptyString(settingsMap['imageQualityInFullView']?.toString()),
      postsPerPage: _asInt(settingsMap['postsPerPage']),
      safeMode: _asBool(settingsMap['safeMode']),
      hideBlacklist: _asBool(settingsMap['hideBlacklist']),
      downloadQuality:
          _asNonEmptyString(settingsMap['downloadQuality']?.toString()),
      downloadNetworkPolicy:
          _asNonEmptyString(settingsMap['downloadNetworkPolicy']?.toString()),
      downloadFileExistedBehavior: _asNonEmptyString(
        settingsMap['downloadFileExistedBehavior']?.toString(),
      ),
      imageGridSpacing: _asDouble(settingsMap['imageGridSpacing']),
      imageBorderRadius: _asDouble(settingsMap['imageBorderRadius']),
      imageGridPadding: _asDouble(settingsMap['imageGridPadding']),
      imageGridAspectRatio: _asDouble(settingsMap['imageGridAspectRatio']),
      reduceAnimations: _asBool(settingsMap['reduceAnimations']),
      videoAudioDefaultState:
          _asNonEmptyString(settingsMap['videoAudioDefaultState']?.toString()),
      animatedPostsDefaultState: _asNonEmptyString(
        settingsMap['animatedPostsDefaultState']?.toString(),
      ),
      swipeMode: _asNonEmptyString(settingsMap['swipeMode']?.toString()),
    );
  }

  void _parseFavoriteTagsPayload(
    dynamic payload, {
    required String sourceFile,
    required _ParseAccumulator acc,
  }) {
    if (payload is! List) {
      acc.skippedItems.add(
        ImportSkippedItem(
          section: BackupSectionKind.favoriteTags,
          reason: ImportSkipReason.malformedRecord,
          sourceFile: sourceFile,
        ),
      );
      return;
    }

    for (var i = 0; i < payload.length; i++) {
      final raw = payload[i];
      if (raw is! Map) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.favoriteTags,
            reason: ImportSkipReason.malformedRecord,
            sourceFile: sourceFile,
            recordIndex: i,
          ),
        );
        continue;
      }

      final map = Map<String, dynamic>.from(raw);
      final name = _asNonEmptyString(map['name'] ?? map['query']);
      if (name == null) {
        acc.skippedItems.add(
          ImportSkippedItem(
            section: BackupSectionKind.favoriteTags,
            reason: ImportSkipReason.emptyExpression,
            sourceFile: sourceFile,
            recordIndex: i,
          ),
        );
        continue;
      }

      acc.favoriteTags.add(
        ParsedBoorusamaFavoriteTag(
          name: name,
          labels: _parseStringList(map['labels']),
          createdAt: _parseDateTime(map['createdAt']),
          updatedAt: _parseDateTime(map['updatedAt']),
        ),
      );
    }
  }

  static bool _looksLikeZip(Uint8List bytes, {String? fileName}) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
            (bytes[2] == 0x05 && bytes[3] == 0x06) ||
            (bytes[2] == 0x07 && bytes[3] == 0x08))) {
      return true;
    }
    if (fileName != null && fileName.toLowerCase().endsWith('.zip')) {
      return true;
    }
    return false;
  }

  static String _normalizeArchivePath(String rawPath) {
    return rawPath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
  }

  static BackupSectionKind _sectionFromManifestKey(String key) {
    switch (key.trim().toLowerCase()) {
      case 'profiles':
        return BackupSectionKind.profiles;
      case 'bookmarks':
        return BackupSectionKind.bookmarks;
      case 'blacklisted_tags':
      case 'blacklistedtags':
        return BackupSectionKind.blacklistedTags;
      case 'settings':
        return BackupSectionKind.settings;
      case 'favorite_tags':
      case 'favoritetags':
        return BackupSectionKind.favoriteTags;
      case 'search_histories':
      case 'searchhistories':
        return BackupSectionKind.searchHistories;
      case 'downloads':
        return BackupSectionKind.downloads;
      default:
        return BackupSectionKind.unknown;
    }
  }

  static BackupSectionKind _detectSectionFromFileName(String fileName) {
    final lower = p.basename(fileName).toLowerCase();
    if (lower == 'manifest.json') {
      return BackupSectionKind.manifest;
    }
    if (lower.contains('boorusama_profiles') || lower.startsWith('profiles')) {
      return BackupSectionKind.profiles;
    }
    if (lower.contains('boorusama_bookmarks') ||
        lower.startsWith('bookmarks')) {
      return BackupSectionKind.bookmarks;
    }
    if (lower.contains('boorusama_blacklisted_tags') ||
        lower.contains('blacklisted_tags')) {
      return BackupSectionKind.blacklistedTags;
    }
    if (lower.contains('boorusama_settings') || lower.startsWith('settings')) {
      return BackupSectionKind.settings;
    }
    if (lower.contains('boorusama_favorite_tags') ||
        lower.contains('favorite_tags')) {
      return BackupSectionKind.favoriteTags;
    }
    if (lower.contains('search_histor')) {
      return BackupSectionKind.searchHistories;
    }
    if (lower.contains('download')) {
      return BackupSectionKind.downloads;
    }
    return BackupSectionKind.unknown;
  }

  static BackupSectionKind _detectSectionFromStructure(dynamic payload) {
    Map<String, dynamic>? sample;
    if (payload is Map) {
      sample = Map<String, dynamic>.from(payload);
    } else if (payload is List && payload.isNotEmpty && payload.first is Map) {
      sample = Map<String, dynamic>.from(payload.first as Map);
    }

    if (sample == null) {
      return BackupSectionKind.unknown;
    }

    if (sample.containsKey('currentBooruConfigId') ||
        sample.containsKey('booruConfigIdOrders') ||
        sample.containsKey('imageListType') ||
        sample.containsKey('themeMode')) {
      return BackupSectionKind.settings;
    }
    if (sample.containsKey('thumbnailUrl') ||
        sample.containsKey('sampleUrl') ||
        sample.containsKey('originalUrl') ||
        sample.containsKey('sourceUrl')) {
      return BackupSectionKind.bookmarks;
    }
    if (sample.containsKey('booruId') &&
        sample.containsKey('url') &&
        sample.containsKey('name')) {
      return BackupSectionKind.profiles;
    }
    if (sample.containsKey('name') &&
        (sample.containsKey('isActive') || sample.containsKey('createdDate'))) {
      return BackupSectionKind.blacklistedTags;
    }
    if ((sample.containsKey('name') || sample.containsKey('query')) &&
        sample.containsKey('labels')) {
      return BackupSectionKind.favoriteTags;
    }
    return BackupSectionKind.unknown;
  }

  static String? _asNonEmptyString(dynamic value) {
    if (value == null) return null;
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    return null;
  }

  static int? _asInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static double? _asDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static bool? _asBool(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return null;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is int) {
      if (value <= 0) return null;
      // Handle seconds vs milliseconds heuristically.
      final ms = value < 100000000000 ? value * 1000 : value;
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return null;
      return DateTime.tryParse(trimmed);
    }
    return null;
  }

  static List<String> _parseStringList(dynamic value) {
    if (value is! List) return const <String>[];
    final result = <String>[];
    for (final item in value) {
      final text = item?.toString().trim();
      if (text != null && text.isNotEmpty) {
        result.add(text);
      }
    }
    return List<String>.unmodifiable(result);
  }

  static List<String> _parseJsonOrDirectStringList(dynamic value) {
    if (value == null) return const <String>[];
    if (value is List) {
      return _parseStringList(value);
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return const <String>[];
      if (trimmed.startsWith('[')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) {
            return _parseStringList(decoded);
          }
        } on FormatException {
          // Fall back to line-split if malformed string list.
        }
      }
      return List<String>.unmodifiable(
        trimmed
            .split(RegExp(r'\r?\n'))
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty),
      );
    }
    return const <String>[];
  }

  static List<String> _parseBookmarkTags(dynamic value) {
    if (value == null) return const <String>[];
    if (value is List) {
      return _parseStringList(value);
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return const <String>[];
      return List<String>.unmodifiable(
        trimmed.split(RegExp(r'\s+')).where((t) => t.isNotEmpty),
      );
    }
    return const <String>[];
  }

  static List<int> _parseProfileOrderIds(dynamic value) {
    if (value == null) return const <int>[];
    final result = <int>[];
    if (value is List) {
      for (final item in value) {
        final parsed = _asInt(item);
        if (parsed != null) result.add(parsed);
      }
    } else if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        if (trimmed.startsWith('[')) {
          try {
            final decoded = jsonDecode(trimmed);
            if (decoded is List) {
              return _parseProfileOrderIds(decoded);
            }
          } on FormatException {
            // Fall through to delimiter parsing.
          }
        }
        for (final token in trimmed.split(RegExp(r'[\s,]+'))) {
          final parsed = int.tryParse(token.trim());
          if (parsed != null) result.add(parsed);
        }
      }
    }
    return List<int>.unmodifiable(result);
  }

  static String? _normalizeThemeMode(dynamic raw) {
    if (raw == null) return null;
    if (raw is String) {
      final lower = raw.trim().toLowerCase();
      switch (lower) {
        case 'system':
          return 'system';
        case 'light':
          return 'light';
        case 'dark':
          return 'dark';
        case 'amoleddark':
        case 'amoled_dark':
        case 'amoled':
        case 'black':
          return 'amoled';
      }
    } else if (raw is int) {
      // Boorusama enum index order: 0=amoledDark/system depending on version;
      // map conservatively only when recognizable string is absent.
      switch (raw) {
        case 0:
          return 'system';
        case 1:
          return 'light';
        case 2:
          return 'dark';
        case 3:
          return 'amoled';
      }
    }
    return null;
  }

  static String? _normalizeLanguageCode(dynamic raw) {
    final text = _asNonEmptyString(raw?.toString());
    if (text == null) return null;
    final lower = text.toLowerCase();
    if (lower == 'ru' || lower.startsWith('ru-') || lower.startsWith('ru_')) {
      return 'ru';
    }
    if (lower == 'en' || lower.startsWith('en-') || lower.startsWith('en_')) {
      return 'en';
    }
    return null;
  }
}

class _ParseAccumulator {
  _ParseAccumulator({
    required this.inputKind,
    this.sourceName,
  });

  final ImportInputKind inputKind;
  final String? sourceName;
  String? exportVersion;
  DateTime? exportDate;
  ParsedBoorusamaManifest? manifest;
  final List<ParsedBoorusamaProfile> profiles = <ParsedBoorusamaProfile>[];
  final List<ParsedBoorusamaBookmark> bookmarks = <ParsedBoorusamaBookmark>[];
  final List<ParsedBoorusamaBlacklistRule> globalBlacklistRules =
      <ParsedBoorusamaBlacklistRule>[];
  final List<ParsedBoorusamaFavoriteTag> favoriteTags =
      <ParsedBoorusamaFavoriteTag>[];
  ParsedBoorusamaSettings? settings;
  final Set<BackupSectionKind> detectedSections = <BackupSectionKind>{};
  final Set<BackupSectionKind> deferredSections = <BackupSectionKind>{};
  final List<ImportWarning> warnings = <ImportWarning>[];
  final List<ImportSkippedItem> skippedItems = <ImportSkippedItem>[];

  BoorusamaBackupBundle build() {
    return BoorusamaBackupBundle(
      inputKind: inputKind,
      sourceName: sourceName,
      exportVersion: exportVersion,
      exportDate: exportDate,
      manifest: manifest,
      profiles: List<ParsedBoorusamaProfile>.unmodifiable(profiles),
      bookmarks: List<ParsedBoorusamaBookmark>.unmodifiable(bookmarks),
      globalBlacklistRules:
          List<ParsedBoorusamaBlacklistRule>.unmodifiable(globalBlacklistRules),
      favoriteTags: List<ParsedBoorusamaFavoriteTag>.unmodifiable(favoriteTags),
      settings: settings,
      detectedSections: Set<BackupSectionKind>.unmodifiable(detectedSections),
      deferredSections: Set<BackupSectionKind>.unmodifiable(deferredSections),
      warnings: List<ImportWarning>.unmodifiable(warnings),
      skippedItems: List<ImportSkippedItem>.unmodifiable(skippedItems),
    );
  }
}
