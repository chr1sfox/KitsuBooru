import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/database/daos/settings_dao.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/settings/settings.dart';

class _ControlledSettingsDao extends SettingsDao {
  _ControlledSettingsDao(super.database);
  Completer<void>? gate;
  bool failNext = false;

  @override
  Future<AppSetting> updateSettings(AppSettingsCompanion patch) async {
    await gate?.future;
    if (failNext) {
      failNext = false;
      throw StateError('synthetic database failure');
    }
    return super.updateSettings(patch);
  }
}

void main() {
  late KitsuDatabase db;
  late ProviderContainer container;
  late ImageCache cache;
  KitsuSettingsController getController() =>
      container.read(kitsuSettingsControllerProvider.notifier);
  ProviderContainer createContainer() => ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        settingsImageCacheProvider.overrideWithValue(cache),
        secureCredentialStoreProvider.overrideWith((ref) =>
            throw StateError('Settings must never access credential storage')),
      ]);

  setUp(() async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    cache = ImageCache();
    container = createContainer();
    await container.read(kitsuSettingsControllerProvider.future);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<KitsuAppPreferences> reload() {
    container.dispose();
    container = createContainer();
    return container.read(kitsuSettingsControllerProvider.future);
  }

  Future<T> changed<T>(ProviderListenable<AsyncValue<T>> provider,
      Future<void> Function() action, bool Function(T) matches) async {
    final result = Completer<T>();
    final sub = container.listen(provider, (_, next) {
      next.whenData((value) {
        if (!result.isCompleted && matches(value)) result.complete(value);
      });
    });
    try {
      await action();
      return await result.future.timeout(const Duration(seconds: 5));
    } finally {
      sub.close();
    }
  }

  test('fresh install uses defaults and creates no personal data', () async {
    final p = container.read(kitsuSettingsControllerProvider).requireValue;
    expect(p.themeMode, KitsuThemeMode.system);
    expect(p.colorPalette.storageKey, 'fox_orange');
    expect(p.localeCode, isNull);
    expect(p.activeProfileId, isNull);
    expect(p.activeIconSkin, 'default');
    expect(p.reduceAnimations, false);
    expect(p.useDynamicColor, true);
    expect(p.nsfwBlurMode, NsfwBlurMode.off);
    expect(p.feedConfig.hideViewed, false);
    expect(p.feedConfig.hideBookmarked, false);
    expect(p.feedConfig.showMediaBadges, true);
    expect(p.ramBudgetConfig.maxImageCacheEntries, 150);
    expect(p.ramBudgetConfig.maxImageCacheBytes, 80 * 1024 * 1024);
    expect(await db.serversDao.getAllServers(), isEmpty);
    expect(await db.profilesDao.getAllProfiles(), isEmpty);
  });

  test('theme palette locale animations and reserved icon persist on reload',
      () async {
    final controller = getController();
    await controller.setThemeMode(KitsuThemeMode.amoled);
    await controller.setColorPalette(KitsuColorPalette.crimsonFox);
    await controller.setLocaleCode('ru');
    await controller.setReduceAnimations(true);
    await controller.setActiveIconSkin('default');
    final row = await db.settingsDao.getSettings();
    expect(row.themeMode, 'amoled');
    expect(row.colorPalette, 'crimson_fox');
    expect(row.localeCode, 'ru');
    final p = await reload();
    expect(p.themeMode, KitsuThemeMode.amoled);
    expect(p.colorPalette, KitsuColorPalette.crimsonFox);
    expect(p.localeCode, 'ru');
    expect(p.reduceAnimations, true);
    expect(p.activeIconSkin, 'default');
    await getController().setLocaleCode('en');
    expect((await reload()).localeCode, 'en');
    await getController().setLocaleCode(null);
    expect((await reload()).localeCode, isNull);
  });

  test('all feed fields persist across controller recreation', () async {
    const value = FeedViewConfig(
        layoutType: FeedLayoutType.grid,
        columnCount: 4,
        cardSpacing: 9,
        cardPadding: 3,
        borderRadius: 14,
        hideBookmarked: true,
        hideViewed: true,
        showMediaBadges: false);
    await getController().setFeedConfig(value);
    expect(feedSettingsToJson((await reload()).feedConfig),
        feedSettingsToJson(value));
  });

  test('every NSFW blur mode persists across recreation and unrelated edits',
      () async {
    for (final mode in NsfwBlurMode.values) {
      await getController().setNsfwBlurMode(mode);
      await getController().setLocaleCode('en');
      expect(
          jsonDecode((await db.settingsDao.getSettings()).cacheSettingsJson)[
              'nsfwBlurMode'],
          mode.name);
      expect((await reload()).nsfwBlurMode, mode);
    }
    await db.settingsDao.updateSettings(const AppSettingsCompanion(
        cacheSettingsJson: Value('{"nsfwBlurMode":"unknown"}')));
    expect((await reload()).nsfwBlurMode, NsfwBlurMode.off);
  });

  test('all viewer fields persist across controller recreation', () async {
    const value = ViewerSettings(
        defaultQuality: ViewerQuality.original,
        swipeDirection: ViewerSwipeDirection.vertical,
        autoplayVideo: false,
        muteVideoByDefault: false,
        showOverlayInitially: false);
    await getController().setViewerSettings(value);
    expect(viewerSettingsToJson((await reload()).viewerSettings),
        viewerSettingsToJson(value));
  });

  test('all download fields persist across controller recreation', () async {
    const value = DownloadSettings(
        baseSubfolder: 'Synthetic',
        filenameTemplate: '{id}.{ext}',
        separateFolderPerProfile: false,
        skipExisting: false,
        wifiOnly: true,
        sidecarFormat: SidecarMetadataFormat.txt,
        maxConcurrentDownloads: 3,
        customDownloadTreeUri: 'content://synthetic.documents/tree/downloads',
        customDownloadTreeLabel: 'Synthetic Downloads');
    await getController().setDownloadSettings(value);
    expect(downloadSettingsToJson((await reload()).downloadSettings),
        downloadSettingsToJson(value));
    await getController().updateDownloads((v) => v.copyWith(wifiOnly: false));
    expect((await reload()).downloadSettings.customDownloadTreeUri,
        value.customDownloadTreeUri);
    await getController()
        .updateDownloads((v) => v.copyWith(clearCustomDownloadTree: true));
    final cleared = (await reload()).downloadSettings;
    expect(cleared.customDownloadTreeUri, isNull);
    expect(cleared.customDownloadTreeLabel, isNull);
  });

  test('RAM preferences persist every budget field', () async {
    const value = RamBudgetConfig(
        maxImageCacheEntries: 30,
        maxImageCacheBytes: 32 * 1024 * 1024,
        maxThumbnailDecodePx: 360,
        maxRetainedFeedPosts: 500,
        maxSessionSnapshotPosts: 24);
    await getController().setRamBudgetConfig(value);
    expect(ramSettingsToJson((await reload()).ramBudgetConfig),
        ramSettingsToJson(value));
  });

  test('serialized rapid edits preserve all fields and external active profile',
      () async {
    final server = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Synthetic',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://settings.example'));
    final profile = await db.profilesDao.insertProfile(
        ProfilesCompanion.insert(serverId: server, name: 'Synthetic'));
    await db.settingsDao.setActiveProfileId(profile);
    final controller = getController();
    await Future.wait([
      controller.setThemeMode(KitsuThemeMode.dark),
      controller.setLocaleCode('en'),
      controller.updateFeed(
          (v) => const FeedSettingsOverrides(columnCount: 3).applyTo(v)),
      controller.updateFeed(
          (v) => const FeedSettingsOverrides(hideViewed: true).applyTo(v)),
      controller.updateDownloads((v) => v.copyWith(wifiOnly: true)),
    ]);
    final p = await reload();
    expect(p.themeMode, KitsuThemeMode.dark);
    expect(p.localeCode, 'en');
    expect(p.feedConfig.columnCount, 3);
    expect(p.feedConfig.hideViewed, true);
    expect(p.downloadSettings.wifiOnly, true);
    expect(p.activeProfileId, profile);
    await getController().setActiveProfileId(null);
    expect((await reload()).activeProfileId, isNull);
  });

  test('external SettingsDao edits are watched including RAM preferences',
      () async {
    await changed(kitsuSettingsControllerProvider, () async {
      await db.settingsDao.updateSettings(const AppSettingsCompanion(
          themeMode: Value('light'),
          cacheSettingsJson: Value(
              '{"maxImageCacheEntries":12,"maxImageCacheBytes":1048576}')));
    }, (p) => p.themeMode == KitsuThemeMode.light);
    final budget = container
        .read(kitsuSettingsControllerProvider)
        .requireValue
        .ramBudgetConfig;
    expect(budget.maxImageCacheEntries, 12);
    expect(budget.maxImageCacheBytes, 1048576);
  });

  test('dynamic colors default safely and round trip without a schema change',
      () async {
    await getController().setUseDynamicColor(false);
    expect(
        jsonDecode((await db.settingsDao.getSettings()).cacheSettingsJson)[
            'useDynamicColor'],
        false);
    expect((await reload()).useDynamicColor, false);
    await getController().setUseDynamicColor(true);
    expect((await reload()).useDynamicColor, true);
    await db.settingsDao.updateSettings(const AppSettingsCompanion(
        cacheSettingsJson: Value('{"useDynamicColor":"bad"}')));
    expect((await reload()).useDynamicColor, true);
  });

  test(
      'switch values publish synchronously and never bounce during queued saves',
      () async {
    final dao = _ControlledSettingsDao(db)..gate = Completer<void>();
    container.dispose();
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      settingsDaoProvider.overrideWithValue(dao),
    ]);
    await container.read(kitsuSettingsControllerProvider.future);
    final controller = getController();
    final first =
        controller.updateViewer((v) => v.copyWith(autoplayVideo: false));
    expect(
        container
            .read(kitsuSettingsControllerProvider)
            .requireValue
            .viewerSettings
            .autoplayVideo,
        false);
    final second =
        controller.updateDownloads((v) => v.copyWith(wifiOnly: true));
    final third =
        controller.updateViewer((v) => v.copyWith(autoplayVideo: true));
    final seen = <bool>[];
    final sub = container.listen(
        kitsuSettingsControllerProvider,
        (_, value) =>
            seen.add(value.requireValue.viewerSettings.autoplayVideo));
    dao.gate!.complete();
    await Future.wait([first, second, third]);
    sub.close();
    expect(seen, everyElement(true));
    final p = await reload();
    expect(p.viewerSettings.autoplayVideo, true);
    expect(p.downloadSettings.wifiOnly, true);
  });

  test('failed save rolls back only its edit and preserves later queued edits',
      () async {
    final dao = _ControlledSettingsDao(db)
      ..gate = Completer<void>()
      ..failNext = true;
    container.dispose();
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      settingsDaoProvider.overrideWithValue(dao),
    ]);
    await container.read(kitsuSettingsControllerProvider.future);
    final first = getController().setUseDynamicColor(false);
    final failure = expectLater(first, throwsA(SettingsFailure.save));
    final second =
        getController().updateDownloads((v) => v.copyWith(wifiOnly: true));
    expect(
        container
            .read(kitsuSettingsControllerProvider)
            .requireValue
            .useDynamicColor,
        false);
    dao.gate!.complete();
    await failure;
    expect(
        container
            .read(kitsuSettingsControllerProvider)
            .requireValue
            .useDynamicColor,
        true);
    expect(
        container
            .read(kitsuSettingsControllerProvider)
            .requireValue
            .downloadSettings
            .wifiOnly,
        true);
    await second;
    final p = await reload();
    expect(p.useDynamicColor, true);
    expect(p.downloadSettings.wifiOnly, true);
  });

  test(
      'malformed stored fields fall back independently without losing valid ones',
      () async {
    await db.settingsDao.updateSettings(const AppSettingsCompanion(
        themeMode: Value('future-mode'),
        colorPalette: Value('future-palette'),
        localeCode: Value('xx'),
        feedSettingsJson:
            Value('{"columnCount":99,"hideViewed":true,"cardPadding":"bad"}'),
        viewerSettingsJson: Value('broken'),
        downloadSettingsJson: Value('[]'),
        cacheSettingsJson:
            Value('{"maxImageCacheBytes":-1,"reduceAnimations":true}')));
    final p = await reload();
    expect(p.themeMode, KitsuThemeMode.system);
    expect(p.colorPalette, KitsuColorPalette.foxOrange);
    expect(p.localeCode, isNull);
    expect(p.feedConfig.columnCount, 2);
    expect(p.feedConfig.hideViewed, true);
    expect(p.viewerSettings.defaultQuality, ViewerQuality.sample);
    expect(p.downloadSettings.maxConcurrentDownloads, 2);
    expect(p.ramBudgetConfig.maxImageCacheBytes, 80 * 1024 * 1024);
    expect(p.reduceAnimations, true);
  });

  test('writes preserve unrelated JSON fields and search settings', () async {
    await db.settingsDao.updateSettings(const AppSettingsCompanion(
        searchSettingsJson: Value('{"syntheticSearchFlag":true}'),
        cacheSettingsJson: Value('{"futureCacheField":42}'),
        feedSettingsJson: Value('{"futureFeedField":true}')));
    await getController().setThemeMode(KitsuThemeMode.light);
    final row = await db.settingsDao.getSettings();
    expect(jsonDecode(row.cacheSettingsJson)['futureCacheField'], 42);
    expect(jsonDecode(row.feedSettingsJson)['futureFeedField'], true);
    expect(row.searchSettingsJson, '{"syntheticSearchFlag":true}');
  });

  test('failed edit exposes typed failure and does not poison subsequent saves',
      () async {
    await expectLater(
        getController().updatePreferences((_) => throw StateError('synthetic')),
        throwsA(SettingsFailure.save));
    await getController().setThemeMode(KitsuThemeMode.dark);
    expect((await reload()).themeMode, KitsuThemeMode.dark);
  });

  test(
      'effective providers react to profile/server/global edits and reset/delete',
      () async {
    final server = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Synthetic',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://inheritance.example',
        extraConfigJson: const Value('{"engineFlag":true}')));
    final profile = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
        serverId: server,
        name: 'Synthetic',
        customSettingsJson: const Value('{"otherFlag":true}')));
    final store = container.read(settingsOverrideStoreProvider);
    await store.updateServer(
        server,
        (_) => const SettingsOverrideLayer(
            feed: FeedSettingsOverrides(columnCount: 3),
            viewer:
                ViewerSettingsOverrides(defaultQuality: ViewerQuality.original),
            download: DownloadSettingsOverrides(wifiOnly: true)));
    final feed = effectiveFeedConfigProvider(profile);
    final viewer = effectiveViewerSettingsProvider(profile);
    final downloads = effectiveDownloadSettingsProvider(profile);
    final subs = [
      container.listen(feed, (_, __) {}),
      container.listen(viewer, (_, __) {}),
      container.listen(downloads, (_, __) {})
    ];
    addTearDown(() {
      for (final sub in subs) {
        sub.close();
      }
    });
    expect((await container.read(feed.future)).columnCount, 3);
    expect((await container.read(viewer.future)).defaultQuality,
        ViewerQuality.original);
    expect((await container.read(downloads.future)).wifiOnly, true);
    await changed(
        feed,
        () => store.updateProfile(
            profile,
            (_) => const SettingsOverrideLayer(
                feed: FeedSettingsOverrides(columnCount: 4))),
        (v) => v.columnCount == 4);
    await changed(
        feed,
        () => store.updateProfile(
            profile, (layer) => layer.resetFeed(FeedSettingField.columnCount)),
        (v) => v.columnCount == 3);
    await changed(
        feed,
        () => store.updateServer(server, (layer) => layer.resetAll()),
        (v) => v.columnCount == 2);
    await changed(
        feed,
        () =>
            getController().setFeedConfig(const FeedViewConfig(columnCount: 4)),
        (v) => v.columnCount == 4);
    expect((await db.serversDao.getServerById(server))!.extraConfigJson,
        '{"engineFlag":true}');
    expect((await db.profilesDao.getProfileById(profile))!.customSettingsJson,
        '{"otherFlag":true}');
    await changed(feed, () async {
      await db.profilesDao.deleteProfile(profile);
    }, (v) => v.columnCount == 4);
    expect(
        (await container.read(effectiveFeedConfigProvider(null).future))
            .columnCount,
        4);
    expect(
        (await container.read(effectiveViewerSettingsProvider(9999).future))
            .defaultQuality,
        ViewerQuality.sample);
  });
}
