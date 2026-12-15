import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/kitsu_theme.dart';
import '../../../core/database/kitsu_database.dart';
import '../../feed/models/feed_models.dart';
import '../../feed/cache/ram_budget_manager.dart';
import '../../viewer/models/viewer_models.dart';
import '../../downloads/models/download_models.dart';

export '../../../app/theme/kitsu_theme.dart' show KitsuThemeMode;
export '../../feed/models/feed_models.dart' show FeedViewConfig, FeedLayoutType;
export '../../feed/cache/ram_budget_manager.dart' show RamBudgetConfig;
export '../../viewer/models/viewer_models.dart'
    show ViewerSettings, ViewerQuality, ViewerSwipeDirection;
export '../../downloads/models/download_models.dart'
    show DownloadSettings, SidecarMetadataFormat;

/// Stable storage IDs and centralized accent seeds for the app theme boundary.
enum KitsuColorPalette {
  foxOrange('fox_orange', KitsuTheme.brandSeed),
  sunsetCoral('sunset_coral', Color(0xFFFF7043)),
  amberGold('amber_gold', Color(0xFFFFB300)),
  crimsonFox('crimson_fox', Color(0xFFD84343)),
  indigo('indigo', Color(0xFF536DFE)),
  emerald('emerald', Color(0xFF00875A));

  const KitsuColorPalette(this.storageKey, this.seedColor);
  final String storageKey;
  final Color seedColor;
}

enum NsfwBlurMode { off, explicitOnly, questionableAndExplicit }

enum FeedLongPressAction { menu, select, bookmark, download, info }

enum FeedBookmarkButtonMode { always, bookmarkedOnly, hidden }

enum ViewerLongPressAction { none, bookmark, download, info }

/// Malformed/unknown JSON and fields fall back independently, without logging
/// imported payloads. Unknown keys never become settings or overrides.
Map<String, dynamic> decodeSettingsJson(String? source) {
  try {
    final value = jsonDecode(source ?? '{}');
    return value is Map<String, dynamic> ? value : {};
  } on FormatException {
    return {};
  }
}

Map<String, dynamic> _object(Object? value) =>
    value is Map<String, dynamic> ? value : {};

T? _enum<T extends Enum>(List<T> values, Object? value) {
  for (final item in values) {
    if (item.name == value) return item;
  }
  return null;
}

int? _integer(Object? value, int min, int max) =>
    value is int && value >= min && value <= max ? value : null;
double? _dimension(Object? value) =>
    value is num && value.isFinite && value >= 0 && value <= 128
        ? value.toDouble()
        : null;
String? _text(Object? value) =>
    value is String && value.length <= 512 ? value : null;
bool? _boolean(Object? value) => value is bool ? value : null;

String? _treeUri(Object? value) {
  if (value is! String || value.length > 8192) return null;
  final uri = Uri.tryParse(value);
  return uri?.scheme == 'content' && uri!.host.isNotEmpty ? value : null;
}

Map<String, dynamic> feedSettingsToJson(FeedViewConfig value) => {
      'layoutType': value.layoutType.name,
      'columnCount': value.columnCount,
      'cardSpacing': value.cardSpacing,
      'cardPadding': value.cardPadding,
      'borderRadius': value.borderRadius,
      'hideBookmarked': value.hideBookmarked,
      'hideViewed': value.hideViewed,
      'showMediaBadges': value.showMediaBadges,
    };

FeedViewConfig feedSettingsFromJson(Map<String, dynamic> json) =>
    FeedViewConfig(
      layoutType: _enum(FeedLayoutType.values, json['layoutType']) ??
          FeedLayoutType.masonry,
      columnCount: _integer(json['columnCount'], 2, 4) ?? 2,
      cardSpacing: _dimension(json['cardSpacing']) ?? 4,
      cardPadding: _dimension(json['cardPadding']) ?? 0,
      borderRadius: _dimension(json['borderRadius']) ?? 8,
      hideBookmarked: _boolean(json['hideBookmarked']) ?? false,
      hideViewed: _boolean(json['hideViewed']) ?? false,
      showMediaBadges: _boolean(json['showMediaBadges']) ?? true,
    );

