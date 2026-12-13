import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Kitsu';

  @override
  String get homeSubtitle => 'Local-only Android Booru client';

  @override
  String get homeStageBannerTitle => 'Welcome to Kitsu';

  @override
  String get homeStageBannerBody => 'Add a profile manually, or restore a Kitsu or Boorusama backup.';

  @override
  String get openBackupImport => 'Import Boorusama Backup';

  @override
  String get backupImportTitle => 'Boorusama Backup Import';

  @override
  String get backupImportIntroTitle => 'Import your Boorusama backup locally';

  @override
  String get backupImportIntroBody => 'Select a Boorusama .zip archive or standalone .json backup files (profiles, bookmarks, blacklists, settings). Original files are read-only and never modified.';

  @override
  String get backupImportSecurityNote => 'Credentials (API keys, pass hashes, passwords, proxy credentials) are stored exclusively in Android Keystore-backed secure storage — never in plaintext SQLite.';

  @override
  String get backupImportSelectFilesButton => 'Select Backup Files (.zip / .json)';

  @override
  String get backupImportChooseAnotherButton => 'Choose Different Files';

  @override
  String get backupImportConfirmButton => 'Start Import';

  @override
  String get backupImportResetButton => 'Import Another Backup';

  @override
  String get backupImportDoneButton => 'Done';

  @override
  String get backupImportParsingTitle => 'Reading backup files…';

  @override
  String get backupImportParsingBody => 'Parsing archive and validating records without modifying local storage.';

  @override
  String get backupImportImportingTitle => 'Importing into Kitsu…';

  @override
  String backupImportProgressCount(int processed, int total) {
    return '$processed of $total items processed';
  }

  @override
  String backupImportProgressSection(String section) {
    return 'Current section: $section';
  }

  @override
  String get backupImportPreviewTitle => 'Import Preview';

  @override
  String get backupImportPreviewEmpty => 'No importable records were found in the selected backup.';

  @override
  String get backupImportSourceLabel => 'Source';

  @override
  String get backupImportVersionLabel => 'Boorusama version';

  @override
  String get backupImportProfilesLabel => 'Profiles';

  @override
  String get backupImportCredentialsCountLabel => 'Profiles with credentials (secure storage)';

  @override
  String get backupImportBookmarksLabel => 'Bookmarks';

  @override
  String get backupImportGlobalBlacklistLabel => 'Global blacklist rules';

  @override
  String get backupImportProfileBlacklistLabel => 'Profile blacklist rules';

  @override
  String get backupImportSettingsLabel => 'Global settings';

  @override
  String get backupImportFavoriteTagsDeferredLabel => 'Favorite tags (deferred for future stage)';

  @override
  String get backupImportDeferredSectionsLabel => 'Deferred sections skipped in Stage 1';

  @override
  String get backupImportYes => 'Yes';

  @override
  String get backupImportNo => 'No';

  @override
  String get backupImportReportTitle => 'Import Complete';

  @override
  String get backupImportReportSubtitle => 'All changes were committed safely to local storage.';

  @override
  String get backupImportServersCreatedLabel => 'Servers created / reused';

  @override
  String backupImportServersCreatedValue(int created, int reused) {
    return '$created created, $reused reused';
  }

  @override
  String get backupImportProfilesResultLabel => 'Profiles imported';

  @override
  String backupImportProfilesResultValue(int created, int updated, int stubs) {
    return '$created created, $updated updated, $stubs auto-created';
  }

  @override
  String get backupImportCredentialsStoredLabel => 'Credential sets secured';

  @override
  String get backupImportBookmarksResultLabel => 'Bookmarks imported';

  @override
  String backupImportBookmarksResultValue(int imported, int duplicates) {
    return '$imported imported, $duplicates duplicates skipped';
  }

  @override
  String get backupImportBlacklistsResultLabel => 'Blacklist rules imported';

  @override
  String backupImportBlacklistsResultValue(int imported, int duplicates) {
    return '$imported imported, $duplicates duplicates skipped';
  }

  @override
  String get backupImportDurationLabel => 'Duration';

  @override
  String backupImportDurationMs(int ms) {
    return '$ms ms';
  }

  @override
  String backupImportWarningsTitle(int count) {
    return 'Warnings ($count)';
  }

  @override
  String backupImportSkippedTitle(int count) {
    return 'Skipped Records ($count)';
  }

  @override
  String backupImportSkippedItemSummary(String reason, int count) {
    return '$reason ($count)';
  }

  @override
  String backupImportErrorSourceFile(String fileName) {
    return 'File: $fileName';
  }

  @override
  String get backupErrorFileNotFound => 'The selected backup file could not be found.';

  @override
  String get backupErrorFileRead => 'Unable to read the selected backup file.';

  @override
  String get backupErrorEmptyInput => 'No readable files were provided.';

  @override
  String get backupErrorInvalidZip => 'The selected .zip archive is invalid or corrupted.';

  @override
  String get backupErrorInvalidJson => 'The selected .json file could not be parsed.';

  @override
  String get backupErrorUnsupportedFormat => 'Unsupported backup file format. Select a Boorusama .zip or .json file.';

  @override
  String get backupErrorStorageFailure => 'Import failed while saving to local storage. All changes were rolled back cleanly.';

  @override
  String get backupErrorUnexpected => 'An unexpected error occurred during backup import.';

  @override
  String get backupSectionManifest => 'Manifest';

  @override
  String get backupSectionProfiles => 'Profiles';

  @override
  String get backupSectionBookmarks => 'Bookmarks';

  @override
  String get backupSectionBlacklistedTags => 'Blacklisted tags';

  @override
  String get backupSectionSettings => 'Settings';

  @override
  String get backupSectionFavoriteTags => 'Favorite tags';

  @override
  String get backupSectionSearchHistories => 'Search history';

  @override
  String get backupSectionDownloads => 'Downloads';

  @override
  String get backupSectionUnknown => 'Unknown section';

  @override
  String backupWarningTrailingBytes(int bytes) {
    return 'Recovered trailing corrupted bytes in JSON ($bytes bytes ignored).';
  }

  @override
  String get backupWarningUnknownBooruEngine => 'Encountered an unrecognized Booru engine type; imported as unknown.';

  @override
  String backupWarningDeferredSection(String section) {
    return 'Section \"$section\" is deferred to a later stage and was skipped.';
  }

  @override
  String get backupWarningManifestMissingEntry => 'A file referenced by manifest.json was missing from the archive.';

  @override
  String get backupWarningManifestExportFailure => 'Boorusama reported an export failure in manifest.json.';

  @override
  String backupWarningPostIdFromSourceUrl(int count) {
    return 'Extracted post IDs from source URLs for $count bookmark(s).';
  }

  @override
  String backupWarningPostIdFallbackMd5(int count) {
    return 'Used MD5 fallback identity for $count bookmark(s) missing a post ID.';
  }

  @override
  String backupWarningProfileStubAutoCreated(int count) {
    return 'Auto-created $count placeholder profile(s) for unmatched bookmarks.';
  }

  @override
  String get backupWarningUnsupportedSectionFile => 'Skipped an unsupported file inside the backup.';

  @override
  String get backupWarningInvalidRecordFieldFallback => 'Used fallback values for one or more invalid record fields.';

  @override
  String get backupSkipMissingPostIdentity => 'Missing post identity';

  @override
  String get backupSkipMalformedRecord => 'Malformed record';

  @override
  String get backupSkipDuplicateRecord => 'Duplicate record';

  @override
  String get backupSkipEmptyExpression => 'Empty blacklist expression';

  @override
  String get backupSkipInvalidUrl => 'Invalid server URL';

  @override
  String get backupSkipUnsupportedFileType => 'Unsupported file type';

  @override
  String get backupSkipDeferredForFutureStage => 'Deferred for a future stage';

  @override
  String get errorGenericTitle => 'Something went wrong';

  @override
  String get errorUnknown => 'An unexpected error occurred.';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionBack => 'Back';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get feedTitle => 'Feed';

  @override
  String get profilesTitle => 'Switch profile';

  @override
  String get noActiveProfile => 'Import a profile to use this scope.';

  @override
  String get feedEmpty => 'No posts to show. Try another query or review your blacklist.';

  @override
  String get searchHint => 'Search tags...';

  @override
  String get searchAction => 'Search';

  @override
  String get layoutMasonry => 'Masonry';

  @override
  String get layoutGrid => 'Grid';

  @override
  String get columnsLabel => 'Columns';

  @override
  String get appearanceLabel => 'Appearance';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeAmoled => 'AMOLED';

  @override
  String get themeSystem => 'System';

  @override
  String get sortLabel => 'Sort';

  @override
  String get sortNewest => 'Newest';

  @override
  String get sortOldest => 'Oldest';

  @override
  String get sortScore => 'Score';

  @override
  String get sortFavorites => 'Favorites';

  @override
  String get sortRandom => 'Random';

  @override
  String get feedRatingSection => 'Rating';

  @override
  String get feedVisibilitySection => 'Visibility';

  @override
  String get ratingAll => 'All ratings';

  @override
  String get ratingGeneral => 'General';

  @override
  String get ratingSensitive => 'Sensitive';

  @override
  String get ratingQuestionable => 'Questionable';

  @override
  String get ratingExplicit => 'Explicit';

  @override
  String get ratingUnknown => 'Unknown';

  @override
  String get categoryGeneral => 'General';

  @override
  String get categoryArtist => 'Artist';

  @override
  String get categoryCharacter => 'Character';

  @override
  String get categoryCopyright => 'Copyright';

  @override
  String get categoryMeta => 'Meta';

  @override
  String get categorySpecies => 'Species';

  @override
  String get categoryLore => 'Lore';

  @override
  String get categoryStudio => 'Studio';

  @override
  String get categoryUnknown => 'Uncategorized';

  @override
  String get blacklistTitle => 'Blacklists';

  @override
  String get scopeGlobal => 'Global';

  @override
  String get scopeServer => 'Current server';

  @override
  String get scopeProfile => 'Current profile';

  @override
  String get scopeEnabled => 'Scope enabled';

  @override
  String get blacklistBypass => 'Bypass blacklist for this session';

  @override
  String get blacklistReveal => 'Reveal hidden posts temporarily';

  @override
  String get blacklistSearch => 'Filter rules';

  @override
  String get blacklistEmpty => 'No matching rules';

  @override
  String get ruleAdd => 'Add rule';

  @override
  String get ruleEdit => 'Edit rule';

  @override
  String get ruleDelete => 'Delete rule';

  @override
  String get ruleExpression => 'Rule expression';

  @override
  String get ruleEnabled => 'Rule enabled';

  @override
  String get actionSave => 'Save';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionCopy => 'Copy';

  @override
  String get actionClose => 'Close';

  @override
  String get ruleInvalid => 'Invalid or duplicate rule. Check the expression and try again.';

  @override
  String get ruleDeleteBody => 'Delete this rule from the selected scope?';

  @override
  String get rulesTransfer => 'Import / export rules';

  @override
  String get rulesImport => 'Import rules';

  @override
  String get rulesExport => 'Export rules';

  @override
  String get rulesText => 'Plain text';

  @override
  String get rulesJson => 'JSON';

  @override
  String get rulesData => 'Rules data';

  @override
  String get rulesTransferHelp => 'Text: one rule per line. JSON preserves enabled flags. Import adds rules to the selected scope.';

  @override
  String get rulesTransferInvalid => 'Some rules are invalid. Nothing was imported.';

  @override
  String get selectAll => 'Select all';

  @override
  String get selectionClear => 'Clear selection';

  @override
  String get bulkBookmark => 'Bookmark selected';

  @override
  String get bookmarkToggle => 'Toggle bookmark';

  @override
  String get postInfo => 'Post info & tags';

  @override
  String get tagExclude => 'Exclude tag';

  @override
  String get tagCopy => 'Copy tag';

  @override
  String get tagsCopyAll => 'Copy all tags';

  @override
  String get tagBlacklist => 'Add tag to blacklist';

  @override
  String get mediaVideo => 'Video';

  @override
  String get mediaGif => 'GIF';

  @override
  String get mediaAnimated => 'Animated';

  @override
  String get previewUnavailable => 'Preview unavailable';

  @override
  String get errorNetwork => 'Unable to load posts. Check your connection and retry.';

  @override
  String get errorAuth => 'Authentication required. Check this profile’s credentials.';

  @override
  String get errorRateLimit => 'Server rate limit reached. Wait before retrying.';

  @override
  String get errorStorage => 'Unable to update local data. Please retry.';

  @override
  String get errorBlacklistLoad => 'Unable to load blacklist rules. Retry before viewing posts.';

  @override
  String get autocompleteError => 'Tag suggestions are unavailable. You can still search.';

  @override
  String get feedContinue => 'Load more';

  @override
  String get engineDanbooru => 'Danbooru';

  @override
  String get engineGelbooru => 'Gelbooru';

  @override
  String get engineGelbooruV2 => 'Gelbooru V2';

  @override
  String get engineMoebooru => 'Moebooru';

  @override
  String get engineE621 => 'e621';

  @override
  String get engineZerochan => 'Zerochan';

  @override
  String get engineSankaku => 'Sankaku';

  @override
  String get engineShimmie2 => 'Shimmie2';

  @override
  String get engineUnknown => 'Unknown engine';

  @override
  String blacklistHiddenSummary(int count) {
    return 'Hidden: $count';
  }

  @override
  String selectionCount(int count) {
    return '$count selected';
  }

  @override
  String ruleMatchCount(int count) {
    return '$count loaded posts match';
  }

  @override
  String tagPostCount(int count) {
    return '$count posts';
  }

  @override
  String columnsCount(int count) {
    return '$count columns';
  }

  @override
  String tagLimitWarning(int count, int max) {
    return '$count tags exceed this profile’s limit of $max. The query is kept intact.';
  }

  @override
  String postMetadata(String id, String width, String height, String rating) {
    return 'Post $id · $width × $height · $rating';
  }

  @override
  String rulesImported(int count, int duplicates) {
    return 'Imported $count rules; skipped $duplicates duplicates.';
  }

  @override
  String get viewerSample => 'Sample';

  @override
  String get viewerLoadOriginal => 'Load original';

  @override
  String get viewerDownloadOriginal => 'Download original';

  @override
  String get viewerOpenSource => 'Open source page';

  @override
  String get viewerShare => 'Share';

  @override
  String get viewerCopyLink => 'Copy link';

  @override
  String get viewerFullscreen => 'Toggle fullscreen';

  @override
  String get viewerPlay => 'Play';

  @override
  String get viewerPause => 'Pause';

  @override
  String get viewerMute => 'Mute';

  @override
  String get viewerUnmute => 'Unmute';

  @override
  String get viewerSeek => 'Video position';

  @override
  String get viewerParentPost => 'Parent post';

  @override
  String get viewerChildPosts => 'Child posts';

  @override
  String get viewerMediaError => 'Unable to load media.';

  @override
  String get viewerActionError => 'Unable to complete this action.';

  @override
  String get viewerFileSize => 'File size';

  @override
  String get bookmarksTitle => 'Bookmarks';

  @override
  String get bookmarksAll => 'All';

  @override
  String get bookmarksAddFolder => 'Create folder';

  @override
  String get bookmarksRenameFolder => 'Rename folder';

  @override
  String get bookmarksDeleteFolder => 'Delete folder';

  @override
  String get bookmarksCancel => 'Cancel';

  @override
  String get bookmarksSave => 'Save';

  @override
  String get bookmarksSearch => 'Search tags';

  @override
  String get bookmarksFilters => 'Filters';

  @override
  String get bookmarksProfile => 'Profile';

  @override
  String get bookmarksServer => 'Server';

  @override
  String get bookmarksSort => 'Sort';

  @override
  String get bookmarksApplyBlacklist => 'Apply blacklists';

  @override
  String get bookmarksNewest => 'Newest added';

  @override
  String get bookmarksOldest => 'Oldest added';

  @override
  String get bookmarksPostIdDescending => 'Post ID descending';

  @override
  String get bookmarksPostIdAscending => 'Post ID ascending';

  @override
  String get bookmarksMove => 'Move to folder';

  @override
  String get bookmarksDownload => 'Download selected';

  @override
  String get bookmarksDelete => 'Delete';

  @override
  String get bookmarksClear => 'Clear selection';

  @override
  String get bookmarksSelectAll => 'Select all';

  @override
  String get bookmarksRetry => 'Retry';

  @override
  String get bookmarksAuthRequired => 'Authentication required';

  @override
  String get bookmarksRateLimited => 'Rate limit reached. Retry later.';

  @override
  String get bookmarksUnavailable => 'Post unavailable';

  @override
  String get bookmarksNetworkError => 'Unable to load media';

  @override
  String get bookmarksEmpty => 'No bookmarks';

  @override
  String get bookmarksLoadMore => 'Load more';

  @override
  String get bookmarksConfirmDelete => 'Delete the selected items? Deleting a folder keeps its bookmarks.';

  @override
  String get downloadsTitle => 'Downloads';

  @override
  String get downloadsActive => 'Active';

  @override
  String get downloadsQueued => 'Queued';

  @override
  String get downloadsCompleted => 'Completed';

  @override
  String get downloadsFailed => 'Failed';

  @override
  String get downloadsCancel => 'Cancel';

  @override
  String get downloadsRetry => 'Retry';

  @override
  String get downloadsClearCompleted => 'Clear completed';

  @override
  String get downloadsSettings => 'Download settings';

  @override
  String get downloadsSubfolder => 'Destination subfolder';

  @override
  String get downloadsPerProfile => 'Separate folder per profile';

  @override
  String get downloadsFilenameTemplate => 'Filename template';

  @override
  String get downloadsSkipExisting => 'Skip existing files';

  @override
  String get downloadsWifiOnly => 'Wi-Fi only';

  @override
  String get downloadsSidecar => 'Metadata sidecar';

  @override
  String get downloadsSave => 'Save';

  @override
  String get downloadsCancelSettings => 'Close';

  @override
  String get downloadsEmpty => 'No downloads';

  @override
  String get downloadsProfile => 'Profile';

  @override
  String get downloadsPaused => 'Paused';

  @override
  String get downloadsSkippedExists => 'Already exists';

  @override
  String get downloadsCancelled => 'Cancelled';

  @override
  String get downloadsNone => 'None';

  @override
  String get downloadsJson => 'JSON';

  @override
  String get downloadsTxt => 'Text';

  @override
  String get downloadsWifiRequired => 'Wi-Fi required. Connect and retry.';

  @override
  String get downloadsInsufficientSpace => 'Not enough storage space';

  @override
  String get downloadsNetworkError => 'Download failed. Check your connection.';

  @override
  String get downloadsStorageError => 'Unable to save file';

  @override
  String get downloadsMissingUrl => 'Original media URL unavailable';

  @override
  String get bulkDownload => 'Download selected';

  @override
  String get addSiteProfile => 'Add Site / Profile';

  @override
  String get manageSitesProfiles => 'Add / Manage Profiles';

  @override
  String get filterDisplay => 'Filter & Display';

  @override
  String get hideBookmarked => 'Hide bookmarked';

  @override
  String get hideViewed => 'Hide viewed';

  @override
  String get profilesAdd => 'Add profile';

  @override
  String get profilesEdit => 'Edit profile';

  @override
  String get profilesName => 'Profile name';

  @override
  String get profilesSite => 'Site';

  @override
  String get profilesCustomSite => 'Custom site';

  @override
  String get profilesUrl => 'HTTPS site URL';

  @override
  String get profilesEngine => 'Booru engine';

  @override
  String get profilesAuth => 'Authentication';

  @override
  String get profilesLogin => 'Login';

  @override
  String get profilesSecret => 'Credential';

  @override
  String get profilesShow => 'Show credential';

  @override
  String get profilesHide => 'Hide credential';

  @override
  String get profilesTags => 'Always include tags';

  @override
  String get profilesDuplicate => 'Duplicate profile';

  @override
  String get profilesTest => 'Test connection';

  @override
  String get profilesSuccess => 'Connection successful';

  @override
  String get profilesFailure => 'Connection failed. Check site and credentials.';

  @override
  String get profilesError => 'Unable to save profile. Check the name, HTTPS URL and credentials.';

  @override
  String get authAnonymous => 'Anonymous';

  @override
  String get authApiKey => 'API key';

  @override
  String get authPassHash => 'Password hash';

  @override
  String get authBasic => 'Login and password';

  @override
  String get authOauth => 'OAuth token';

  @override
  String get authCookie => 'Session cookie';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsSystem => 'System';

  @override
  String get settingsLight => 'Light';

  @override
  String get settingsDark => 'Dark';

  @override
  String get settingsAmoled => 'AMOLED';

  @override
  String get settingsPalette => 'Color palette';

  @override
  String get settingsFoxOrange => 'Fox orange';

  @override
  String get settingsSunsetCoral => 'Sunset coral';

  @override
  String get settingsAmberGold => 'Amber gold';

  @override
  String get settingsCrimsonFox => 'Crimson fox';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsRussian => 'Russian';

  @override
  String get settingsEnglish => 'English';

  @override
  String get settingsReduceAnimations => 'Reduce animations';

  @override
  String get settingsFeed => 'Feed';

  @override
  String get settingsLayout => 'Layout';

  @override
  String get settingsMasonry => 'Masonry';

  @override
  String get settingsGrid => 'Grid';

  @override
  String get settingsColumns => 'Columns';

  @override
  String get settingsHideBookmarked => 'Hide bookmarked';

  @override
  String get settingsHideViewed => 'Hide viewed';

  @override
  String get settingsShowMediaBadges => 'Show media badges';

  @override
  String get settingsViewer => 'Viewer';

  @override
  String get settingsDefaultQuality => 'Default quality';

  @override
  String get settingsSample => 'Sample';

  @override
  String get settingsOriginal => 'Original';

  @override
  String get settingsSwipeDirection => 'Swipe direction';

  @override
  String get settingsHorizontal => 'Horizontal';

  @override
  String get settingsVertical => 'Vertical';

  @override
  String get settingsAutoplayVideo => 'Autoplay video';

  @override
  String get settingsMuteVideoByDefault => 'Mute video by default';

  @override
  String get settingsShowOverlayInitially => 'Show controls initially';

  @override
  String get settingsDownloads => 'Downloads';

  @override
  String get settingsSubfolder => 'Download subfolder';

  @override
  String get settingsSeparateFolderPerProfile => 'Separate folder per profile';

  @override
  String get settingsFilenameTemplate => 'Filename template';

  @override
  String get settingsSkipExisting => 'Skip existing files';

  @override
  String get settingsWifiOnly => 'Wi-Fi only';

  @override
  String get settingsSidecarMetadata => 'Metadata sidecar';

  @override
  String get settingsNone => 'None';

  @override
  String get settingsJson => 'JSON';

  @override
  String get settingsTxt => 'Text';

  @override
  String get settingsDataAndStorage => 'Data & storage';

  @override
  String get settingsDiskCacheSize => 'Image cache on disk';

  @override
  String get settingsDiskCacheLimit => 'Disk cache limit';

  @override
  String get settingsClearImageCache => 'Clear image cache';

  @override
  String get settingsRamCacheLimit => 'RAM cache limit';

  @override
  String get settingsQuickLinks => 'Quick links';

  @override
  String get settingsManageSitesAndProfiles => 'Sites & profiles';

  @override
  String get settingsBlacklists => 'Blacklists';

  @override
  String get settingsBackupImport => 'Import Boorusama Backup';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsApplicationName => 'Kitsu';

  @override
  String get settingsSave => 'Save';

  @override
  String get settingsCancel => 'Cancel';

  @override
  String get settingsRetry => 'Retry';

  @override
  String get settingsLoadError => 'Unable to load settings.';

  @override
  String get settingsSaveError => 'Unable to save settings.';

  @override
  String get settingsCacheError => 'Unable to access image cache.';

  @override
  String get settingsCacheCleared => 'Image cache cleared.';

  @override
  String settingsBytes(int bytes) {
    return '$bytes B';
  }

  @override
  String settingsKilobytes(String value) {
    return '$value KB';
  }

  @override
  String settingsMegabytes(String value) {
    return '$value MB';
  }

  @override
  String settingsGigabytes(String value) {
    return '$value GB';
  }

  @override
  String get settingsMaterialYouTitle => 'Material You';

  @override
  String get settingsMaterialYouSubtitle => 'Use Android wallpaper colors';

  @override
  String get settingsMaterialYouUnavailable => 'Using Kitsu palette (Android 12+ required)';

  @override
  String get settingsMaterialYouActiveHint => 'Wallpaper dynamic colors are active';

  @override
  String get profileSiteAndAuth => 'Site & Auth';

  @override
  String get profileSearchAndContent => 'Search & Filters';

  @override
  String get profileDisplay => 'Display';

  @override
  String get profileSiteUrl => 'Site URL';

  @override
  String get profileApiUrlOptional => 'API URL (optional)';

  @override
  String get profileClearSavedCredentials => 'Clear saved credentials';

  @override
  String get profileKeepSecretHint => 'Saved — leave blank to keep';

  @override
  String get profilePassword => 'Password';

  @override
  String get profileSankakuTokenHint => 'Sankaku exchanges login/password for an OAuth token stored securely.';

  @override
  String get profileTesting => 'Testing...';

  @override
  String get profileTestsSavedProfile => 'Tests saved profile connection';

  @override
  String get profileAddTags => 'Add raw tags';

  @override
  String get profileFeedLayout => 'Feed layout';

  @override
  String get profileColumns => 'Grid columns';

  @override
  String profileUseGlobal(Object value) {
    return 'Same as global settings ($value)';
  }

  @override
  String profileUseSite(Object value) {
    return 'Same as site ($value)';
  }

  @override
  String get profileImportBoorusama => 'Import Boorusama backup';

  @override
  String get profileActive => 'Active';

  @override
  String get profileUsername => 'Username';

  @override
  String get profileUserId => 'User ID';

  @override
  String get profileAutoDetectEngine => 'Auto-detect engine';

  @override
  String profileAutoDetectFound(String engine) {
    return 'Detected $engine';
  }

  @override
  String get profileAutoDetectNotFound => 'No supported engine detected';

  @override
  String get profileAutoDetectFailed => 'Engine detection failed';

  @override
  String get bookmarksSitesAndFolders => 'Sites & folders';

  @override
  String get bookmarksAllSites => 'All sites';

  @override
  String get bookmarksFolders => 'Folders';

  @override
  String get blacklistGlobalSubtitle => 'Applies to all sites and profiles';

  @override
  String blacklistServerSubtitle(String server) {
    return 'Applies to site: $server';
  }

  @override
  String blacklistProfileSubtitle(String profile) {
    return 'Applies to profile: $profile';
  }

  @override
  String get tagSearch => 'Search tag';

  @override
  String get searchRecentTags => 'Recent tags';

  @override
  String get searchClearRecent => 'Clear';

  @override
  String get downloadsBackgroundTitle => 'Downloading files';

  @override
  String downloadsBackgroundBody(int count) {
    return 'Remaining: $count';
  }

  @override
  String get accountBlacklistTitle => 'Site account blacklist';

  @override
  String accountBlacklistSubtitle(String site) {
    return 'Rules from your $site account (separate from Kitsu)';
  }

  @override
  String accountBlacklistCount(int count) {
    return '$count rules from account';
  }

  @override
  String get accountBlacklistEmpty => 'No blacklist rules on this account';

  @override
  String get accountBlacklistSyncError => 'Could not sync account blacklist';

  @override
  String get accountBlacklistSync => 'Sync';

  @override
  String get settingsGestures => 'Gestures';

  @override
  String get settingsFeedLongPress => 'Feed card long press';

  @override
  String get settingsGestureMenu => 'Action menu';

  @override
  String get quickSelect => 'Select';

  @override
  String get quickDownload => 'Download';

  @override
  String get quickBookmark => 'Bookmark';

  @override
  String get quickRemoveBookmark => 'Remove from bookmarks';

  @override
  String get viewerOriginalLink => 'Original link';

  @override
  String get originalFileLink => 'Original file link';

  @override
  String get quickPostPage => 'Post page';

  @override
  String get linkCopied => 'Link copied';

  @override
  String get copyLinks => 'Copy links';

  @override
  String linksCopied(int count) {
    return 'Copied $count links';
  }

  @override
  String addedToDownloads(int count) {
    return 'Added to downloads: $count';
  }

  @override
  String get openDownloads => 'Open';

  @override
  String get settingsGestureSelect => 'Multi-select';

  @override
  String get settingsGestureBookmark => 'Toggle bookmark';

  @override
  String get settingsGestureDownload => 'Download original';

  @override
  String get settingsGestureInfo => 'Post info & tags';

  @override
  String get settingsGestureNone => 'Off';

  @override
  String get settingsBookmarkButton => 'Bookmark button on cards';

  @override
  String get settingsBookmarkButtonAlways => 'Always';

  @override
  String get settingsBookmarkButtonSavedOnly => 'Saved only';

  @override
  String get settingsBookmarkButtonHidden => 'Hidden';

  @override
  String get settingsViewerLongPress => 'Viewer long press';

  @override
  String get feedSelectPosts => 'Select posts';

  @override
  String get bookmarkAddedToast => 'Added to bookmarks';

  @override
  String get bookmarkRemovedToast => 'Removed from bookmarks';

  @override
  String get settingsBackupAndImport => 'Backup & Import';

  @override
  String get settingsBackupAndImportSubtitle => 'Kitsu (.kitsu.zip) & Boorusama (.zip, .json)';

  @override
  String get backupSelectAnyFile => 'Select backup (.zip / .json)';

  @override
  String get backupSupportsBothHint => 'Supports Kitsu backups (.kitsu.zip) and Boorusama backups (.zip, .json).';

  @override
  String get viewerLoadingVideo => 'Loading video...';

  @override
  String get searchFavoriteTags => 'Favorite tags';

  @override
  String get tagFavoriteAdd => 'Add to favorite tags';

  @override
  String get tagFavoriteRemove => 'Remove from favorite tags';

  @override
  String get backupImportFavoriteTagsLabel => 'Favorite tags';

  @override
  String get poolsTitle => 'Pools & Comics';

  @override
  String get poolsSearchHint => 'Search pools by title...';

  @override
  String get poolsEmpty => 'No pools found';

  @override
  String get poolsLoadError => 'Failed to load pools.';

  @override
  String get poolsOpenError => 'Failed to open pool pages.';

  @override
  String get poolsNotSupported => 'Pools are not supported on this site.';

  @override
  String poolsPostCount(int count) {
    return '$count pages';
  }

  @override
  String get poolsCategorySeries => 'Series';

  @override
  String get poolsCategoryCollection => 'Collection';

  @override
  String get viewerPoolsSection => 'Pools & Series';

  @override
  String get poolsLoadingPages => 'Loading pool pages...';

  @override
  String get settingsPrivacy => 'Privacy';

  @override
  String get privacyFlagSecureTitle => 'Hide in Recents & block screenshots';

  @override
  String get privacyFlagSecureSubtitle => 'Blurs app preview in task switcher and prevents screen capture';

  @override
  String get privacyAppLockTitle => 'App lock (PIN)';

  @override
  String get privacyAppLockSubtitle => 'Require a PIN code when opening Kitsu';

  @override
  String get privacyChangePinTitle => 'Change PIN';

  @override
  String get privacyBiometricTitle => 'Biometric unlock';

  @override
  String get privacyBiometricSubtitle => 'Use fingerprint or face unlock';

  @override
  String get privacyAutoLockTimeoutTitle => 'Auto-lock delay';

  @override
  String get privacyTimeoutImmediate => 'Immediately';

  @override
  String get privacyTimeout30s => '30 seconds';

  @override
  String get privacyTimeout1m => '1 minute';

  @override
  String get privacyTimeout5m => '5 minutes';

  @override
  String get privacyLockTitle => 'Kitsu is locked';

  @override
  String get privacyEnterPinPrompt => 'Enter your PIN to continue';

  @override
  String get privacyWrongPinError => 'Incorrect PIN. Try again.';

  @override
  String get privacyUnlockWithBiometrics => 'Unlock with biometrics';

  @override
  String get privacyBiometricReason => 'Confirm your identity to unlock Kitsu';

  @override
  String get privacyPinSetupTitle => 'Set PIN';

  @override
  String get privacyPinChangeTitle => 'New PIN';

  @override
  String get privacyPinConfirmTitle => 'Confirm PIN';

  @override
  String get privacyPinVerifyTitle => 'Enter current PIN';

  @override
  String get privacyPinFormatHint => 'Enter 4 to 6 digits';

  @override
  String get privacyPinMismatchError => 'PIN codes do not match';

  @override
  String get privacyPinSaved => 'PIN saved';

  @override
  String get privacyPinDisabled => 'App lock disabled';

  @override
  String privacyLockoutMessage(int seconds) {
    return 'Too many failed attempts. Try again in ${seconds}s.';
  }

  @override
  String privacyLockoutMinutesMessage(int minutes, int seconds) {
    return 'Too many failed attempts. Try again in ${minutes}m ${seconds}s.';
  }

  @override
  String get privacyCorruptedPinTitle => 'Unable to verify PIN';

  @override
  String get privacyCorruptedPinBody => 'Your stored PIN record is missing or damaged, or Android Keystore is unavailable. Kitsu stays locked to protect your data.';

  @override
  String get privacyStorageErrorRetry => 'Retry';

  @override
  String get privacyPinRecoveryTitle => 'PIN recovery via Android screen lock';

  @override
  String get privacyPinRecoverySubtitle => 'Allow resetting a forgotten PIN using your phone\'s system PIN, pattern, password, or biometrics';

  @override
  String get privacyPinRecoveryUnavailableSubtitle => 'Set up a system screen lock in Android settings to enable recovery';

  @override
  String get privacyPinLossWarning => 'If you forget your PIN while recovery is disabled, there is no backdoor or master password — you will need to clear Kitsu\'s app data to regain access.';

  @override
  String get privacyForgotPinAction => 'Forgot PIN? Recover via device lock';

  @override
  String get privacyRecoveryReason => 'Confirm your Android device lock to reset Kitsu PIN';

  @override
  String get privacyRecoverySuccess => 'PIN reset successfully. All local data preserved.';

  @override
  String get privacyRecoveryWarningDialogTitle => 'Enable PIN recovery?';

  @override
  String get privacyRecoveryWarningDialogBody => 'Anyone who can unlock this Android device will be able to reset your Kitsu PIN without losing profiles or bookmarks. Local PIN recovery does not affect encrypted backups.';

  @override
  String get privacyHideInRecentsTitle => 'Hide content in Recent Apps';

  @override
  String get privacyHideInRecentsSubtitle => 'Covers feed and viewer with a privacy screen when switching apps';

  @override
  String get backupEncryptTitle => 'Encrypt backup';

  @override
  String get backupEncryptSubtitle => 'Protects the entire archive (bookmarks, settings, history, tags, profiles) with Argon2id + AES-256-GCM';

  @override
  String get backupIncludeCredentialsTitle => 'Include logins, passwords & API keys';

  @override
  String get backupIncludeCredentialsSubtitle => 'Off by default. Requires authentication before export. Encryption is strongly recommended.';

  @override
  String get backupPasswordLabel => 'Backup password';

  @override
  String get backupPasswordConfirmLabel => 'Confirm backup password';

  @override
  String get backupPasswordMismatch => 'Backup passwords do not match';

  @override
  String get backupPasswordRequired => 'Enter a password to encrypt this backup';

  @override
  String get backupPasswordWeakWarning => 'Weak password: use at least 10 characters with mixed letters, digits, or symbols.';

  @override
  String get backupPasswordUnrecoverableWarning => 'Kitsu never stores this password. If you lose it, the encrypted backup cannot be recovered — Android screen lock cannot decrypt it.';

  @override
  String get backupCredentialsAuthRequiredTitle => 'Authentication required';

  @override
  String get backupCredentialsAuthReason => 'Verify your identity to export saved logins, passwords, and API keys';

  @override
  String get backupCredentialsAuthUnavailable => 'To export credentials, first enable Kitsu App Lock (PIN) or set up an Android screen lock.';

  @override
  String get backupPlaintextCredentialsTitle => 'Export credentials WITHOUT encryption?';

  @override
  String get backupPlaintextCredentialsBody => 'Your saved passwords, tokens, and API keys will be stored in plaintext inside the ZIP file. Anyone with access to this file will be able to read them. Continue anyway?';

  @override
  String get backupPlaintextCredentialsConfirm => 'Export unencrypted';

  @override
  String get backupDecryptTitle => 'Encrypted Kitsu backup';

  @override
  String get backupDecryptPrompt => 'Enter the password used when creating this backup. Your local Kitsu PIN and Android lock are separate.';

  @override
  String get backupDecryptAction => 'Decrypt';

  @override
  String get backupDecryptWrongPassword => 'Wrong password or corrupted encrypted backup. Try again.';

  @override
  String get backupFormatEncrypted => 'Encrypted Kitsu backup (.kitsu.enc)';

  @override
  String get backupFormatPlainKitsu => 'Kitsu backup (.kitsu.zip)';

  @override
  String get backupFormatBoorusama => 'Boorusama backup';

  @override
  String get backupFileTooLargeError => 'Backup file exceeds the safety size limit.';

  @override
  String get backupUnsupportedParamsError => 'Unsupported or unsafe encryption parameters in backup header.';

  @override
  String get viewerSortingTags => 'Sorting tags...';

  @override
  String get viewerShowUnsorted => 'Show unsorted';

  @override
  String get viewerSiteVerificationNeeded => 'Site verification is needed to sort all tags';

  @override
  String get viewerVerifySite => 'Verify site';

  @override
  String get viewerVerificationReload => 'Reload';

  @override
  String get viewerVerificationDone => 'Done';

  @override
  String get viewerVerificationError => 'Could not complete verification. Reload the page or try Done again.';

  @override
  String get settingsClearSiteSessions => 'Clear site verification sessions';

  @override
  String get settingsSiteSessionsCleared => 'Site verification sessions cleared.';

  @override
  String get settingsSiteSessionsClearError => 'Unable to clear site verification sessions.';

  @override
  String get profileOriginWarning => 'Changing the site or API address will clear this profile’s saved sign-in details. Save and sign in again on the new site?';

  @override
  String feedProfileValue(Object value) {
    return 'Profile · $value';
  }

  @override
  String feedServerValue(Object value) {
    return 'Site · $value';
  }

  @override
  String feedDefaultValue(Object value) {
    return 'Global settings · $value';
  }

  @override
  String feedUseGlobal(Object value) {
    return 'Use global settings ($value)';
  }

  @override
  String feedUseSite(Object value) {
    return 'Use site settings ($value)';
  }

  @override
  String feedResetServer(Object value) {
    return 'Reset for site ($value)';
  }

  @override
  String feedResetServerConfirm(Object value) {
    return 'Restore the global value “$value” for this site? This affects all profiles without their own setting.';
  }

  @override
  String get feedProfileHint => 'Changes here apply to the current profile.';

  @override
  String get settingOn => 'On';

  @override
  String get settingOff => 'Off';
}
