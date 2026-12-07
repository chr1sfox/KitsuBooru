import 'boorusama_backup_bundle.dart';
import 'import_diagnostics.dart';

/// Read-only summary shown to the user before modifying SQLite or SecureStorage.
class ImportPreview {
  const ImportPreview({
    required this.bundle,
    required this.inputKind,
    required this.profileCount,
    required this.profilesWithCredentialsCount,
    required this.bookmarkCount,
    required this.globalBlacklistRuleCount,
    required this.profileBlacklistRuleCount,
    required this.favoriteTagCount,
    required this.hasSettings,
    required this.detectedSections,
    required this.deferredSections,
    required this.warnings,
    required this.skippedItems,
    this.sourceName,
    this.exportVersion,
    this.exportDate,
  });

  factory ImportPreview.fromBundle(BoorusamaBackupBundle bundle) {
    return ImportPreview(
      bundle: bundle,
      inputKind: bundle.inputKind,
      sourceName: bundle.sourceName,
      exportVersion: bundle.exportVersion,
      exportDate: bundle.exportDate,
      profileCount: bundle.profiles.length,
      profilesWithCredentialsCount:
          bundle.profiles.where((p) => p.hasAnyCredentials).length,
      bookmarkCount: bundle.bookmarks.length,
      globalBlacklistRuleCount: bundle.globalBlacklistRules.length,
      profileBlacklistRuleCount: bundle.profileBlacklistRuleCount,
      favoriteTagCount: bundle.favoriteTags.length,
      hasSettings: bundle.settings != null,
      detectedSections: Set<BackupSectionKind>.unmodifiable(
        bundle.detectedSections,
      ),
      deferredSections: Set<BackupSectionKind>.unmodifiable(
        bundle.deferredSections,
      ),
      warnings: List<ImportWarning>.unmodifiable(bundle.warnings),
      skippedItems: List<ImportSkippedItem>.unmodifiable(bundle.skippedItems),
    );
  }

  final BoorusamaBackupBundle bundle;
  final ImportInputKind inputKind;
  final String? sourceName;
  final String? exportVersion;
  final DateTime? exportDate;
  final int profileCount;
  final int profilesWithCredentialsCount;
  final int bookmarkCount;
  final int globalBlacklistRuleCount;
  final int profileBlacklistRuleCount;
  final int favoriteTagCount;
  final bool hasSettings;
  final Set<BackupSectionKind> detectedSections;
  final Set<BackupSectionKind> deferredSections;
  final List<ImportWarning> warnings;
  final List<ImportSkippedItem> skippedItems;

  int get totalBlacklistRuleCount =>
      globalBlacklistRuleCount + profileBlacklistRuleCount;

  bool get hasImportableData =>
      profileCount > 0 ||
      bookmarkCount > 0 ||
      globalBlacklistRuleCount > 0 ||
      favoriteTagCount > 0 ||
      hasSettings;
}

/// Final non-secret report produced after an import transaction completes.
class ImportReport {
  const ImportReport({
    required this.serversCreated,
    required this.serversReused,
    required this.profilesCreated,
    required this.profilesUpdated,
    required this.stubProfilesCreated,
    required this.credentialsStored,
    required this.bookmarksImported,
    required this.bookmarksSkippedDuplicate,
    required this.globalBlacklistRulesImported,
    required this.globalBlacklistRulesSkippedDuplicate,
    required this.profileBlacklistRulesImported,
    required this.profileBlacklistRulesSkippedDuplicate,
    required this.settingsImported,
    this.favoriteTagsImported = 0,
    this.favoriteTagsDeferred = 0,
    required this.profileIdMapping,
    required this.warnings,
    required this.skippedItems,
    required this.duration,
    this.activeProfileId,
  });

  final int serversCreated;
  final int serversReused;
  final int profilesCreated;
  final int profilesUpdated;
  final int stubProfilesCreated;
  final int credentialsStored;
  final int bookmarksImported;
  final int bookmarksSkippedDuplicate;
  final int globalBlacklistRulesImported;
  final int globalBlacklistRulesSkippedDuplicate;
  final int profileBlacklistRulesImported;
  final int profileBlacklistRulesSkippedDuplicate;
  final bool settingsImported;
  final int favoriteTagsImported;
  final int favoriteTagsDeferred;

  /// Mapping from original Boorusama profile ID to Kitsu local profile ID.
  final Map<int, int> profileIdMapping;
  final int? activeProfileId;
  final List<ImportWarning> warnings;
  final List<ImportSkippedItem> skippedItems;
  final Duration duration;

  int get totalBlacklistRulesImported =>
      globalBlacklistRulesImported + profileBlacklistRulesImported;

  int get totalDuplicatesSkipped =>
      bookmarksSkippedDuplicate +
      globalBlacklistRulesSkippedDuplicate +
      profileBlacklistRulesSkippedDuplicate;

  int get totalSkippedItems => skippedItems.length + totalDuplicatesSkipped;

  @override
  String toString() =>
      'ImportReport(serversCreated: $serversCreated, serversReused: $serversReused, '
      'profilesCreated: $profilesCreated, profilesUpdated: $profilesUpdated, '
      'stubProfilesCreated: $stubProfilesCreated, credentialsStored: $credentialsStored, '
      'bookmarksImported: $bookmarksImported, bookmarksSkippedDuplicate: $bookmarksSkippedDuplicate, '
      'blacklistRulesImported: $totalBlacklistRulesImported, '
      'settingsImported: $settingsImported, warnings: ${warnings.length}, '
      'skippedItems: ${skippedItems.length}, durationMs: ${duration.inMilliseconds})';
}
