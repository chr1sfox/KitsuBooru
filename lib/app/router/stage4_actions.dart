import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/booru/booru.dart';
import '../../core/providers/core_providers.dart';
import '../../features/blacklist/blacklist.dart';
import '../../features/booru_adapters/booru_adapters.dart';
import '../../features/feed/controllers/feed_controller.dart';
import '../../features/feed/models/feed_models.dart';
import '../../features/feed/providers/tag_search_feed_providers.dart';
import '../../features/feed/providers/feed_actions_provider.dart';
import '../../features/search/search.dart';
import '../../features/viewer/viewer.dart';
import '../../l10n/generated/app_localizations.dart';
import 'app_router.dart';
import 'download_feedback.dart';

Future<String?> openFeedViewer({
  required BuildContext context,
  required WidgetRef ref,
  required ProfileWithServer profile,
  required ProviderListenable<FeedState> feed,
  required FeedController controller,
  required List<BooruPost> posts,
  required int index,
  required Set<String> bookmarkedIds,
}) async {
  final state = ref.read(feed);
  final livePosts = ValueNotifier(posts);
  final openedId = posts[index].postId;
  var lastViewedId = openedId;
  final subscription = ref.listenManual(feed, (previous, next) {
    if (identical(previous?.rawPosts, next.rawPosts) &&
        identical(previous?.visiblePosts, next.visiblePosts) &&
        previous?.isShowingHidden == next.isShowingHidden) return;
    final offeredIds = livePosts.value.map((post) => post.postId).toSet();
    livePosts.value = controller.filterViewerPosts(next.rawPosts, offeredIds);
  });
  try {
    controller.markPostViewed(openedId);
    await context.push<void>(AppRoutes.viewer,
        extra: collectionViewerArgs(
            context: context,
            ref: ref,
            profile: profile,
            posts: posts,
            index: index,
            bookmarkedIds: bookmarkedIds,
            sortOrder: state.sortOrder,
            ratingFilter: state.ratingFilter,
            onViewed: controller.markPostViewed,
            onExitToPostId: (id) => lastViewedId = id,
            livePosts: livePosts,
            filterRetainedPosts: (posts) => controller.filterViewerPosts(
                posts, posts.map((post) => post.postId).toSet()),
            hasMorePosts: () => context.mounted && ref.read(feed).hasMore,
            onLoadMorePosts: controller.loadMore));
  } finally {
    subscription.close();
    livePosts.dispose();
  }
  return lastViewedId == openedId ? null : lastViewedId;
}

