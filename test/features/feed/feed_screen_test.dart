import 'dart:async';
import '../../media_cache_test_support.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:drift/native.dart';
import 'package:kitsu/app/router/app_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/booru_adapters/booru_adapters.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/search/presentation/tag_search_composer.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/features/viewer/viewer.dart';
import 'package:kitsu/features/bookmarks/bookmarks.dart';
import 'package:kitsu/features/downloads/downloads.dart';
import 'package:kitsu/features/feed/providers/feed_actions_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/feed/presentation/grid_scroll_position.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';
import 'feed_test_support.dart';
import 'package:kitsu/features/feed/presentation/post_quick_actions_sheet.dart';
import 'package:kitsu/features/viewer/presentation/viewer_info_sheet.dart';

class _Links extends Fake implements ViewerExternalActions {
  String? opened;
  @override
  Future<void> openExternalUrl(String url) async {
    opened = url;
  }
}

class _Queue extends DownloadQueueController {
  @override
  DownloadQueueState build() => const DownloadQueueState();
  void publish(List<DownloadStatus> statuses) {
    final now = DateTime.now();
    state = DownloadQueueState(tasks: [
      for (final (index, status) in statuses.indexed)
        DownloadTaskItem(
            taskId: '$index',
            profileId: 1,
            profileName: 'Profile',
            siteName: 'Site',
            postId: '$index',
            mediaUrl: 'https://example.test/$index.jpg',
            targetSubfolder: '',
            fileName: '$index.jpg',
            status: status,
            createdAt: now,
            updatedAt: now)
    ]);
  }
}