enum FeedSettingField {
  layoutType,
  columnCount,
  cardSpacing,
  cardPadding,
  borderRadius,
  hideBookmarked,
  hideViewed,
  showMediaBadges
}

/// Null means inherit; false/zero are explicit local values.
class FeedSettingsOverrides {
  const FeedSettingsOverrides({
    this.layoutType,
    this.columnCount,
    this.cardSpacing,
    this.cardPadding,
    this.borderRadius,
    this.hideBookmarked,
    this.hideViewed,
    this.showMediaBadges,
  });
  final FeedLayoutType? layoutType;
  final int? columnCount;
  final double? cardSpacing;
  final double? cardPadding;
  final double? borderRadius;
  final bool? hideBookmarked;
  final bool? hideViewed;
  final bool? showMediaBadges;

  factory FeedSettingsOverrides.fromJson(Map<String, dynamic> json) =>
      FeedSettingsOverrides(
        layoutType: _enum(FeedLayoutType.values, json['layoutType']),
        columnCount: _integer(json['columnCount'], 2, 4),
        cardSpacing: _dimension(json['cardSpacing']),
        cardPadding: _dimension(json['cardPadding']),
        borderRadius: _dimension(json['borderRadius']),
        hideBookmarked: _boolean(json['hideBookmarked']),
        hideViewed: _boolean(json['hideViewed']),
        showMediaBadges: _boolean(json['showMediaBadges']),
      );

  Map<String, dynamic> toJson() => {
        if (layoutType != null) 'layoutType': layoutType!.name,
        if (columnCount != null) 'columnCount': columnCount,
        if (cardSpacing != null) 'cardSpacing': cardSpacing,
        if (cardPadding != null) 'cardPadding': cardPadding,
        if (borderRadius != null) 'borderRadius': borderRadius,
        if (hideBookmarked != null) 'hideBookmarked': hideBookmarked,
        if (hideViewed != null) 'hideViewed': hideViewed,
        if (showMediaBadges != null) 'showMediaBadges': showMediaBadges,
      };
  Set<FeedSettingField> get overriddenFields => {
        if (layoutType != null) FeedSettingField.layoutType,
        if (columnCount != null) FeedSettingField.columnCount,
        if (cardSpacing != null) FeedSettingField.cardSpacing,
        if (cardPadding != null) FeedSettingField.cardPadding,
        if (borderRadius != null) FeedSettingField.borderRadius,
        if (hideBookmarked != null) FeedSettingField.hideBookmarked,
        if (hideViewed != null) FeedSettingField.hideViewed,
        if (showMediaBadges != null) FeedSettingField.showMediaBadges,
      };
  bool get isEmpty => overriddenFields.isEmpty;
  bool isOverridden(FeedSettingField field) => overriddenFields.contains(field);
  FeedSettingsOverrides reset(FeedSettingField field) =>
      FeedSettingsOverrides.fromJson(toJson()..remove(field.name));
  FeedSettingsOverrides resetAll() => const FeedSettingsOverrides();
  FeedViewConfig applyTo(FeedViewConfig base) => FeedViewConfig(
        layoutType: layoutType ?? base.layoutType,
        columnCount: columnCount ?? base.columnCount,
        cardSpacing: cardSpacing ?? base.cardSpacing,
        cardPadding: cardPadding ?? base.cardPadding,
        borderRadius: borderRadius ?? base.borderRadius,
        hideBookmarked: hideBookmarked ?? base.hideBookmarked,
        hideViewed: hideViewed ?? base.hideViewed,
        showMediaBadges: showMediaBadges ?? base.showMediaBadges,
      );
}

Map<String, dynamic> viewerSettingsToJson(ViewerSettings value) => {
      'defaultQuality': value.defaultQuality.name,
      'swipeDirection': value.swipeDirection.name,
      'autoplayVideo': value.autoplayVideo,
      'muteVideoByDefault': value.muteVideoByDefault,
      'showOverlayInitially': value.showOverlayInitially,
    };

