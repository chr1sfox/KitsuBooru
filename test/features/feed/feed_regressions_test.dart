import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/features/booru_adapters/booru_adapters.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/feed/presentation/grid_scroll_position.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/features/feed/presentation/post_info_sheet.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/features/settings/settings.dart';

import 'feed_test_support.dart';
import 'tag_navigation_test.dart'
    show boot, openViewer, systemBack, tapViewerTag;

void main() {
  testWidgets('keeps the mounted grid during adapter and search reloads',
      (tester) async {
    final dependency = StateProvider<Future<BooruAdapter>?>((_) => null);
    final adapter = WidgetTestAdapter(posts: syntheticPosts(80));
    final app = (await tester.runAsync(() => FeedTestApp.create(
        adapter: adapter,
        adapterResolver: (ref) async =>
            await ref.watch(dependency) ?? adapter)))!;
    addTearDown(app.close);
    await pumpTestApp(tester, app);

    final grid = find.byKey(const Key('masonry-feed'));
    final element = tester.element(grid);
    final scroll = tester
        .widget<CustomScrollView>(find.byKey(const Key('feed-scroll')))
        .controller!;
    scroll.jumpTo(4500);
    await tester.pumpAndSettle();
    final offset = scroll.offset;
    final pending = Completer<BooruAdapter>();
    app.container.read(dependency.notifier).state = pending.future;
    final adapterProvider = booruAdapterForProfileProvider(app.profileId);
    final searchProvider = profileSearchControllerProvider(app.profileId);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.element(grid), same(element));
      expect(scroll.offset, offset);
      if (app.container.read(searchProvider) is AsyncLoading) break;
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    for (final dependency in [
      app.container.read(adapterProvider),
      app.container.read(searchProvider),
    ]) {
      expect(dependency, isA<AsyncLoading>());
      expect(dependency.hasValue, isTrue);
      expect(dependency.asData, isNull);
    }
    pending.complete(adapter);
    await flushUi(tester);
    expect(tester.element(grid), same(element));
    expect(scroll.offset, offset);
  });

  testWidgets('reduced animations apply to bottom navigation', (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setReduceAnimations(true));
    await flushUi(tester);
    expect(
        tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .themeAnimationDuration,
        Duration.zero);
    final dock = find.ancestor(
        of: find.byKey(const Key('nav-downloads')),
        matching: find.byType(AnimatedSize));
    expect(tester.widget<AnimatedSize>(dock).duration, Duration.zero);
  });
  testWidgets('effective grid spacing on main feed', (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedConfig(const FeedViewConfig(cardSpacing: 9)));
    await flushUi(tester);
    expect(
        app.container
            .read(effectiveFeedConfigProvider(app.profileId))
            .requireValue
            .cardSpacing,
        9);
    expect(
        (tester
                .widget<SliverGrid>(find.byKey(const Key('masonry-feed')))
                .gridDelegate as MasonrySliverGridDelegate)
            .mainAxisSpacing,
        9);
  });

  testWidgets('a hidden-only trim preserves masonry and its scroll position',
      (tester) async {
    final app = await boot(tester);
    await app.controller.updatePostFilter((posts) => FeedFilterResult(
          visiblePosts:
              posts.where((post) => !post.tags.contains('blocked_tag')).toList(),
          hiddenPosts:
              posts.where((post) => post.tags.contains('blocked_tag')).toList(),
        ));
    await tester.pumpAndSettle();
    final grid = find.byKey(const Key('masonry-feed'));
    final element = tester.element(grid);
    final scroll = tester
        .widget<CustomScrollView>(find.byKey(const Key('feed-scroll')))
        .controller!;
    scroll.jumpTo(1600);
    await tester.pumpAndSettle();
    final offset = scroll.offset;
    expect(offset, greaterThan(0));
    expect(app.state.visiblePosts.first.postId, '999');
    expect(app.controller.trimRetainedPosts(maxPosts: 49), 1);
    await tester.pumpAndSettle();
    expect(app.state.visiblePosts.first.postId, '999');
    expect(tester.element(grid), same(element));
    expect(scroll.offset, offset);
  });

  for (final layout in FeedLayoutType.values) {
    testWidgets('preserves the bottom $layout card when the head is trimmed',
        (tester) async {
      final posts = syntheticPosts(120)
          .map((post) => post.copyWith(
              width: 120, height: post.postId == '881' ? 360 : 120))
          .toList();
      final app = await boot(tester, adapter: WidgetTestAdapter(posts: posts));
      await tester.runAsync(() async {
        await app.container
            .read(kitsuSettingsControllerProvider.notifier)
            .setFeedConfig(FeedViewConfig(
                layoutType: layout, columnCount: 2, cardPadding: 17));
      });
      await flushUi(tester);
      await app.controller.updatePostFilter((posts) {
        final hidden = posts.where((post) => post.postId == '1000').toList();
        return FeedFilterResult(
            visiblePosts: posts.where((post) => post.postId != '1000').toList(),
            hiddenPosts: hidden,
            uniqueHiddenCount: hidden.length);
      });
      await tester.pumpAndSettle();
      expect(app.state.uniqueHiddenCount, 1);
      expect(find.byKey(const Key('hidden-counter')), findsOneWidget);
      final scroll = tester
          .widget<CustomScrollView>(find.byKey(const Key('feed-scroll')))
          .controller!;
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      // The first jump can land on an estimated extent while laying out the tail.
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final lastCard = find.byKey(const Key('post-881'));
      final beforeTop = tester.getTopLeft(lastCard).dy;
      final beforeOffset = scroll.offset;
      expect(app.controller.trimRetainedPosts(maxPosts: 8), 112);
      await tester.pumpAndSettle();
      expect(app.state.rawPosts, hasLength(8));
      expect(scroll.offset, greaterThan(0));
      expect(tester.getTopLeft(lastCard).dy, closeTo(beforeTop, 2),
          reason: 'Scroll moved from $beforeOffset to ${scroll.offset} of '
              '${scroll.position.maxScrollExtent}. '
              'The last card is ${tester.getSize(lastCard).height} px tall.');
      expect(app.state.uniqueHiddenCount, 0);
    });

    testWidgets('retain scroll position as the $layout feed window moves',
        (tester) async {
      final adapter = WidgetTestAdapter();
      adapter.fetch = (req) async => FeedPageResult(
          posts: syntheticPosts(req.page == 1 ? 40 : 6,
              offset: req.page == 1 ? 0 : 40),
          nextPage: req.page + 1,
          hasMore: true,
          rawPostCount: req.page == 1 ? 40 : 6);
      final app = await boot(tester, adapter: adapter);
      final settings =
          app.container.read(kitsuSettingsControllerProvider.notifier);
      await tester.runAsync(() async {
        await settings
            .setFeedConfig(FeedViewConfig(layoutType: layout, columnCount: 2));
        await settings.setRamBudgetConfig(
            const RamBudgetConfig(maxRetainedFeedPosts: 40));
      });
      await flushUi(tester);
      final scroll = tester
          .widget<CustomScrollView>(find.byKey(const Key('feed-scroll')))
          .controller!;
      scroll.jumpTo(3300);
      await flushUi(tester);
      final before = scroll.offset;
      await tester.runAsync(app.controller.loadMore);
      await flushUi(tester);
      expect(app.state.rawPosts, hasLength(40));
      expect(app.state.rawPosts.first.postId, '994');
      expect(app.state.rawPosts.last.postId, '955');
      expect(scroll.offset, lessThan(before - 900));
      expect(scroll.offset, greaterThan(before - 1700));
      expect(adapter.requests, hasLength(2));
    });
  }
  test('preserve typed query', () async {
    final app = await FeedTestApp.create(alwaysTags: ['always_tag']);
    addTearDown(app.close);
    final search = profileSearchControllerProvider(app.profileId);
    await app.container.read(search.notifier).setQuery('fox');
    await app.controller
        .search(app.container.read(search).requireValue.effectiveTags);
    await app.controller.saveSession();
    app.container.invalidate(search);
    final restored = await app.container.read(search.future);
    expect(restored.rawQuery, 'fox');
  });
  testWidgets('tag feed long press bookmark', (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedLongPressAction(FeedLongPressAction.bookmark));
    await flushUi(tester);
    await openViewer(tester);
    await tapViewerTag(tester, 'blocked_tag');
    await flushUi(tester);
    expect(find.byKey(const Key('tag-search-feed')), findsOneWidget);
    await tester.longPress(find.byType(PostGridCard).hitTestable().first);
    await flushUi(tester);
    expect(find.byType(PostInfoSheet), findsNothing);
    final saved = await tester.runAsync(() => app.db.bookmarksDao
        .getBookmarkByProfileAndPostId(app.profileId, '1000'));
    expect(saved, isNotNull);
  });
  for (final type in [BooruApiType.danbooru, BooruApiType.e621]) {
    test('$type score page 2', () async {
      final app = await FeedTestApp.create(waitForFeed: false);
      addTearDown(app.close);
      final site = BooruSiteContext(
          serverId: app.serverId,
          profileId: app.profileId,
          apiType: type,
          baseUrl: 'https://synthetic.example.test',
          authType: AuthType.anonymous);
      final pages = <String>[];
      final dio = Dio();
      addTearDown(dio.close);
      dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        final page = options.uri.queryParameters['page']!;
        pages.add(page);
        final body = List.generate(
            2,
            (i) => {
                  'id': (page == '1' ? 10 : 20) - i,
                  'rating': 'g',
                  'file_url': 'https://synthetic.example.test/file.jpg',
                  'file': {'url': 'https://synthetic.example.test/file.jpg'}
                });
        handler.resolve(Response(
            requestOptions: options,
            statusCode: 200,
            data: type == BooruApiType.danbooru ? body : {'posts': body}));
      }));
      final BooruAdapter adapter = type == BooruApiType.danbooru
          ? DanbooruAdapter(siteContext: site, dio: dio)
          : E621Adapter(siteContext: site, dio: dio);
      final c = FeedController(
          profileId: app.profileId,
          adapterResolver: () async => adapter,
          sessionsDao: app.db.feedSessionsDao,
          pageSize: 2);
      addTearDown(c.dispose);
      await c.search([], sortOrder: PostSortOrder.score);
      expect(c.state.rawPosts, hasLength(2));
      expect(c.state.nextPage, 2);
      await c.loadMore();
      expect(c.state.rawPosts, hasLength(4));
      expect(c.state.hasMore, isTrue);
      expect(pages, ['1', '2'],
          reason:
              'posts=${c.state.rawPosts.length}, hasMore=${c.state.hasMore}, loop=${c.state.stoppedByLoopGuard}');
    });
  }
  testWidgets('hide viewed after swipe', (tester) async {
    final app = await boot(tester);
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedConfig(const FeedViewConfig(hideViewed: true)));
    await flushUi(tester);
    expect(app.state.hideViewed, isTrue);
    await openViewer(tester);
    final pages = find.byKey(const Key('viewer-pages'));
    await tester.drag(pages, const Offset(-650, 0));
    await flushUi(tester);
    expect(tester.widget<PageView>(pages).controller!.page, 1);
    await systemBack(tester);
    expect(app.state.viewedPostIds, containsAll(['1000', '999']),
        reason: 'first visible=${app.state.visiblePosts.first.postId}');
  });

  testWidgets(
      'deep masonry scroll builds only visible cards and preserves exact column X and card Y on front trim',
      (tester) async {
    final posts = [
      for (var i = 0; i < 400; i++)
        BooruPost(
          postId: '${1000 - i}',
          width: 300,
          height: i.isEven ? 300 : 480,
          rating: PostRating.general,
        ),
    ];
    final app = await boot(tester, adapter: WidgetTestAdapter(posts: posts));
    final scroll = tester
        .widget<CustomScrollView>(find.byKey(const Key('feed-scroll')))
        .controller!;
    scroll.jumpTo(scroll.position.maxScrollExtent - 600);
    await flushUi(tester);

    // Leading index-0 card must NOT be built when viewport is scrolled deep down.
    expect(find.byKey(const ValueKey('post-1000')), findsNothing);
    final visibleCards =
        tester.widgetList<PostGridCard>(find.byType(PostGridCard)).toList();
    expect(visibleCards, isNotEmpty);
    final targetPostId = visibleCards.first.post.postId;
    final targetFinder = find.byKey(ValueKey('post-$targetPostId'));
    final beforeRect = tester.getRect(targetFinder);
    final beforeOffset = scroll.offset;

    expect(app.controller.trimRetainedPosts(maxPosts: 150), 250);
    await flushUi(tester);

    expect(app.state.rawPosts, hasLength(150));
    expect(scroll.offset, lessThan(beforeOffset));
    final afterRect = tester.getRect(targetFinder);
    expect(afterRect.left, closeTo(beforeRect.left, 0.5));
    expect(afterRect.top, closeTo(beforeRect.top, 1.5));
  });
}
