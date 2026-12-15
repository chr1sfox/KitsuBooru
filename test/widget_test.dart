import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kitsu/app/app.dart';
import 'package:kitsu/app/theme/kitsu_theme.dart';
import 'package:kitsu/app/theme/dynamic_color_service.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/security.dart';
import 'package:kitsu/features/backup_import/backup_import.dart';
import 'package:kitsu/features/booru_adapters/booru_adapters.dart';
import 'package:kitsu/features/feed/presentation/feed_screen.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/app/router/app_router.dart';
import 'package:kitsu/app/router/download_feedback.dart';
import 'features/feed/feed_test_support.dart';

class _TrackingSettingsImageCache extends ImageCache {
  int limitWrites = 0;
  @override
  set maximumSize(int value) {
    limitWrites++;
    super.maximumSize = value;
  }

  @override
  set maximumSizeBytes(int value) {
    limitWrites++;
    super.maximumSizeBytes = value;
  }
}

class _FakeBackupFilePicker implements BackupFilePicker {
  _FakeBackupFilePicker(this.result);

  PickedBackupFiles? result;

  @override
  Future<PickedBackupFiles?> pickBackupFiles() async => result;
}

Uint8List _buildSyntheticZipWithTrailingGarbage() {
  final archive = Archive();

  void addJson(String name, Object payload, {String trailing = ''}) {
    final bytes = utf8.encode('${jsonEncode(payload)}$trailing');
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  addJson('manifest.json', {
    'version': 1,
    'appVersion': '4.6.3',
    'exportDate': '2026-01-15T10:00:00.000Z',
    'sourceFiles': {
      'profiles': 'boorusama_profiles_test.json',
      'bookmarks': 'boorusama_bookmarks_test.json',
      'blacklisted_tags': 'boorusama_blacklisted_tags_test.json',
      'settings': 'boorusama_settings_test.json',
    },
    'failed': <String>[],
    'skipped': <String>[],
  });

  addJson(
    'boorusama_profiles_test.json',
    {
      'version': 1,
      'exportVersion': '4.6.3',
      'date': '2026-01-15T10:00:00.000Z',
      'data': [
        {
          'id': 1,
          'booruId': 21,
          'url': 'https://gelbooru.com/',
          'name': 'Synthetic Gelbooru',
          'login': 'synthetic_user_1',
          'apiKey': 'SYNTHETIC_API_KEY_DO_NOT_LOG',
          'blacklistedTags': {
            'combinationMode': 'merge',
            'blacklistedTags': '["guro"]',
            'enable': true,
          },
        },
      ],
    },
    trailing: 'CORRUPT_TAIL',
  );

  addJson('boorusama_bookmarks_test.json', {
    'version': 1,
    'exportVersion': '4.6.3',
    'date': '2026-01-15T10:00:00.000Z',
    'data': [
      {
        'id': 10,
        'booruId': 21,
        'sourceUrl': 'https://gelbooru.com/index.php?page=post&s=view&id=99001',
        'thumbnailUrl': 'https://img.example.test/thumb_99001.jpg',
        'md5': '0123456789abcdef0123456789abcdef',
        'tags': ['fox_ears', 'solo'],
        'format': '.png',
      },
    ],
  });

  addJson('boorusama_blacklisted_tags_test.json', {
    'version': 1,
    'exportVersion': '4.6.3',
    'date': '2026-01-15T10:00:00.000Z',
    'data': [
      {
        'id': 1,
        'name': 'gore',
        'isActive': true,
      },
    ],
  });

  addJson('boorusama_settings_test.json', {
    'version': 1,
    'exportVersion': '4.6.3',
    'date': '2026-01-15T10:00:00.000Z',
    'data': {
      'themeMode': 'amoledDark',
      'language': 'en-US',
      'currentBooruConfigId': 1,
    },
  });

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Future<void> _waitForStage(
  WidgetTester tester,
  ProviderContainer container,
  ImportStage expected,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (container.read(backupImportControllerProvider).stage != expected) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError(
        'Timed out waiting for $expected (current: '
        '${container.read(backupImportControllerProvider).stage})',
      );
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('selection follows the scrolling dock and tab changes restore it',
      (tester) async {
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    final app = (await tester.runAsync(() => FeedTestApp.create(
        adapter: WidgetTestAdapter(posts: syntheticPosts(50)))))!;
    addTearDown(app.close);
    await pumpTestApp(tester, app);
    await tester.runAsync(() => app.container
        .read(blacklistManagerControllerProvider.notifier)
        .addRule(const BlacklistTarget.global(), 'blocked_tag'));
    await flushUi(tester);
    final scroll = find.byKey(const Key('feed-scroll'));
    final nav = find.byType(NavigationBar);
    final dock = find.ancestor(of: nav, matching: find.byType(AnimatedSize));
    final opacity =
        find.ancestor(of: nav, matching: find.byType(AnimatedOpacity));
    final pointer = find.ancestor(
        of: dock,
        matching: find.byWidgetPredicate((widget) =>
            widget is IgnorePointer && widget.child is AnimatedSize));
    expect(tester.getSize(dock).height, greaterThan(0));
    expect(
        find.byKey(const Key('hidden-counter')).hitTestable(), findsOneWidget);

    await tester.drag(scroll, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.getSize(dock).height, 0);
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    expect(tester.widget<IgnorePointer>(pointer).ignoring, isTrue);
    expect(find.byKey(const Key('feed-search')).hitTestable(), findsNothing);
    expect(find.byKey(const Key('hidden-counter')).hitTestable(), findsNothing);
    expect(find.byKey(const Key('nav-feed')).hitTestable(), findsNothing);

    // A horizontal gesture must not reveal the dock while browsing artwork.
    UserScrollNotification(
      metrics: FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: 100,
          pixels: 50,
          viewportDimension: 100,
          axisDirection: AxisDirection.right,
          devicePixelRatio: 1),
      context: tester.element(scroll),
      direction: ScrollDirection.forward,
    ).dispatch(tester.element(scroll));
    await tester.pumpAndSettle();
    expect(tester.getSize(dock).height, 0);

    await tester.drag(scroll, const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(tester.getSize(dock).height, greaterThan(0));
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    expect(tester.widget<IgnorePointer>(pointer).ignoring, isFalse);
    expect(find.byKey(const Key('feed-search')).hitTestable(), findsOneWidget);
    expect(
        find.byKey(const Key('hidden-counter')).hitTestable(), findsOneWidget);

    await tester.longPress(find.byType(PostGridCard).hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    final selection = find.byKey(const Key('selection-bar'));
    expect(selection.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(selection).dy,
        lessThanOrEqualTo(tester.getTopLeft(nav).dy));
    expect(tester.getTopLeft(selection).dy,
        greaterThan(tester.getCenter(scroll).dy));
    final selectionTop = tester.getTopLeft(selection).dy;
    final safeBottom =
        (tester.view.physicalSize.height - tester.view.viewPadding.bottom) /
            tester.view.devicePixelRatio;
    await tester.drag(scroll, const Offset(0, -300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(selection.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(selection).dy, greaterThan(selectionTop));
    expect(tester.getBottomLeft(selection).dy, lessThan(safeBottom));
    await tester.pumpAndSettle();
    expect(selection.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(selection).dy, safeBottom);
    expect(find.byTooltip('Clear selection').hitTestable(), findsOneWidget);
    expect(tester.getSize(dock).height, 0);

    await tester.drag(scroll, const Offset(0, 80));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(selection.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(selection).dy, greaterThan(selectionTop));
    expect(tester.getBottomLeft(selection).dy, lessThan(safeBottom));
    await tester.pumpAndSettle();
    expect(selection.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(selection).dy, selectionTop);
    expect(tester.getRect(selection).bottom,
        lessThanOrEqualTo(tester.getRect(nav).top));

    await tester.drag(scroll, const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(tester.getSize(dock).height, 0);

    // Navigation can also change via routing while the dock is hidden.
    app.container.read(appRouterProvider).go(AppRoutes.bookmarks);
    await flushUi(tester);
    expect(tester.widget<NavigationBar>(nav).selectedIndex, 1);
    expect(tester.getSize(dock).height, greaterThan(0));
    expect(tester.widget<IgnorePointer>(pointer).ignoring, isFalse);
    expect(find.byKey(const Key('nav-feed')).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav-feed')));
    await flushUi(tester);
    expect(tester.widget<NavigationBar>(nav).selectedIndex, 0);
    expect(tester.getSize(dock).height, greaterThan(0));
  });

  testWidgets(
      'download feedback clears the visible dock and hidden gesture bar',
      (tester) async {
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    final app = (await tester.runAsync(() => FeedTestApp.create(
        adapter: WidgetTestAdapter(posts: syntheticPosts(50)))))!;
    addTearDown(app.close);
    await pumpTestApp(tester, app);
    final scroll = find.byKey(const Key('feed-scroll'));
    final context = tester.element(scroll);
    final nav = find.byType(NavigationBar);
    final snackSurface = find
        .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
        .first;
    final bottom = tester.getBottomLeft(find.byType(FeedScreen)).dy;

    showDownloadFeedback(context, 1);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(snackSurface),
        Offset(16, tester.getTopLeft(nav).dy - 12));

    await tester.drag(scroll, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-feed')).hitTestable(), findsNothing);
    final safeInset = 24 / tester.view.devicePixelRatio;
    expect(tester.getBottomLeft(snackSurface),
        Offset(16, bottom - safeInset - 12));

    showDownloadFeedback(context, 2);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(snackSurface),
        Offset(16, bottom - safeInset - 12));

    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    await tester.tap(find.byType(PostGridCard).hitTestable().first);
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('viewer-download')));
    await tester.pumpAndSettle();
    final viewerSnack = find.byType(SnackBar);
    expect(tester.widget<SnackBar>(viewerSnack).margin, viewerFeedbackMargin);
    expect(find.widgetWithText(SnackBarAction, 'Open'), findsOneWidget);
    await tester.tap(find.widgetWithText(SnackBarAction, 'Open'));
    await flushUi(tester);
    expect(
        app.container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        AppRoutes.downloads);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'non-theme edits leave MaterialApp and ThemeData intact; RAM limits listen by value',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final cache = _TrackingSettingsImageCache();
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      settingsImageCacheProvider.overrideWithValue(cache),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await tester.runAsync(() async {
      await container.read(kitsuSettingsControllerProvider.future);
      await container.read(activeProfileProvider.future);
    });
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: const KitsuApp()));
    await flushUi(tester);
    final before = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(cache.maximumSize, 150);
    expect(cache.maximumSizeBytes, 80 * 1024 * 1024);
    final initialWrites = cache.limitWrites;
    final controller = container.read(kitsuSettingsControllerProvider.notifier);
    await tester.runAsync(() async {
      await controller.updateViewer((v) => v.copyWith(autoplayVideo: false));
      await controller.updateDownloads((v) => v.copyWith(
          wifiOnly: true,
          skipExisting: false,
          sidecarFormat: SidecarMetadataFormat.json));
    });
    await flushUi(tester);
    expect(
        identical(tester.widget<MaterialApp>(find.byType(MaterialApp)), before),
        true);
    expect(cache.limitWrites, initialWrites);

    await tester.runAsync(() => controller.setRamBudgetConfig(
        const RamBudgetConfig(
            maxImageCacheEntries: 30, maxImageCacheBytes: 32 * 1024 * 1024)));
    await flushUi(tester);
    expect(cache.maximumSize, 30);
    expect(cache.maximumSizeBytes, 32 * 1024 * 1024);
    expect(cache.limitWrites, initialWrites + 2);
    expect(
        identical(tester.widget<MaterialApp>(find.byType(MaterialApp)), before),
        true);

    await tester.runAsync(() => controller.setLocaleCode('ru'));
    await flushUi(tester);
    final localized = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(localized.locale, const Locale('ru'));
    expect(identical(localized.theme, before.theme), true);
    expect(identical(localized.darkTheme, before.darkTheme), true);
  });

  testWidgets(
      'Material You applies wallpaper seed and toggles back to Kitsu palette',
      (tester) async {
    const palette = DynamicColorPalette(
        accent1: Color(0xFF536DFE),
        accent2: Color(0xFF625B71),
        accent3: Color(0xFF7D5260),
        neutral1: Color(0xFF605D62),
        neutral2: Color(0xFF625F69));
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      dynamicColorPaletteProvider.overrideWith((ref) async => palette),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await tester.runAsync(() async {
      await container.read(kitsuSettingsControllerProvider.future);
      await container.read(activeProfileProvider.future);
    });
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: const KitsuApp(locale: Locale('en'))));
    await flushUi(tester);
    expect(
        tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .theme!
            .colorScheme
            .primary,
        KitsuTheme.light(dynamicPalette: palette).colorScheme.primary);
    await tester.tap(find.byKey(const Key('nav-settings')));
    await flushUi(tester);
    expect(
        find.text('Colors from your wallpaper · Android 12+'), findsOneWidget);
    expect(find.text('Choose a palette to use Kitsu colors'), findsOneWidget);
    await tester.tap(find.byKey(const Key('useDynamicColor')));
    // The control responds before SQLite gets a chance to complete.
    expect(
        container
            .read(kitsuSettingsControllerProvider)
            .requireValue
            .useDynamicColor,
        false);
    await flushUi(tester);
    expect(
        tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .theme!
            .colorScheme
            .primary,
        KitsuTheme.light().colorScheme.primary);
    expect(find.text('Choose a palette to use Kitsu colors'), findsNothing);
  });

  testWidgets('KitsuApp boots with Material 3 and unified backup navigation',
      (tester) async {
    final app =
        (await tester.runAsync(() => FeedTestApp.create(withProfile: false)))!;
    addTearDown(app.close);
    await pumpTestApp(tester, app, language: 'en');

    expect(find.text('Kitsu'), findsWidgets);
    expect(find.text('Welcome to Kitsu'), findsOneWidget);
    expect(find.byKey(const Key('welcome-add-site')), findsOneWidget);
    expect(find.byKey(const Key('welcome-import')), findsOneWidget);
    await tester.tap(find.text('Add Site / Profile'));
    await flushUi(tester);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    app.container.read(appRouterProvider).pop();
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Add a profile manually, or restore a Kitsu or Boorusama backup.'),
        findsOneWidget);
    expect(find.text('Backup & Import'), findsOneWidget);
    expect(find.text('Kitsu (.kitsu.zip) & Boorusama (.zip, .json)'),
        findsOneWidget);

    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.theme?.useMaterial3, isTrue);
    expect(materialApp.darkTheme?.useMaterial3, isTrue);

    await tester.tap(find.byKey(const Key('welcome-import')));
    await tester.pumpAndSettle();

    expect(find.text('Restore backup'), findsOneWidget);
    expect(find.byKey(const Key('backup-select-file')), findsOneWidget);
  });

  testWidgets(
      'BackupImportScreen completes pick -> preview -> confirm -> report flow '
      'and persists data securely', (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final credentialStore = InMemorySecureCredentialStore();
    addTearDown(() async => db.close());

    final zipBytes = _buildSyntheticZipWithTrailingGarbage();
    final fakePicker = _FakeBackupFilePicker(
      PickedBackupFiles(
        inMemoryFiles: [
          NamedBackupBytes(
            fileName: 'synthetic_test_archive.zip',
            bytes: zipBytes,
          ),
        ],
      ),
    );

    final container = ProviderContainer(
      overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        secureCredentialStoreProvider.overrideWithValue(credentialStore),
        backupFilePickerProvider.overrideWithValue(fakePicker),
        booruAdapterForProfileProvider
            .overrideWith((ref, id) async => WidgetTestAdapter()),
      ],
    );
    addTearDown(container.dispose);

    await tester.runAsync(() => container.read(activeProfileProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const KitsuApp(locale: Locale('en')),
      ),
    );
    await tester.pumpAndSettle();

    // Navigate to /import.
    container.read(appRouterProvider).go(AppRoutes.importBackup);
    await tester.pumpAndSettle();

    // Trigger file pick -> preview.
    await tester.tap(find.text('Select Backup Files (.zip / .json)'));
    await _waitForStage(tester, container, ImportStage.previewReady);

    expect(find.text('Import Preview'), findsOneWidget);
    expect(find.text('4.6.3'), findsOneWidget);

    final warningFinder =
        find.textContaining('Recovered trailing corrupted bytes');
    await tester.scrollUntilVisible(warningFinder, 200);
    expect(warningFinder, findsOneWidget);

    // Scroll to Confirm button and tap it.
    final confirmFinder = find.text('Start Import');
    await tester.scrollUntilVisible(confirmFinder, 200);
    await tester.tap(confirmFinder);
    await _waitForStage(tester, container, ImportStage.completed);

    expect(find.text('Import Complete'), findsOneWidget);
    expect(find.text('1 created, 0 reused'), findsOneWidget);
    expect(find.text('1 imported, 0 duplicates skipped'), findsOneWidget);
    expect(find.text('2 imported, 0 duplicates skipped'), findsOneWidget);

    // Verify persistence and secret isolation.
    expect(await db.serversDao.countServers(), 1);
    expect(await db.profilesDao.countProfiles(), 1);
    expect(await db.bookmarksDao.countBookmarks(), 1);
    expect(credentialStore.length, 1);

    // Done returns directly to the live feed after importing a profile.
    final doneFinder = find.text('Done');
    await tester.scrollUntilVisible(doneFinder, 200);
    await tester.tap(doneFinder);
    await flushUi(tester);
    expect(find.text('Feed'), findsOneWidget);
  });

  testWidgets('BackupImportScreen shows localized error on corrupted archive',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final credentialStore = InMemorySecureCredentialStore();
    addTearDown(() async => db.close());

    final fakePicker = _FakeBackupFilePicker(
      PickedBackupFiles(
        inMemoryFiles: [
          NamedBackupBytes(
            fileName: 'broken_archive.zip',
            bytes: Uint8List.fromList(<int>[0x50, 0x4B, 0x00, 0x01, 0x02]),
          ),
        ],
      ),
    );

    final container = ProviderContainer(
      overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        secureCredentialStoreProvider.overrideWithValue(credentialStore),
        backupFilePickerProvider.overrideWithValue(fakePicker),
        booruAdapterForProfileProvider
            .overrideWith((ref, id) async => WidgetTestAdapter()),
      ],
    );
    addTearDown(container.dispose);

    await tester.runAsync(() => container.read(activeProfileProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const KitsuApp(locale: Locale('en')),
      ),
    );
    await tester.pumpAndSettle();

    container.read(appRouterProvider).go(AppRoutes.importBackup);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select Backup Files (.zip / .json)'));
    await _waitForStage(tester, container, ImportStage.failed);

    expect(find.text('Something went wrong'), findsOneWidget);
    expect(
      find.text('The selected .zip archive is invalid or corrupted.'),
      findsOneWidget,
    );
    expect(find.text('File: broken_archive.zip'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Select Backup Files (.zip / .json)'), findsOneWidget);
  });

  testWidgets('KitsuApp supports Russian localization on Home and /import',
      (tester) async {
    final app =
        (await tester.runAsync(() => FeedTestApp.create(withProfile: false)))!;
    addTearDown(app.close);
    await pumpTestApp(tester, app, language: 'ru');

    expect(find.text('Добро пожаловать в Kitsu'), findsOneWidget);
    expect(
        find.text(
            'Добавьте профиль вручную или восстановите резервную копию Kitsu или Boorusama.'),
        findsOneWidget);
    expect(find.text('Бэкап и импорт'), findsOneWidget);
    expect(find.text('Копии Kitsu (.kitsu.zip) и Boorusama (.zip, .json)'),
        findsOneWidget);

    await tester.tap(find.byKey(const Key('welcome-import')));
    await tester.pumpAndSettle();
    expect(find.text('Восстановить копию'), findsOneWidget);
    expect(find.byKey(const Key('backup-select-file')), findsOneWidget);

    app.container.read(appRouterProvider).go(AppRoutes.importBackup);
    await tester.pumpAndSettle();

    expect(find.text('Импорт из Boorusama'), findsOneWidget);
    expect(find.text('Выбрать файлы копии (.zip / .json)'), findsOneWidget);
  });

  testWidgets(
      'theme, palette and locale update live, survive reload and honor explicit locale',
      (tester) async {
    final app =
        (await tester.runAsync(() => FeedTestApp.create(withProfile: false)))!;
    addTearDown(app.close);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: app.container, child: const KitsuApp()));
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('nav-settings')));
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AMOLED').last);
    await flushUi(tester);
    final crimson = find.byKey(const Key('palette-swatch-crimson_fox'));
    await tester.ensureVisible(crimson);
    await tester.tap(crimson);
    await flushUi(tester);
    expect(
        app.container
            .read(kitsuSettingsControllerProvider)
            .requireValue
            .useDynamicColor,
        false);
    await tester.tap(find.byKey(const Key('language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Russian').last);
    await flushUi(tester);
    var material = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(material.locale, const Locale('ru'));
    expect(material.themeMode, ThemeMode.dark);
    expect(material.darkTheme!.colorScheme.surface, const Color(0xFF000000));
    expect(
        material.darkTheme!.colorScheme.primary,
        KitsuTheme.amoled(seedColor: KitsuColorPalette.crimsonFox.seedColor)
            .colorScheme
            .primary);
    expect(find.text('Настройки'), findsWidgets);

    final reloaded = ProviderContainer(
        overrides: [kitsuDatabaseProvider.overrideWithValue(app.db)]);
    addTearDown(reloaded.dispose);
    await tester
        .runAsync(() => reloaded.read(kitsuSettingsControllerProvider.future));
    await tester.pumpWidget(UncontrolledProviderScope(
        container: reloaded, child: const KitsuApp()));
    await flushUi(tester);
    material = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(material.locale, const Locale('ru'));
    expect(material.themeMode, ThemeMode.dark);
    expect(
        material.darkTheme!.colorScheme.primary,
        KitsuTheme.amoled(seedColor: KitsuColorPalette.crimsonFox.seedColor)
            .colorScheme
            .primary);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: reloaded, child: const KitsuApp(locale: Locale('en'))));
    await flushUi(tester);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).locale,
        const Locale('en'));
    expect(
        reloaded.read(kitsuSettingsControllerProvider).requireValue.localeCode,
        'ru');
  });

  test('every palette seeds light, dark and AMOLED themes', () {
    for (final palette in KitsuColorPalette.values) {
      for (final brightness in Brightness.values) {
        final theme = brightness == Brightness.light
            ? KitsuTheme.light(seedColor: palette.seedColor)
            : KitsuTheme.dark(seedColor: palette.seedColor);
        expect(
            theme.colorScheme.primary,
            ColorScheme.fromSeed(
                    seedColor: palette.seedColor, brightness: brightness)
                .primary);
      }
      expect(
          KitsuTheme.amoled(seedColor: palette.seedColor).colorScheme.primary,
          KitsuTheme.dark(seedColor: palette.seedColor).colorScheme.primary);
    }
  });

  test('KitsuTheme provides Light, Dark, and pure-black AMOLED themes', () {
    final light = KitsuTheme.light();
    final dark = KitsuTheme.dark();
    final amoled = KitsuTheme.amoled();

    expect(light.useMaterial3, isTrue);
    expect(light.colorScheme.brightness, Brightness.light);

    expect(dark.useMaterial3, isTrue);
    expect(dark.colorScheme.brightness, Brightness.dark);

    expect(amoled.useMaterial3, isTrue);
    expect(amoled.colorScheme.brightness, Brightness.dark);
    expect(amoled.colorScheme.surface, const Color(0xFF000000));
    expect(amoled.scaffoldBackgroundColor, const Color(0xFF000000));
  });

  testWidgets(
      'HomeScreen shows calm loading screen on cold start without flashing Welcome/Import until resolved to null',
      (tester) async {
    final completer = Completer<ProfileWithServer?>();
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() async => db.close());

    final container = ProviderContainer(
      overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        booruAdapterForProfileProvider
            .overrideWith((ref, id) async => WidgetTestAdapter()),
        activeProfileProvider.overrideWith(
          () => _ControlledActiveProfileController(() => completer.future),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const KitsuApp(locale: Locale('en')),
      ),
    );
    await tester.pump();

    // While loading initially, show calm themed spinner with ZERO Welcome/Import text.
    expect(find.byKey(const Key('home-loading')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Welcome to Kitsu'), findsNothing);
    expect(find.byKey(const Key('welcome-add-site')), findsNothing);
    expect(find.byKey(const Key('welcome-import')), findsNothing);

    // Resolving to null reveals Welcome screen cleanly.
    completer.complete(null);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-loading')), findsNothing);
    expect(find.text('Welcome to Kitsu'), findsOneWidget);
    expect(find.byKey(const Key('welcome-add-site')), findsOneWidget);
    expect(find.byKey(const Key('welcome-import')), findsOneWidget);
  });

  testWidgets(
      'HomeScreen keeps FeedScreen mounted during background activeProfileProvider reloads without flashing Welcome',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() async => db.close());

    final serverId = await tester.runAsync(() => db.serversDao.insertServer(
          ServersCompanion.insert(
            name: 'Synthetic site',
            apiType: BooruApiType.moebooru,
            baseUrl: 'https://synthetic.example.test',
          ),
        ));
    final profileId = await tester.runAsync(() => db.profilesDao.insertProfile(
          ProfilesCompanion.insert(
            serverId: serverId!,
            name: 'Synthetic profile',
          ),
        ));
    final server =
        await tester.runAsync(() => db.serversDao.getServerById(serverId!));
    final profile =
        await tester.runAsync(() => db.profilesDao.getProfileById(profileId!));
    final activeProfile = ProfileWithServer(
      profile: profile!,
      server: server!,
      alwaysIncludeTags: const [],
    );

    final reloadCompleter = Completer<ProfileWithServer?>();
    var step = 0;
    final reloadContainer = ProviderContainer(
      overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        booruAdapterForProfileProvider
            .overrideWith((ref, id) async => WidgetTestAdapter()),
        activeProfileProvider.overrideWith(
          () => _ControlledActiveProfileController(() {
            step++;
            return step == 1
                ? Future.value(activeProfile)
                : reloadCompleter.future;
          }),
        ),
      ],
    );
    addTearDown(reloadContainer.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: reloadContainer,
        child: const KitsuApp(locale: Locale('en')),
      ),
    );
    await flushUi(tester);
    expect(find.byType(FeedScreen), findsOneWidget);

    // Trigger background reload: previous profile remains rendered, never flashing Welcome or loading screen.
    reloadContainer.invalidate(activeProfileProvider);
    await tester.pump();
    expect(find.byType(FeedScreen), findsOneWidget);
    expect(find.byKey(const Key('home-loading')), findsNothing);
    expect(find.text('Welcome to Kitsu'), findsNothing);

    reloadCompleter.complete(activeProfile);
    await flushUi(tester);
    expect(find.byType(FeedScreen), findsOneWidget);
  });
}

class _ControlledActiveProfileController extends ActiveProfileController {
  _ControlledActiveProfileController(this._loader);

  final Future<ProfileWithServer?> Function() _loader;

  @override
  Future<ProfileWithServer?> build() => _loader();
}
