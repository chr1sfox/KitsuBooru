import 'import_diagnostics.dart';

/// Parsed representation of Boorusama `manifest.json`.
class ParsedBoorusamaManifest {
  const ParsedBoorusamaManifest({
    this.version,
    this.appVersion,
    this.exportDate,
    this.sourceFiles = const <String, String>{},
    this.failed = const <String>[],
    this.skipped = const <String>[],
  });

  final int? version;
  final String? appVersion;
  final DateTime? exportDate;
  final Map<String, String> sourceFiles;
  final List<String> failed;
  final List<String> skipped;
}

/// Parsed representation of a Boorusama profile (`boorusama_profiles*.json`).
///
/// SECURITY: Sensitive fields (`login`, `apiKey`, `passHash`, `password`,
/// `token`, `proxyUsername`, `proxyPassword`) exist ONLY in memory during the
/// import pipeline and are written exclusively to `SecureCredentialStore`.
/// [toString] redacts all credential fields.
class ParsedBoorusamaProfile {
  const ParsedBoorusamaProfile({
    required this.originalId,
    required this.booruId,
    required this.url,
    required this.normalizedBaseUrl,
    required this.host,
    required this.name,
    this.booruIdHint,
    this.login,
    this.apiKey,
    this.passHash,
    this.password,
    this.token,
    this.proxyUsername,
    this.proxyPassword,
    this.proxyType,
    this.proxyHost,
    this.proxyPort,
    this.proxyEnabled,
    this.deletedItemBehavior,
    this.ratingFilter,
    this.granularRatingFilters,
    this.bannedPostVisibility,
    this.customDownloadFileNameFormat,
    this.customBulkDownloadFileNameFormat,
    this.postGestures,
    this.thumbnailActions,
    this.listing,
    this.defaultListedTags,
    this.imageDetailsQuality,
    this.pageMode,
    this.alwaysIncludeTags = const <String>[],
    this.blacklistedTagsEnabled = true,
    this.blacklistedTagsCombinationMode = 'merge',
    this.blacklistedTags = const <String>[],
  });

  final int originalId;
  final int booruId;
  final int? booruIdHint;
  final String url;
  final String normalizedBaseUrl;
  final String host;
  final String name;

  // Sensitive credential fields (NEVER stored in SQLite, NEVER logged).
  final String? login;
  final String? apiKey;
  final String? passHash;
  final String? password;
  final String? token;
  final String? proxyUsername;
  final String? proxyPassword;

  // Non-secret proxy metadata.
  final String? proxyType;
  final String? proxyHost;
  final int? proxyPort;
  final bool? proxyEnabled;

  // Non-secret profile configuration.
  final int? deletedItemBehavior;
  final int? ratingFilter;
  final List<dynamic>? granularRatingFilters;
  final int? bannedPostVisibility;
  final String? customDownloadFileNameFormat;
  final String? customBulkDownloadFileNameFormat;
  final Map<String, dynamic>? postGestures;
  final List<String>? thumbnailActions;
  final Map<String, dynamic>? listing;
  final List<String>? defaultListedTags;
  final dynamic imageDetailsQuality;
  final dynamic pageMode;
  final List<String> alwaysIncludeTags;

  // Profile-scoped blacklist rules.
  final bool blacklistedTagsEnabled;
  final String blacklistedTagsCombinationMode;
  final List<String> blacklistedTags;

  bool get hasAnyCredentials =>
      _isNonEmpty(login) ||
      _isNonEmpty(apiKey) ||
      _isNonEmpty(passHash) ||
      _isNonEmpty(password) ||
      _isNonEmpty(token) ||
      _isNonEmpty(proxyUsername) ||
      _isNonEmpty(proxyPassword);

  bool get hasAuthCredentials =>
      _isNonEmpty(apiKey) ||
      _isNonEmpty(passHash) ||
      _isNonEmpty(password) ||
      _isNonEmpty(token) ||
      _isNonEmpty(login);