ViewerSettings viewerSettingsFromJson(Map<String, dynamic> json) =>
    ViewerSettings(
      defaultQuality: _enum(ViewerQuality.values, json['defaultQuality']) ??
          ViewerQuality.sample,
      swipeDirection:
          _enum(ViewerSwipeDirection.values, json['swipeDirection']) ??
              ViewerSwipeDirection.horizontal,
      autoplayVideo: _boolean(json['autoplayVideo']) ?? true,
      muteVideoByDefault: _boolean(json['muteVideoByDefault']) ?? true,
      showOverlayInitially: _boolean(json['showOverlayInitially']) ?? true,
    );

enum ViewerSettingField {
  defaultQuality,
  swipeDirection,
  autoplayVideo,
  muteVideoByDefault,
  showOverlayInitially
}

/// Null means inherit; false/zero are explicit local values.
class ViewerSettingsOverrides {
  const ViewerSettingsOverrides({
    this.defaultQuality,
    this.swipeDirection,
    this.autoplayVideo,
    this.muteVideoByDefault,
    this.showOverlayInitially,
  });
  final ViewerQuality? defaultQuality;
  final ViewerSwipeDirection? swipeDirection;
  final bool? autoplayVideo;
  final bool? muteVideoByDefault;
  final bool? showOverlayInitially;

  factory ViewerSettingsOverrides.fromJson(Map<String, dynamic> json) =>
      ViewerSettingsOverrides(
        defaultQuality: _enum(ViewerQuality.values, json['defaultQuality']),
        swipeDirection:
            _enum(ViewerSwipeDirection.values, json['swipeDirection']),
        autoplayVideo: _boolean(json['autoplayVideo']),
        muteVideoByDefault: _boolean(json['muteVideoByDefault']),
        showOverlayInitially: _boolean(json['showOverlayInitially']),
      );

  Map<String, dynamic> toJson() => {
        if (defaultQuality != null) 'defaultQuality': defaultQuality!.name,
        if (swipeDirection != null) 'swipeDirection': swipeDirection!.name,
        if (autoplayVideo != null) 'autoplayVideo': autoplayVideo,
        if (muteVideoByDefault != null)
          'muteVideoByDefault': muteVideoByDefault,
        if (showOverlayInitially != null)
          'showOverlayInitially': showOverlayInitially,
      };
  Set<ViewerSettingField> get overriddenFields => {
        if (defaultQuality != null) ViewerSettingField.defaultQuality,
        if (swipeDirection != null) ViewerSettingField.swipeDirection,
        if (autoplayVideo != null) ViewerSettingField.autoplayVideo,
        if (muteVideoByDefault != null) ViewerSettingField.muteVideoByDefault,
        if (showOverlayInitially != null)
          ViewerSettingField.showOverlayInitially,
      };
  bool get isEmpty => overriddenFields.isEmpty;
  bool isOverridden(ViewerSettingField field) =>
      overriddenFields.contains(field);
  ViewerSettingsOverrides reset(ViewerSettingField field) =>
      ViewerSettingsOverrides.fromJson(toJson()..remove(field.name));
  ViewerSettingsOverrides resetAll() => const ViewerSettingsOverrides();
  ViewerSettings applyTo(ViewerSettings base) => ViewerSettings(
        defaultQuality: defaultQuality ?? base.defaultQuality,
        swipeDirection: swipeDirection ?? base.swipeDirection,
        autoplayVideo: autoplayVideo ?? base.autoplayVideo,
        muteVideoByDefault: muteVideoByDefault ?? base.muteVideoByDefault,
        showOverlayInitially: showOverlayInitially ?? base.showOverlayInitially,
      );
}

Map<String, dynamic> downloadSettingsToJson(DownloadSettings value) => {
      'baseSubfolder': value.baseSubfolder,
      'separateFolderPerProfile': value.separateFolderPerProfile,
      'filenameTemplate': value.filenameTemplate,
      'skipExisting': value.skipExisting,
      'wifiOnly': value.wifiOnly,
      'sidecarFormat': value.sidecarFormat.name,
      'maxConcurrentDownloads': value.maxConcurrentDownloads,
      'customDownloadTreeUri': value.customDownloadTreeUri,
      'customDownloadTreeLabel': value.customDownloadTreeLabel,
    };

