// Structured warning, skip-reason, and progress models for Boorusama backup
// parsing and importing.
//
// All diagnostic payloads are strictly non-secret and use enum codes so the UI
// layer can localize messages cleanly without hardcoded user-facing strings.

enum ImportInputKind {
  zipArchive,
  standaloneJson,
}

enum BackupSectionKind {
  manifest,
  profiles,
  bookmarks,
  blacklistedTags,
  settings,
  favoriteTags,
  searchHistories,
  downloads,
  unknown,
}

enum ImportWarningCode {
  trailingBytesRecovered,
  unknownBooruEngine,
  deferredSectionSkipped,
  manifestEntryMissingInArchive,
  manifestReportedExportFailure,
  postIdExtractedFromSourceUrl,
  postIdFallbackToMd5,
  profileStubAutoCreated,
  unsupportedSectionFile,
  invalidRecordFieldFallback,
}

enum ImportSkipReason {
  missingPostIdentity,
  malformedRecord,
  duplicateRecord,
  emptyExpression,
  invalidUrl,
  unsupportedFileType,
  deferredForFutureStage,
}

enum PostIdSource {
  sitePostId,
  postIdField,
  sourceUrlQuery,
  sourceUrlPath,
  md5Fallback,
}

enum ImportStage {
  idle,
  parsing,
  previewReady,
  importing,
  completed,
  failed,
}

class ImportWarning {
  const ImportWarning({
    required this.code,
    this.sourceFile,
    this.section,
    this.recordIndex,
    this.byteCount,
    this.booruId,
    this.detailKey,
    this.count = 1,
  });

  final ImportWarningCode code;
  final String? sourceFile;
  final BackupSectionKind? section;
  final int? recordIndex;
  final int? byteCount;
  final int? booruId;

  /// Non-secret machine identifier (e.g., normalized host or section name).
  final String? detailKey;

  /// Optional aggregated count (e.g., number of bookmarks whose postId came
  /// from sourceUrl fallback) to avoid emitting 10,000 individual warnings.
  final int count;

  @override
  String toString() =>
      'ImportWarning(code: $code, sourceFile: $sourceFile, section: $section, '
      'recordIndex: $recordIndex, byteCount: $byteCount, booruId: $booruId, '
      'detailKey: $detailKey, count: $count)';
}

class ImportSkippedItem {
  const ImportSkippedItem({
    required this.section,
    required this.reason,
    this.sourceFile,
    this.recordIndex,
    this.itemReference,
  });

  final BackupSectionKind section;
  final ImportSkipReason reason;
  final String? sourceFile;
  final int? recordIndex;

  /// Non-secret reference such as an original numeric ID or normalized host.
  final String? itemReference;

  @override
  String toString() =>
      'ImportSkippedItem(section: $section, reason: $reason, '
      'sourceFile: $sourceFile, recordIndex: $recordIndex, '
      'itemReference: $itemReference)';
}

class ImportProgress {
  const ImportProgress({
    required this.stage,
    this.processedItems = 0,
    this.totalItems = 0,
    this.currentSection,
  });

  final ImportStage stage;
  final int processedItems;
  final int totalItems;
  final BackupSectionKind? currentSection;

  double? get fraction =>
      totalItems > 0 ? (processedItems / totalItems).clamp(0.0, 1.0) : null;
}
