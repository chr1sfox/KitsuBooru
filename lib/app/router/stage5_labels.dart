import '../../features/settings/settings.dart';
import '../../features/profiles/presentation/profile_editor_dialog.dart';
import '../../l10n/generated/app_localizations.dart';

/// Formats a byte count into localized human-readable B / KB / MB / GB units.
String formatStorageBytes(int bytes, AppLocalizations l) {
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  final safeBytes = bytes < 0 ? 0 : bytes;
  if (safeBytes < kb) {
    return l.settingsBytes(safeBytes);
  }
  String formatUnit(double value) {
    final decimals = value < 10 ? 2 : 1;
    var formatted = value.toStringAsFixed(decimals);
    if (formatted.contains('.')) {
      formatted = formatted
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
    }
    return formatted;
  }

  if (safeBytes < mb) {
    return l.settingsKilobytes(formatUnit(safeBytes / kb));
  }
  if (safeBytes < gb) {
    return l.settingsMegabytes(formatUnit(safeBytes / mb));
  }
  return l.settingsGigabytes(formatUnit(safeBytes / gb));
}

SettingsLabels settingsLabels(AppLocalizations l) => SettingsLabels(
      text: (key) => switch (key) {
        SettingsText.title => l.settingsTitle,
        SettingsText.appearance => l.settingsAppearance,
        SettingsText.theme => l.settingsTheme,
        SettingsText.system => l.settingsSystem,
        SettingsText.light => l.settingsLight,
        SettingsText.dark => l.settingsDark,
        SettingsText.amoled => l.settingsAmoled,
        SettingsText.palette => l.settingsPalette,
        SettingsText.foxOrange => l.settingsFoxOrange,
        SettingsText.sunsetCoral => l.settingsSunsetCoral,
        SettingsText.amberGold => l.settingsAmberGold,
        SettingsText.crimsonFox => l.settingsCrimsonFox,
        SettingsText.language => l.settingsLanguage,
        SettingsText.russian => l.settingsRussian,
        SettingsText.english => l.settingsEnglish,
        SettingsText.reduceAnimations => l.settingsReduceAnimations,
        SettingsText.feed => l.settingsFeed,
        SettingsText.layout => l.settingsLayout,
        SettingsText.masonry => l.settingsMasonry,
        SettingsText.grid => l.settingsGrid,
        SettingsText.columns => l.settingsColumns,
        SettingsText.hideBookmarked => l.settingsHideBookmarked,
        SettingsText.hideViewed => l.settingsHideViewed,
        SettingsText.showMediaBadges => l.settingsShowMediaBadges,
        SettingsText.viewer => l.settingsViewer,
        SettingsText.defaultQuality => l.settingsDefaultQuality,
        SettingsText.sample => l.settingsSample,
        SettingsText.original => l.settingsOriginal,
        SettingsText.swipeDirection => l.settingsSwipeDirection,
        SettingsText.horizontal => l.settingsHorizontal,
        SettingsText.vertical => l.settingsVertical,
        SettingsText.autoplayVideo => l.settingsAutoplayVideo,
        SettingsText.muteVideoByDefault => l.settingsMuteVideoByDefault,
        SettingsText.showOverlayInitially => l.settingsShowOverlayInitially,
        SettingsText.downloads => l.settingsDownloads,
        SettingsText.subfolder => l.settingsSubfolder,
        SettingsText.separateFolderPerProfile =>
          l.settingsSeparateFolderPerProfile,
        SettingsText.filenameTemplate => l.settingsFilenameTemplate,
        SettingsText.skipExisting => l.settingsSkipExisting,
        SettingsText.wifiOnly => l.settingsWifiOnly,
        SettingsText.sidecarMetadata => l.settingsSidecarMetadata,
        SettingsText.none => l.settingsNone,
        SettingsText.json => l.settingsJson,
        SettingsText.txt => l.settingsTxt,
        SettingsText.dataAndStorage => l.settingsDataAndStorage,
        SettingsText.diskCacheSize => l.settingsDiskCacheSize,
        SettingsText.diskCacheLimit => l.settingsDiskCacheLimit,
        SettingsText.clearImageCache => l.settingsClearImageCache,
        SettingsText.ramCacheLimit => l.settingsRamCacheLimit,
        SettingsText.quickLinks => l.settingsQuickLinks,
        SettingsText.manageSitesAndProfiles => l.settingsManageSitesAndProfiles,
        SettingsText.blacklists => l.settingsBlacklists,
        SettingsText.backupImport => l.settingsBackupImport,
        SettingsText.about => l.settingsAbout,
        SettingsText.applicationName => l.settingsApplicationName,
        SettingsText.save => l.settingsSave,
        SettingsText.cancel => l.settingsCancel,
        SettingsText.retry => l.settingsRetry,
        SettingsText.loadError => l.settingsLoadError,
        SettingsText.saveError => l.settingsSaveError,
        SettingsText.cacheError => l.settingsCacheError,
        SettingsText.cacheCleared => l.settingsCacheCleared,
      },
      formatBytes: (bytes) => formatStorageBytes(bytes, l),
    );

ProfilesLabels profilesLabels(AppLocalizations l) => ProfilesLabels(
      title: l.profilesTitle,
      add: l.profilesAdd,
      edit: l.profilesEdit,
      name: l.profilesName,
      site: l.profilesSite,
      customSite: l.profilesCustomSite,
      url: l.profilesUrl,
      engine: l.profilesEngine,
      auth: l.profilesAuth,
      login: l.profilesLogin,
      secret: l.profilesSecret,
      show: l.profilesShow,
      hide: l.profilesHide,
      tags: l.profilesTags,
      save: l.settingsSave,
      cancel: l.settingsCancel,
      delete: l.actionDelete,
      duplicate: l.profilesDuplicate,
      test: l.profilesTest,
      success: l.profilesSuccess,
      failure: l.profilesFailure,
      error: l.profilesError,
    );
