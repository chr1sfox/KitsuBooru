import '../../media_cache_test_support.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_test/flutter_test.dart' as flutter_test;
import 'package:kitsu/app/theme/kitsu_theme.dart';
import 'package:kitsu/app/router/app_router.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/bookmarks/bookmarks.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_media_refresh_service.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_url_utils.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';
import 'bookmarks_controller_test.dart' show FakeAdapter;
import '../feed/feed_test_support.dart';

const labels = BookmarksLabels(
    title: 'Bookmarks',
    all: 'All',
    sitesAndFolders: 'Sites & folders',
    allSites: 'All sites',
    folders: 'Folders',
    addFolder: 'Add folder',
    renameFolder: 'Rename folder',
    deleteFolder: 'Delete folder',
    cancel: 'Cancel',
    save: 'Save',
    search: 'Search',
    filters: 'Filters',
    profile: 'Profile',
    server: 'Server',
    sort: 'Sort',
    applyBlacklist: 'Blacklist',
    newest: 'Newest',
    oldest: 'Oldest',
    postIdDescending: 'ID descending',
    postIdAscending: 'ID ascending',
    move: 'Move',
    download: 'Download',
    delete: 'Delete',
    clear: 'Clear',
    selectAll: 'Select all',
    retry: 'Retry',
    authRequired: 'Auth required',
    rateLimited: 'Rate limited',
    unavailable: 'Unavailable',
    networkError: 'Network error',
    empty: 'Empty',
    loadMore: 'Load more',
    confirmDelete: 'Confirm delete');