void main() {
  setUp(useNoIoMediaCache);

  testWidgets('grid image priority respects engine, density and quality',
      (tester) async {
    const thumb = 'https://cdn.example.test/thumb.jpg';
    const sample = 'https://cdn.example.test/sample.jpg';
    const original = 'https://cdn.example.test/original.png';
    const twoColumnMediumUrls = {
      BooruApiType.danbooru: thumb,
      BooruApiType.zerochan: thumb,
      BooruApiType.sankaku: thumb,
      BooruApiType.gelbooru: sample,
      BooruApiType.gelbooruV2: sample,
      BooruApiType.e621: sample,
      BooruApiType.moebooru: sample,
      BooruApiType.shimmie2: sample,
    };
    for (final entry in twoColumnMediumUrls.entries) {
      for (final (quality, columns, firstUrl) in [
        (GridThumbnailQuality.low, 2, thumb),
        (GridThumbnailQuality.medium, 2, entry.value),
        (GridThumbnailQuality.high, 2, entry.value),
        (GridThumbnailQuality.medium, 3, thumb),
        (GridThumbnailQuality.high, 4, thumb),
      ]) {
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SizedBox(
            width: 200,
            height: 200,
            child: PostGridCard(
              post: const BooruPost(
                  postId: '1',
                  thumbnailUrl: thumb,
                  sampleUrl: sample,
                  originalUrl: original),
              profileId: 1,
              apiType: entry.key,
              thumbnailQuality: quality,
              columnCount: columns,
              bookmarked: false,
              selected: false,
              onTap: () {},
              onLongPress: () {},
              onBookmark: () {},
            ),
          ),
        ));
        final image =
            tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
        final reason = '${entry.key} $quality $columns columns';
        expect(image.imageUrl, firstUrl, reason: reason);
        final context = tester.element(find.byType(CachedNetworkImage));
        final fallback = image.errorWidget!(context, firstUrl, Exception())
            as CachedNetworkImage;
        expect(fallback.imageUrl, firstUrl == thumb ? sample : thumb,
            reason: reason);
        final last =
            fallback.errorWidget!(context, fallback.imageUrl, Exception())
                as CachedNetworkImage;
        expect(last.imageUrl, original, reason: reason);
      }
    }
  });

  Future<FeedTestApp> boot(WidgetTester tester,
      {WidgetTestAdapter? adapter,
      List<Override> overrides = const [],
      String language = 'en',
      List<String> alwaysTags = const []}) async {
    final app = (await tester.runAsync(() => FeedTestApp.create(
        adapter: adapter, overrides: overrides, alwaysTags: alwaysTags)))!;
    addTearDown(app.close);
    await pumpTestApp(tester, app, language: language);
    return app;
  }

  testWidgets(
      'filters show all supported sorts and select oldest on the root navigator',
      (tester) async {
    final app = await boot(tester, adapter: _AllSortsAdapter());
    final feedContext = tester.element(find.byKey(const Key('filter-display')));
    final rootNavigator = Navigator.of(feedContext, rootNavigator: true);
    expect(Navigator.of(feedContext), isNot(same(rootNavigator)));

    await tester.tap(find.byKey(const Key('filter-display')));
    await tester.pumpAndSettle();
    final sheetContext = tester.element(find.byType(BottomSheet));
    expect(ModalRoute.of(sheetContext)!.navigator, same(rootNavigator));
    expect(find.byKey(const Key('nav-feed')).hitTestable(), findsNothing);
    for (final sort in PostSortOrder.values) {
      expect(find.byKey(Key('feed-sort-${sort.name}')), findsOneWidget);
    }
    final oldest = find.byKey(const Key('feed-sort-oldest'));
    expect(find.descendant(of: oldest, matching: find.text('Oldest')),
        findsOneWidget);
    await tester.ensureVisible(oldest);
    await tester.tap(oldest);
    await flushUi(tester);
    expect(app.adapter.requests.last.sortOrder, PostSortOrder.oldest);
    expect(tester.widget<ChoiceChip>(oldest).selected, isTrue);
    expect(
        app.container
            .read(profileSearchControllerProvider(app.profileId))
            .requireValue
            .sortOrder,
        PostSortOrder.oldest);

    await tester.drag(find.byType(BottomSheet), const Offset(0, -180));
    await tester.pumpAndSettle();
    final dock = find.ancestor(
        of: find.byType(NavigationBar), matching: find.byType(AnimatedSize));
    expect(tester.getSize(dock).height, greaterThan(0));
    app.container.read(appRouterProvider).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav-feed')).hitTestable(), findsOneWidget);
  });

  for (final layout in FeedLayoutType.values) {
    testWidgets(
        'viewer return reveals a distant $layout card only after swiping',
        (tester) async {
      final app = await boot(tester,
          adapter: WidgetTestAdapter(posts: syntheticPosts(90)));
      await tester.runAsync(() => app.container
          .read(kitsuSettingsControllerProvider.notifier)
          .setFeedConfig(FeedViewConfig(layoutType: layout, columnCount: 2)));
      await flushUi(tester);
      final scroll = tester
          .widget<CustomScrollView>(find.byKey(const Key('feed-scroll')))
          .controller!;
      scroll.jumpTo(820);
      await tester.pumpAndSettle();
      final before = scroll.offset;
      final visibleCard = find.byType(PostGridCard).hitTestable().first;
      await tester.tap(visibleCard);
      await flushUi(tester);
      await tester.tap(find.byKey(const Key('viewer-close')));
      await flushUi(tester);
      expect(scroll.offset, before);

      final target = find.byKey(const Key('post-940'));
      expect(target, findsNothing);
      await tester.tap(visibleCard);
      await flushUi(tester);
      tester
          .widget<PageView>(find.byKey(const Key('viewer-pages')))
          .controller!
          .jumpToPage(60);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await flushUi(tester);
      expect(target.hitTestable(), findsOneWidget);
      expect(scroll.offset, greaterThan(before));
      await tester.pumpWidget(const SizedBox.shrink());
      await flushUi(tester);
      await tester.pump(Duration.zero);
    });
  }

  testWidgets(
      'display settings persist and four tabs preserve Feed scroll and query',
      (tester) async {
    final app = await boot(tester,
        adapter: WidgetTestAdapter(posts: syntheticPosts(50)));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const Key('hidden-counter')), findsNothing);
    final grid =
        tester.widget<SliverGrid>(find.byKey(const Key('masonry-feed')));
    expect(grid.gridDelegate, isA<MasonrySliverGridDelegate>());
    await tester.tap(find.byKey(const Key('filter-display')));
    await tester.pumpAndSettle();
    final sheetScrollable = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('layout-grid')),
      200,
      scrollable: sheetScrollable,
    );
    await tester.tap(find.byKey(const Key('layout-grid')));
    await flushUi(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('columns-4')),
      200,
      scrollable: sheetScrollable,
    );
    await tester.tap(find.byKey(const Key('columns-4')));
    await flushUi(tester);
    app.container.read(appRouterProvider).pop();
    await tester.pumpAndSettle();
    final regularGrid =
        tester.widget<SliverGrid>(find.byKey(const Key('regular-feed')));
    expect(
        (regularGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount,
        4);
    final scrollView =
        tester.widget<CustomScrollView>(find.byKey(const Key('feed-scroll')));
    await tester.tap(find.byKey(const Key('feed-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'raw_tag');
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await flushUi(tester);
    scrollView.controller!.jumpTo(400);
    await tester.pumpAndSettle();
    final controller = app.controller;
    final requests = app.adapter.requests.length;
    for (final tab in ['bookmarks', 'downloads', 'settings']) {
      await tester.tap(find.byKey(Key('nav-$tab')));
      await flushUi(tester);
      expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          ['feed', 'bookmarks', 'downloads', 'settings'].indexOf(tab));
    }
    await tester.tap(find.byKey(const Key('nav-feed')));
    await flushUi(tester);
    expect(app.controller, same(controller));
    expect(scrollView.controller!.offset, 400);
    await tester.drag(
        find.byKey(const Key('feed-scroll')), const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(const Key('feed-search')),
            matching: find.text('raw_tag')),
        findsOneWidget);
    expect(app.adapter.requests.length, requests);
    final config = await tester.runAsync(() =>
        app.container.read(effectiveFeedConfigProvider(app.profileId).future));
    expect(config!.layoutType, FeedLayoutType.grid);
    expect(config.columnCount, 4);
  });

  testWidgets(
      'tag chip composer debounces autocomplete, picks multiple chips, warns without truncating, and clears cleanly',
      (tester) async {
    final app = await boot(tester);
    final initialCalls = app.adapter.requests.length;
    await tester.tap(find.byKey(const Key('feed-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('tag-composer-input')), 'fo');
    await tester.pump(const Duration(milliseconds: 299));
    expect(app.adapter.prefixes, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await flushUi(tester);
    expect(app.adapter.prefixes, ['fo']);
    expect(find.text('fox_ears'), findsOneWidget);
    expect(find.textContaining('fox_alias ? fox_ears'), findsOneWidget);
    expect(find.text('123'), findsOneWidget);
    // Picking excluded suggestion adds chip, clears input, and keeps composer open without searching yet.
    await tester.tap(find.byTooltip('Exclude tag'));
    await flushUi(tester);
    expect(find.byKey(const ValueKey('tag-chip--fox_ears')), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('tag-composer-input')))
            .controller!
            .text,
        isEmpty);
    expect(app.adapter.requests.length, initialCalls);
    // Entering more tags shows tag-limit warning without truncating.
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'one two');
    await tester.pump();
    expect(find.textContaining('3 tags exceed'), findsOneWidget);
    // Keyboard submit executes raw tokens as one query.
    await tester.showKeyboard(find.byKey(const Key('tag-composer-input')));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await flushUi(tester);
    expect(app.adapter.requests.length, initialCalls + 1);
    expect(app.adapter.requests.last.tags, ['-fox_ears', 'one', 'two']);
    expect(
        find.descendant(
            of: find.byKey(const Key('feed-search')),
            matching: find.text('-fox_ears one two')),
        findsOneWidget);
    // Quick clear button clears query in one tap.
    await tester.tap(find.byKey(const Key('feed-search-clear')));
    await flushUi(tester);
    expect(app.adapter.requests.last.tags, isEmpty);
    expect(find.byKey(const Key('feed-search-clear')), findsNothing);
    await tester.tap(find.byKey(const Key('filter-display')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feed-sort-score')), findsOneWidget);
    expect(find.byKey(const Key('feed-sort-oldest')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('feed-sort-score')));
    await tester.tap(find.byKey(const Key('feed-sort-score')));
    await flushUi(tester);
    expect(app.adapter.requests.last.sortOrder, PostSortOrder.score);
    await tester.ensureVisible(find.byKey(const Key('feed-rating-sensitive')));
    await tester.tap(find.byKey(const Key('feed-rating-sensitive')));
    await flushUi(tester);
    expect(app.adapter.requests.last.ratingFilter, PostRating.sensitive);
    expect(find.text('Oldest'), findsNothing);
  });

  testWidgets(
      'blacklist edits re-filter raw posts and keep controller/scroll; bypass and reveal do not fetch',
      (tester) async {
    final app = await boot(tester,
        adapter: WidgetTestAdapter(posts: syntheticPosts(50)));
    expect(find.byKey(const Key('hidden-counter')), findsNothing);
    final controller = app.controller;
    final scrollView =
        tester.widget<CustomScrollView>(find.byKey(const Key('feed-scroll')));
    scrollView.controller!.jumpTo(400);
    await tester.pumpAndSettle();
    final calls = app.adapter.requests.length;
    await tester.runAsync(() => app.container
        .read(blacklistManagerControllerProvider.notifier)
        .addRule(const BlacklistTarget.global(), 'blocked_tag'));
    await flushUi(tester);
    expect(app.controller, same(controller));
    expect(app.state.rawPosts.length, 50);
    expect(app.state.uniqueHiddenCount, 1);
    expect(app.state.visiblePosts.length, 49);
    expect(scrollView.controller!.offset, 400);
    // Reveal the floating header before opening its filters after scrolling.
    await tester.drag(
        find.byKey(const Key('feed-scroll')), const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(find.text('Hidden: 1'), findsOneWidget);
    expect(find.byKey(const Key('hidden-counter')), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter-display')));
    await tester.pumpAndSettle();
    final sheetScrollable = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('blacklist-reveal')),
      200,
      scrollable: sheetScrollable,
    );
    await tester.ensureVisible(find.byKey(const Key('blacklist-reveal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('blacklist-reveal')));
    await tester.pumpAndSettle();
    expect(app.state.isShowingHidden, isTrue);
    await tester.scrollUntilVisible(
      find.byKey(const Key('blacklist-bypass')),
      200,
      scrollable: sheetScrollable,
    );
    await tester.ensureVisible(find.byKey(const Key('blacklist-bypass')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('blacklist-bypass')));
    await flushUi(tester);
    expect(app.state.visiblePosts.length, 50);
    expect(app.state.uniqueHiddenCount, 1);
    expect(app.adapter.requests.length, calls);
    await tester.ensureVisible(find.byKey(const Key('blacklist-bypass')));
    await tester.tap(find.byKey(const Key('blacklist-bypass')));
    await flushUi(tester);
    await tester.ensureVisible(find.byKey(const Key('blacklist-reveal')));
    await tester.tap(find.byKey(const Key('blacklist-reveal')));
    await tester.pumpAndSettle();
    expect(app.state.visiblePosts.length, 49);
    expect(app.state.isShowingHidden, isFalse);
  });

  testWidgets(
      'feed images use configured public media headers without credentials',
      (tester) async {
    await boot(tester,
        adapter: WidgetTestAdapter(posts: [
          syntheticPosts(1)
              .single
              .copyWith(thumbnailUrl: 'https://cdn.example.test/thumb.jpg')
        ]));
    final image =
        tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(
        image.httpHeaders,
        buildMediaRequestHeaders(
            apiType: BooruApiType.moebooru,
            baseUrl: 'https://synthetic.example.test',
            mediaUrl: image.imageUrl));
    expect(image.httpHeaders!['Referer'], 'https://synthetic.example.test/');
    expect(image.httpHeaders!.keys.map((k) => k.toLowerCase()),
        isNot(contains(anyOf('authorization', 'cookie'))));
  });

  testWidgets(
      'effective Feed and Viewer settings apply live without replacing the controller',
      (tester) async {
    final app = await boot(tester);
    final controller = app.controller;
    final post = app.state.visiblePosts.first;
    await tester.runAsync(() => app.container
        .read(feedActionsProvider)
        .bookmarkPosts(app.profileId, [post]));
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedConfig(const FeedViewConfig(hideBookmarked: true)));
    await flushUi(tester);
    expect(app.state.visiblePosts.any((p) => p.postId == post.postId), isFalse);
    expect(app.controller, same(controller));
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setViewerSettings(const ViewerSettings(
            swipeDirection: ViewerSwipeDirection.vertical,
            showOverlayInitially: false)));
    await flushUi(tester);
    await tester.tap(find.byType(PostGridCard).first);
    await flushUi(tester);
    expect(
        tester
            .widget<PageView>(find.byKey(const Key('viewer-pages')))
            .scrollDirection,
        Axis.vertical);
    expect(find.byKey(const Key('viewer-top-overlay')), findsNothing);
    app.container.read(appRouterProvider).pop();
    await flushUi(tester);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedConfig(const FeedViewConfig(hideViewed: true)));
    await flushUi(tester);
    expect(app.state.visiblePosts.length, 5);
    expect(app.controller, same(controller));
  });

  testWidgets('Downloads tab badges queued work and clears cancelled work',
      (tester) async {
    final app = await boot(tester);
    final queue = app.container.read(downloadQueueControllerProvider.notifier);
    final taskId = queue.enqueuePost(
        profileId: app.profileId,
        profileName: 'Synthetic',
        siteName: 'Synthetic',
        post: const BooruPost(
            postId: '42',
            originalUrl: 'https://cdn.example.test/original.jpg'));
    await tester.pump();
    final badgeFinder = find.descendant(
        of: find.byKey(const Key('nav-downloads')),
        matching: find.byType(Badge));
    expect(tester.widget<Badge>(badgeFinder).isLabelVisible, isTrue);
    queue.cancelTask(taskId);
    await flushUi(tester);
    expect(tester.widget<Badge>(badgeFinder).isLabelVisible, isFalse);
  });

  testWidgets('downloads badge counts only queued and downloading tasks',
      (tester) async {
    final queue = _Queue();
    await boot(tester,
        overrides: [downloadQueueControllerProvider.overrideWith(() => queue)]);
    final count = find.descendant(
        of: find.byKey(const Key('nav-downloads')), matching: find.text('2'));
    queue.publish([
      DownloadStatus.queued,
      DownloadStatus.downloading,
      DownloadStatus.completed,
      DownloadStatus.failed
    ]);
    await tester.pumpAndSettle();
    expect(count, findsWidgets);
    queue.publish([DownloadStatus.completed]);
    await tester.pumpAndSettle();
    expect(count, findsNothing);
  });

  testWidgets(
      'default quick menu copies and opens original and opens viewer info',
      (tester) async {
    final links = _Links();
    const url = 'https://media.example.test/file.jpg';
    await boot(tester,
        adapter: WidgetTestAdapter(
            posts: const [BooruPost(postId: '42', originalUrl: url)]),
        overrides: [viewerExternalActionsProvider.overrideWithValue(links)]);
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    Future<void> menu() async {
      await tester.longPress(find.byType(PostGridCard).first);
      await tester.pumpAndSettle();
      expect(find.byType(PostQuickActionsSheet), findsOneWidget);
    }

    await menu();
    for (final label in [
      'Select',
      'Download',
      'Bookmark',
      'Post info & tags',
      'Original file link'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Copy link'));
    await tester.pumpAndSettle();
    expect(copied, url);
    expect(find.text('Link copied'), findsOneWidget);
    await menu();
    await tester.tap(find.text('Original file link'));
    await tester.pumpAndSettle();
    expect(links.opened, url);
    await menu();
    await tester.tap(find.text('Post info & tags'));
    await tester.pumpAndSettle();
    expect(find.byType(ViewerInfoSheet), findsOneWidget);
  });

  testWidgets('quick menu copies the post page independently of the file',
      (tester) async {
    const page = 'https://site.example.test/posts/42';
    await boot(tester,
        adapter: WidgetTestAdapter(posts: const [
          BooruPost(
              postId: '42',
              sourceUrl: page,
              originalUrl: 'https://media.example.test/file.jpg')
        ]));
    final writes = recordClipboardWrites(tester);
    await tester.longPress(find.byType(PostGridCard).first);
    await tester.pumpAndSettle();
    final copy = find.descendant(
        of: find.widgetWithText(ListTile, 'Post page'),
        matching: find.byTooltip('Copy link'));
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(writes, [page]);
    expect(find.text('Link copied'), findsOneWidget);
    expect(find.byType(PostQuickActionsSheet), findsNothing);
  });

  testWidgets('copy links keeps selection order and skips duplicates and HTTP',
      (tester) async {
    const first = 'https://site.example.test/posts/1';
    const second = 'https://site.example.test/posts/2';
    final app = await boot(tester,
        adapter: WidgetTestAdapter(posts: const [
          BooruPost(postId: '1', sourceUrl: first),
          BooruPost(postId: '2', sourceUrl: second),
          BooruPost(postId: '3', sourceUrl: 'http://site.example.test/posts/3'),
          BooruPost(postId: '4', sourceUrl: ' $second '),
          BooruPost(postId: '5'),
        ]));
    final writes = recordClipboardWrites(tester);
    app.controller.toggleSelection('2');
    app.controller.selectAllVisible();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy links'));
    await tester.pumpAndSettle();
    expect(writes, ['$second\n$first']);
    expect(find.text('Copied 2 links'), findsOneWidget);
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).behavior,
        SnackBarBehavior.floating);
    expect(app.state.selectedPostIds, isEmpty);
  });

  testWidgets('long press selects; select all, clear and bulk bookmark persist',
      (tester) async {
    final app = await boot(tester);
    await tester.longPress(find.byType(PostGridCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    final bar = find.byKey(const Key('selection-bar'));
    expect(bar, findsOneWidget);
    final colors = Theme.of(tester.element(bar)).colorScheme;
    final materials = tester.widgetList<Material>(
        find.descendant(of: bar, matching: find.byType(Material)));
    expect(
        materials.any((m) =>
            m.color == colors.surfaceContainerHighest &&
            m.elevation == 4 &&
            (m.shape as RoundedRectangleBorder).side.color ==
                colors.outlineVariant.withOpacity(.55)),
        isTrue);
    expect(materials.any((m) => m.color == colors.primaryContainer), isTrue);
    expect(app.state.selectedPostIds.length, 1);
    await tester.tap(find.byTooltip('Select all'));
    await tester.pumpAndSettle();
    expect(app.state.selectedPostIds.length, 6);
    await tester.tap(find.byTooltip('Clear selection'));
    await tester.pumpAndSettle();
    expect(app.state.selectedPostIds, isEmpty);
    await tester.longPress(find.byType(PostGridCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Bookmark selected'));
    await flushUi(tester);
    expect(
        await tester.runAsync(
            () => app.db.bookmarksDao.countBookmarks(profileId: app.profileId)),
        1);
    expect(app.state.selectedPostIds, isEmpty);
  });

  testWidgets('load-more error footer retries and preserves loaded posts',
      (tester) async {
    final adapter = WidgetTestAdapter(posts: syntheticPosts(2));
    var failed = false;
    adapter.fetch = (request) async {
      if (request.page == 2 && !failed) {
        failed = true;
        throw const KitsuNetworkException(code: NetworkErrorCode.offline);
      }
      return FeedPageResult(
          posts:
              request.page == 1 ? adapter.posts : syntheticPosts(2, offset: 2),
          rawPostCount: 2,
          hasMore: request.page == 1,
          nextPage: request.page + 1);
    };
    final app = await boot(tester, adapter: adapter);
    await tester.runAsync(app.controller.loadMore);
    await flushUi(tester);
    expect(app.state.rawPosts.length, 2);
    expect(find.byKey(const Key('post-1000')), findsOneWidget);
    final scrollView =
        tester.widget<CustomScrollView>(find.byKey(const Key('feed-scroll')));
    scrollView.controller!
        .jumpTo(scrollView.controller!.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feed-retry')), findsOneWidget);
    await tester.tap(find.byKey(const Key('feed-retry')));
    await flushUi(tester);
    expect(app.state.rawPosts.length, 4);
    expect(app.state.error, isNull);
    scrollView.controller!.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('post-1000')), findsOneWidget);
  });

  testWidgets('Russian labels preserve raw Booru tags in post info',
      (tester) async {
    final app = await boot(tester, language: 'ru');
    expect(find.text('Лента'), findsOneWidget);
    await tester.tap(find.byType(PostGridCard).first);
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('viewer-info')));
    // Category loading reads SQLite while the sorting indicator animates.
    await flushUi(tester);
    expect(find.text('Информация и теги'), findsOneWidget);
    expect(find.text('blocked_tag'), findsOneWidget);
    expect(find.text('Копировать все теги'), findsOneWidget);
    expect(app.adapter.requests.length, 1);
  });

  testWidgets('viewer round trip and missing extra preserve feed and scroll',
      (tester) async {
    final app = await boot(tester,
        adapter: WidgetTestAdapter(posts: syntheticPosts(50)));
    final controller = app.controller;
    final scrollView =
        tester.widget<CustomScrollView>(find.byKey(const Key('feed-scroll')));
    scrollView.controller!.jumpTo(400);
    await tester.pumpAndSettle();
    final posts = app.state.visiblePosts;
    final calls = app.adapter.requests.length;
    await tester.tap(find.byType(PostGridCard).hitTestable().first);
    await flushUi(tester);
    final viewer = tester
        .widget<FullscreenViewerScreen>(find.byType(FullscreenViewerScreen));
    expect(find.byType(NavigationBar), findsNothing);
    expect(viewer.args.posts, posts);
    expect(viewer.args.posts[viewer.args.initialIndex].postId, isNotEmpty);
    expect(viewer.args.profileId, app.profileId);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await tester.pumpAndSettle();
    expect(app.controller, same(controller));
    expect(scrollView.controller!.offset, 400);
    expect(app.adapter.requests.length, calls);
    app.container.read(appRouterProvider).go(AppRoutes.viewer);
    await tester.pumpAndSettle();
    expect(find.byType(FullscreenViewerScreen), findsNothing);
    expect(find.byKey(const Key('masonry-feed')), findsOneWidget);
    expect(scrollView.controller!.offset, 400);
  });

  testWidgets(
      'bookmark route opens its collection and bulk downloads selected entries',
      (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() => app.container
        .read(feedActionsProvider)
        .bookmarkPosts(app.profileId, app.state.visiblePosts.take(2)));
    app.container.read(appRouterProvider).push(AppRoutes.bookmarks);
    await flushUi(tester);
    final bookmarks =
        tester.widget<BookmarksScreen>(find.byType(BookmarksScreen));
    final loaded = app.container.read(bookmarksControllerProvider).requireValue;
    bookmarks.onOpenBookmark(
        loaded.entries.map((e) => e.toBooruPost()).toList(),
        1,
        app.profileId,
        loaded.entries.first.apiType);
    await flushUi(tester);
    final viewer = tester
        .widget<FullscreenViewerScreen>(find.byType(FullscreenViewerScreen));
    expect(viewer.args.initialIndex, 1);
    expect(viewer.args.posts.length, 2);
    expect(viewer.args.isBookmarked!(viewer.args.posts[1]), isTrue);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await flushUi(tester);
    final refreshed =
        tester.widget<BookmarksScreen>(find.byType(BookmarksScreen));
    refreshed.onBulkDownload(loaded.entries);
    await tester.pump();
    final tasks = app.container.read(downloadQueueControllerProvider).tasks;
    expect(tasks.map((t) => t.postId).toSet(),
        loaded.entries.map((e) => e.bookmark.postId).toSet());
    expect(tasks.every((t) => t.profileId == app.profileId), isTrue);
    expect(
        tasks.every((t) =>
            t.apiType == app.state.apiType &&
            t.baseUrl == 'https://synthetic.example.test'),
        isTrue);
    app.container.read(appRouterProvider).go(AppRoutes.downloads);
    await flushUi(tester);
    expect(find.byType(DownloadsScreen), findsOneWidget);
    expect(find.text('Original media URL unavailable'), findsNWidgets(2));
  });

  testWidgets('feed multi-select enqueues only selected original downloads',
      (tester) async {
    final app = await boot(tester);
    final post = app.state.visiblePosts.first;
    await tester.longPress(find.byType(PostGridCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Download selected'));
    await tester.tap(find.byTooltip('Download selected'));
    await tester.pumpAndSettle();
    final task =
        app.container.read(downloadQueueControllerProvider).tasks.single;
    expect(find.text('Added to downloads: 1'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(task.apiType, app.state.apiType);
    expect(task.baseUrl, 'https://synthetic.example.test');
    expect(task.postId, post.postId);
    expect(task.mediaUrl, post.originalUrl ?? '');
    expect(app.state.selectedPostIds, isEmpty);
    await tester.tap(find.text('Open'));
    await flushUi(tester);
    expect(find.byType(DownloadsScreen), findsOneWidget);
  });

  testWidgets('profile sheet switches profile and keeps import accessible',
      (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() => app.db.profilesDao.insertProfile(
        ProfilesCompanion.insert(
            serverId: app.serverId, name: 'Second synthetic profile')));
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('profile-switcher')));
    await tester.pumpAndSettle();
    final sheetContext = tester.element(find.byType(BottomSheet));
    expect(ModalRoute.of(sheetContext)!.navigator,
        same(Navigator.of(sheetContext, rootNavigator: true)));
    expect(find.byKey(const Key('nav-feed')).hitTestable(), findsNothing);
    expect(find.text('Synthetic site'), findsWidgets);
    expect(find.text('Moebooru'), findsWidgets);
    expect(find.text('Import Boorusama Backup'), findsOneWidget);
    await tester.tap(find.text('Second synthetic profile'));
    await flushUi(tester);
    expect(find.text('Second synthetic profile'), findsOneWidget);
    await tester.tap(find.byKey(const Key('profile-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import Boorusama Backup'));
    await flushUi(tester);
    expect(find.text('Boorusama Backup Import'), findsOneWidget);
  });

  testWidgets(
      'viewer copies raw tags, bookmarks and quick-adds to the profile blacklist',
      (tester) async {
    final app = await boot(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.byType(PostGridCard).first);
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('viewer-info')));
    // Category loading reads SQLite while the sorting indicator animates.
    await flushUi(tester);
    await tester.tap(find.text('Copy all tags'));
    await tester.pumpAndSettle();
    expect(copied, 'blocked_tag synthetic');
    app.container.read(appRouterProvider).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('viewer-bookmark')));
    await flushUi(tester);
    expect(
        await tester.runAsync(
            () => app.db.bookmarksDao.countBookmarks(profileId: app.profileId)),
        1);
    await tester.tap(find.byKey(const Key('viewer-info')));
    // Category loading reads SQLite while the sorting indicator animates.
    await flushUi(tester);
    final tagChip = find.byKey(const Key('viewer-tag-blocked_tag'));
    await tester.longPress(tagChip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy tag'));
    await tester.pumpAndSettle();
    expect(copied, 'blocked_tag');
    await tester.longPress(tagChip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add tag to blacklist'));
    await flushUi(tester);
    final snapshot = await tester.runAsync(() => app.container
        .read(blacklistManagerControllerProvider.notifier)
        .loadScope(BlacklistTarget.profile(app.profileId)));
    expect(snapshot!.rules.single.expression, 'blocked_tag');
    await tester.tap(find.text('blocked_tag'));
    await flushUi(tester);
    expect(app.adapter.requests.last.tags, ['blocked_tag']);
    expect(find.text('Post info & tags'), findsNothing);
  });

  testWidgets(
      'dependency failure retries startup without fetching unfiltered posts',
      (tester) async {
    var fail = true;
    final adapter = WidgetTestAdapter();
    final app = (await tester.runAsync(() => FeedTestApp.create(
        adapter: adapter,
        waitForFeed: false,
        adapterResolver: (_) async {
          if (fail) {
            throw const KitsuNetworkException(code: NetworkErrorCode.offline);
          }
          return adapter;
        })))!;
    addTearDown(app.close);
    await pumpTestApp(tester, app);
    expect(find.text('Unable to load posts. Check your connection and retry.'),
        findsOneWidget);
    expect(adapter.requests, isEmpty);
    final controller = app.controller;
    fail = false;
    await tester.tap(find.text('Retry'));
    await flushUi(tester);
    expect(app.controller, same(controller));
    expect(app.state.rawPosts.length, 6);
    expect(adapter.requests.length, 1);
  });

  testWidgets(
      'Russian controls and error footer fit a narrow phone with four columns',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = await boot(tester, language: 'ru');
    await tester.tap(find.byKey(const Key('filter-display')));
    await tester.pumpAndSettle();
    final sheetScrollable = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('layout-grid')),
      200,
      scrollable: sheetScrollable,
    );
    await tester.tap(find.byKey(const Key('layout-grid')));
    await flushUi(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('columns-4')),
      200,
      scrollable: sheetScrollable,
    );
    await tester.tap(find.byKey(const Key('columns-4')));
    await flushUi(tester);
    app.container.read(appRouterProvider).pop();
    await tester.pumpAndSettle();
    app.adapter.fetch = (_) async =>
        throw const KitsuNetworkException(code: NetworkErrorCode.offline);
    await tester.runAsync(app.controller.loadInitial);
    await flushUi(tester);
    expect(find.text('Повторить'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('profile-switcher')));
    await tester.pumpAndSettle();
    expect(find.text('Импортировать бэкап Boorusama'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'feed hides Load more during normal browsing and renders inline spinner or manual button only at scroll end',
      (tester) async {
    final page2Completer = Completer<FeedPageResult>();
    final adapter = WidgetTestAdapter(posts: syntheticPosts(50));
    adapter.fetch = (request) {
      if (request.page == 1) {
        return Future.value(FeedPageResult(
          posts: adapter.posts,
          rawPostCount: adapter.posts.length,
          hasMore: true,
          nextPage: 2,
        ));
      }
      return page2Completer.future;
    };
    final app = await boot(tester, adapter: adapter);

    // Zero permanently pinned Load more bar during normal browsing.
    expect(find.byKey(const Key('feed-load-more')), findsNothing);
    expect(find.text('Load more'), findsNothing);
    expect(find.byKey(const Key('feed-loading-more')), findsNothing);

    // Scrolling near bottom triggers infinite scroll and shows compact spinner inside scroll view.
    final scrollView =
        tester.widget<CustomScrollView>(find.byKey(const Key('feed-scroll')));
    scrollView.controller!
        .jumpTo(scrollView.controller!.position.maxScrollExtent);
    await tester.pump();
    expect(app.state.isLoadingMore, isTrue);
    scrollView.controller!
        .jumpTo(scrollView.controller!.position.maxScrollExtent);
    await tester.pump();
    expect(find.byKey(const Key('feed-loading-more')), findsOneWidget);

    // Complete page 2 with hasMore still true; at scroll bottom manual Load more is reachable inside scroll view.
    page2Completer.complete(FeedPageResult(
      posts: syntheticPosts(4, offset: 50),
      rawPostCount: 4,
      hasMore: true,
      nextPage: 3,
    ));
    await flushUi(tester);
    // Simulate autoSkipStoppedByLimit so manual Load more stays visible without auto-firing page 3.
    app.controller.state = app.state.copyWith(autoSkipStoppedByLimit: true);
    await tester.pump();
    scrollView.controller!
        .jumpTo(scrollView.controller!.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feed-load-more')), findsOneWidget);
  });

  testWidgets(
      'refresh error preserves visible posts with non-destructive banner and HTTP status code',
      (tester) async {
    final adapter = WidgetTestAdapter(posts: syntheticPosts(4));
    var failRefresh = false;
    adapter.fetch = (request) async {
      if (failRefresh) {
        throw const KitsuNetworkException(
          code: NetworkErrorCode.forbidden,
          statusCode: 403,
        );
      }
      return FeedPageResult(
        posts: adapter.posts,
        rawPostCount: adapter.posts.length,
        hasMore: true,
        nextPage: 2,
      );
    };
    final app = await boot(tester, adapter: adapter);
    expect(find.byKey(const Key('post-1000')), findsOneWidget);

    failRefresh = true;
    await tester.runAsync(app.controller.refresh);
    await flushUi(tester);

    // Loaded posts stay on screen; non-destructive error banner shows localized auth error + HTTP 403.
    expect(find.byKey(const Key('post-1000')), findsOneWidget);
    expect(find.byKey(const Key('feed-error-banner')), findsOneWidget);
    expect(find.textContaining('HTTP 403'), findsOneWidget);
    expect(find.byKey(const Key('feed-retry')), findsOneWidget);

    failRefresh = false;
    await tester.tap(find.byKey(const Key('feed-retry')));
    await flushUi(tester);
    expect(find.byKey(const Key('feed-error-banner')), findsNothing);
    expect(find.byKey(const Key('post-1000')), findsOneWidget);

    // Pagination error also appends non-secret HTTP status code (e.g. HTTP 429) in the inline footer.
    adapter.fetch = (request) async => throw const KitsuNetworkException(
          code: NetworkErrorCode.rateLimited,
          statusCode: 429,
        );
    await tester.runAsync(app.controller.loadMore);
    await flushUi(tester);
    final scrollView =
        tester.widget<CustomScrollView>(find.byKey(const Key('feed-scroll')));
    scrollView.controller!
        .jumpTo(scrollView.controller!.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.textContaining('HTTP 429'), findsOneWidget);
    expect(find.byKey(const Key('feed-retry')), findsOneWidget);
    expect(app.state.visiblePosts.any((p) => p.postId == '1000'), isTrue);
  });

  testWidgets(
      'cold start restores saved query/sort/rating and loads fresh posts instead of stale cached snapshot',
      (tester) async {
    final adapter = WidgetTestAdapter(posts: syntheticPosts(3));
    final app = (await tester.runAsync(() async {
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      final serverId = await db.serversDao.insertServer(
        ServersCompanion.insert(
          name: 'Synthetic site',
          apiType: BooruApiType.moebooru,
          baseUrl: 'https://synthetic.example.test',
        ),
      );
      final profileId = await db.profilesDao.insertProfile(
        ProfilesCompanion.insert(
          serverId: serverId,
          name: 'Synthetic profile',
        ),
      );
      // Seed a stale cached session from an earlier run.
      const codec = FeedSessionCodec();
      await db.feedSessionsDao.upsertSession(
        codec.encode(
          profileId: profileId,
          state: const FeedState(
            profileId: 1,
            apiType: BooruApiType.moebooru,
            queryTags: ['fox'],
            sortOrder: PostSortOrder.score,
            ratingFilter: PostRating.general,
            rawPosts: [
              BooruPost(
                postId: 'stale-999',
                numericId: 999,
                width: 100,
                height: 100,
                tags: ['fox'],
              ),
            ],
            scrollOffset: 300,
          ),
        ),
      );
      final container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        booruAdapterForProfileProvider.overrideWith((ref, id) async => adapter),
      ]);
      await container.read(activeProfileProvider.future);
      container.read(feedControllerProvider(profileId));
      await waitUntil(() => container
          .read(feedControllerProvider(profileId))
          .rawPosts
          .isNotEmpty);
      return FeedTestApp(db, container, adapter, profileId, serverId);
    }))!;
    addTearDown(app.close);
    await pumpTestApp(tester, app);

    expect(
        find.descendant(
            of: find.byKey(const Key('feed-search')),
            matching: find.text('fox')),
        findsOneWidget);
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.tags, ['fox']);
    expect(adapter.requests.single.sortOrder, PostSortOrder.score);
    expect(adapter.requests.single.ratingFilter, PostRating.general);
    expect(find.byKey(const Key('post-1000')), findsOneWidget);
    expect(find.byKey(const Key('post-stale-999')), findsNothing);
  });

  testWidgets(
      'showTagSearchComposer supports local fetchSuggestions, chip removal, and cancel',
      (tester) async {
    final app = await boot(tester);
    List<String>? result;
    final context = tester.element(find.byKey(const Key('feed-search')));
    final future = showTagSearchComposer(
      context,
      initialTags: const ['cat_ears', '-lowres'],
      fetchSuggestions: (prefix) {
        const all = [
          BooruTagSuggestion(
            name: 'fox_ears',
            category: TagCategory.character,
            postCount: 42,
          ),
          BooruTagSuggestion(
            name: 'solo',
            category: TagCategory.general,
            postCount: 99,
          ),
        ];
        if (prefix.isEmpty) return all;
        return all.where((s) => s.name.startsWith(prefix)).toList();
      },
    ).then((value) => result = value);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('tag-chip-cat_ears')), findsOneWidget);
    expect(find.byKey(const ValueKey('tag-chip--lowres')), findsOneWidget);
    expect(find.text('fox_ears'), findsOneWidget);

    // Delete initial chip '-lowres'.
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('tag-chip--lowres')),
      matching: find.byIcon(Icons.close_rounded),
    ));
    await tester.pump();
    expect(find.byKey(const ValueKey('tag-chip--lowres')), findsNothing);

    // Type prefix and pick suggestion.
    await tester.enterText(find.byKey(const Key('tag-composer-input')), 'fox');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tag-suggestion-fox_ears')));
    await tester.pump();
    expect(find.byKey(const ValueKey('tag-chip-fox_ears')), findsOneWidget);

    // Tap Search -> returns exact ordered tags.
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await tester.pumpAndSettle();
    await future;
    expect(result, ['cat_ears', 'fox_ears']);
    expect(app.state.rawPosts, isNotEmpty);
  });
}

class _AllSortsAdapter extends WidgetTestAdapter {
  @override
  BooruCapabilities get capabilities => BooruCapabilities(
        supportedAuthTypes: super.capabilities.supportedAuthTypes,
        paginationMode: super.capabilities.paginationMode,
        supportsIdCursorPagination: false,
        supportedSorts: PostSortOrder.values.toSet(),
        supportsTagAutocomplete: true,
        supportsTagCategories: true,
        supportsTagAliases: true,
        supportsMetatags: true,
        supportsServerFavorites: true,
        supportsBatchPostLookup: false,
        hasExpiringMediaUrls: false,
        maxTagsPerQueryAnonymous: 2,
        maxPostsPerPage: 100,
        supportsAnonymousBrowsing: true,
      );
}
