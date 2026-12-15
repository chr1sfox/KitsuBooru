import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/app/router/app_router.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';
import 'package:kitsu/features/booru_adapters/booru_adapters.dart';
import 'package:kitsu/features/bookmarks/bookmarks.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/features/feed/presentation/tag_search_feed_screen.dart';
import 'package:kitsu/features/feed/providers/feed_actions_provider.dart';
import 'package:kitsu/features/feed/providers/tag_search_feed_providers.dart';
import 'package:kitsu/features/pools/pools.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/features/viewer/viewer.dart';

import 'feed_test_support.dart';
import '../../media_cache_test_support.dart';

Future<FeedTestApp> boot(WidgetTester tester,
    {WidgetTestAdapter? adapter,
    List<String> alwaysTags = const [],
    BooruApiType apiType = BooruApiType.moebooru}) async {
  final app = (await tester.runAsync(() => FeedTestApp.create(
      adapter: adapter ?? WidgetTestAdapter(posts: syntheticPosts(50)),
      alwaysTags: alwaysTags,
      apiType: apiType)))!;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(Duration.zero);
    await app.close();
    await tester.pump(Duration.zero);
  });
  await pumpTestApp(tester, app);
  return app;
}

FullscreenViewerScreen viewer(WidgetTester tester) =>
    tester.widget<FullscreenViewerScreen>(find.byType(FullscreenViewerScreen));

TagFeedLaunchArgs tagArgs(WidgetTester tester) =>
    tester.widget<TagSearchFeedScreen>(find.byType(TagSearchFeedScreen)).args;

Future<void> openViewer(WidgetTester tester) async {
  await tester.tap(find.byType(PostGridCard).hitTestable().first);
  await flushUi(tester);
}

Future<void> tapViewerTag(WidgetTester tester, String tag) async {
  await tester.tap(find.byKey(const Key('viewer-info')));
  // Category loading reads SQLite while the sorting indicator animates.
  await flushUi(tester);
  final chip = find.descendant(
      of: find.byKey(Key('viewer-tag-$tag')),
      matching: find.byType(ActionChip));
  await tester.ensureVisible(chip);
  await tester.tap(chip);
}

Future<void> systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await flushUi(tester);
  await tester.pump(Duration.zero);
}

Future<void> waitForRequest(
    WidgetTester tester, FeedTestApp app, String tag) async {
  for (var i = 0; i < 50; i++) {
    if (app.adapter.requests.last.tags.contains(tag)) return;
    // Let SQLite deliver stream dependencies without settling a loading spinner.
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 16));
  }
  fail('Tag request did not start: $tag');
}

