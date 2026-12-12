import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/features/booru_adapters/booru_adapters.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/features/feed/presentation/post_info_sheet.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/features/settings/settings.dart';

import 'feed_test_support.dart';
import 'tag_navigation_test.dart'
    show boot, openViewer, systemBack, tapViewerTag;

void main() {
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
        matching: find.byType(AnimatedSlide));
    expect(tester.widget<AnimatedSlide>(dock).duration, Duration.zero);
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
        tester
            .widget<SliverMasonryGrid>(find.byKey(const Key('masonry-feed')))
            .mainAxisSpacing,
        9);
  });
  for (final layout in FeedLayoutType.values) {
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
}