  /// Builds a strictly non-secret settings map safe for SQLite persistence.
  Map<String, dynamic> toNonSecretCustomSettings() {
    final map = <String, dynamic>{};
    if (booruIdHint != null) map['booruIdHint'] = booruIdHint;
    if (deletedItemBehavior != null) {
      map['deletedItemBehavior'] = deletedItemBehavior;
    }
    if (ratingFilter != null) map['ratingFilter'] = ratingFilter;
    if (granularRatingFilters != null && granularRatingFilters!.isNotEmpty) {
      map['granularRatingFilters'] = granularRatingFilters;
    }
    if (bannedPostVisibility != null) {
      map['bannedPostVisibility'] = bannedPostVisibility;
    }
    if (_isNonEmpty(customDownloadFileNameFormat)) {
      map['customDownloadFileNameFormat'] = customDownloadFileNameFormat;
    }
    if (_isNonEmpty(customBulkDownloadFileNameFormat)) {
      map['customBulkDownloadFileNameFormat'] =
          customBulkDownloadFileNameFormat;
    }
    if (postGestures != null && postGestures!.isNotEmpty) {
      map['postGestures'] = postGestures;
    }
    if (thumbnailActions != null && thumbnailActions!.isNotEmpty) {
      map['thumbnailActions'] = thumbnailActions;
    }
    if (listing != null && listing!.isNotEmpty) {
      map['listing'] = listing;
    }
    if (defaultListedTags != null && defaultListedTags!.isNotEmpty) {
      map['defaultListedTags'] = defaultListedTags;
    }
    if (imageDetailsQuality != null) {
      map['imageDetailsQuality'] = imageDetailsQuality;
    }
    if (pageMode != null) map['pageMode'] = pageMode;
    if (proxyType != null ||
        _isNonEmpty(proxyHost) ||
        proxyPort != null ||
        proxyEnabled != null) {
      map['proxy'] = <String, dynamic>{
        if (proxyType != null) 'type': proxyType,
        if (_isNonEmpty(proxyHost)) 'host': proxyHost,
        if (proxyPort != null) 'port': proxyPort,
        if (proxyEnabled != null) 'enable': proxyEnabled,
      };
    }
    return map;
  }

  static bool _isNonEmpty(String? value) =>
      value != null && value.trim().isNotEmpty;

  @override
  String toString() =>
      'ParsedBoorusamaProfile(originalId: $originalId, booruId: $booruId, '
      'host: $host, name: $name, hasAuth: $hasAuthCredentials, '
      'credentials: [REDACTED])';
}

/// Parsed representation of a Boorusama bookmark (`boorusama_bookmarks*.json`).
class ParsedBoorusamaBookmark {
  const ParsedBoorusamaBookmark({
    required this.postId,
    required this.postIdSource,
    this.sourceBookmarkId,
    this.booruId,
    this.booruUrl,
    this.host,
    this.md5,
    this.sourceUrl,
    this.realSourceUrl,
    this.thumbnailUrl,
    this.sampleUrl,
    this.originalUrl,
    this.width,
    this.height,
    this.tags = const <String>[],
    this.mediaFormat,
    this.metadata,
    this.createdAt,
    this.updatedAt,
  });

  final int? sourceBookmarkId;
  final int? booruId;
  final String? booruUrl;
  final String? host;

  /// Stable post identity (`sitePostId` -> `postId` -> `sourceUrl` -> `md5:<md5>`).
  final String postId;
  final PostIdSource postIdSource;
  final String? md5;
  final String? sourceUrl;
  final String? realSourceUrl;
  final String? thumbnailUrl;
  final String? sampleUrl;
  final String? originalUrl;
  final double? width;
  final double? height;
  final List<String> tags;
  final String? mediaFormat;
  final Map<String, dynamic>? metadata;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}

/// Parsed representation of a global blacklist rule
/// (`boorusama_blacklisted_tags*.json`).
class ParsedBoorusamaBlacklistRule {
  const ParsedBoorusamaBlacklistRule({
    required this.expression,
    this.sourceId,
    this.isEnabled = true,
    this.createdAt,
    this.updatedAt,
  });

  final int? sourceId;
  final String expression;
  final bool isEnabled;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}

/// Parsed representation of a favorite tag (`boorusama_favorite_tags*.json`).
///
/// Its raw tag/query name is merged into AppSettings.searchSettingsJson under
/// favoriteTags. Labels and timestamps are parsed but are not persisted.
class ParsedBoorusamaFavoriteTag {
  const ParsedBoorusamaFavoriteTag({
    required this.name,
    this.labels = const <String>[],
    this.createdAt,
    this.updatedAt,
  });

  final String name;
  final List<String> labels;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}

/// Parsed representation of Boorusama global settings
/// (`boorusama_settings*.json`).
class ParsedBoorusamaSettings {
  const ParsedBoorusamaSettings({
    this.themeMode,
    this.language,
    this.currentBooruConfigId,
    this.booruConfigIdOrders = const <int>[],
    this.imageListType,
    this.gridSize,
    this.imageQuality,
    this.imageQualityInFullView,
    this.postsPerPage,
    this.safeMode,
    this.hideBlacklist,
    this.downloadQuality,
    this.downloadNetworkPolicy,
    this.downloadFileExistedBehavior,
    this.imageGridSpacing,
    this.imageBorderRadius,
    this.imageGridPadding,
    this.imageGridAspectRatio,
    this.reduceAnimations,
    this.videoAudioDefaultState,
    this.animatedPostsDefaultState,
    this.swipeMode,
  });