DownloadSettings downloadSettingsFromJson(Map<String, dynamic> json) =>
    DownloadSettings(
      baseSubfolder: _text(json['baseSubfolder']) ?? 'Kitsu',
      separateFolderPerProfile:
          _boolean(json['separateFolderPerProfile']) ?? true,
      filenameTemplate:
          _text(json['filenameTemplate']) ?? '{site}_{id}_{md5}.{ext}',
      skipExisting: _boolean(json['skipExisting']) ?? true,
      wifiOnly: _boolean(json['wifiOnly']) ?? false,
      sidecarFormat:
          _enum(SidecarMetadataFormat.values, json['sidecarFormat']) ??
              SidecarMetadataFormat.none,
      maxConcurrentDownloads:
          _integer(json['maxConcurrentDownloads'], 1, 8) ?? 2,
      customDownloadTreeUri: _treeUri(json['customDownloadTreeUri']),
      customDownloadTreeLabel: _text(json['customDownloadTreeLabel']),
    );

enum DownloadSettingField {
  baseSubfolder,
  separateFolderPerProfile,
  filenameTemplate,
  skipExisting,
  wifiOnly,
  sidecarFormat,
  maxConcurrentDownloads
}

/// Null means inherit; false/zero are explicit local values.
class DownloadSettingsOverrides {
  const DownloadSettingsOverrides({
    this.baseSubfolder,
    this.separateFolderPerProfile,
    this.filenameTemplate,
    this.skipExisting,
    this.wifiOnly,
    this.sidecarFormat,
    this.maxConcurrentDownloads,
  });
  final String? baseSubfolder;
  final bool? separateFolderPerProfile;
  final String? filenameTemplate;
  final bool? skipExisting;
  final bool? wifiOnly;
  final SidecarMetadataFormat? sidecarFormat;
  final int? maxConcurrentDownloads;

  factory DownloadSettingsOverrides.fromJson(Map<String, dynamic> json) =>
      DownloadSettingsOverrides(
        baseSubfolder: _text(json['baseSubfolder']),
        separateFolderPerProfile: _boolean(json['separateFolderPerProfile']),
        filenameTemplate: _text(json['filenameTemplate']),
        skipExisting: _boolean(json['skipExisting']),
        wifiOnly: _boolean(json['wifiOnly']),
        sidecarFormat:
            _enum(SidecarMetadataFormat.values, json['sidecarFormat']),
        maxConcurrentDownloads: _integer(json['maxConcurrentDownloads'], 1, 8),
      );

  Map<String, dynamic> toJson() => {
        if (baseSubfolder != null) 'baseSubfolder': baseSubfolder,
        if (separateFolderPerProfile != null)
          'separateFolderPerProfile': separateFolderPerProfile,
        if (filenameTemplate != null) 'filenameTemplate': filenameTemplate,
        if (skipExisting != null) 'skipExisting': skipExisting,
        if (wifiOnly != null) 'wifiOnly': wifiOnly,
        if (sidecarFormat != null) 'sidecarFormat': sidecarFormat!.name,
        if (maxConcurrentDownloads != null)
          'maxConcurrentDownloads': maxConcurrentDownloads,
      };
  Set<DownloadSettingField> get overriddenFields => {
        if (baseSubfolder != null) DownloadSettingField.baseSubfolder,
        if (separateFolderPerProfile != null)
          DownloadSettingField.separateFolderPerProfile,
        if (filenameTemplate != null) DownloadSettingField.filenameTemplate,
        if (skipExisting != null) DownloadSettingField.skipExisting,
        if (wifiOnly != null) DownloadSettingField.wifiOnly,
        if (sidecarFormat != null) DownloadSettingField.sidecarFormat,
        if (maxConcurrentDownloads != null)
          DownloadSettingField.maxConcurrentDownloads,
      };
  bool get isEmpty => overriddenFields.isEmpty;
  bool isOverridden(DownloadSettingField field) =>
      overriddenFields.contains(field);
  DownloadSettingsOverrides reset(DownloadSettingField field) =>
      DownloadSettingsOverrides.fromJson(toJson()..remove(field.name));
  DownloadSettingsOverrides resetAll() => const DownloadSettingsOverrides();
  DownloadSettings applyTo(DownloadSettings base) => DownloadSettings(
        baseSubfolder: baseSubfolder ?? base.baseSubfolder,
        separateFolderPerProfile:
            separateFolderPerProfile ?? base.separateFolderPerProfile,
        filenameTemplate: filenameTemplate ?? base.filenameTemplate,
        skipExisting: skipExisting ?? base.skipExisting,
        wifiOnly: wifiOnly ?? base.wifiOnly,
        sidecarFormat: sidecarFormat ?? base.sidecarFormat,
        maxConcurrentDownloads:
            maxConcurrentDownloads ?? base.maxConcurrentDownloads,
        customDownloadTreeUri: base.customDownloadTreeUri,
        customDownloadTreeLabel: base.customDownloadTreeLabel,
      );
}

