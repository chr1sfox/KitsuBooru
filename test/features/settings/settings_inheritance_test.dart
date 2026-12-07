import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/settings/settings.dart';

void main() {
  const resolver = SettingsInheritanceResolver();
  const server = SettingsOverrideLayer(
    feed: FeedSettingsOverrides(columnCount: 3, hideViewed: true),
    viewer: ViewerSettingsOverrides(
        defaultQuality: ViewerQuality.original, autoplayVideo: false),
    download: DownloadSettingsOverrides(wifiOnly: true, skipExisting: false),
  );
  const profile = SettingsOverrideLayer(
    feed: FeedSettingsOverrides(columnCount: 4, hideViewed: false),
    viewer: ViewerSettingsOverrides(autoplayVideo: true),
    download: DownloadSettingsOverrides(wifiOnly: false),
  );

  test('absent overrides inherit all global fields', () {
    const global = FeedViewConfig(cardSpacing: 12, cardPadding: 6);
    final actual = resolver.resolveFeed(global: global);
    expect(feedSettingsToJson(actual), feedSettingsToJson(global));
    expect(
        resolver.resolveViewer(global: const ViewerSettings()).defaultQuality,
        ViewerQuality.sample);
    expect(resolver.resolveDownload(global: const DownloadSettings()).wifiOnly,
        false);
  });

  test('feed resolves Profile > Server > Global including explicit false', () {
    final result = resolver.resolveFeed(
        global: const FeedViewConfig(cardPadding: 12),
        server: server,
        profile: profile);
    expect(result.columnCount, 4);
    expect(result.hideViewed, false);
    expect(result.cardPadding, 12);
    expect(result.hideBookmarked, false);
    expect(result.showMediaBadges, true);
  });

  test('viewer partial overrides retain server and global values', () {
    final result = resolver.resolveViewer(
        global:
            const ViewerSettings(swipeDirection: ViewerSwipeDirection.vertical),
        server: server,
        profile: profile);
    expect(result.defaultQuality, ViewerQuality.original);
    expect(result.autoplayVideo, true);
    expect(result.swipeDirection, ViewerSwipeDirection.vertical);
    expect(result.muteVideoByDefault, true);
    expect(result.showOverlayInitially, true);
  });

  test('downloads partial overrides retain server and global values', () {
    final result = resolver.resolveDownload(
        global: const DownloadSettings(baseSubfolder: 'Synthetic'),
        server: server,
        profile: profile);
    expect(result.baseSubfolder, 'Synthetic');
    expect(result.wifiOnly, false);
    expect(result.skipExisting, false);
    expect(result.maxConcurrentDownloads, 2);
  });

  test('source detection identifies local, inherited server, and global', () {
    expect(
        resolver.feedSource(FeedSettingField.columnCount,
            server: server, profile: profile),
        SettingsValueSource.profile);
    expect(
        resolver.viewerSource(ViewerSettingField.defaultQuality,
            server: server, profile: profile),
        SettingsValueSource.server);
    expect(
        resolver.downloadSource(DownloadSettingField.filenameTemplate,
            server: server, profile: profile),
        SettingsValueSource.global);
    expect(profile.feed.overriddenFields,
        {FeedSettingField.columnCount, FeedSettingField.hideViewed});
  });

  test('reset one field resumes inheritance and preserves other overrides', () {
    final reset = profile.resetFeed(FeedSettingField.columnCount);
    final result = resolver.resolveFeed(
        global: const FeedViewConfig(), server: server, profile: reset);
    expect(result.columnCount, 3);
    expect(result.hideViewed, false);
    expect(profile.feed.columnCount, 4); // Immutable original.
    expect(reset.feed.isOverridden(FeedSettingField.columnCount), false);
    expect(profile.resetViewer(ViewerSettingField.autoplayVideo).viewer.isEmpty,
        true);
    expect(
        profile.resetDownload(DownloadSettingField.wifiOnly).download.isEmpty,
        true);
  });

  test('reset all returns an empty sparse JSON object', () {
    expect(profile.resetAll().isEmpty, true);
    expect(profile.resetAll().toJson(), isEmpty);
    expect(profile.feed.resetAll().isEmpty, true);
    expect(profile.viewer.resetAll().isEmpty, true);
    expect(profile.download.resetAll().isEmpty, true);
  });

  test('sparse JSON round trip preserves only specified fields', () {
    final result = SettingsOverrideLayer.fromJsonString(profile.toJsonString());
    expect(result.toJson(), profile.toJson());
    expect(result.viewer.defaultQuality, isNull);
    expect(result.feed.hideViewed, false);
    const zero = SettingsOverrideLayer(
        feed: FeedSettingsOverrides(cardSpacing: 0, borderRadius: 0));
    expect(
        SettingsOverrideLayer.fromJsonString(zero.toJsonString())
            .feed
            .cardSpacing,
        0);
  });

  test('malformed, unsupported and credential-shaped fields are ignored', () {
    for (final json in ['bad json', '[]', 'null', '42']) {
      expect(SettingsOverrideLayer.fromJsonString(json).isEmpty, true);
    }
    final result = SettingsOverrideLayer.fromJson({
      'authorization': 'synthetic-placeholder',
      'feed': {'columnCount': 99, 'hideViewed': 'true', 'cardSpacing': -1},
      'viewer': {'defaultQuality': 'future-option'},
      'download': {'maxConcurrentDownloads': 0, 'cookie': 'placeholder'},
    });
    expect(result.isEmpty, true);
    expect(result.toJson(), isEmpty);
  });

  test('every feed field applies and serializes', () {
    const value = FeedViewConfig(
        layoutType: FeedLayoutType.grid,
        columnCount: 4,
        cardSpacing: 7,
        cardPadding: 3,
        borderRadius: 11,
        hideBookmarked: true,
        hideViewed: true,
        showMediaBadges: false);
    final overrides = FeedSettingsOverrides.fromJson(feedSettingsToJson(value));
    expect(overrides.overriddenFields.length, FeedSettingField.values.length);
    expect(feedSettingsToJson(overrides.applyTo(const FeedViewConfig())),
        feedSettingsToJson(value));
  });
}