ViewerLaunchArgs collectionViewerArgs({
  required BuildContext context,
  required WidgetRef ref,
  required ProfileWithServer profile,
  required List<BooruPost> posts,
  required int index,
  required Set<String> bookmarkedIds,
  ValueChanged<String>? onViewed,
  ValueChanged<String>? onExitToPostId,
  ValueListenable<List<BooruPost>>? livePosts,
  List<BooruPost> Function(List<BooruPost>)? filterRetainedPosts,
  bool Function()? hasMorePosts,
  Future<void> Function()? onLoadMorePosts,
  PostSortOrder? sortOrder,
  PostRating? ratingFilter,
}) {
  final id = profile.profile.id;
  final router = GoRouter.of(context);
  final l = AppLocalizations.of(context);
  Future<void> search(String tag, bool exclude) async {
    final depth = router.routerDelegate.currentConfiguration.matches
        .where((match) =>
            match.route is GoRoute &&
            (match.route as GoRoute).path == AppRoutes.tagFeed)
        .length;
    if (depth >= TagFeedLaunchArgs.maxStackDepth) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.viewerActionError)));
      }
      return;
    }
    // Nothing remote (or persisted) may precede this push. The mounted route
    // owns its query, controller, cancellation token and loading UI.
    final token = normalizeSearchTag(tag, apiType: profile.server.apiType);
    if (token.isEmpty) return;
    unawaited(router.push(AppRoutes.tagFeed,
        extra: TagFeedLaunchArgs(
            profile: profile,
            initialQuery: exclude ? '-$token' : token,
            sortOrder: sortOrder,
            ratingFilter: ratingFilter)));
  }

  Future<void> openPool(BooruPool pool, ScaffoldMessengerState messenger,
      {EdgeInsets? margin}) async {
    final route = ModalRoute.of(messenger.context);
    bool readerActive() =>
        context.mounted &&
        messenger.mounted &&
        route?.isActive != false;
    if (!readerActive()) return;
    messenger.clearSnackBars();
    messenger.removeCurrentSnackBar();
    final loading = messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: margin,
      duration: const Duration(minutes: 1),
      content: Row(children: [
        const SizedBox.square(
            dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 12),
        Expanded(child: Text(l.poolsLoadingPages)),
      ]),
    ));
    var loadingClosed = false;
    unawaited(loading.closed.then((_) => loadingClosed = true));
    void closeLoading() {
      if (loadingClosed || !messenger.mounted) return;
      loadingClosed = true;
      loading.close();
    }

    try {
      final adapter =
          await ref.read(booruAdapterForProfileProvider(id).future);
      if (adapter is! PoolCapableAdapter) {
        throw StateError('Pools unavailable');
      }
      final poolPosts =
          await (adapter as PoolCapableAdapter).fetchPoolPosts(pool);
      if (!readerActive()) return;
      if (poolPosts.isEmpty) throw StateError('Pool unavailable');
      final dao = ref.read(bookmarksDaoProvider);
      final bookmarks = await Future.wait(poolPosts
          .map((post) => dao.getBookmarkByProfileAndPostId(id, post.postId)));
      if (!context.mounted || !readerActive()) return;
      closeLoading();
      await router.push(AppRoutes.viewer,
          extra: collectionViewerArgs(
              context: context,
              ref: ref,
              profile: profile,
              posts: poolPosts,
              index: 0,
              bookmarkedIds: {
                for (final bookmark in bookmarks)
                  if (bookmark != null) bookmark.postId,
              },
              sortOrder: sortOrder,
              ratingFilter: ratingFilter));
    } catch (_) {
      if (!readerActive()) return;
      closeLoading();
      messenger.showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: margin,
          content: Text(l.poolsOpenError)));
    } finally {
      closeLoading();
    }
  }

  return ViewerLaunchArgs(
    posts: posts,
    initialIndex: index,
    watchBookmarks: true,
    onViewed: onViewed,
    onExitToPostId: onExitToPostId,
    livePosts: livePosts,
    filterRetainedPosts: filterRetainedPosts,
    hasMorePosts: hasMorePosts,
    onLoadMorePosts: onLoadMorePosts,
    profileId: id,
    apiType: profile.server.apiType,
    baseUrl: profile.server.baseUrl,
    isBookmarked: (post) => bookmarkedIds.contains(post.postId),
    onToggleBookmark: (post) =>
        ref.read(feedActionsProvider).toggleBookmark(id, post),
    enqueueDownloadPost: (post) => queueDownloads(ref,
        profile: profile, apiType: profile.server.apiType, posts: [post]),
    onSearchTag: (tag) => search(tag, false),
    onExcludeTag: (tag) => search(tag, true),
    onAddTagToBlacklist: (tag) async {
      await ref.read(blacklistManagerControllerProvider.notifier).quickAddTag(
          BlacklistTarget.profile(id), tag,
          scopeName: l.scopeProfile);
    },
    loadPostPools: (post, {cancelToken}) async {
      final adapter = await ref.read(booruAdapterForProfileProvider(id).future);
      if (cancelToken?.isCancelled ?? false) return const [];
      if (adapter is! PoolCapableAdapter) return const [];
      return (adapter as PoolCapableAdapter)
          .fetchPoolsForPost(post.postId, cancelToken: cancelToken);
    },
    onOpenPool: (pool) async {
      if (!context.mounted) return;
      await openPool(pool, ScaffoldMessenger.of(context));
    },
    onOpenPoolWithMessenger: (pool, messenger) =>
        openPool(pool, messenger, margin: viewerFeedbackMargin),
    onOpenRelatedPost: (postId) async {
      final adapter = await ref.read(booruAdapterForProfileProvider(id).future);
      final related = await adapter.fetchPostById(postId);
      if (related == null) throw StateError('Post unavailable');
      final bookmark = await ref
          .read(bookmarksDaoProvider)
          .getBookmarkByProfileAndPostId(id, postId);
      if (!context.mounted) return;
      await router.push(AppRoutes.viewer,
          extra: collectionViewerArgs(
              context: context,
              ref: ref,
              profile: profile,
              posts: [related],
              index: 0,
              bookmarkedIds: {...bookmarkedIds, if (bookmark != null) postId},
              sortOrder: sortOrder,
              ratingFilter: ratingFilter));
    },
  );
}