void main() {
  setUp(useNoIoMediaCache);

  test('cold tag-feed dependencies start together and wait for blacklist',
      () async {
    final app = await FeedTestApp.create(waitForFeed: false);
    addTearDown(app.close);
    app.adapter.posts = syntheticPosts(5);
    final profile = app.container.read(activeProfileProvider).requireValue!;
    final blacklist = Completer<EffectiveBlacklistEngine>();
    final config = Completer<FeedViewConfig>();
    final preferences = Completer<KitsuAppPreferences>();
    final adapter = Completer<BooruAdapter>();
    final started = <String>{};
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(app.db),
      effectiveBlacklistProvider(app.profileId).overrideWith((_) {
        started.add('blacklist');
        return blacklist.future;
      }),
      effectiveFeedConfigProvider(app.profileId).overrideWith((_) {
        started.add('config');
        return config.future;
      }),
      kitsuSettingsControllerProvider.overrideWith(() =>
          _PendingSettingsController(
              preferences.future, () => started.add('preferences'))),
      booruAdapterForProfileProvider(app.profileId).overrideWith((_) {
        started.add('adapter');
        return adapter.future;
      }),
    ]);
    addTearDown(container.dispose);
    final args = TagFeedLaunchArgs(profile: profile, initialQuery: 'cold_tag');
    container.listen(tagSearchFeedProvider(args), (_, __) {});
    final controller = container.read(tagSearchFeedProvider(args).notifier);
    final search = controller.search(['cold_tag']);
    expect(started, {'blacklist', 'config', 'preferences', 'adapter'});
    adapter.complete(app.adapter);
    config.complete(const FeedViewConfig(hideViewed: true));
    preferences.complete(const KitsuAppPreferences(
        ramBudgetConfig: RamBudgetConfig(maxRetainedFeedPosts: 5)));
    await container.pump();
    expect(app.adapter.requests, isEmpty);
    blacklist.complete(EffectiveBlacklistEngine.compile(
        profileId: app.profileId,
        serverId: app.serverId,
        blacklists: [],
        rules: [],
        extraRuleExpressions: ['blocked_tag']));
    await search;
    final state = container.read(tagSearchFeedProvider(args));
    expect(app.adapter.requests, hasLength(1));
    expect(state.error, isNull);
    expect(state.hideViewed, isTrue);
    expect(controller.maxPosts, 5);
    expect(state.uniqueHiddenCount, 1);
    expect(
        state.visiblePosts.any((p) => p.tags.contains('blocked_tag')), isFalse);
  });

  test(
      'family sessions are lazy, independent and auto-disposed with their listeners',
      () async {
    final app = await FeedTestApp.create();
    addTearDown(app.close);
    final profile = app.container.read(activeProfileProvider).requireValue!;
    final first = TagFeedLaunchArgs(profile: profile, initialQuery: 'same_tag');
    final second =
        TagFeedLaunchArgs(profile: profile, initialQuery: 'same_tag');
    final firstSubscription =
        app.container.listen(tagSearchFeedProvider(first), (_, __) {});
    final secondSubscription =
        app.container.listen(tagSearchFeedProvider(second), (_, __) {});
    final firstController =
        app.container.read(tagSearchFeedProvider(first).notifier);
    final secondController =
        app.container.read(tagSearchFeedProvider(second).notifier);
    final calls = app.adapter.requests.length;
    expect(firstController, isNot(same(secondController)));
    expect(app.container.read(tagSearchFeedProvider(first)).rawPosts, isEmpty);
    expect(app.adapter.requests.length, calls);
    await firstController.search(['first_tag']);
    expect(
        app.container.read(tagSearchFeedProvider(second)).queryTags, isEmpty);
    firstSubscription.close();
    await app.container.pump();
    expect(firstController.mounted, isFalse);
    expect(app.container.exists(tagSearchFeedProvider(first)), isFalse);
    expect(secondController.mounted, isTrue);
    secondSubscription.close();
    await app.container.pump();
    expect(secondController.mounted, isFalse);
  });

  test('tag feed publishes only bounded windows and writes no session',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = WidgetTestAdapter();
    adapter.fetch = (request) async => FeedPageResult(
        posts: syntheticPosts(40, offset: (request.page - 1) * 40),
        hasMore: true,
        rawPostCount: 40,
        nextPage: request.page + 1);
    final controller = TagSearchFeedController(
        profileId: 1,
        adapterResolver: () async => adapter,
        sessionsDao: db.feedSessionsDao,
        maxPosts: 45);
    addTearDown(controller.dispose);
    final states = <FeedState>[];
    final remove = controller.addListener(states.add, fireImmediately: false);
    addTearDown(remove);
    await controller.search(['bounded_tag']);
    await controller.loadMore();
    expect(states.last.rawPosts.map((post) => post.postId),
        syntheticPosts(45, offset: 35).map((post) => post.postId));
    expect(states.last.hasMore, isTrue);
    expect(states.last.nextPage, 3);
    expect(states.every((state) => state.rawPosts.length <= 45), isTrue);
    expect(await db.feedSessionsDao.getSessionForProfile(1), isNull);
    controller.setPostLimit(10);
    expect(states.last.rawPosts.length, 10);
    expect(states.last.rawPosts.first.postId, '930');
    await controller.loadMore();
    expect(adapter.requests.last.page, 3);
    expect(states.last.rawPosts.first.postId, '890');
    expect(states.last.hasMore, isTrue);
  });

  test('tag feed paginates through over 5,000 posts in a bounded window',
      () async {
    final adapter = WidgetTestAdapter()
      ..fetch = (request) async => FeedPageResult(
          posts: syntheticPosts(40, offset: (request.page - 1) * 40),
          hasMore: true,
          rawPostCount: 40,
          nextPage: request.page + 1);
    final app = await FeedTestApp.create(adapter: adapter, waitForFeed: false);
    addTearDown(app.close);
    final profile = app.container.read(activeProfileProvider).requireValue!;
    final args = TagFeedLaunchArgs(profile: profile, initialQuery: 'fox');
    final provider = tagSearchFeedProvider(args);
    app.container.listen(provider, (_, __) {});
    await app.container.read(kitsuSettingsControllerProvider.future);
    final controller = app.container.read(provider.notifier);
    expect(controller.maxPosts, 1500);
    await app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setRamBudgetConfig(const RamBudgetConfig(maxRetainedFeedPosts: 365));
    await controller.search(['fox']);
    for (var page = 2; page <= 8; page++) {
      await controller.loadMore();
    }
    expect(app.container.read(provider).rawPosts, hasLength(320));
    expect(app.container.read(provider).hasMore, isTrue);
    await controller.loadMore();
    await controller.loadMore();
    expect(app.container.read(provider).rawPosts, hasLength(365));
    for (var page = 11; page <= 130; page++) {
      await controller.loadMore();
      expect(app.container.read(provider).rawPosts, hasLength(365));
      expect(app.container.read(provider).hasMore, isTrue);
    }
    expect(adapter.requests.map((request) => request.page),
        List.generate(130, (i) => i + 1));
  });

  for (final (apiType, tags) in [
    (BooruApiType.zerochan, ['Genshin Impact']),
    (BooruApiType.moebooru, ['Genshin', 'Impact']),
  ]) {
    testWidgets('tag route preserves $apiType query boundaries',
        (tester) async {
      final app = await boot(tester, apiType: apiType);
      final profile = app.container.read(activeProfileProvider).requireValue!;
      app.container.read(appRouterProvider).push(AppRoutes.tagFeed,
          extra: TagFeedLaunchArgs(
              profile: profile, initialQuery: ' Genshin Impact '));
      await flushUi(tester);
      expect(find.byType(TagSearchFeedScreen), findsOneWidget);
      expect(app.adapter.requests.last.tags, tags);
    });
  }

  test('disposal before adapter resolution prevents a late HTTP request',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final pending = Completer<BooruAdapter>();
    final adapter = WidgetTestAdapter();
    final controller = TagSearchFeedController(
        profileId: 1,
        adapterResolver: () => pending.future,
        sessionsDao: db.feedSessionsDao,
        maxPosts: 40);
    final search = controller.search(['closed_before_ready']);
    controller.dispose();
    pending.complete(adapter);
    await search;
    expect(adapter.requests, isEmpty);
  });
  testWidgets(
      'tag round trip preserves original query, posts, scroll and swiped artwork',
      (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() async {
      final query = app.container
          .read(profileSearchControllerProvider(app.profileId).notifier);
      await query.setQuery('original_query');
      await app.controller.search(['original_query']);
    });
    await flushUi(tester);
    final originalController = app.controller;
    final originalPosts = app.state.rawPosts;
    final scroll = tester
        .widget<CustomScrollView>(find.byKey(const Key('feed-scroll')))
        .controller!;
    scroll.jumpTo(400);
    await tester.pumpAndSettle();
    final originalCalls = app.adapter.requests.length;
    await openViewer(tester);
    final originalViewer = tester.state(find.byType(FullscreenViewerScreen));
    final pages =
        tester.widget<PageView>(find.byKey(const Key('viewer-pages')));
    pages.controller!.jumpToPage(viewer(tester).args.initialIndex + 1);
    await tester.pumpAndSettle();
    final currentIndex = pages.controller!.page;
    final viewedId = viewer(tester).args.posts[currentIndex!.round()].postId;
    await tapViewerTag(tester, 'fox_ears');
    await flushUi(tester);
    final args = tagArgs(tester);
    expect(args.initialQuery, 'fox_ears');
    expect(app.state.queryTags, ['original_query']);
    expect(app.state.rawPosts, same(originalPosts));
    expect(app.adapter.requests.length, originalCalls + 1);
    final tagController =
        app.container.read(tagSearchFeedProvider(args).notifier);
    await systemBack(tester);
    expect(tester.state(find.byType(FullscreenViewerScreen)),
        same(originalViewer));
    expect(pages.controller!.page, currentIndex);
    expect(tagController.mounted, isFalse);
    expect(app.container.exists(tagSearchFeedProvider(args)), isFalse);
    await systemBack(tester);
    expect(find.byType(FullscreenViewerScreen), findsNothing);
    expect(app.controller, same(originalController));
    expect(app.state.rawPosts, same(originalPosts));
    expect(app.state.queryTags, ['original_query']);
    expect(
        find.byKey(ValueKey('post-$viewedId')).hitTestable(), findsOneWidget);
    expect(app.adapter.requests.length, originalCalls + 1);
    final session = await tester.runAsync(
        () => app.db.feedSessionsDao.getSessionForProfile(app.profileId));
    expect(session!.searchQuery, 'original_query');
  });

  testWidgets('tag selection copies one post page and clears selection',
      (tester) async {
    const page = 'https://site.example.test/posts/1000';
    final posts = syntheticPosts(6);
    posts[0] = posts.first.copyWith(sourceUrl: page);
    await boot(tester, adapter: WidgetTestAdapter(posts: posts));
    await openViewer(tester);
    await tapViewerTag(tester, 'blocked_tag');
    await flushUi(tester);
    final writes = recordClipboardWrites(tester);
    await tester.longPress(find.byType(PostGridCard).hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy links'));
    await tester.pumpAndSettle();
    expect(writes, [page]);
    expect(find.text('Link copied'), findsOneWidget);
    expect(find.byKey(const Key('selection-bar')), findsNothing);
  });

  testWidgets('tag menu starts selection and downloads the selected posts',
      (tester) async {
    await boot(tester);
    await openViewer(tester);
    await tapViewerTag(tester, 'blocked_tag');
    await flushUi(tester);
    await tester.longPress(find.byType(PostGridCard).hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    final bar = find.byKey(const Key('selection-bar'));
    expect(bar.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(bar).dy,
        tester.getBottomLeft(find.byKey(const Key('tag-feed-scroll'))).dy);
    await tester.ensureVisible(find.byTooltip('Download selected'));
    await tester.tap(find.byTooltip('Download selected'));
    await tester.pumpAndSettle();
    expect(find.text('Added to downloads: 1'), findsOneWidget);
  });

  testWidgets('chained tag feeds pop through both viewers and keep each scroll',
      (tester) async {
    final app = await boot(tester);
    await openViewer(tester);
    final artworkA = tester.state(find.byType(FullscreenViewerScreen));
    await tapViewerTag(tester, 'blocked_tag');
    await flushUi(tester);
    final first = tagArgs(tester);
    final firstController =
        app.container.read(tagSearchFeedProvider(first).notifier);
    final firstPosts =
        app.container.read(tagSearchFeedProvider(first)).rawPosts;
    final scroll = tester
        .widget<CustomScrollView>(find.byKey(const Key('tag-feed-scroll')))
        .controller!;
    scroll.jumpTo(300);
    await tester.pumpAndSettle();
    await openViewer(tester);
    final artworkB = tester.state(find.byType(FullscreenViewerScreen));
    final pages =
        tester.widget<PageView>(find.byKey(const Key('viewer-pages')));
    final indexB = pages.controller!.page;
    await tapViewerTag(tester, 'fox_ears');
    await flushUi(tester);
    final second = tagArgs(tester);
    expect(second, isNot(same(first)));
    expect(second.initialQuery, 'fox_ears');
    final secondController =
        app.container.read(tagSearchFeedProvider(second).notifier);
    final calls = app.adapter.requests.length;
    await systemBack(tester);
    expect(tester.state(find.byType(FullscreenViewerScreen)), same(artworkB));
    expect(pages.controller!.page, indexB);
    expect(secondController.mounted, isFalse);
    await systemBack(tester);
    expect(tagArgs(tester), same(first));
    expect(scroll.offset, 300);
    expect(app.container.read(tagSearchFeedProvider(first).notifier),
        same(firstController));
    expect(app.container.read(tagSearchFeedProvider(first)).rawPosts,
        same(firstPosts));
    await systemBack(tester);
    expect(tester.state(find.byType(FullscreenViewerScreen)), same(artworkA));
    await systemBack(tester);
    expect(find.byKey(const Key('feed-scroll')), findsOneWidget);
    expect(app.adapter.requests.length, calls);
  });

  testWidgets('tag push finishes under 100ms while HTTP takes over two seconds',
      (tester) async {
    final app = await boot(tester);
    await openViewer(tester);
    var networkFinished = false;
    final pending = Completer<FeedPageResult>();
    final timer = Timer(const Duration(milliseconds: 2200), () {
      networkFinished = true;
      pending.complete(FeedPageResult(
          posts: syntheticPosts(2), hasMore: false, rawPostCount: 2));
    });
    addTearDown(timer.cancel);
    app.adapter.fetch = (_) => pending.future;
    final time = tester.binding.clock.now();
    // The callback itself must complete immediately; waiting on route pop or
    // HTTP would hang here. The first visible frame must also be below 100ms.
    final watch = Stopwatch()..start();
    await viewer(tester).args.onSearchTag!('delayed_tag');
    watch.stop();
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 100)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.clock.now().difference(time),
        lessThan(const Duration(milliseconds: 100)));
    expect(find.byKey(const Key('tag-search-feed')), findsOneWidget);
    expect(find.text('delayed_tag'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.byKey(const Key('tag-feed-search')), findsOneWidget);
    expect(find.byKey(const Key('tag-feed-filters')), findsOneWidget);
    expect(find.byKey(const Key('tag-feed-loading')), findsOneWidget);
    expect(networkFinished, isFalse);
    await waitForRequest(tester, app, 'delayed_tag');
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pumpAndSettle();
    expect(networkFinished, isTrue);
    expect(find.byKey(const Key('tag-feed-loading')), findsNothing);
    expect(find.byType(PostGridCard), findsNWidgets(2));
  });

  testWidgets('empty rate-limited tag feed shows only Retry and recovers',
      (tester) async {
    final app = await boot(tester);
    await openViewer(tester);
    app.adapter.fetch = (_) async => throw const KitsuNetworkException(
        code: NetworkErrorCode.rateLimited,
        statusCode: 429,
        retryAfter: Duration(seconds: 10));
    await viewer(tester).args.onSearchTag!('rate_limited_tag');
    await flushUi(tester);
    final args = tagArgs(tester);
    expect(app.container.read(tagSearchFeedProvider(args)).error!.code,
        NetworkErrorCode.rateLimited);
    expect(find.text('Retry').hitTestable(), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
    app.adapter.fetch = (_) async => FeedPageResult(
        posts: syntheticPosts(2)
            .map((post) => post.copyWith(width: 400, height: 100))
            .toList(),
        hasMore: true,
        rawPostCount: 2,
        nextPage: 2);
    await tester.tap(find.text('Retry'));
    await flushUi(tester);
    expect(find.byType(PostGridCard), findsNWidgets(2));
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Load more'), findsOneWidget);
    app.adapter.fetch = (_) async => throw const KitsuNetworkException(
        code: NetworkErrorCode.rateLimited, statusCode: 429);
    await tester.runAsync(() =>
        app.container.read(tagSearchFeedProvider(args).notifier).loadMore());
    await flushUi(tester);
    expect(find.byType(PostGridCard), findsNWidgets(2));
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('tag feed passes configured column count to grid cards',
      (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedConfig(const FeedViewConfig(columnCount: 4)));
    await flushUi(tester);
    expect(
        tester
            .widgetList<PostGridCard>(find.byType(PostGridCard))
            .every((card) => card.columnCount == 4),
        isTrue);
    await openViewer(tester);
    await viewer(tester).args.onSearchTag!('dense_grid_tag');
    await flushUi(tester);
    expect(
        tester
            .widgetList<PostGridCard>(find.byType(PostGridCard))
            .every((card) => card.columnCount == 4),
        isTrue);
  });

  testWidgets('fast Back cancels HTTP, disposes state and ignores late success',
      (tester) async {
    final app = await boot(tester);
    await openViewer(tester);
    final original = tester.state(find.byType(FullscreenViewerScreen));
    final pending = Completer<FeedPageResult>();
    app.adapter.fetch =
        (_) => pending.future; // Intentionally ignores cancellation.
    await viewer(tester).args.onSearchTag!('cancelled_tag');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final args = tagArgs(tester);
    final controller = app.container.read(tagSearchFeedProvider(args).notifier);
    await waitForRequest(tester, app, 'cancelled_tag');
    final request = app.adapter.requests.last;
    expect(request.tags, ['cancelled_tag']);
    expect(request.cancelToken!.isCancelled, isFalse);
    await systemBack(tester);
    expect(request.cancelToken!.isCancelled, isTrue);
    expect(controller.mounted, isFalse);
    expect(app.container.exists(tagSearchFeedProvider(args)), isFalse);
    expect(app.container.exists(tagFeedBookmarkIdsProvider(args)), isFalse);
    expect(tester.state(find.byType(FullscreenViewerScreen)), same(original));
    pending.complete(FeedPageResult(
        posts: syntheticPosts(4), hasMore: false, rawPostCount: 4));
    await tester.pumpAndSettle();
    expect(app.container.exists(tagSearchFeedProvider(args)), isFalse);
    expect(app.state.queryTags, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('query edits cancel stale HTTP and do not write the main query',
      (tester) async {
    final app = await boot(tester);
    await openViewer(tester);
    final old = Completer<FeedPageResult>();
    app.adapter.fetch = (request) =>
        request.tags.length == 1 && request.tags.contains('old_tag')
            ? old.future
            : Future.value(FeedPageResult(
                posts: syntheticPosts(1, offset: 100),
                hasMore: false,
                rawPostCount: 1));
    await viewer(tester).args.onSearchTag!('old_tag');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final args = tagArgs(tester);
    await waitForRequest(tester, app, 'old_tag');
    final oldRequest = app.adapter.requests.last;
    await tester.tap(find.byKey(const Key('tag-feed-search')));
    // A loading feed keeps animating behind this sheet, so do not settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'new_tag');
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await flushUi(tester);
    expect(oldRequest.cancelToken!.isCancelled, isTrue);
    expect(app.container.read(tagSearchFeedProvider(args)).queryTags,
        ['old_tag', 'new_tag']);
    await tester.tap(find.byKey(const Key('tag-feed-search')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byKey(const Key('tag-chip-old_tag')),
        matching: find.byIcon(Icons.close_rounded)));
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await flushUi(tester);
    old.complete(FeedPageResult(
        posts: syntheticPosts(5), hasMore: false, rawPostCount: 5));
    await flushUi(tester);
    expect(
        app.container.read(tagSearchFeedProvider(args)).rawPosts.single.postId,
        '900');
    expect(app.state.queryTags, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Bookmarks viewer tag search keeps collection and active feed intact',
      (tester) async {
    final app = await boot(tester);
    final otherId = (await tester.runAsync(() => app.db.profilesDao
        .insertProfile(ProfilesCompanion.insert(
            serverId: app.serverId, name: 'Other synthetic profile'))))!;
    await tester.runAsync(() => app.container
        .read(feedActionsProvider)
        .bookmarkPosts(otherId, app.state.visiblePosts.take(2)));
    final router = app.container.read(appRouterProvider);
    router.go(AppRoutes.bookmarks);
    await flushUi(tester);
    final bookmarks =
        tester.widget<BookmarksScreen>(find.byType(BookmarksScreen));
    final loaded = app.container.read(bookmarksControllerProvider).requireValue;
    bookmarks.onOpenBookmark(
        loaded.entries.map((e) => e.toBooruPost()).toList(),
        1,
        otherId,
        loaded.entries.first.apiType);
    await flushUi(tester);
    final original = tester.state(find.byType(FullscreenViewerScreen));
    final calls = app.adapter.requests.length;
    final active = app.container.read(activeProfileProvider).requireValue;
    await tapViewerTag(tester, 'synthetic');
    await flushUi(tester);
    expect(find.byKey(const Key('tag-search-feed')), findsOneWidget);
    expect(
        app.container.read(activeProfileProvider).requireValue, same(active));
    expect(app.state.queryTags, isEmpty);
    expect(app.container.exists(feedControllerProvider(otherId)), isFalse);
    expect(app.container.exists(profileSearchControllerProvider(otherId)),
        isFalse);
    await systemBack(tester);
    expect(tester.state(find.byType(FullscreenViewerScreen)), same(original));
    expect(viewer(tester).args.initialIndex, 1);
    await systemBack(tester);
    expect(find.byType(BookmarksScreen), findsOneWidget);
    expect(app.adapter.requests.length, calls + 1);
  });

  testWidgets('Bookmarks reveal the last viewed tile after a swipe',
      (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() => app.container
        .read(feedActionsProvider)
        .bookmarkPosts(app.profileId, syntheticPosts(50)));
    app.container.read(appRouterProvider).go(AppRoutes.bookmarks);
    await flushUi(tester);
    final scroll = tester
        .widget<CustomScrollView>(find.byKey(const Key('bookmarks-scroll')))
        .controller!;
    scroll.jumpTo(500);
    await tester.pumpAndSettle();
    final offset = scroll.offset;
    final card = find.byType(BookmarkScreenTile).hitTestable().first;
    await tester.tap(card);
    await flushUi(tester);
    await systemBack(tester);
    expect(scroll.offset, offset);

    await tester.tap(card);
    await flushUi(tester);
    final targetId = viewer(tester).args.posts[42].postId;
    final target = find.byWidgetPredicate((widget) =>
        widget is BookmarkScreenTile &&
        widget.entry.bookmark.postId == targetId);
    expect(target, findsNothing);
    tester
        .widget<PageView>(find.byKey(const Key('viewer-pages')))
        .controller!
        .jumpToPage(42);
    await tester.pumpAndSettle();
    await systemBack(tester);
    expect(target.hitTestable(), findsOneWidget);
  });

  testWidgets(
      'Pools viewer and related viewer preserve their full return stack',
      (tester) async {
    final adapter = _PoolAdapter();
    final app = await boot(tester, adapter: adapter);
    app.container
        .read(appRouterProvider)
        .push(AppRoutes.pools, extra: app.profileId);
    await flushUi(tester);
    final poolsState = tester.state(find.byType(PoolsScreen));
    await tester.tap(find.byKey(const Key('pool-card-synthetic-pool')));
    await flushUi(tester);
    final poolViewer = tester.state(find.byType(FullscreenViewerScreen));
    unawaited(
        Future.sync(() => viewer(tester).args.onOpenRelatedPost!('related')));
    await flushUi(tester);
    final relatedViewer = tester.state(find.byType(FullscreenViewerScreen));
    expect(viewer(tester).args.posts.single.postId, 'related');
    await tapViewerTag(tester, 'related_tag');
    await flushUi(tester);
    expect(tagArgs(tester).initialQuery, 'related_tag');
    await systemBack(tester);
    expect(
        tester.state(find.byType(FullscreenViewerScreen)), same(relatedViewer));
    await systemBack(tester);
    expect(tester.state(find.byType(FullscreenViewerScreen)), same(poolViewer));
    await systemBack(tester);
    expect(tester.state(find.byType(PoolsScreen)), same(poolsState));
  });

  testWidgets(
      'twenty tag hops stop at eight sessions and release every popped session',
      (tester) async {
    final app = await boot(tester,
        adapter: WidgetTestAdapter(posts: syntheticPosts(2)));
    await openViewer(tester);
    final sessions = <TagFeedLaunchArgs>[];
    for (var i = 0; i < TagFeedLaunchArgs.maxStackDepth; i++) {
      await viewer(tester).args.onSearchTag!('tag_$i');
      await flushUi(tester);
      sessions.add(tagArgs(tester));
      await openViewer(tester);
    }
    final topViewer = tester.state(find.byType(FullscreenViewerScreen));
    final calls = app.adapter.requests.length;
    for (var i = 8; i < 22; i++) {
      await viewer(tester).args.onSearchTag!('tag_$i');
      await tester.pump();
    }
    expect(tester.state(find.byType(FullscreenViewerScreen)), same(topViewer));
    expect(app.adapter.requests.length, calls);
    for (final args in sessions.reversed) {
      await systemBack(tester); // viewer -> tag feed
      expect(tagArgs(tester), same(args));
      await systemBack(tester); // tag feed -> previous viewer
      expect(app.container.exists(tagSearchFeedProvider(args)), isFalse);
    }
    await systemBack(tester);
    expect(find.byKey(const Key('feed-scroll')), findsOneWidget);
  });

  testWidgets(
      'memory cap respects RAM settings without persisting tag sessions',
      (tester) async {
    final adapter = WidgetTestAdapter()
      ..fetch = (request) async => request.tags.contains('bounded_tag')
          ? FeedPageResult(
              posts: syntheticPosts(request.limit,
                  offset: (request.page - 1) * request.limit),
              hasMore: true,
              rawPostCount: request.limit,
              nextPage: request.page + 1)
          : FeedPageResult(
              posts: syntheticPosts(20), hasMore: false, rawPostCount: 20);
    final app =
        await boot(tester, adapter: adapter, alwaysTags: ['always_tag']);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setRamBudgetConfig(const RamBudgetConfig(maxRetainedFeedPosts: 5)));
    await flushUi(tester);
    final originalPosts = app.state.rawPosts;
    await openViewer(tester);
    await viewer(tester).args.onSearchTag!('bounded_tag');
    await flushUi(tester);
    final args = tagArgs(tester);
    final controller = app.container.read(tagSearchFeedProvider(args).notifier);
    final state = app.container.read(tagSearchFeedProvider(args));
    expect(controller.maxPosts, 5);
    expect(state.rawPosts.length, 5);
    expect(state.hasMore, isTrue);
    expect(app.adapter.requests.last.tags, ['bounded_tag', 'always_tag']);
    expect(app.adapter.requests.last.limit, 5);
    expect(app.state.rawPosts, same(originalPosts));
    await tester.runAsync(controller.loadMore);
    final next = app.container.read(tagSearchFeedProvider(args));
    expect(next.rawPosts.map((post) => post.postId),
        ['995', '994', '993', '992', '991']);
    expect(next.hasMore, isTrue);
    expect(next.nextPage, 3);
  });

  for (final layout in FeedLayoutType.values) {
    testWidgets('tag $layout preserves a visible tile through pagination',
        (tester) async {
      final gate = Completer<FeedPageResult>();
      final adapter = WidgetTestAdapter()
        ..fetch = (request) async {
          if (request.page > 1) return gate.future;
          return FeedPageResult(
              posts: syntheticPosts(40),
              hasMore: true,
              nextPage: 2,
              rawPostCount: 40);
        };
      final app = await boot(tester, adapter: adapter);
      await tester.runAsync(() async {
        final settings =
            app.container.read(kitsuSettingsControllerProvider.notifier);
        await settings
            .setFeedConfig(FeedViewConfig(layoutType: layout, columnCount: 2));
        await settings.setRamBudgetConfig(
            const RamBudgetConfig(maxRetainedFeedPosts: 40));
      });
      await flushUi(tester);
      app.container.read(appRouterProvider).push(AppRoutes.tagFeed,
          extra: TagFeedLaunchArgs(
              profile: app.container.read(activeProfileProvider).requireValue!,
              initialQuery: 'fox'));
      await flushUi(tester);

      final scroll = tester
          .widget<CustomScrollView>(find.byKey(const Key('tag-feed-scroll')))
          .controller!;
      scroll.jumpTo(3600);
      await tester.pumpAndSettle();
      final viewport = tester.getRect(find.byKey(const Key('tag-feed-scroll')));
      final anchor = find
          .byWidgetPredicate((widget) =>
              widget is PostGridCard &&
              tester.getTopLeft(find.byKey(widget.key!)).dy >= viewport.top)
          .first;
      final anchorKey = tester.widget<PostGridCard>(anchor).key!;
      final anchorTile = find.byKey(anchorKey);
      final before = tester.getTopLeft(anchorTile).dy;

      final provider = tagSearchFeedProvider(tagArgs(tester));
      final load = app.container.read(provider.notifier).loadMore();
      await tester.pump();
      expect(app.container.read(provider).isLoadingMore, isTrue);
      final slivers = tester
          .widget<CustomScrollView>(find.byKey(const Key('tag-feed-scroll')))
          .slivers;
      expect(
          slivers
              .whereType<SliverToBoxAdapter>()
              .where((sliver) => sliver.child is TextButton),
          isEmpty);
      expect(find.text('Download selected'), findsNothing);
      gate.complete(FeedPageResult(
          posts: syntheticPosts(6, offset: 40),
          hasMore: false,
          rawPostCount: 6));
      await load;
      await flushUi(tester);
      expect(app.container.read(provider).rawPosts.first.postId, '994');
      expect(tester.getTopLeft(anchorTile).dy, closeTo(before, 1));
      expect(find.text('Download selected'), findsNothing);
    });
  }

  testWidgets('tag viewer pages through a trim and returns to a new tile',
      (tester) async {
    final gate = Completer<FeedPageResult>();
    final adapter = WidgetTestAdapter()
      ..fetch = (request) async {
        if (!request.tags.contains('fox')) {
          return FeedPageResult(
              posts: syntheticPosts(12), hasMore: false, rawPostCount: 12);
        }
        if (request.page == 2) return gate.future;
        return FeedPageResult(
            posts: syntheticPosts(12),
            hasMore: true,
            nextPage: 2,
            rawPostCount: 12);
      };
    final app = await boot(tester, adapter: adapter);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setRamBudgetConfig(const RamBudgetConfig(maxRetainedFeedPosts: 15)));
    await flushUi(tester);
    final mainPosts = app.state.rawPosts;
    app.container.read(appRouterProvider).push(AppRoutes.tagFeed,
        extra: TagFeedLaunchArgs(
            profile: app.container.read(activeProfileProvider).requireValue!,
            initialQuery: 'fox'));
    await flushUi(tester);
    await openViewer(tester);
    final pages = tester
        .widget<PageView>(find.byKey(const Key('viewer-pages')))
        .controller!;
    pages.jumpToPage(9);
    await tester.pump();
    expect(find.text('10 / 12'), findsOneWidget);
    expect(adapter.requests.last.page, 2);
    gate.complete(FeedPageResult(
        posts: syntheticPosts(8, offset: 12), hasMore: false, rawPostCount: 8));
    await flushUi(tester);
    expect(find.text('5 / 15'), findsOneWidget);
    expect(find.byKey(const ValueKey('991')).hitTestable(), findsOneWidget);
    pages.jumpToPage(12);
    await tester.pumpAndSettle();
    await systemBack(tester);
    expect(find.byKey(const Key('tag-post-983')).hitTestable(), findsOneWidget);
    expect(app.state.rawPosts, same(mainPosts));
  });

  testWidgets('viewer blacklist removes matching posts even with Hide viewed',
      (tester) async {
    final posts = syntheticPosts(12);
    for (final index in [1, 2]) {
      posts[index] = posts[index].copyWith(tags: const ['viewer_blocked']);
    }
    final adapter = WidgetTestAdapter()
      ..fetch = (request) async => request.page == 1
          ? FeedPageResult(
              posts: posts, hasMore: true, nextPage: 2, rawPostCount: 12)
          : const FeedPageResult(
              posts: [
                BooruPost(postId: 'new-blocked', tags: ['viewer_blocked']),
                BooruPost(postId: 'new-visible'),
              ],
              hasMore: false,
              rawPostCount: 2);
    final app = await boot(tester, adapter: adapter);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedConfig(const FeedViewConfig(hideViewed: true)));
    await flushUi(tester);
    await openViewer(tester);
    final pages = tester
        .widget<PageView>(find.byKey(const Key('viewer-pages')))
        .controller!;
    pages.jumpToPage(1);
    await tester.pumpAndSettle();
    pages.jumpToPage(0);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('1000')).hitTestable(), findsOneWidget);
    expect(app.state.visiblePosts.map((post) => post.postId),
        isNot(contains('1000')));
    pages.jumpToPage(1);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('viewer-info')));
    await flushUi(tester);
    await tester.longPress(find.byKey(const Key('viewer-tag-viewer_blocked')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tag-action-blacklist')));
    await flushUi(tester);
    final live = viewer(tester).args.livePosts!;
    expect(live.value.map((post) => post.postId),
        ['1000', ...posts.skip(3).map((post) => post.postId)]);
    await systemBack(tester);
    expect(find.byKey(const ValueKey('997')).hitTestable(), findsOneWidget);
    await tester.runAsync(app.controller.loadMore);
    await flushUi(tester);
    expect(live.value.map((post) => post.postId),
        ['1000', ...posts.skip(3).map((post) => post.postId), 'new-visible']);
    pages.jumpToPage(0);
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const Key('viewer-pages')),
        const Offset(-650, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('997')).hitTestable(), findsOneWidget);
  });

  for (final tagFeed in [false, true]) {
    testWidgets('Zerochan includes and composes multi-word tags in '
        '${tagFeed ? 'Tag Search' : 'Feed'}', (tester) async {
      const apiType = BooruApiType.zerochan;
      final posts = [const BooruPost(postId: '1', tags: ['Night Sky'])];
      final app = await boot(tester,
          apiType: apiType,
          adapter: WidgetTestAdapter(posts: posts, apiType: apiType));
      await tester.runAsync(() => app.container
          .read(kitsuSettingsControllerProvider.notifier)
          .setFeedLongPressAction(FeedLongPressAction.info));
      await flushUi(tester);
      if (tagFeed) {
        await openViewer(tester);
        await viewer(tester).args.onSearchTag!('Fantasy World');
        await flushUi(tester);
      } else {
        await tester.tap(find.byKey(const Key('feed-search')));
        await tester.pumpAndSettle();
        await tester.enterText(
            find.byKey(const Key('tag-composer-input')), 'Fantasy World');
        await tester.tap(find.byKey(const Key('tag-composer-search')));
        await flushUi(tester);
      }
      expect(app.adapter.requests.last.tags, ['Fantasy World']);
      await tester.longPress(find.byType(PostGridCard).hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Night Sky'));
      await flushUi(tester);
      expect(app.adapter.requests.last.tags, ['Fantasy World', 'Night Sky']);

      await tester.tap(
          find.byKey(Key(tagFeed ? 'tag-feed-search' : 'feed-search')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tag-chip-Fantasy World')), findsOneWidget);
      expect(find.byKey(const ValueKey('tag-chip-Night Sky')), findsOneWidget);
      await tester.enterText(
          find.byKey(const Key('tag-composer-input')), 'Winter Moon, Red Fox');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await flushUi(tester);
      expect(app.adapter.requests.last.tags,
          ['Fantasy World', 'Night Sky', 'Winter Moon', 'Red Fox']);
    });
  }

  testWidgets(
      'identical queries have separate disposable family state and filters',
      (tester) async {
    final app = await boot(tester);
    await openViewer(tester);
    await viewer(tester).args.onSearchTag!('same_tag');
    await flushUi(tester);
    final first = tagArgs(tester);
    await openViewer(tester);
    await viewer(tester).args.onExcludeTag!('same_tag');
    await flushUi(tester);
    final second = tagArgs(tester);
    expect(second.initialQuery, '-same_tag');
    expect(app.adapter.requests.last.tags, ['-same_tag']);
    await tester.tap(find.byKey(const Key('tag-feed-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Score'));
    await flushUi(tester);
    expect(app.container.read(tagSearchFeedProvider(second)).sortOrder,
        PostSortOrder.score);
    expect(app.container.read(tagSearchFeedProvider(first)).sortOrder,
        PostSortOrder.newest);
    expect(app.state.sortOrder, PostSortOrder.newest);
    app.container.read(appRouterProvider).pop(); // filter sheet
    await tester.pumpAndSettle();
    await systemBack(tester);
    await systemBack(tester);
    await openViewer(tester);
    await viewer(tester).args.onSearchTag!('same_tag');
    await flushUi(tester);
    final third = tagArgs(tester);
    expect(third.initialQuery, first.initialQuery);
    expect(third, isNot(same(first)));
    expect(app.container.read(tagSearchFeedProvider(third).notifier),
        isNot(same(app.container.read(tagSearchFeedProvider(first).notifier))));
  });
}

class _PendingSettingsController extends KitsuSettingsController {
  _PendingSettingsController(this.pending, this.onBuild);
  final Future<KitsuAppPreferences> pending;
  final VoidCallback onBuild;

  @override
  Future<KitsuAppPreferences> build() {
    onBuild();
    return pending;
  }
}

class _PoolAdapter extends WidgetTestAdapter implements PoolCapableAdapter {
  final pool =
      BooruPool(id: 'synthetic-pool', name: 'Synthetic pool', postCount: 2);

  @override
  Future<PoolPageResult> fetchPools(
          {String? query,
          int page = 1,
          int limit = 20,
          CancelToken? cancelToken}) async =>
      PoolPageResult(pools: [pool], hasMore: false, page: page);

  @override
  Future<BooruPool?> fetchPoolById(String poolId,
          {CancelToken? cancelToken}) async =>
      pool;

  @override
  Future<List<BooruPost>> fetchPoolPosts(BooruPool pool,
          {int limit = 100, CancelToken? cancelToken}) async =>
      syntheticPosts(2);

  @override
  Future<List<BooruPool>> fetchPoolsForPost(String postId,
          {CancelToken? cancelToken}) async =>
      [];

  @override
  Future<BooruPost?> fetchPostById(String postId,
          {CancelToken? cancelToken}) async =>
      const BooruPost(postId: 'related', tags: ['related_tag']);
}
