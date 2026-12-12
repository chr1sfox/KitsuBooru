import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';
import 'package:kitsu/features/bookmarks/bookmarks.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/features/feed/providers/feed_actions_provider.dart';
import 'package:kitsu/features/settings/settings.dart';

import 'feed_test_support.dart';
import 'tag_navigation_test.dart'
    show boot, systemBack, openViewer, tapViewerTag, viewer;

void main() {
  testWidgets('same bookmark toggled through nested viewer routes',
      (tester) async {
    final app = await boot(tester);
    final button = find.byKey(const Key('viewer-bookmark'));
    Future<void> check(String step) async {
      final args = viewer(tester).args;
      final id = args.posts[args.initialIndex].postId;
      final saved = await tester.runAsync(() =>
          app.db.bookmarksDao.getBookmarkByProfileAndPostId(app.profileId, id));
      final filled = (tester.widget<IconButton>(button).icon as Icon).icon ==
          Icons.bookmark_rounded;
      expect(id, '1000');
      expect(filled, saved != null, reason: step);
      expect(filled, step == 'nested after tap' || step == 'returned');
    }

    await openViewer(tester);
    await check('original');
    await tapViewerTag(tester, 'blocked_tag');
    await flushUi(tester);
    await openViewer(tester);
    await tester.tap(button);
    await flushUi(tester);
    await check('nested after tap');
    await systemBack(tester);
    await systemBack(tester);
    await check('returned');
    await tester.tap(button);
    await flushUi(tester);
    await check('original after tap');
  });
  testWidgets('compare Settings and Feed after changing columns in the sheet',
      (tester) async {
    final app = await boot(tester);
    final c = app.container;
    final global = c.read(kitsuSettingsControllerProvider.notifier);
    Future<void> columns(int count, {int? local}) async {
      await tester.runAsync(() => global.updateFeed(
          (base) => FeedSettingsOverrides(columnCount: count).applyTo(base)));
      await flushUi(tester);
      final grid = tester
          .widget<SliverMasonryGrid>(find.byKey(const Key('masonry-feed')));
      final delegate =
          grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
      final layers = c.read(settingsLayersProvider(app.profileId)).requireValue;
      expect(
          c
              .read(kitsuSettingsControllerProvider)
              .requireValue
              .feedConfig
              .columnCount,
          count);
      expect(layers.profile.feed.columnCount, local);
      expect(delegate.crossAxisCount, local ?? count);
    }

    await columns(3);
    await tester.tap(find.byKey(const Key('filter-display')));
    await tester.pumpAndSettle();
    final scroll = find.descendant(
        of: find.byType(BottomSheet), matching: find.byType(Scrollable));
    await tester.dragUntilVisible(
        find.byKey(const Key('columns-2')).hitTestable(),
        scroll,
        const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('columns-2')));
    await flushUi(tester);
    await systemBack(tester);
    await columns(2, local: 2);
    await columns(4, local: 2);
    await tester.runAsync(app.controller.refresh);
    await flushUi(tester);
    expect(
        c
            .read(effectiveFeedConfigProvider(app.profileId))
            .requireValue
            .columnCount,
        2);
    await tester.tap(find.byKey(const Key('nav-settings')));
    await flushUi(tester);
    final reset = find.byKey(const ValueKey('inherit-columnCount'));
    await tester.ensureVisible(reset);
    await flushUi(tester);
    expect(find.text('Profile · 2'), findsOneWidget);
    expect(find.text('Use global settings (4)'), findsOneWidget);
    await tester.tap(reset);
    await flushUi(tester);
    expect(reset, findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, 360));
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('nav-feed')));
    await flushUi(tester);
    await columns(4);
  });
  testWidgets('reset shows the next layer for one field at a time',
      (tester) async {
    final app = await boot(tester);
    final c = app.container;
    final store = c.read(settingsOverrideStoreProvider);
    await tester.runAsync(() async {
      await c
          .read(kitsuSettingsControllerProvider.notifier)
          .setFeedConfig(const FeedViewConfig(columnCount: 4));
      await store.updateServer(
          app.serverId,
          (_) => const SettingsOverrideLayer(
              feed: FeedSettingsOverrides(columnCount: 3)));
      await store.updateProfile(
          app.profileId,
          (_) => const SettingsOverrideLayer(
              feed: FeedSettingsOverrides(columnCount: 2, hideViewed: true)));
    });
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('filter-display')));
    await tester.pumpAndSettle();
    final scroll = find.descendant(
        of: find.byType(BottomSheet), matching: find.byType(Scrollable));
    final reset = find.byKey(const ValueKey('inherit-columnCount'));
    await tester.dragUntilVisible(
        reset.hitTestable(), scroll, const Offset(0, -90));
    await tester.pumpAndSettle();
    expect(find.text('Use site settings (3)'), findsOneWidget);
    await tester.tap(reset);
    await flushUi(tester);
    expect(find.text('Reset for site (4)'), findsOneWidget);
    final effective = effectiveFeedConfigProvider(app.profileId);
    expect(c.read(effective).requireValue.columnCount, 3);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(c.read(effective).requireValue.columnCount, 3);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await flushUi(tester);
    expect(c.read(effective).requireValue.columnCount, 4);
    expect(c.read(effective).requireValue.hideViewed, isTrue);
    expect(reset, findsNothing);
    await systemBack(tester);
  });
  test('bookmarks reload under blacklist and subsequent rule changes',
      () async {
    final app = await FeedTestApp.create(waitForFeed: false);
    addTearDown(app.close);
    final c = app.container;
    final db = app.db;
    await c.read(feedActionsProvider).bookmarkPosts(
        app.profileId,
        List.generate(
            120,
            (i) => BooruPost(
                postId: '$i', tags: [i.isEven ? 'hidden' : 'visible'])));
    final list = await db.blacklistsDao.insertBlacklist(
        BlacklistsCompanion.insert(scope: BlacklistScope.global, name: 'test'));
    await db.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
        blacklistId: list, expression: 'hidden'));
    await c.read(bookmarksControllerProvider.future);
    final ctrl = c.read(bookmarksControllerProvider.notifier);
    BookmarksState current() =>
        c.read(bookmarksControllerProvider).requireValue;
    void checkPage() {
      expect(current().entries, hasLength(60));
      expect(current().offset, 120);
      expect(current().selectedIds, hasLength(1));
    }

    await ctrl.setFilter(const BookmarkFilterState(applyBlacklist: true));
    await ctrl.loadMore();
    ctrl.toggleSelection(current().entries.last.bookmark.id);
    checkPage();
    await ctrl.refresh();
    checkPage();
    final sub = c.listen(blacklistSnapshotProvider, (_, __) {});
    await db.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
        blacklistId: list, expression: 'visible'));
    await waitUntil(
        () => c.read(blacklistSnapshotProvider).valueOrNull?.rules.length == 2);
    await waitUntil(() => current().entries.isEmpty);
    expect(current().selectedIds, isEmpty);
    await ctrl.refresh();
    expect(current().entries, isEmpty);
    sub.close();
  });
  testWidgets('hidden first page with more posts', (tester) async {
    final adapter = WidgetTestAdapter();
    adapter.fetch = (req) async => FeedPageResult(
        posts: syntheticPosts(6, offset: (req.page - 1) * 6),
        nextPage: req.page + 1,
        hasMore: true,
        rawPostCount: 6);
    final app = await boot(tester, adapter: adapter);
    final c = app.container;
    await tester.runAsync(() => c
        .read(feedActionsProvider)
        .bookmarkPosts(app.profileId, app.state.rawPosts));
    await flushUi(tester);
    await tester.runAsync(() => c
        .read(kitsuSettingsControllerProvider.notifier)
        .setFeedConfig(const FeedViewConfig(hideBookmarked: true)));
    await flushUi(tester);
    expect(app.state.hasMore, isTrue);
    expect(find.byType(PostGridCard), findsNothing);
    await tester.tap(find.byKey(const Key('feed-load-more')));
    await flushUi(tester);
    expect(app.state.visiblePosts, isNotEmpty);
  });
}
