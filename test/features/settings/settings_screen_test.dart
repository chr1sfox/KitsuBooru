import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/features/downloads/downloads.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

class _CacheService extends StorageCacheService {
  int clears = 0;
  int? lastEnforcedLimit;
  bool fail = false;
  Completer<void>? clearing;
  @override
  Future<int> approximateDiskCacheBytes() async => clears == 0 ? 4096 : 0;
  @override
  Future<int> enforceDiskCacheLimit(int maxBytes) async {
    lastEnforcedLimit = maxBytes;
    return 0;
  }

  @override
  Future<void> clearImageCaches() async {
    clears++;
    if (fail) throw StateError('synthetic private platform detail');
    await clearing?.future;
  }
}

final _labels = SettingsLabels(
    text: (key) => 'localized:${key.name}',
    formatBytes: (bytes) => 'localized:bytes:$bytes');

void main() {
  late KitsuDatabase db;
  late ProviderContainer container;
  late _CacheService cache;
  late List<String> navigation;
  late InMemoryMediaStoreBridge bridge;

  Future<void> mount(WidgetTester tester, {bool customAbout = true}) async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    cache = _CacheService();
    navigation = [];
    bridge = InMemoryMediaStoreBridge();
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      storageCacheServiceProvider.overrideWithValue(cache),
      settingsImageCacheProvider.overrideWithValue(ImageCache()),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
    ]);
    await tester
        .runAsync(() => container.read(kitsuSettingsControllerProvider.future));
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: ThemeData(useMaterial3: true),
            home: SettingsScreen(
              labels: _labels,
              onManageSitesAndProfiles: () => navigation.add('profiles'),
              onBlacklists: () => navigation.add('blacklists'),
              onBackupImport: () => navigation.add('backup'),
              onAbout: customAbout ? () => navigation.add('about') : null,
            ))));
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.runAsync(db.close);
    });
  }

  Future<void> visible(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.scrollUntilVisible(finder, 250,
        scrollable: find.byType(Scrollable).first, maxScrolls: 50);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> select(WidgetTester tester, String key, String label) async {
    await visible(tester, key);
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.runAsync(() async {
      // Real Drift I/O runs outside Flutter's fake async clock.
      await Future<void>.delayed(const Duration(milliseconds: 25));
    });
    await tester.pumpAndSettle();
  }

  Future<void> toggle(WidgetTester tester, String key) async {
    await visible(tester, key);
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    });
    await tester.pumpAndSettle();
  }

  KitsuAppPreferences current() =>
      container.read(kitsuSettingsControllerProvider).requireValue;

  testWidgets('theme and palette choices persist and language resets to system',
      (tester) async {
    await mount(tester);
    await select(tester, 'theme', 'localized:amoled');
    expect(current().themeMode, KitsuThemeMode.amoled);
    await toggle(tester, 'palette-swatch-sunset_coral');
    expect(current().colorPalette, KitsuColorPalette.sunsetCoral);
    expect(current().useDynamicColor, false);
    await select(tester, 'language', 'localized:russian');
    expect(current().localeCode, 'ru');
    await select(tester, 'language', 'localized:system');
    expect(current().localeCode, isNull);
    await toggle(tester, 'reduceAnimations');
    expect(current().reduceAnimations, true);
    final row = await tester.runAsync(db.settingsDao.getSettings);
    expect(row!.themeMode, 'amoled');
    expect(row.colorPalette, 'sunset_coral');
    expect(row.localeCode, isNull);
  });

  testWidgets('feed columns layout and visibility switches persist',
      (tester) async {
    await mount(tester);
    await select(tester, 'layout', 'localized:grid');
    await select(tester, 'columns', '4');
    await toggle(tester, 'hideBookmarked');
    await toggle(tester, 'hideViewed');
    await toggle(tester, 'showMediaBadges');
    final feed = current().feedConfig;
    expect(feed.layoutType, FeedLayoutType.grid);
    expect(feed.columnCount, 4);
    expect(feed.hideBookmarked, true);
    expect(feed.hideViewed, true);
    expect(feed.showMediaBadges, false);
  });

  testWidgets('unified color selector switches Material You and Kitsu swatches',
      (tester) async {
    await mount(tester);
    bool selected(KitsuColorPalette palette) => tester
        .widget<ChoiceChip>(
            find.byKey(ValueKey('palette-swatch-${palette.storageKey}')))
        .selected;
    expect(find.byKey(const ValueKey('palette')), findsNothing);
    expect(find.byKey(const ValueKey('useDynamicColor')), findsOneWidget);
    expect(current().useDynamicColor, true);
    for (final palette in KitsuColorPalette.values) {
      expect(selected(palette), false);
    }

    await toggle(tester, 'palette-swatch-sunset_coral');
    expect(current().useDynamicColor, false);
    expect(current().colorPalette, KitsuColorPalette.sunsetCoral);
    expect(selected(KitsuColorPalette.sunsetCoral), true);
    await toggle(tester, 'useDynamicColor');
    expect(current().useDynamicColor, true);
    expect(selected(KitsuColorPalette.sunsetCoral), false);
    await toggle(tester, 'palette-swatch-fox_orange');
    expect(current().useDynamicColor, false);
    expect(current().colorPalette, KitsuColorPalette.foxOrange);
    expect(selected(KitsuColorPalette.foxOrange), true);
    expect(selected(KitsuColorPalette.sunsetCoral), false);
    final row = await tester.runAsync(db.settingsDao.getSettings);
    final saved = KitsuAppPreferences.fromAppSetting(row!);
    expect(saved.useDynamicColor, false);
    expect(saved.colorPalette, KitsuColorPalette.foxOrange);
  });

  testWidgets('NSFW blur choices save and update the Settings subtitle',
      (tester) async {
    await mount(tester);
    for (final entry in {
      NsfwBlurMode.explicitOnly: 'Blur 18+ (Explicit)',
      NsfwBlurMode.questionableAndExplicit: 'Blur Questionable & 18+',
      NsfwBlurMode.off: 'Off',
    }.entries) {
      await select(tester, 'nsfwBlurMode', entry.value);
      expect(current().nsfwBlurMode, entry.key);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('nsfwBlurMode')),
              matching: find.text(entry.value)),
          findsOneWidget);
      final row = await tester.runAsync(db.settingsDao.getSettings);
      expect(KitsuAppPreferences.fromAppSetting(row!).nsfwBlurMode, entry.key);
    }
  });

  testWidgets(
      'folder picker saves SAF selection, cancel retains it and reset clears it',
      (tester) async {
    await mount(tester);
    const folder = DownloadFolderSelection(
        uri: 'content://synthetic.documents/tree/downloads',
        displayName: 'Synthetic Downloads');
    bridge.folderSelection = folder;
    await toggle(tester, 'customDownloadFolder');
    expect(current().downloadSettings.customDownloadTreeUri, folder.uri);
    expect(
        current().downloadSettings.customDownloadTreeLabel, folder.displayName);
    expect(find.textContaining(folder.displayName), findsOneWidget);
    var row = await tester.runAsync(db.settingsDao.getSettings);
    expect(
        KitsuAppPreferences.fromAppSetting(row!)
            .downloadSettings
            .customDownloadTreeUri,
        folder.uri);

    bridge.folderSelection = null;
    await toggle(tester, 'customDownloadFolder');
    expect(current().downloadSettings.customDownloadTreeUri, folder.uri);
    await toggle(tester, 'resetDownloadFolder');
    expect(current().downloadSettings.customDownloadTreeUri, isNull);
    expect(current().downloadSettings.customDownloadTreeLabel, isNull);
    expect(find.byKey(const ValueKey('resetDownloadFolder')), findsNothing);
    row = await tester.runAsync(db.settingsDao.getSettings);
    expect(
        KitsuAppPreferences.fromAppSetting(row!)
            .downloadSettings
            .customDownloadTreeUri,
        isNull);
  });

  testWidgets('filename editor chips update preview and save the template',
      (tester) async {
    await mount(tester);
    await visible(tester, 'filenameTemplate');
    await tester.tap(find.byKey(const ValueKey('filenameTemplate')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('filenamePreview')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('filenameTemplateInput')),
        'custom_{id}.{ext}');
    await tester.pump();
    expect(find.text('custom_12698557.jpg'), findsOneWidget);
    tester
        .widget<TextField>(find.byKey(const ValueKey('filenameTemplateInput')))
        .controller!
        .selection = const TextSelection(baseOffset: 7, extentOffset: 11);
    await tester
        .ensureVisible(find.byKey(const ValueKey('filename-token-artist')));
    await tester.tap(find.byKey(const ValueKey('filename-token-artist')));
    await tester.pump();
    expect(find.text('custom_sample_artist.jpg'), findsOneWidget);
    await tester.tap(find.text('localized:save'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    });
    await tester.pumpAndSettle();
    expect(
        current().downloadSettings.filenameTemplate, 'custom_{artist}.{ext}');
    final row = await tester.runAsync(db.settingsDao.getSettings);
    expect(
        KitsuAppPreferences.fromAppSetting(row!)
            .downloadSettings
            .filenameTemplate,
        'custom_{artist}.{ext}');
  });

  testWidgets('viewer swipe quality and video options persist', (tester) async {
    await mount(tester);
    await select(tester, 'defaultQuality', 'localized:original');
    await select(tester, 'swipeDirection', 'localized:vertical');
    await toggle(tester, 'autoplayVideo');
    await toggle(tester, 'muteVideoByDefault');
    await toggle(tester, 'showOverlayInitially');
    final viewer = current().viewerSettings;
    expect(viewer.defaultQuality, ViewerQuality.original);
    expect(viewer.swipeDirection, ViewerSwipeDirection.vertical);
    expect(viewer.autoplayVideo, false);
    expect(viewer.muteVideoByDefault, false);
    expect(viewer.showOverlayInitially, false);
  });

  testWidgets('Wi-Fi only and sidecar selection persist', (tester) async {
    await mount(tester);
    await toggle(tester, 'wifiOnly');
    await select(tester, 'sidecarMetadata', 'localized:json');
    expect(current().downloadSettings.wifiOnly, true);
    expect(
        current().downloadSettings.sidecarFormat, SidecarMetadataFormat.json);
  });

  testWidgets('subfolder text editor saves and cancel preserves filename',
      (tester) async {
    await mount(tester);
    await visible(tester, 'subfolder');
    await tester.tap(find.byKey(const ValueKey('subfolder')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'SyntheticFolder');
    await tester.tap(find.text('localized:save'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    });
    await tester.pumpAndSettle();
    expect(current().downloadSettings.baseSubfolder, 'SyntheticFolder');
    await visible(tester, 'filenameTemplate');
    await tester.tap(find.byKey(const ValueKey('filenameTemplate')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '{id}.{ext}');
    await tester.tap(find.text('localized:cancel'));
    await tester.pumpAndSettle();
    expect(
        current().downloadSettings.filenameTemplate, '{site}_{id}_{md5}.{ext}');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'clear cache displays size, disables while clearing and preserves DB',
      (tester) async {
    await mount(tester);
    final before = await tester.runAsync(db.settingsDao.getSettings);
    cache.clearing = Completer<void>();
    await visible(tester, 'clearImageCache');
    expect(find.text('localized:bytes:4096'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clearImageCache')));
    await tester.pump();
    expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('clearImageCache')))
            .enabled,
        false);
    expect(cache.clears, 1);
    cache.clearing!.complete();
    await tester.pumpAndSettle();
    expect(find.text('localized:bytes:0'), findsOneWidget);
    expect(find.text('localized:cacheCleared'), findsOneWidget);
    final after = await tester.runAsync(db.settingsDao.getSettings);
    expect(after!.toJson(), before!.toJson());
  });

  testWidgets('cache failure uses localized message and re-enables button',
      (tester) async {
    await mount(tester);
    cache.fail = true;
    await visible(tester, 'clearImageCache');
    await tester.tap(find.byKey(const ValueKey('clearImageCache')));
    await tester.pumpAndSettle();
    expect(find.text('localized:cacheError'), findsOneWidget);
    expect(find.textContaining('synthetic private'), findsNothing);
    expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('clearImageCache')))
            .enabled,
        true);
  });

  testWidgets('RAM and disk cache selectors persist and trim disk cache',
      (tester) async {
    await mount(tester);
    await select(tester, 'diskCacheLimit', 'localized:bytes:1073741824');
    expect(current().maxDiskCacheBytes, 1024 * 1024 * 1024);
    expect(cache.lastEnforcedLimit, 1024 * 1024 * 1024);

    await select(tester, 'ramCacheLimit', 'localized:bytes:33554432');
    expect(current().ramBudgetConfig.maxImageCacheBytes, 32 * 1024 * 1024);
    await select(tester, 'ramCacheLimit', 'localized:bytes:536870912');
    expect(current().ramBudgetConfig.maxImageCacheBytes, 512 * 1024 * 1024);
    final row = await tester.runAsync(db.settingsDao.getSettings);
    final saved = KitsuAppPreferences.fromAppSetting(row!);
    expect(saved.maxDiskCacheBytes, 1024 * 1024 * 1024);
    expect(saved.ramBudgetConfig.maxImageCacheBytes, 512 * 1024 * 1024);
  });

  testWidgets('quick links invoke each router callback', (tester) async {
    await mount(tester);
    for (final key in [
      'manageSitesAndProfiles',
      'blacklists',
      'kitsuBackup',
      'about'
    ]) {
      await visible(tester, key);
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    expect(navigation, ['profiles', 'blacklists', 'backup', 'about']);
    expect(find.byKey(const ValueKey('backupImport')), findsNothing);
    expect(find.text('Backup & Import'), findsOneWidget);
    expect(find.text('1.0.0-rc.4+4'), findsOneWidget);
  });

  testWidgets('gesture choices persist and preserve other preferences',
      (tester) async {
    await mount(tester);
    expect(current().feedLongPressAction, FeedLongPressAction.menu);
    await select(tester, 'feedLongPressAction', 'Toggle bookmark');
    await select(tester, 'feedBookmarkButtonMode', 'Saved only');
    await select(tester, 'viewerLongPressAction', 'Post info & tags');
    expect(current().feedLongPressAction, FeedLongPressAction.bookmark);
    expect(current().feedBookmarkButtonMode,
        FeedBookmarkButtonMode.bookmarkedOnly);
    expect(current().viewerLongPressAction, ViewerLongPressAction.info);
    final row = await tester.runAsync(db.settingsDao.getSettings);
    final saved = KitsuAppPreferences.fromAppSetting(row!);
    expect(saved.feedLongPressAction, FeedLongPressAction.bookmark);
    expect(saved.feedBookmarkButtonMode, FeedBookmarkButtonMode.bookmarkedOnly);
    expect(saved.viewerLongPressAction, ViewerLongPressAction.info);
  });

  testWidgets('default About includes app version and opens licenses',
      (tester) async {
    await mount(tester, customAbout: false);
    await visible(tester, 'about');
    await tester.tap(find.byKey(const ValueKey('about')));
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsOneWidget);
    expect(find.text('localized:applicationName'), findsOneWidget);
    expect(find.text('1.0.0-rc.4+4'), findsWidgets);
    await tester.tap(find.text('View licenses'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });

  testWidgets('all settings trailing chevrons align on the same right edge',
      (tester) async {
    await mount(tester);
    final rightEdges = <double>[];
    final scrollable = find.byType(Scrollable).first;
    for (final key in [
      'theme',
      'nsfwBlurMode',
      'layout',
      'customDownloadFolder',
      'subfolder',
      'diskCacheLimit',
      'clearImageCache',
      'ramCacheLimit',
      'manageSitesAndProfiles',
      'kitsuBackup',
      'about',
    ]) {
      final tile = find.byKey(ValueKey(key));
      await tester.scrollUntilVisible(tile, 250,
          scrollable: scrollable, maxScrolls: 50);
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      final chevron = find.descendant(
        of: tile,
        matching: find.byIcon(Icons.chevron_right_rounded),
      );
      expect(chevron, findsOneWidget, reason: 'Expected chevron on $key');
      rightEdges.add(tester.getRect(chevron).right);
    }
    final expectedRight = rightEdges.first;
    for (final right in rightEdges) {
      expect(right, closeTo(expectedRight, 0.01));
    }
  });
}