  /// Normalized Kitsu theme mode (`system`, `light`, `dark`, `amoled`).
  final String? themeMode;

  /// Normalized locale code (e.g., `en`, `ru`).
  final String? language;
  final int? currentBooruConfigId;
  final List<int> booruConfigIdOrders;
  final String? imageListType;
  final String? gridSize;
  final String? imageQuality;
  final String? imageQualityInFullView;
  final int? postsPerPage;
  final bool? safeMode;
  final bool? hideBlacklist;
  final String? downloadQuality;
  final String? downloadNetworkPolicy;
  final String? downloadFileExistedBehavior;
  final double? imageGridSpacing;
  final double? imageBorderRadius;
  final double? imageGridPadding;
  final double? imageGridAspectRatio;
  final bool? reduceAnimations;
  final String? videoAudioDefaultState;
  final String? animatedPostsDefaultState;
  final String? swipeMode;

  Map<String, dynamic> toFeedSettingsMap() => <String, dynamic>{
        if (imageListType != null) 'imageListType': imageListType,
        if (gridSize != null) 'gridSize': gridSize,
        if (imageQuality != null) 'imageQuality': imageQuality,
        if (postsPerPage != null) 'postsPerPage': postsPerPage,
        if (safeMode != null) 'safeMode': safeMode,
        if (hideBlacklist != null) 'hideBlacklist': hideBlacklist,
        if (imageGridSpacing != null) 'imageGridSpacing': imageGridSpacing,
        if (imageBorderRadius != null) 'imageBorderRadius': imageBorderRadius,
        if (imageGridPadding != null) 'imageGridPadding': imageGridPadding,
        if (imageGridAspectRatio != null)
          'imageGridAspectRatio': imageGridAspectRatio,
        if (reduceAnimations != null) 'reduceAnimations': reduceAnimations,
        if (animatedPostsDefaultState != null)
          'animatedPostsDefaultState': animatedPostsDefaultState,
      };

  Map<String, dynamic> toViewerSettingsMap() => <String, dynamic>{
        if (imageQualityInFullView != null)
          'imageQualityInFullView': imageQualityInFullView,
        if (videoAudioDefaultState != null)
          'videoAudioDefaultState': videoAudioDefaultState,
        if (swipeMode != null) 'swipeMode': swipeMode,
      };

  Map<String, dynamic> toDownloadSettingsMap() => <String, dynamic>{
        if (downloadQuality != null) 'downloadQuality': downloadQuality,
        if (downloadNetworkPolicy != null)
          'downloadNetworkPolicy': downloadNetworkPolicy,
        if (downloadFileExistedBehavior != null)
          'downloadFileExistedBehavior': downloadFileExistedBehavior,
      };
}

/// Complete parsed result from either a Boorusama `.zip` archive or one or
/// more standalone `.json` files.
class BoorusamaBackupBundle {
  const BoorusamaBackupBundle({
    required this.inputKind,
    this.sourceName,
    this.exportVersion,
    this.exportDate,
    this.manifest,
    this.profiles = const <ParsedBoorusamaProfile>[],
    this.bookmarks = const <ParsedBoorusamaBookmark>[],
    this.globalBlacklistRules = const <ParsedBoorusamaBlacklistRule>[],
    this.favoriteTags = const <ParsedBoorusamaFavoriteTag>[],
    this.settings,
    this.detectedSections = const <BackupSectionKind>{},
    this.deferredSections = const <BackupSectionKind>{},
    this.warnings = const <ImportWarning>[],
    this.skippedItems = const <ImportSkippedItem>[],
  });

  final ImportInputKind inputKind;
  final String? sourceName;
  final String? exportVersion;
  final DateTime? exportDate;
  final ParsedBoorusamaManifest? manifest;
  final List<ParsedBoorusamaProfile> profiles;
  final List<ParsedBoorusamaBookmark> bookmarks;
  final List<ParsedBoorusamaBlacklistRule> globalBlacklistRules;
  final List<ParsedBoorusamaFavoriteTag> favoriteTags;
  final ParsedBoorusamaSettings? settings;
  final Set<BackupSectionKind> detectedSections;
  final Set<BackupSectionKind> deferredSections;
  final List<ImportWarning> warnings;
  final List<ImportSkippedItem> skippedItems;

  int get profileBlacklistRuleCount => profiles.fold<int>(
        0,
        (sum, profile) => sum + profile.blacklistedTags.length,
      );

  bool get isEmpty =>
      profiles.isEmpty &&
      bookmarks.isEmpty &&
      globalBlacklistRules.isEmpty &&
      favoriteTags.isEmpty &&
      settings == null;
}
