import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_router.dart';
import '../../../app/router/stage4_actions.dart';
import '../../../core/booru/booru.dart';
import '../../../core/providers/core_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../search/search.dart';
import '../providers/pools_providers.dart';

class PoolsScreen extends ConsumerStatefulWidget {
  const PoolsScreen({
    super.key,
    required this.profileId,
    this.onOpenPoolPosts,
  });

  final int profileId;
  final FutureOr<void> Function(List<BooruPost> posts)? onOpenPoolPosts;

  @override
  ConsumerState<PoolsScreen> createState() => _PoolsScreenState();
}

class _PoolsScreenState extends ConsumerState<PoolsScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String? _openingPoolId;
  CancelToken? _openCancel;

  PoolsController get _controller =>
      ref.read(poolsControllerProvider(widget.profileId).notifier);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadMore);
  }

  @override
  void dispose() {
    _openCancel?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _loadMore() {
    if (!_scroll.hasClients || _scroll.position.extentAfter > 320) return;
    final state = ref.read(poolsControllerProvider(widget.profileId));
    if (!state.hasError) unawaited(_controller.loadMore());
  }

  Future<void> _submit(String query) async {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    await _controller.search(query);
  }

  Future<void> _openPool(BooruPool pool) async {
    if (_openingPoolId == pool.id) return;
    _openCancel?.cancel();
    final cancel = _openCancel = CancelToken();
    setState(() => _openingPoolId = pool.id);
    try {
      final posts = await loadPoolPostsForProfile(ref, widget.profileId, pool,
          cancelToken: cancel);
      if (!mounted || cancel.isCancelled) return;
      if (posts.isEmpty) throw StateError('Pool unavailable');
      if (widget.onOpenPoolPosts case final open?) {
        await open(posts);
      } else {
        final profiles = await ref.read(allProfilesWithServersProvider.future);
        if (!mounted || cancel.isCancelled) return;
        final profile = profiles
            .firstWhere((profile) => profile.profile.id == widget.profileId);
        final dao = ref.read(bookmarksDaoProvider);
        final bookmarks = await Future.wait(posts.map((post) =>
            dao.getBookmarkByProfileAndPostId(widget.profileId, post.postId)));
        if (!mounted || cancel.isCancelled) return;
        await context.push(AppRoutes.viewer,
            extra: collectionViewerArgs(
                context: context,
                ref: ref,
                profile: profile,
                posts: posts,
                index: 0,
                bookmarkedIds: {
                  for (final bookmark in bookmarks)
                    if (bookmark != null) bookmark.postId,
                }));
      }
    } catch (_) {
      if (!mounted || cancel.isCancelled) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(AppLocalizations.of(context).poolsOpenError)));
    } finally {
      if (mounted && identical(_openCancel, cancel)) {
        setState(() => _openingPoolId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(poolsControllerProvider(widget.profileId));
    final profiles = ref.watch(allProfilesWithServersProvider).valueOrNull;
    final profile = profiles
        ?.where((profile) => profile.profile.id == widget.profileId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.poolsTitle),
            if (profile != null)
              Text(profile.profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              key: const Key('pools-search-field'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: _submit,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: l.poolsSearchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHigh,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(32),
                    borderSide: BorderSide.none),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l.searchClearRecent,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          setState(_search.clear);
                          unawaited(_submit(''));
                        }),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _controller.refresh,
              child: CustomScrollView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (state.isLoading ||
                      !state.isSupported ||
                      state.pools.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: state.isLoading
                            ? const CircularProgressIndicator()
                            : Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.collections_bookmark_rounded,
                                        size: 48,
                                        color: theme.colorScheme.primary),
                                    const SizedBox(height: 16),
                                    Text(
                                        !state.isSupported
                                            ? l.poolsNotSupported
                                            : state.hasError
                                                ? l.poolsLoadError
                                                : l.poolsEmpty,
                                        textAlign: TextAlign.center),
                                    if (state.hasError)
                                      TextButton.icon(
                                          onPressed: _controller.loadInitial,
                                          icon:
                                              const Icon(Icons.refresh_rounded),
                                          label: Text(l.actionRetry)),
                                  ],
                                ),
                              ),
                      ),
                    )
                  else ...[
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.builder(
                        itemCount: state.pools.length,
                        itemBuilder: (context, index) =>
                            _poolCard(state.pools[index], theme, l),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Center(
                          child: state.isLoadingMore
                              ? const CircularProgressIndicator()
                              : state.hasError
                                  ? Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                          Text(l.poolsLoadError),
                                          TextButton.icon(
                                              onPressed: _controller.loadMore,
                                              icon: const Icon(
                                                  Icons.refresh_rounded),
                                              label: Text(l.actionRetry)),
                                        ])
                                  : state.hasMore
                                      ? TextButton(
                                          onPressed: _controller.loadMore,
                                          child: Text(l.bookmarksLoadMore))
                                      : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _poolCard(BooruPool pool, ThemeData theme, AppLocalizations l) {
    final description = pool.description
        ?.replaceAll(RegExp(r'\[/?[a-zA-Z][^\]]*\]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final category = switch (pool.category) {
      'series' => l.poolsCategorySeries,
      'collection' => l.poolsCategoryCollection,
      _ => null,
    };
    Widget pill(String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(16)),
          child: Text(text,
              style: theme.textTheme.labelMedium
                  ?.copyWith(color: theme.colorScheme.onSecondaryContainer)),
        );
    return Card(
      key: Key('pool-card-${pool.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      color: theme.colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        onTap: () => unawaited(_openPool(pool)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(pool.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    pill(l.poolsPostCount(pool.postCount)),
                    if (category != null) pill(category),
                  ]),
                  if (description != null && description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (_openingPoolId == pool.id)
              SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                    strokeWidth: 2, semanticsLabel: l.poolsLoadingPages),
              )
            else
              const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );
  }
}
