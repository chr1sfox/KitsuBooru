import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/booru/booru.dart';
import '../../core/providers/core_providers.dart';
import '../../features/blacklist/blacklist.dart';
import '../../features/booru_adapters/booru_adapters.dart';
import '../../features/downloads/downloads.dart';
import '../../features/feed/providers/tag_search_feed_providers.dart';
import '../../features/feed/providers/feed_actions_provider.dart';
import '../../features/search/search.dart';
import '../../features/viewer/viewer.dart';
import '../../l10n/generated/app_localizations.dart';
import 'app_router.dart';

ViewerLaunchArgs collectionViewerArgs({
  required BuildContext context,
  required WidgetRef ref,
  required ProfileWithServer profile,
  required List<BooruPost> posts,
  required int index,
  required Set<String> bookmarkedIds,
  ValueChanged<String>? onViewed,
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
    unawaited(router.push(AppRoutes.tagFeed,
        extra: TagFeedLaunchArgs(
            profile: profile,
            initialQuery: exclude ? '-$tag' : tag,
            sortOrder: sortOrder,
            ratingFilter: ratingFilter)));
  }

  return ViewerLaunchArgs(
    posts: posts,
    initialIndex: index,
    watchBookmarks: true,
    onViewed: onViewed,
    profileId: id,
    apiType: profile.server.apiType,
    baseUrl: profile.server.baseUrl,
    isBookmarked: (post) => bookmarkedIds.contains(post.postId),
    onToggleBookmark: (post) =>
        ref.read(feedActionsProvider).toggleBookmark(id, post),
    onDownloadPost: (post) {
      ref.read(downloadQueueControllerProvider.notifier).enqueuePost(
          profileId: id,
          profileName: profile.profile.name,
          siteName: profile.server.name,
          apiType: profile.server.apiType,
          baseUrl: profile.server.baseUrl,
          post: post);
    },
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
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.removeCurrentSnackBar();
      final loading = messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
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
        if (!context.mounted) return;
        if (poolPosts.isEmpty) throw StateError('Pool unavailable');
        final dao = ref.read(bookmarksDaoProvider);
        final bookmarks = await Future.wait(poolPosts
            .map((post) => dao.getBookmarkByProfileAndPostId(id, post.postId)));
        if (!context.mounted) return;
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
        if (!context.mounted) return;
        closeLoading();
        messenger.showSnackBar(SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(l.poolsOpenError)));
      } finally {
        closeLoading();
      }
    },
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