Map<String, dynamic> ramSettingsToJson(RamBudgetConfig value) => {
      'maxImageCacheEntries': value.maxImageCacheEntries,
      'maxImageCacheBytes': value.maxImageCacheBytes,
      'maxThumbnailDecodePx': value.maxThumbnailDecodePx,
      'maxRetainedFeedPosts': value.maxRetainedFeedPosts,
      'maxSessionSnapshotPosts': value.maxSessionSnapshotPosts,
    };

RamBudgetConfig ramSettingsFromJson(Map<String, dynamic> json) =>
    RamBudgetConfig(
      maxImageCacheEntries:
          _integer(json['maxImageCacheEntries'], 0, 10000) ?? 150,
      maxImageCacheBytes: _integer(json['maxImageCacheBytes'], 0, 1073741824) ??
          80 * 1024 * 1024,
      maxThumbnailDecodePx:
          _integer(json['maxThumbnailDecodePx'], 1, 4096) ?? 720,
      maxRetainedFeedPosts: _integer(json['maxRetainedFeedPosts'], 1, 100000) ??
          RamBudgetConfig.defaultMaxRetainedFeedPosts,
      maxSessionSnapshotPosts:
          _integer(json['maxSessionSnapshotPosts'], 0, 5000) ?? 60,
    );

class KitsuAppPreferences {
  static const int defaultMaxDiskCacheBytes = 512 * 1024 * 1024;
  static const int minDiskCacheBytes = 64 * 1024 * 1024;
  static const int maxDiskCacheBytesCap = 4 * 1024 * 1024 * 1024;

  const KitsuAppPreferences({
    this.flagSecureEnabled = false,
    this.hideInRecentsEnabled = false,
    this.appLockEnabled = false,
    this.biometricUnlockEnabled = false,
    this.pinRecoveryEnabled = false,
    this.appLockTimeoutSeconds = 0,
    this.themeMode = KitsuThemeMode.system,
    this.colorPalette = KitsuColorPalette.foxOrange,
    this.useDynamicColor = true,
    this.localeCode,
    this.reduceAnimations = false,
    this.activeIconSkin = 'default',
    this.feedConfig = const FeedViewConfig(),
    this.viewerSettings = const ViewerSettings(),
    this.downloadSettings = const DownloadSettings(),
    this.ramBudgetConfig = const RamBudgetConfig(),
    this.maxDiskCacheBytes = defaultMaxDiskCacheBytes,
    this.activeProfileId,
    this.nsfwBlurMode = NsfwBlurMode.off,
    this.feedLongPressAction = FeedLongPressAction.menu,
    this.feedBookmarkButtonMode = FeedBookmarkButtonMode.always,
    this.viewerLongPressAction = ViewerLongPressAction.none,
  });
  final bool flagSecureEnabled;
  final bool hideInRecentsEnabled;
  final bool appLockEnabled;
  final bool biometricUnlockEnabled;
  final bool pinRecoveryEnabled;
  final int appLockTimeoutSeconds;
  final KitsuThemeMode themeMode;
  final KitsuColorPalette colorPalette;
  final bool useDynamicColor;
  final String? localeCode;
  final bool reduceAnimations;
  final String activeIconSkin;
  final FeedViewConfig feedConfig;
  final ViewerSettings viewerSettings;
  final DownloadSettings downloadSettings;
  final RamBudgetConfig ramBudgetConfig;
  final int maxDiskCacheBytes;
  final int? activeProfileId;
  final NsfwBlurMode nsfwBlurMode;
  final FeedLongPressAction feedLongPressAction;
  final FeedBookmarkButtonMode feedBookmarkButtonMode;
  final ViewerLongPressAction viewerLongPressAction;

