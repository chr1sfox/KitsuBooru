import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/booru/booru.dart';
import '../../core/providers/core_providers.dart';
import '../../features/blacklist/blacklist.dart';
import '../../features/booru_adapters/booru_adapters.dart';
import '../../features/downloads/downloads.dart';
import '../../features/feed/feed.dart';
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
  Future<void> Function(String tag, bool exclude)? onSearch,
}) {
  final id = profile.profile.id;
  final router = GoRouter.of(context);
  final l = AppLocalizations.of(context);
  Future<void> search(String tag, bool exclude) async {
    if (onSearch != null) {
      // Remove any related-post viewers too; the existing home page is reused.
      router.go(AppRoutes.home);
      await onSearch(tag, exclude);
      return;
    }
    await ref.read(activeProfileProvider.notifier).switchProfile(id);
    await ref.read(profileSearchControllerProvider(id).future);
    final search = ref.read(profileSearchControllerProvider(id).notifier);
    await search.setQuery(exclude ? '-$tag' : tag);
    final query = ref.read(profileSearchControllerProvider(id)).requireValue;
    await ref.read(feedControllerProvider(id).notifier).search(
        query.effectiveTags,
        sortOrder: query.sortOrder,
        ratingFilter: query.ratingFilter,
        clearRatingFilter: query.ratingFilter == null);
    router.go(AppRoutes.home);
  }

  return ViewerLaunchArgs(
    posts: posts,
    initialIndex: index,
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
                onSearch: onSearch));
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
              onSearch: onSearch));
    },
  );
}