void main() {
  void testWidgets(String description,
      Future<void> Function(flutter_test.WidgetTester tester) body) {
    flutter_test.testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      }
    });
  }

  late KitsuDatabase db;
  var fixtureClosed = false;
  late int profile;
  late int bookmark;
  setUp(() async {
    fixtureClosed = false;
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final server = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Test server',
        apiType: BooruApiType.sankaku,
        baseUrl: 'https://example.test'));
    profile = await db.profilesDao.insertProfile(
        ProfilesCompanion.insert(serverId: server, name: 'Test profile'));
    bookmark = await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(profileId: profile, postId: '123'));
  });
  tearDown(() async {
    if (!fixtureClosed) await db.close();
  });
  Widget app(
          {void Function(List<BookmarkEntry>)? download, ThemeData? theme}) =>
      ProviderScope(
          overrides: [
            kitsuDatabaseProvider.overrideWithValue(db),
            sankakuMediaRefreshServiceProvider.overrideWithValue(
                SankakuMediaRefreshService(
                    bookmarksDao: db.bookmarksDao,
                    adapterResolver: (_) async => FakeAdapter(404)))
          ],
          child: MaterialApp(
              theme: theme,
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: BookmarksScreen(
                  labels: labels,
                  onOpenBookmark: (_, __, ___, ____) => null,
                  onBulkDownload: download ?? (_) {})));

  testWidgets(
      'copy bookmark links respects selection order and skips missing or HTTP URLs',
      (tester) async {
    useNoIoMediaCache();
    const first = 'https://site.example.test/posts/1';
    const second = 'https://site.example.test/posts/2';
    Future<int> save(String id, String url) =>
        db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
            profileId: profile, postId: id, sourceUrl: Value(url)));
    final a = await save('1', first);
    final b = await save('2', second);
    final invalid = await save('3', 'http://site.example.test/posts/3');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final container =
        ProviderScope.containerOf(tester.element(find.byType(BookmarksScreen)));
    final controller = container.read(bookmarksControllerProvider.notifier);
    for (final id in [a, bookmark, invalid, b]) {
      controller.toggleSelection(id);
    }
    await tester.pumpAndSettle();
    final writes = recordClipboardWrites(tester);
    await tester.tap(find.byTooltip('Copy links'));
    await tester.pumpAndSettle();
    expect(writes, ['$first\n$second']);
    expect(find.text('Copied 2 links'), findsOneWidget);
    expect(find.byKey(const Key('selection-bar')), findsNothing);
  });

  testWidgets('Sankaku video uses image thumbnail and prefers webp to avif',
      (tester) async {
    useNoIoMediaCache();
    final saved = (await db.bookmarksDao.getBookmarkById(bookmark))!;
    final entry = BookmarkEntry(
        bookmark: saved.copyWith(
          cachedSampleUrl: const Value('https://example.test/video.mp4?x=1'),
          cachedThumbnailUrl: const Value('https://example.test/preview.jpg'),
        ),
        apiType: BooruApiType.sankaku,
        serverName: 'Sankaku',
        profileName: 'Test',
        folderIds: {});
    Widget tile(BookmarkEntry value) => MaterialApp(
        home: SizedBox(
            width: 200,
            height: 200,
            child: BookmarkScreenTile(
              entry: value,
              labels: labels,
              selected: false,
              onTap: () {},
              onLongPress: () {},
              onRetry: () {},
              onLoadError: () {},
            )));
    await tester.pumpWidget(tile(entry));
    expect(
        tester
            .widget<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .imageUrl,
        'https://example.test/preview.jpg');
    final imageEntry = BookmarkEntry(
        bookmark: saved.copyWith(
          cachedSampleUrl: const Value('https://example.test/sample.webp'),
          cachedThumbnailUrl: const Value('https://example.test/preview.avif'),
        ),
        apiType: BooruApiType.sankaku,
        serverName: 'Sankaku',
        profileName: 'Test',
        folderIds: {});
    await tester.pumpWidget(tile(imageEntry));
    expect(
        tester
            .widget<CachedNetworkImage>(find.byType(CachedNetworkImage))
            .imageUrl,
        'https://example.test/sample.webp');
  });

  testWidgets('expired and placeholder Sankaku URLs trigger one refresh',
      (tester) async {
    final saved = (await db.bookmarksDao.getBookmarkById(bookmark))!;
    final entry = BookmarkEntry(
        bookmark: saved.copyWith(
          cachedSampleUrl: const Value('https://example.test/sample.jpg?e=1'),
          cachedThumbnailUrl:
              const Value('https://example.test/default-preview.jpg'),
        ),
        apiType: BooruApiType.sankaku,
        serverName: 'Sankaku',
        profileName: 'Test',
        folderIds: {});
    var refreshes = 0;
    Widget tile() => MaterialApp(
        home: SizedBox(
            width: 200,
            height: 200,
            child: BookmarkScreenTile(
              entry: entry,
              labels: labels,
              selected: false,
              onTap: () {},
              onLongPress: () {},
              onRetry: () {},
              onLoadError: () => refreshes++,
            )));
    await tester.pumpWidget(tile());
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    expect(refreshes, 1);
    await tester.pumpWidget(tile());
    expect(refreshes, 1);
  });

  test('legacy Sankaku bookmark links normalize using the proper host',
      () async {
    final saved = (await db.bookmarksDao.getBookmarkById(bookmark))!;
    for (final path in ['/post/123', '/post/show/123']) {
      final entry = BookmarkEntry(
          bookmark:
              saved.copyWith(sourceUrl: Value('http://sankaku.app$path?old=1')),
          apiType: BooruApiType.sankaku,
          serverName: 'Sankaku',
          profileName: 'Test',
          folderIds: {});
      expect(entry.toBooruPost().sourceUrl, 'https://sankaku.app/posts/123');
    }
    final missing = BookmarkEntry(
        bookmark: saved,
        apiType: BooruApiType.sankaku,
        serverBaseUrl: 'https://beta.sankakucomplex.com',
        serverName: 'Sankaku',
        profileName: 'Test',
        folderIds: {});
    expect(missing.toBooruPost().sourceUrl,
        'https://beta.sankakucomplex.com/posts/123');
  });

  for (final (format, original, sample, tags, label, icon) in [
    (
      null,
      'https://example.test/clip.GIF?download=1',
      null,
      '[]',
      'GIF',
      Icons.gif_rounded
    ),
    (
      null,
      'https://example.test/clip.mp4?token=synthetic',
      null,
      '[]',
      'Video',
      Icons.play_arrow_rounded
    ),
    (
      '',
      null,
      'https://example.test/clip.WEBM?format=jpg',
      '[]',
      'Video',
      Icons.play_arrow_rounded
    ),
    (
      ' GIF ',
      'https://example.test/clip.jpg',
      null,
      '[]',
      'GIF',
      Icons.gif_rounded
    ),
    (
      null,
      'https://example.test/clip.MOV',
      null,
      '[]',
      'Video',
      Icons.play_arrow_rounded
    ),
    (
      null,
      'https://example.test/clip.jpg',
      null,
      '["ANIMATED_GIF"]',
      'Animated',
      Icons.motion_photos_on_rounded
    ),
  ]) {
    testWidgets(
        'bookmark and feed badges detect $label from $original / $sample / $format / $tags',
        (tester) async {
      useNoIoMediaCache();
      await (db.update(db.bookmarks)..where((t) => t.id.equals(bookmark)))
          .write(BookmarksCompanion(
        mediaFormat: Value(format),
        cachedOriginalUrl: Value(original),
        cachedSampleUrl: Value(sample),
        tagsJson: Value(tags),
      ));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      final tile =
          tester.widget<BookmarkScreenTile>(find.byType(BookmarkScreenTile));
      final badge = find.byKey(const Key('bookmark-media-badge'));
      expect(find.descendant(of: badge, matching: find.text(label)),
          findsOneWidget);
      expect(find.descendant(of: badge, matching: find.byIcon(icon)),
          findsOneWidget);
      final post = tile.entry.toBooruPost();
      expect(post.isVideo, label == 'Video');
      expect(post.isAnimated, label != 'Video');

      final container = ProviderScope.containerOf(
          tester.element(find.byType(BookmarksScreen)));
      await container
          .read(kitsuSettingsControllerProvider.notifier)
          .setFeedConfig(const FeedViewConfig(showMediaBadges: false));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bookmark-media-badge')), findsNothing);

      // Exercise adapter output without flags or an inferred mediaFormat.
      final rawPost = BooruPost(
          postId: post.postId,
          originalUrl: original,
          sampleUrl: sample,
          mediaFormat: format,
          tags: post.tags);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: SizedBox(
            width: 200,
            height: 200,
            child: PostGridCard(
              post: rawPost,
              profileId: profile,
              apiType: BooruApiType.danbooru,
              bookmarked: false,
              selected: false,
              onTap: () {},
              onLongPress: () {},
              onBookmark: () {},
            )),
      ));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(MediaTypeBadge), matching: find.text(label)),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(MediaTypeBadge), matching: find.byIcon(icon)),
          findsOneWidget);
    });
  }

  testWidgets('bookmark badge supports tiles without localization delegates',
      (tester) async {
    final entry = BookmarkEntry(
      bookmark: (await db.bookmarksDao.getBookmarkById(bookmark))!
          .copyWith(mediaFormat: const Value('mp4')),
      apiType: BooruApiType.danbooru,
      serverName: 'Synthetic site',
      profileName: 'Synthetic profile',
      folderIds: {},
    );
    await tester.pumpWidget(MaterialApp(
        home: SizedBox(
      width: 200,
      height: 200,
      child: BookmarkScreenTile(
          entry: entry,
          labels: labels,
          selected: false,
          onTap: () {},
          onLongPress: () {},
          onRetry: () {},
          onLoadError: () {}),
    )));
    expect(find.text('VIDEO'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'live table updates preserve loaded pages, selection, media and scroll',
      (tester) async {
    useNoIoMediaCache();
    await db.transaction(() async {
      for (var i = 0; i < 200; i++) {
        await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
            profileId: profile, postId: '${1000 + i}'));
      }
    });
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final container =
        ProviderScope.containerOf(tester.element(find.byType(BookmarksScreen)));
    final controller = container.read(bookmarksControllerProvider.notifier);
    BookmarksState current() =>
        container.read(bookmarksControllerProvider).requireValue;
    await controller.loadMore();
    await controller.loadMore();
    expect(current().entries, hasLength(180));
    final selected =
        current().entries.take(2).map((e) => e.bookmark.id).toSet();
    for (final id in selected) {
      controller.toggleSelection(id);
    }
    await controller.refreshExpiredMediaForBookmark(current().entries.first,
        forceRefresh: true);
    expect(current().media, isNotEmpty);
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(find
        .descendant(
            of: find.byKey(const Key('bookmarks-scroll')),
            matching: find.byType(Scrollable))
        .first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent * 0.65);
    await tester.pumpAndSettle();
    final cachedMedia = current().media;
    final offset = scroll.position.pixels;
    expect(offset, greaterThan(1000));
    final loadedIds = current().entries.map((e) => e.bookmark.id).toList();
    final emitted = <BookmarksState>[];
    final subscription =
        container.listen(bookmarksControllerProvider, (_, next) {
      if (next.hasValue) emitted.add(next.requireValue);
    });
    addTearDown(subscription.close);

    Future<void> waitForReload(bool Function() finished) async {
      for (var i = 0; i < 100 && !finished(); i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(finished(), isTrue);
      expect(emitted, isNotEmpty);
      expect(emitted.every((s) => s.entries.length == 180), isTrue);
      expect(current().offset, 180);
      expect(current().hasMore, isTrue);
      for (final item in cachedMedia.entries) {
        expect(current().media[item.key], same(item.value));
      }
      expect(scroll.position.pixels, closeTo(offset, 0.01));
      emitted.clear();
    }

    await db.profilesDao.updateProfileById(
        profile,
        const ProfilesCompanion(
            name: Value('Updated profile'),
            customSettingsJson: Value('{"synthetic":true}')));
    await waitForReload(
        () => current().entries.first.profileName == 'Updated profile');
    expect(current().entries.map((e) => e.bookmark.id), loadedIds);
    expect(current().selectedIds, selected);

    final inserted = await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(profileId: profile, postId: 'new-synthetic'));
    await waitForReload(() => current().entries.first.bookmark.id == inserted);
    expect(current().selectedIds, selected);
    await db.bookmarksDao.deleteBookmark(selected.first);
    await waitForReload(() => !current().selectedIds.contains(selected.first));
    expect(current().selectedIds, selected.difference({selected.first}));

    await controller.loadMore();
    expect(current().entries, hasLength(201));
    expect(current().offset, 201);
    expect(current().hasMore, isFalse);
    expect(current().entries.map((e) => e.bookmark.id).toSet(), hasLength(201));
  });

  testWidgets(
      'bookmark scroll survives tab switches and a viewer bookmark toggle',
      (tester) async {
    useNoIoMediaCache();
    // The full-app harness owns a database opened outside the fake async zone.
    await db.close();
    fixtureClosed = true;
    final h = (await tester.runAsync(FeedTestApp.create))!;
    addTearDown(h.close);
    await tester.runAsync(() => h.db.transaction(() async {
          for (var i = 0; i < 150; i++) {
            await h.db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
                profileId: h.profileId, postId: '${2000 + i}'));
          }
        }));
    await pumpTestApp(tester, h);
    final router = h.container.read(appRouterProvider);
    router.go(AppRoutes.bookmarks);
    await flushUi(tester);
    final controller = h.container.read(bookmarksControllerProvider.notifier);
    await tester.runAsync(controller.loadMore);
    await flushUi(tester);
    BookmarksState current() =>
        h.container.read(bookmarksControllerProvider).requireValue;
    expect(current().entries, hasLength(120));
    ScrollableState scroll() => tester.state<ScrollableState>(find
        .descendant(
            of: find.byKey(const Key('bookmarks-scroll')),
            matching: find.byType(Scrollable))
        .first);
    final scrollController = scroll().widget.controller;
    scroll().position.jumpTo(scroll().position.maxScrollExtent * 0.6);
    await tester.pumpAndSettle();
    final offset = scroll().position.pixels;
    expect(offset, greaterThan(1000));

    router.go(AppRoutes.home);
    await flushUi(tester);
    await tester.runAsync(() => h.db.profilesDao.updateProfileById(
        h.profileId,
        const ProfilesCompanion(
            customSettingsJson: Value('{"synthetic":true}'))));
    await flushUi(tester);
    router.go(AppRoutes.bookmarks);
    await flushUi(tester);
    expect(current().entries, hasLength(120));
    expect(scroll().widget.controller, same(scrollController));
    expect(scroll().position.pixels, closeTo(offset, 0.01));

    final tile = tester.widget<BookmarkScreenTile>(
        find.byType(BookmarkScreenTile).hitTestable().first);
    final screen = tester.widget<BookmarksScreen>(find.byType(BookmarksScreen));
    screen.onOpenBookmark(
        current().entries.map((e) => e.toBooruPost()).toList(),
        current().entries.indexOf(tile.entry),
        h.profileId,
        tile.entry.apiType);
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('viewer-bookmark')));
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await flushUi(tester);
    expect(current().entries, hasLength(120));
    expect(
        current().entries.any((e) => e.bookmark.id == tile.entry.bookmark.id),
        isFalse);
    expect(scroll().widget.controller, same(scrollController));
    expect(scroll().position.pixels, closeTo(offset, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme sheet title stays wide and add folder is tappable',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(theme: KitsuTheme.dark()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmark-folder-chip')));
    await tester.pumpAndSettle();

    final title = find.text(labels.sitesAndFolders);
    expect(tester.getSize(title).width, greaterThan(120));
    expect(tester.getSize(title).height, lessThan(40));
    expect(tester.takeException(), isNull);
    final add = find.byKey(const Key('bookmark-add-folder-button'));
    expect(add.hitTestable(), findsOneWidget);
    expect(tester.getSize(add).width, lessThan(200));
    expect(tester.getRect(add).center.dy,
        closeTo(tester.getRect(find.text(labels.folders)).center.dy, 1));
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(labels.addFolder), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters sheet has sort chips and blacklist without site pickers',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(theme: KitsuTheme.dark()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(labels.filters));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(find.text(labels.filters), findsOneWidget);
    expect(find.text(labels.profile), findsNothing);
    expect(find.text(labels.server), findsNothing);
    expect(find.byType(DropdownButtonFormField<int?>), findsNothing);
    expect(
        find.byType(DropdownButtonFormField<BookmarkSortMode>), findsNothing);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    expect(tester.getSize(sheet).height, lessThanOrEqualTo(844 * .78));
    expect(tester.widget<BottomSheet>(sheet).showDragHandle, isTrue);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(BookmarksScreen)));
    for (final mode in BookmarkSortMode.values) {
      final chip = find.byKey(Key('bookmarks-sort-${mode.name}'));
      expect(tester.widget<ChoiceChip>(chip).selected,
          mode == BookmarkSortMode.newestAdded);
    }
    for (final mode in [
      BookmarkSortMode.oldestAdded,
      BookmarkSortMode.postIdDesc,
      BookmarkSortMode.postIdAsc,
      BookmarkSortMode.newestAdded,
    ]) {
      final chip = find.byKey(Key('bookmarks-sort-${mode.name}'));
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
      expect(
          container
              .read(bookmarksControllerProvider)
              .requireValue
              .filter
              .sortMode,
          mode);
    }
    final blacklist = find.byKey(const Key('bookmarks-apply-blacklist'));
    expect(tester.widget<SwitchListTile>(blacklist).value, isFalse);
    await tester.tap(blacklist);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(blacklist).value, isTrue);
    expect(
        container
            .read(bookmarksControllerProvider)
            .requireValue
            .filter
            .applyBlacklist,
        isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'filter badge tracks nondefault sorting and blacklist application',
      (tester) async {
    await tester.pumpWidget(app(theme: KitsuTheme.dark()));
    await tester.pumpAndSettle();
    final badge = find.descendant(
        of: find.byTooltip(labels.filters), matching: find.byType(Badge));
    expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);

    await tester.tap(find.byTooltip(labels.filters));
    await tester.pumpAndSettle();
    for (final mode in [
      BookmarkSortMode.oldestAdded,
      BookmarkSortMode.postIdDesc,
      BookmarkSortMode.postIdAsc,
      BookmarkSortMode.newestAdded,
    ]) {
      await tester.tap(find.byKey(Key('bookmarks-sort-${mode.name}')));
      await tester.pumpAndSettle();
      expect(tester.widget<Badge>(badge).isLabelVisible,
          mode != BookmarkSortMode.newestAdded);
    }
    final blacklist = find.byKey(const Key('bookmarks-apply-blacklist'));
    await tester.tap(blacklist);
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
    await tester.tap(blacklist);
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('default folder pill hugs its All label and shows layers',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final pill = find.byKey(const Key('bookmark-folder-chip'));
    final chip = tester.widget<ActionChip>(pill);
    expect(
        find.descendant(of: pill, matching: find.text('All')), findsOneWidget);
    expect(
        find.descendant(of: pill, matching: find.byIcon(Icons.layers_rounded)),
        findsOneWidget);
    expect(
        find.descendant(
            of: pill, matching: find.byIcon(Icons.keyboard_arrow_down_rounded)),
        findsOneWidget);
    expect(find.descendant(of: pill, matching: find.byType(BookmarkSiteIcon)),
        findsNothing);
    expect(chip.backgroundColor, isNull);
    expect(chip.side, isNull);
    expect(chip.visualDensity, VisualDensity.compact);
    expect(chip.materialTapTargetSize, MaterialTapTargetSize.shrinkWrap);
    expect(tester.getSize(pill).width,
        lessThan(tester.view.physicalSize.width * .34));

    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(find.text('Sites & folders'), findsOneWidget);
    expect(find.text('Folders'), findsOneWidget);
    expect(find.byKey(const Key('bookmark-server-chip-all')), findsNothing);
    expect(
        tester
            .widget<ListTile>(
                find.byKey(const Key('bookmark-folder-option-all')))
            .selected,
        isTrue);
    expect(find.byKey(const Key('bookmark-add-folder-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'site icon and selected folder name share the compact header pill',
      (tester) async {
    useNoIoMediaCache();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final otherServer = await db.serversDao.insertServer(
        ServersCompanion.insert(
            name: 'Other site',
            apiType: BooruApiType.danbooru,
            baseUrl: 'https://other.example.test'));
    final folder = await db.bookmarksDao.upsertFolderByName(
        'A long synthetic folder name that must fit the pill');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final pill = find.byKey(const Key('bookmark-folder-chip'));
    await tester.tap(pill);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('bookmark-server-chip-$otherServer')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(
        find.descendant(of: pill, matching: find.text('All')), findsOneWidget);

    await tester.tap(pill);
    await tester.pumpAndSettle();
    final option = find.byKey(ValueKey('bookmark-folder-option-${folder.id}'));
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.descendant(of: pill, matching: find.text(folder.name)),
        findsOneWidget);
    final icon = tester.widget<BookmarkSiteIcon>(
        find.descendant(of: pill, matching: find.byType(BookmarkSiteIcon)));
    expect(icon.serverBaseUrl, 'https://other.example.test');
    expect(icon.apiType, BooruApiType.danbooru);
    final colors = Theme.of(tester.element(pill)).colorScheme;
    final chip = tester.widget<ActionChip>(pill);
    expect(chip.backgroundColor, colors.secondaryContainer);
    expect(chip.side, BorderSide(color: colors.primary.withOpacity(.45)));
    expect(tester.getSize(pill).width, lessThanOrEqualTo(390 * .34));
    expect(
        tester.getSize(find.byKey(const Key('bookmarks-search'))).height, 44);
    expect(tester.takeException(), isNull);

    // Clearing the site keeps the folder selected and restores the layers icon.
    await tester.tap(pill);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmark-server-chip-all')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: pill, matching: find.text(folder.name)),
        findsOneWidget);
    expect(
        find.descendant(of: pill, matching: find.byIcon(Icons.layers_rounded)),
        findsOneWidget);
    expect(tester.widget<ActionChip>(pill).backgroundColor,
        colors.secondaryContainer);
  });
  testWidgets('site selection preserves compatible profiles and clears others',
      (tester) async {
    useNoIoMediaCache();
    final otherServer = await db.serversDao.insertServer(
        ServersCompanion.insert(
            name: 'Other site',
            apiType: BooruApiType.danbooru,
            baseUrl: 'https://other.example.test'));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final container =
        ProviderScope.containerOf(tester.element(find.byType(BookmarksScreen)));
    final controller = container.read(bookmarksControllerProvider.notifier);
    final initial = container.read(bookmarksControllerProvider).requireValue;
    await controller
        .setFilter(initial.filter.copyWith(selectedProfileId: profile));
    await tester.pumpAndSettle();

    // Both the matching site and All sites retain the selected profile.
    for (final siteId in [
      initial.profiles.single.serverId,
      null,
      otherServer
    ]) {
      await tester.tap(find.byKey(const Key('bookmark-folder-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(siteId == null
          ? 'bookmark-server-chip-all'
          : 'bookmark-server-chip-$siteId')));
      await tester.pumpAndSettle();
      final filter =
          container.read(bookmarksControllerProvider).requireValue.filter;
      expect(filter.selectedServerId, siteId);
      expect(
          filter.selectedProfileId, siteId == otherServer ? isNull : profile);
      expect(find.byType(BottomSheet), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('long folder lists scroll within the sheet height limit',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    BookmarkFolder? last;
    for (var i = 0; i < 20; i++) {
      last = await db.bookmarksDao.upsertFolderByName('Folder $i');
    }
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmark-folder-chip')));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(BottomSheet)).height,
        lessThanOrEqualTo(844 * .78));
    final option = find.byKey(ValueKey('bookmark-folder-option-${last!.id}'));
    await tester.scrollUntilVisible(option, 300,
        scrollable: find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const Key('bookmark-folder-chip')),
            matching: find.text(last.name)),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'bookmark images use the stored server origin and no auth headers',
      (tester) async {
    useNoIoMediaCache();
    await db.bookmarksDao.updateCachedUrls(
        profileId: profile,
        postId: '123',
        thumbnailUrl: 'https://cdn.example.test/thumb.jpg');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final card =
        tester.widget<BookmarkScreenTile>(find.byType(BookmarkScreenTile));
    expect(card.entry.serverBaseUrl, 'https://example.test');
    final image = tester.widget<CachedNetworkImage>(find.byWidgetPredicate(
        (widget) =>
            widget is CachedNetworkImage &&
            widget.imageUrl.endsWith('thumb.jpg')));
    expect(image.httpHeaders!['Referer'], 'https://example.test/');
    expect(image.httpHeaders!['User-Agent'], isNotEmpty);
    expect(image.httpHeaders!.keys.map((k) => k.toLowerCase()),
        isNot(contains(anyOf('authorization', 'cookie'))));
  });

  for (final refreshed in [false, true]) {
    testWidgets(
        '${refreshed ? 'refreshed Sankaku' : 'Danbooru'} bookmarks prefer samples and fall back with correct cache variants',
        (tester) async {
      useNoIoMediaCache();
      await db.bookmarksDao.updateCachedUrls(
          profileId: profile,
          postId: '123',
          sampleUrl: 'https://cdn.example.test/sample.jpg',
          thumbnailUrl: 'https://cdn.example.test/thumb.jpg',
          originalUrl: 'https://cdn.example.test/original.jpg');
      final entry = BookmarkEntry(
        bookmark: (await db.bookmarksDao.getBookmarkById(bookmark))!,
        apiType: refreshed ? BooruApiType.sankaku : BooruApiType.danbooru,
        serverName: 'Synthetic site',
        profileName: 'Synthetic profile',
        folderIds: const {},
        serverBaseUrl: 'https://example.test',
      );
      await tester.pumpWidget(MaterialApp(
        home: SizedBox.square(
          dimension: 240,
          child: BookmarkScreenTile(
            entry: entry,
            labels: labels,
            selected: true,
            blurred: true,
            onTap: () {},
            onLongPress: () {},
            onRetry: () {},
            onLoadError: () {},
            media: refreshed
                ? BookmarkMediaState(
                    resolution: SankakuMediaResolution(
                      profileId: profile,
                      postId: '123',
                      status: SankakuMediaResolutionStatus.refreshed,
                      sampleUrl: 'https://cdn.example.test/fresh-sample.jpg',
                      thumbnailUrl: 'https://cdn.example.test/fresh-thumb.jpg',
                    ),
                  )
                : null,
          ),
        ),
      ));
      final tile = find.byType(BookmarkScreenTile);
      final images = find.descendant(
          of: tile,
          matching: find.byWidgetPredicate((widget) =>
              widget is CachedNetworkImage &&
              widget.imageUrl.endsWith('.jpg')));
      var image = tester.widget<CachedNetworkImage>(images);
      final candidates = [
        if (refreshed) ...[
          ('fresh-sample', MediaVariant.sample),
          ('fresh-thumb', MediaVariant.thumbnail),
        ],
        ('sample', MediaVariant.sample),
        ('thumb', MediaVariant.thumbnail),
        ('original', MediaVariant.original),
      ];
      for (var i = 0; i < candidates.length; i++) {
        final (name, variant) = candidates[i];
        expect(image.imageUrl, 'https://cdn.example.test/$name.jpg');
        expect(
            image.cacheKey,
            refreshed
                ? buildStableMediaCacheKey(
                    profileId: profile, postId: '123', variant: variant)
                : image.imageUrl);
        expect(image.memCacheWidth, lessThanOrEqualTo(1024));
        expect(image.memCacheHeight, isNull,
            reason: 'Every fallback must preserve the decoded aspect ratio');
        if (i < candidates.length - 1) {
          image = image.errorWidget!(tester.element(tile), image.imageUrl,
              StateError('Synthetic image failure')) as CachedNetworkImage;
        }
      }
      expect(find.byType(BookmarkSiteBadge), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(
          (tester.widget<Card>(find.byType(Card)).shape
                  as RoundedRectangleBorder)
              .borderRadius,
          BorderRadius.circular(14));
    });
  }

  testWidgets('site badges distinguish hosts and use public HTTPS favicons',
      (tester) async {
    useNoIoMediaCache();
    const sites = {
      'http://user:password@safebooru.donmai.us/path?token=secret': 'Safebooru',
      'https://danbooru.donmai.us': 'Danbooru',
      'https://gelbooru.com': 'Gelbooru',
      'https://rule34.xxx': 'Rule34',
    };
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Column(children: [
        for (final site in sites.keys)
          BookmarkSiteBadge(
              serverBaseUrl: site, apiType: BooruApiType.gelbooru),
      ])),
    ));
    for (final name in sites.values) {
      expect(find.text(name), findsOneWidget);
    }
    final images = tester
        .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
        .toList();
    expect(images.map((image) => image.imageUrl), [
      'https://safebooru.donmai.us/favicon.ico',
      'https://danbooru.donmai.us/favicon.ico',
      'https://gelbooru.com/favicon.ico',
      'https://rule34.xxx/favicon.ico',
    ]);
    for (final image in images) {
      expect(
          image.httpHeaders!.keys.map((key) => key.toLowerCase()),
          isNot(contains(
              anyOf('authorization', 'cookie', 'proxy-authorization'))));
      expect(image.httpHeaders!['Referer'],
          '${Uri.parse(image.imageUrl).origin}/');
      expect(image.memCacheWidth, 48);
      expect(image.memCacheHeight, 48);
    }
    expect(bookmarkFaviconUri('file:///etc/passwd'), isNull);
  });

  testWidgets('creates a folder and filters the grid', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmark-folder-chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmark-add-folder-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Cats');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmark-folder-chip')));
    await tester.pumpAndSettle();
    expect(find.text('Cats'), findsOneWidget);
    await tester.tap(find.text('Cats'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmarks-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'no match');
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await tester.pumpAndSettle();
    expect(find.text('Empty'), findsOneWidget);
  });

  testWidgets(
      'masonry preserves artwork shapes and reacts to feed display settings',
      (tester) async {
    useNoIoMediaCache();
    const dimensions = {
      '301': (500, 1000),
      '302': (1600, 1000),
      '303': (100, 2000),
      '304': (5000, 100),
    };
    for (final entry in dimensions.entries) {
      await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
        profileId: profile,
        postId: entry.key,
        width: Value(entry.value.$1.toDouble()),
        height: Value(entry.value.$2.toDouble()),
      ));
    }
    await db.settingsDao.updateSettings(const AppSettingsCompanion(
        feedSettingsJson: Value(
            '{"layoutType":"masonry","columnCount":3,"cardSpacing":10}')));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    final tiles = find.byType(BookmarkScreenTile);
    expect(tiles, findsNWidgets(5));
    final rects = <Rect>[];
    for (final element in tiles.evaluate()) {
      final tile = element.widget as BookmarkScreenTile;
      final rect = tester.getRect(find.byWidget(tile));
      final size = dimensions[tile.entry.bookmark.postId];
      final ratio = size == null ? 0.8 : (size.$1 / size.$2).clamp(0.45, 2.2);
      expect(rect.width / rect.height, closeTo(ratio, 0.001));
      rects.add(rect);
    }
    // Three columns, exact requested gaps, and an uneven next masonry row.
    expect(rects[1].left - rects[0].right, closeTo(10, 0.001));
    expect(rects[2].left - rects[1].right, closeTo(10, 0.001));
    expect(
        rects[3].top,
        closeTo(
            rects.take(3).map((r) => r.bottom).reduce((a, b) => a < b ? a : b) +
                10,
            0.001));

    final container =
        ProviderScope.containerOf(tester.element(find.byType(BookmarksScreen)));
    await container
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedConfig(const FeedViewConfig(
            layoutType: FeedLayoutType.grid, columnCount: 2, cardSpacing: 12));
    await tester.pumpAndSettle();
    final squares = tester.widgetList<BookmarkScreenTile>(tiles).toList();
    for (final tile in squares) {
      final size = tester.getSize(find.byWidget(tile));
      expect(size.width, closeTo(size.height, 0.001));
    }
    final first = tester.getRect(find.byWidget(squares[0]));
    final second = tester.getRect(find.byWidget(squares[1]));
    expect(second.left - first.right, closeTo(12, 0.001));
    final scroll = tester.state<ScrollableState>(find
        .descendant(
            of: find.byKey(const Key('bookmarks-scroll')),
            matching: find.byType(Scrollable))
        .first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final last = tester.getRect(find.byWidgetPredicate((widget) =>
        widget is BookmarkScreenTile && widget.entry.bookmark.postId == '123'));
    final viewport = tester.getRect(find.byKey(const Key('bookmarks-scroll')));
    expect(viewport.bottom - last.bottom, closeTo(108, 0.001));
  });

  testWidgets(
      'compact chrome hides, floats back, and pins bulk actions on a phone',
      (tester) async {
    useNoIoMediaCache();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final server = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Other site',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://other.example.test'));
    await db.profilesDao.insertProfile(
        ProfilesCompanion.insert(serverId: server, name: 'Other profile'));
    for (var i = 0; i < 80; i++) {
      await db.bookmarksDao.insertBookmark(
          BookmarksCompanion.insert(profileId: profile, postId: '${1000 + i}'));
    }
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('bookmarks-search'));
    final pill = find.byKey(const Key('bookmark-folder-chip'));
    final header = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
    expect(find.byType(BookmarkServersBar), findsNothing);
    expect(find.byKey(const Key('bookmark-servers-bar')), findsNothing);
    expect(header.bottom, isNull);
    expect(header.toolbarHeight, 56);
    expect(header.titleSpacing, 8);
    expect(header.floating, isTrue);
    expect(header.snap, isTrue);
    expect(header.pinned, isFalse);
    expect(header.primary, isFalse);
    expect(header.automaticallyImplyLeading, isFalse);
    expect(tester.getRect(search).center.dy, tester.getRect(pill).center.dy);
    expect(pill.hitTestable(), findsOneWidget);
    expect(search.hitTestable(), findsOneWidget);

    final scroll = find.byKey(const Key('bookmarks-scroll'));
    await tester.drag(scroll, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(search.hitTestable(), findsNothing);
    expect(pill.hitTestable(), findsNothing);
    // A slight reverse scroll restores all browsing controls.
    await tester.drag(scroll, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(search.hitTestable(), findsOneWidget);
    expect(pill.hitTestable(), findsOneWidget);

    await tester.drag(scroll, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(search.hitTestable(), findsNothing);
    await tester.longPress(find.byType(BookmarkScreenTile).hitTestable().first);
    await tester.pumpAndSettle();
    expect(find.text('Remove from bookmarks'), findsOneWidget);
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Download'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Download').hitTestable(), findsOneWidget);
    expect(search.hitTestable(), findsNothing);
    final bar = find.byKey(const Key('selection-bar'));
    expect(tester.getTopLeft(bar).dy, greaterThan(tester.getCenter(scroll).dy));
    await tester.drag(scroll, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Download').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('selection moves to a folder and invokes download',
      (tester) async {
    final folder = await db.bookmarksDao.upsertFolderByName('Cats');
    List<BookmarkEntry>? downloaded;
    await tester.pumpWidget(app(download: (entries) => downloaded = entries));
    await tester.pumpAndSettle();
    await tester.longPress(find.byType(BookmarkScreenTile));
    await tester.pumpAndSettle();
    expect(find.text('Remove from bookmarks'), findsOneWidget);
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    await tester.tap(find.byTooltip('Download'));
    expect(downloaded!.single.bookmark.id, bookmark);
    await tester.pumpAndSettle();
    expect(find.text('Added to downloads: 1'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Move'));
    expect(find.byTooltip('Move').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Move'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cats').last);
    await tester.pumpAndSettle();
    expect((await db.bookmarksDao.getBookmarksInFolder(folder.id)).single.id,
        bookmark);
  });
  testWidgets('unavailable badge retains local bookmark', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Unavailable'), findsOneWidget);
    expect(await db.bookmarksDao.getBookmarkById(bookmark), isNotNull);
  });

  testWidgets('compact unavailable tile keeps badge and retry accessible',
      (tester) async {
    useNoIoMediaCache();
    final entry = BookmarkEntry(
      bookmark: (await db.bookmarksDao.getBookmarkById(bookmark))!,
      apiType: BooruApiType.sankaku,
      serverName: 'Synthetic site',
      serverBaseUrl: 'https://example.test',
      profileName: 'Test',
      folderIds: const {},
    );
    var retries = 0;
    var refreshes = 0;
    Widget tile(BookmarkMediaState? media) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 200,
              height: 110,
              child: BookmarkScreenTile(
                entry: entry,
                labels: labels,
                selected: false,
                media: media,
                onTap: () {},
                onLongPress: () {},
                onRetry: () => retries++,
                onLoadError: () => refreshes++,
              ),
            ),
          ),
        );
    await tester.pumpWidget(tile(null));
    expect(refreshes, 1);
    await tester.pumpWidget(tile(BookmarkMediaState(
      resolution: SankakuMediaResolution(
        profileId: profile,
        postId: '123',
        status: SankakuMediaResolutionStatus.deletedOrUnavailable,
      ),
    )));
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
    final card = tester.getRect(find.byType(Card));
    final badge = tester.getRect(find.byType(BookmarkSiteBadge));
    expect(card.bottom - badge.bottom, inInclusiveRange(0, 10));
    await tester.tap(find.byTooltip('Retry'));
    expect(retries, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(tile(null));
    expect(refreshes, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unified sheet filters bookmarks by server after live updates',
      (tester) async {
    useNoIoMediaCache();
    // A single site needs no site selection section.
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bookmark-servers-bar')), findsNothing);

    // Add a second server + profile + bookmarks; live table updates surface it.
    final gelbooruServer = await db.serversDao.insertServer(
        ServersCompanion.insert(
            name: 'gelbooru.com',
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://gelbooru.example'));
    final gelbooruProfile = await db.profilesDao.insertProfile(
        ProfilesCompanion.insert(serverId: gelbooruServer, name: 'Gel'));
    await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(profileId: gelbooruProfile, postId: '201'));
    await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(profileId: gelbooruProfile, postId: '202'));

    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();

    expect(find.byType(BookmarkServersBar), findsNothing);
    expect(find.byType(BookmarkScreenTile), findsNWidgets(3));
    await tester.tap(find.byKey(const Key('bookmark-folder-chip')));
    await tester.pumpAndSettle();
    final allSites = find.byKey(const Key('bookmark-server-chip-all'));
    final gelbooru =
        find.byKey(ValueKey('bookmark-server-chip-$gelbooruServer'));
    expect(find.descendant(of: allSites, matching: find.text('All sites')),
        findsOneWidget);
    expect(find.descendant(of: allSites, matching: find.text('3')),
        findsOneWidget);
    expect(
        find.descendant(of: gelbooru, matching: find.text('gelbooru.example')),
        findsOneWidget);
    expect(find.descendant(of: gelbooru, matching: find.text('2')),
        findsOneWidget);
    expect(tester.widget<ListTile>(allSites).selected, isTrue);

    // Selecting a site closes the sheet and filters the grid.
    await tester.tap(gelbooru);
    await tester.pumpAndSettle();
    expect(find.byType(BookmarkScreenTile), findsNWidgets(2));

    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(find.byKey(const Key('bookmark-folder-chip')));
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(gelbooru).selected, isTrue);
    expect(
        find.descendant(
            of: gelbooru, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    // All sites clears the site filter back to all three bookmarks.
    await tester.tap(find.byKey(const Key('bookmark-server-chip-all')));
    await tester.pumpAndSettle();
    expect(find.byType(BookmarkScreenTile), findsNWidgets(3));
  });

  testWidgets(
      'tag chip search composer suggests local bookmark tags and filters with negation',
      (tester) async {
    await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
        profileId: profile,
        postId: '301',
        tagsJson: const Value('["cat_ears","blue_eyes"]')));
    await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
        profileId: profile,
        postId: '302',
        tagsJson: const Value('["cat_ears","red_eyes"]')));

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byType(BookmarkScreenTile), findsNWidgets(3));

    // Open Boorusama-style tag chip composer from Bookmarks search pill.
    await tester.tap(find.byKey(const Key('bookmarks-search')));
    await tester.pumpAndSettle();

    // Pick positive tag `cat_ears` from local suggestions.
    await tester.enterText(find.byKey(const Key('tag-composer-input')), 'cat');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tag-suggestion-cat_ears')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-chip-cat_ears')), findsOneWidget);

    // Exclude `red_eyes` using the `-` button on the suggestion row.
    await tester.enterText(find.byKey(const Key('tag-composer-input')), 'red');
    await tester.pumpAndSettle();
    final redTile = find.byKey(const ValueKey('tag-suggestion-red_eyes'));
    await tester.tap(find.descendant(
        of: redTile, matching: find.byIcon(Icons.remove_rounded)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-chip--red_eyes')), findsOneWidget);

    // Confirm search -> only post 301 matches `cat_ears -red_eyes`.
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await tester.pumpAndSettle();
    expect(find.text('cat_ears -red_eyes'), findsOneWidget);
    final cards = tester
        .widgetList<BookmarkScreenTile>(find.byType(BookmarkScreenTile))
        .toList();
    expect(cards.map((c) => c.entry.bookmark.postId), ['301']);

    // Clear search -> all 3 bookmarks return.
    await tester.tap(find.byKey(const Key('bookmarks-search-clear')));
    await tester.pumpAndSettle();
    expect(find.byType(BookmarkScreenTile), findsNWidgets(3));
  });

  testWidgets(
      'non-Sankaku bookmark controller refreshes failed media via adapter and persists to SQLite',
      (tester) async {
    useNoIoMediaCache();
    final db2 = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db2.close);
    final srv = await db2.serversDao.insertServer(ServersCompanion.insert(
      name: 'Danbooru',
      baseUrl: 'https://danbooru.donmai.us',
      apiType: BooruApiType.danbooru,
    ));
    final prof = await db2.profilesDao.insertProfile(ProfilesCompanion.insert(
      serverId: srv,
      name: 'Default',
    ));
    final bId = await db2.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
      profileId: prof,
      postId: '501',
      tagsJson: const Value('["1girl"]'),
      cachedThumbnailUrl:
          const Value('https://cdn.example.test/old-501-thumb.jpg'),
      cachedSampleUrl:
          const Value('https://cdn.example.test/old-501-sample.jpg'),
      cachedOriginalUrl:
          const Value('https://cdn.example.test/old-501-orig.jpg'),
    ));
    final adapter = _FixedRefreshAdapter(const RefreshedPostMedia(
      postId: '501',
      thumbnailUrl: 'https://cdn.example.test/new-501-thumb.jpg',
      sampleUrl: 'https://cdn.example.test/new-501-sample.jpg',
      originalUrl: 'https://cdn.example.test/new-501-orig.png',
    ));
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db2),
      booruAdapterForProfileProvider.overrideWith((ref, id) async => adapter),
      bookmarkMediaCacheEvictorProvider.overrideWithValue((_) async {}),
    ]);
    addTearDown(container.dispose);

    final initial = await container.read(bookmarksControllerProvider.future);
    expect(initial.entries, hasLength(1));

    await container
        .read(bookmarksControllerProvider.notifier)
        .refreshExpiredMediaForBookmark(initial.entries.first,
            afterLoadError: true);

    expect(adapter.refreshCalls, 1);
    final updatedRow = await db2.bookmarksDao.getBookmarkById(bId);
    expect(updatedRow!.cachedSampleUrl,
        'https://cdn.example.test/new-501-sample.jpg');
    final latest = container.read(bookmarksControllerProvider).requireValue;
    expect(latest.media[(prof, '501')]?.resolution?.isSuccess, isTrue);
    expect(latest.entries.first.bookmark.cachedThumbnailUrl,
        'https://cdn.example.test/new-501-thumb.jpg');
  });
}

class _FixedRefreshAdapter extends FakeAdapter {
  _FixedRefreshAdapter(this.media) : super(200);
  final RefreshedPostMedia media;
  int refreshCalls = 0;

  @override
  Future<RefreshedPostMedia> refreshPostMedia(String postId,
      {cancelToken}) async {
    refreshCalls++;
    return media;
  }
}