  factory KitsuAppPreferences.fromAppSetting(AppSetting row) {
    final cache = decodeSettingsJson(row.cacheSettingsJson);
    return KitsuAppPreferences(
      flagSecureEnabled: _boolean(cache['flagSecureEnabled']) ?? false,
      hideInRecentsEnabled: _boolean(cache['hideInRecentsEnabled']) ?? false,
      appLockEnabled: _boolean(cache['appLockEnabled']) ?? false,
      biometricUnlockEnabled:
          _boolean(cache['biometricUnlockEnabled']) ?? false,
      pinRecoveryEnabled: _boolean(cache['pinRecoveryEnabled']) ?? false,
      appLockTimeoutSeconds:
          const [0, 30, 60, 300].contains(cache['appLockTimeoutSeconds'])
              ? cache['appLockTimeoutSeconds'] as int
              : 0,
      themeMode:
          _enum(KitsuThemeMode.values, row.themeMode) ?? KitsuThemeMode.system,
      colorPalette: KitsuColorPalette.values.firstWhere(
          (palette) => palette.storageKey == row.colorPalette,
          orElse: () => KitsuColorPalette.foxOrange),
      localeCode:
          const ['ru', 'en'].contains(row.localeCode) ? row.localeCode : null,
      reduceAnimations: _boolean(cache['reduceAnimations']) ?? false,
      useDynamicColor: _boolean(cache['useDynamicColor']) ?? true,
      nsfwBlurMode:
          _enum(NsfwBlurMode.values, cache['nsfwBlurMode']) ?? NsfwBlurMode.off,
      activeIconSkin: row.activeIconSkin,
      feedLongPressAction:
          _enum(FeedLongPressAction.values, cache['feedLongPressAction']) ??
              FeedLongPressAction.menu,
      feedBookmarkButtonMode: _enum(
              FeedBookmarkButtonMode.values, cache['feedBookmarkButtonMode']) ??
          FeedBookmarkButtonMode.always,
      viewerLongPressAction:
          _enum(ViewerLongPressAction.values, cache['viewerLongPressAction']) ??
              ViewerLongPressAction.none,
      activeProfileId: row.activeProfileId,
      feedConfig:
          feedSettingsFromJson(decodeSettingsJson(row.feedSettingsJson)),
      viewerSettings:
          viewerSettingsFromJson(decodeSettingsJson(row.viewerSettingsJson)),
      downloadSettings: downloadSettingsFromJson(
          decodeSettingsJson(row.downloadSettingsJson)),
      ramBudgetConfig: ramSettingsFromJson(cache),
      maxDiskCacheBytes: _integer(
            cache['maxDiskCacheBytes'],
            minDiskCacheBytes,
            maxDiskCacheBytesCap,
          ) ??
          defaultMaxDiskCacheBytes,
    );
  }

  /// Does not write search settings or credentials. Pass the current row to
  /// preserve unrelated JSON keys owned by other features/future versions.
  AppSettingsCompanion toCompanion({AppSetting? existing}) =>
      AppSettingsCompanion(
        themeMode: Value(themeMode.name),
        colorPalette: Value(colorPalette.storageKey),
        localeCode: Value(localeCode),
        activeIconSkin: Value(activeIconSkin),
        activeProfileId: Value(activeProfileId),
        feedSettingsJson: Value(jsonEncode({
          ...decodeSettingsJson(existing?.feedSettingsJson),
          ...feedSettingsToJson(feedConfig)
        })),
        viewerSettingsJson: Value(jsonEncode({
          ...decodeSettingsJson(existing?.viewerSettingsJson),
          ...viewerSettingsToJson(viewerSettings)
        })),
        downloadSettingsJson: Value(jsonEncode({
          ...decodeSettingsJson(existing?.downloadSettingsJson),
          ...downloadSettingsToJson(downloadSettings)
        })),
        cacheSettingsJson: Value(jsonEncode({
          ...decodeSettingsJson(existing?.cacheSettingsJson),
          ...ramSettingsToJson(ramBudgetConfig),
          'flagSecureEnabled': flagSecureEnabled,
          'hideInRecentsEnabled': hideInRecentsEnabled,
          'appLockEnabled': appLockEnabled,
          'biometricUnlockEnabled': biometricUnlockEnabled,
          'pinRecoveryEnabled': pinRecoveryEnabled,
          'appLockTimeoutSeconds': appLockTimeoutSeconds,
          'maxDiskCacheBytes': maxDiskCacheBytes,
          'reduceAnimations': reduceAnimations,
          'useDynamicColor': useDynamicColor,
          'nsfwBlurMode': nsfwBlurMode.name,
          'feedLongPressAction': feedLongPressAction.name,
          'feedBookmarkButtonMode': feedBookmarkButtonMode.name,
          'viewerLongPressAction': viewerLongPressAction.name,
        })),
      );

  KitsuAppPreferences copyWith({
    bool? flagSecureEnabled,
    bool? hideInRecentsEnabled,
    bool? appLockEnabled,
    bool? biometricUnlockEnabled,
    bool? pinRecoveryEnabled,
    int? appLockTimeoutSeconds,
    KitsuThemeMode? themeMode,
    KitsuColorPalette? colorPalette,
    bool? useDynamicColor,
    String? localeCode,
    bool clearLocale = false,
    bool? reduceAnimations,
    String? activeIconSkin,
    FeedViewConfig? feedConfig,
    ViewerSettings? viewerSettings,
    DownloadSettings? downloadSettings,
    RamBudgetConfig? ramBudgetConfig,
    int? maxDiskCacheBytes,
    int? activeProfileId,
    bool clearActiveProfile = false,
    NsfwBlurMode? nsfwBlurMode,
    FeedLongPressAction? feedLongPressAction,
    FeedBookmarkButtonMode? feedBookmarkButtonMode,
    ViewerLongPressAction? viewerLongPressAction,
  }) =>
      KitsuAppPreferences(
        flagSecureEnabled: flagSecureEnabled ?? this.flagSecureEnabled,
        hideInRecentsEnabled: hideInRecentsEnabled ?? this.hideInRecentsEnabled,
        appLockEnabled: appLockEnabled ?? this.appLockEnabled,
        biometricUnlockEnabled:
            biometricUnlockEnabled ?? this.biometricUnlockEnabled,
        pinRecoveryEnabled: pinRecoveryEnabled ?? this.pinRecoveryEnabled,
        appLockTimeoutSeconds:
            appLockTimeoutSeconds ?? this.appLockTimeoutSeconds,
        themeMode: themeMode ?? this.themeMode,
        colorPalette: colorPalette ?? this.colorPalette,
        useDynamicColor: useDynamicColor ?? this.useDynamicColor,
        nsfwBlurMode: nsfwBlurMode ?? this.nsfwBlurMode,
        feedLongPressAction: feedLongPressAction ?? this.feedLongPressAction,
        feedBookmarkButtonMode:
            feedBookmarkButtonMode ?? this.feedBookmarkButtonMode,
        viewerLongPressAction:
            viewerLongPressAction ?? this.viewerLongPressAction,
        localeCode: clearLocale ? null : localeCode ?? this.localeCode,
        reduceAnimations: reduceAnimations ?? this.reduceAnimations,
        activeIconSkin: activeIconSkin ?? this.activeIconSkin,
        feedConfig: feedConfig ?? this.feedConfig,
        viewerSettings: viewerSettings ?? this.viewerSettings,
        downloadSettings: downloadSettings ?? this.downloadSettings,
        ramBudgetConfig: ramBudgetConfig ?? this.ramBudgetConfig,
        maxDiskCacheBytes: maxDiskCacheBytes ?? this.maxDiskCacheBytes,
        activeProfileId:
            clearActiveProfile ? null : activeProfileId ?? this.activeProfileId,
      );
}

/// Only these allowlisted, typed fields can enter an override layer.
/// Servers store this object at extraConfigJson.settingsOverrides; profiles
/// store it directly in customSettingsJson. No auth fields are represented.
class SettingsOverrideLayer {
  const SettingsOverrideLayer({
    this.feed = const FeedSettingsOverrides(),
    this.viewer = const ViewerSettingsOverrides(),
    this.download = const DownloadSettingsOverrides(),
  });
  final FeedSettingsOverrides feed;
  final ViewerSettingsOverrides viewer;
  final DownloadSettingsOverrides download;

  factory SettingsOverrideLayer.fromJson(Map<String, dynamic> json) =>
      SettingsOverrideLayer(
        feed: FeedSettingsOverrides.fromJson(_object(json['feed'])),
        viewer: ViewerSettingsOverrides.fromJson(_object(json['viewer'])),
        download: DownloadSettingsOverrides.fromJson(_object(json['download'])),
      );
  factory SettingsOverrideLayer.fromServer(Server? server) =>
      SettingsOverrideLayer.fromJson(_object(
          decodeSettingsJson(server?.extraConfigJson)['settingsOverrides']));
  factory SettingsOverrideLayer.fromJsonString(String? source) =>
      SettingsOverrideLayer.fromJson(decodeSettingsJson(source));
  Map<String, dynamic> toJson() => {
        if (!feed.isEmpty) 'feed': feed.toJson(),
        if (!viewer.isEmpty) 'viewer': viewer.toJson(),
        if (!download.isEmpty) 'download': download.toJson(),
      };
  String toJsonString() => jsonEncode(toJson());
  bool get isEmpty => feed.isEmpty && viewer.isEmpty && download.isEmpty;
  SettingsOverrideLayer resetFeed(FeedSettingField field) =>
      SettingsOverrideLayer(
          feed: feed.reset(field), viewer: viewer, download: download);
  SettingsOverrideLayer resetViewer(ViewerSettingField field) =>
      SettingsOverrideLayer(
          feed: feed, viewer: viewer.reset(field), download: download);
  SettingsOverrideLayer resetDownload(DownloadSettingField field) =>
      SettingsOverrideLayer(
          feed: feed, viewer: viewer, download: download.reset(field));
  SettingsOverrideLayer resetAll() => const SettingsOverrideLayer();
}

enum SettingsValueSource { global, server, profile }

class SettingsInheritanceResolver {
  const SettingsInheritanceResolver();
  FeedViewConfig resolveFeed(
          {required FeedViewConfig global,
          SettingsOverrideLayer server = const SettingsOverrideLayer(),
          SettingsOverrideLayer profile = const SettingsOverrideLayer()}) =>
      profile.feed.applyTo(server.feed.applyTo(global));
  ViewerSettings resolveViewer(
          {required ViewerSettings global,
          SettingsOverrideLayer server = const SettingsOverrideLayer(),
          SettingsOverrideLayer profile = const SettingsOverrideLayer()}) =>
      profile.viewer.applyTo(server.viewer.applyTo(global));
  DownloadSettings resolveDownload(
          {required DownloadSettings global,
          SettingsOverrideLayer server = const SettingsOverrideLayer(),
          SettingsOverrideLayer profile = const SettingsOverrideLayer()}) =>
      profile.download.applyTo(server.download.applyTo(global));

  SettingsValueSource feedSource(FeedSettingField field,
          {SettingsOverrideLayer server = const SettingsOverrideLayer(),
          SettingsOverrideLayer profile = const SettingsOverrideLayer()}) =>
      _source(
          profile.feed.isOverridden(field), server.feed.isOverridden(field));
  SettingsValueSource viewerSource(ViewerSettingField field,
          {SettingsOverrideLayer server = const SettingsOverrideLayer(),
          SettingsOverrideLayer profile = const SettingsOverrideLayer()}) =>
      _source(profile.viewer.isOverridden(field),
          server.viewer.isOverridden(field));
  SettingsValueSource downloadSource(DownloadSettingField field,
          {SettingsOverrideLayer server = const SettingsOverrideLayer(),
          SettingsOverrideLayer profile = const SettingsOverrideLayer()}) =>
      _source(profile.download.isOverridden(field),
          server.download.isOverridden(field));
  SettingsValueSource _source(bool profile, bool server) => profile
      ? SettingsValueSource.profile
      : server
          ? SettingsValueSource.server
          : SettingsValueSource.global;
}
