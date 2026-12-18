import 'dart:async';

import 'package:flutter/material.dart';
import '../../../app/router/download_feedback.dart';
import 'post_quick_actions_sheet.dart';
import 'selection_action_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/stage4_actions.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/auth_type.dart';
import '../../../core/providers/core_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../booru_adapters/booru_adapters.dart';
import '../../search/presentation/tag_search_composer.dart';
import '../../search/search.dart';
import '../../settings/settings.dart';
import '../providers/feed_actions_provider.dart';
import '../providers/tag_search_feed_providers.dart';
import '../models/feed_models.dart';
import 'feed_labels.dart';
import 'grid_scroll_position.dart';
import 'nsfw_blur_overlay.dart';
import 'post_grid_card.dart';
import 'post_info_sheet.dart';

class TagSearchFeedScreen extends ConsumerStatefulWidget {
  const TagSearchFeedScreen({super.key, required this.args});
  final TagFeedLaunchArgs args;

  @override
  ConsumerState<TagSearchFeedScreen> createState() =>
      _TagSearchFeedScreenState();
}

class _TagSearchFeedScreenState extends ConsumerState<TagSearchFeedScreen> {
  final _scroll = ScrollController();
  late final _grid = GridScrollPosition(_scroll);
  late List<String> _tags;
  bool _started = false;
  int get id => widget.args.profile.profile.id;
  TagSearchFeedController get controller =>
      ref.read(tagSearchFeedProvider(widget.args).notifier);

  @override
  void initState() {
    super.initState();
    _tags = tokenizeSearchQuery(
      widget.args.initialQuery,
      apiType: widget.args.profile.server.apiType,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _started = true;
      unawaited(_search(_tags,
          sort: widget.args.sortOrder, rating: widget.args.ratingFilter));
    });
    _scroll.addListener(() {
      final state = ref.read(tagSearchFeedProvider(widget.args));
      if (!_grid.hasCorrection &&
          _scroll.position.extentAfter < 600 &&
          state.error == null &&
          !state.autoSkipStoppedByLimit) {
        unawaited(controller.loadMore());
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _search(List<String> tags,
      {PostSortOrder? sort, PostRating? rating}) {
    setState(() => _tags = List.of(tags));
    _grid.clearCorrection();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    return controller.search(
        mergeAlwaysIncludeTags(tags, widget.args.profile.alwaysIncludeTags),
        sortOrder: sort,
        ratingFilter: rating,
        clearRatingFilter: rating == null);
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(AppLocalizations.of(context).viewerActionError)));
      }
    }
  }

  Future<void> _compose() async {
    final selected = await showTagSearchComposer(context,
        initialTags: _tags, apiType: widget.args.profile.server.apiType,
        onPrefixChanged: (prefix) {
      final adapter = ref.read(booruAdapterForProfileProvider(id)).valueOrNull;
      if (adapter != null) {
        ref.read(tagAutocompleteControllerProvider.notifier).search(
            serverId: widget.args.profile.server.id,
            adapter: adapter,
            prefix: prefix);
      }
    }, suggestionsBuilder: (_, ref) {
      final state = ref.watch(tagAutocompleteControllerProvider);
      return TagComposerSuggestions(
          suggestions: state.suggestions,
          isLoading: state.isLoading,
          hasError: state.errorCode != null);
    }, tagLimitWarningBuilder: (context, tags) {
      final adapter = ref.read(booruAdapterForProfileProvider(id)).valueOrNull;
      if (adapter == null) return null;
      final warning = checkTagLimit(
          effectiveTags: mergeAlwaysIncludeTags(
              tags, widget.args.profile.alwaysIncludeTags),
          capabilities: adapter.capabilities,
          isAuthenticated:
              widget.args.profile.profile.authType != AuthType.anonymous);
      return warning == null
          ? null
          : AppLocalizations.of(context)
              .tagLimitWarning(warning.currentTagCount, warning.maxAllowedTags);
    });
    if (!mounted || selected == null) return;
    final state = ref.read(tagSearchFeedProvider(widget.args));
    unawaited(
        _search(selected, sort: state.sortOrder, rating: state.ratingFilter));
  }

  void _filters() {
    showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => Consumer(builder: (_, ref, __) {
              final state = ref.watch(tagSearchFeedProvider(widget.args));
              final adapter =
                  ref.watch(booruAdapterForProfileProvider(id)).valueOrNull;
              final l = AppLocalizations.of(sheetContext);
              return SafeArea(
                  child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.sortLabel,
                          style: Theme.of(context).textTheme.titleMedium),
                      Wrap(spacing: 8, children: [
                        for (final sort in PostSortOrder.values)
                          if (adapter?.capabilities.supportedSorts
                                  .contains(sort) ??
                              sort == PostSortOrder.newest)
                            ChoiceChip(
                                label: Text(sortLabel(l, sort)),
                                selected: state.sortOrder == sort,
                                onSelected: (_) => unawaited(_search(_tags,
                                    sort: sort, rating: state.ratingFilter))),
                      ]),
                      const SizedBox(height: 16),
                      Text(l.ratingAll,
                          style: Theme.of(context).textTheme.titleMedium),
                      Wrap(spacing: 8, children: [
                        for (final rating in <PostRating?>[
                          null,
                          ...PostRating.values
                        ])
                          ChoiceChip(
                              label: Text(rating == null
                                  ? l.ratingAll
                                  : ratingLabel(l, rating)),
                              selected: state.ratingFilter == rating,
                              onSelected: (_) => unawaited(_search(_tags,
                                  sort: state.sortOrder, rating: rating))),
                      ]),
                    ]),
              ));
            }));
  }

  void _info(BooruPost post) {
    showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => ProviderScope(
                overrides: [
                  // PostInfoSheet's bookmark indicator must not initialize a main feed
                  // when this route originated in Bookmarks or Pools.
                  feedBookmarkIdsProvider(id).overrideWith((sheetRef) =>
                      watchProfileBookmarkIdsForPosts(
                          sheetRef.watch(bookmarksDaoProvider),
                          id,
                          [post.postId])),
                ],
                child: PostInfoSheet(
                    post: post,
                    profileId: id,
                    serverId: widget.args.profile.server.id,
                    apiType: widget.args.profile.server.apiType,
                    onSearchTag: (tag, exclude) {
                      final state =
                          ref.read(tagSearchFeedProvider(widget.args));
                      final apiType = widget.args.profile.server.apiType;
                      final query = joinSearchQuery(_tags, apiType: apiType);
                      final updated = exclude
                          ? toggleExcludeTag(query, tag, apiType: apiType)
                          : toggleIncludeTag(query, tag, apiType: apiType);
                      unawaited(_search(
                          tokenizeSearchQuery(updated, apiType: apiType),
                          sort: state.sortOrder,
                          rating: state.ratingFilter));
                    })));
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final feed = tagSearchFeedProvider(args);
    final state = ref.watch(feed);
    final config = ref.watch(effectiveFeedConfigProvider(id)).valueOrNull ??
        const FeedViewConfig();
    ref.listen(
        feed,
        (old, next) => _grid.preservePosition(old?.visiblePosts,
            next.visiblePosts, config, controller.trimRevision));
    final prefs = ref.watch(kitsuSettingsControllerProvider).valueOrNull;
    final viewerSettings =
        ref.watch(effectiveViewerSettingsProvider(id)).valueOrNull;
    final bookmarks = ref.watch(tagFeedBookmarkIdsProvider(args)).valueOrNull ??
        const <String>{};
    ref.listen(tagFeedBookmarkIdsProvider(args), (_, next) {
      if (next.asData case final data?) {
        controller.setBookmarkedPostIds(data.value);
      }
    });
    final l = AppLocalizations.of(context);
    final posts = state.visiblePosts;
    final indexById = <String, int>{
      for (var i = 0; i < posts.length; i++) posts[i].postId: i,
    };
    final selecting = state.selectedPosts.isNotEmpty;
    void download(Iterable<BooruPost> items) => enqueueDownloads(context, ref,
        profile: args.profile, apiType: state.apiType, posts: items);

    Widget card(BuildContext context, int index) {
      final post = posts[index];
      return PostGridCard(
          key: ValueKey('tag-post-${post.postId}'),
          post: post,
          profileId: id,
          apiType: args.profile.server.apiType,
          baseUrl: args.profile.server.baseUrl,
          showMediaBadges: config.showMediaBadges,
          borderRadius: config.borderRadius,
          columnCount: config.columnCount,
          thumbnailQuality:
              viewerSettings?.defaultQuality == ViewerQuality.original
                  ? GridThumbnailQuality.high
                  : GridThumbnailQuality.medium,
          maxThumbnailDecodePx:
              prefs?.ramBudgetConfig.maxThumbnailDecodePx ?? 720,
          bookmarkButtonMode:
              prefs?.feedBookmarkButtonMode ?? FeedBookmarkButtonMode.always,
          blurred: shouldBlurPostRating(
              post.rating, prefs?.nsfwBlurMode ?? NsfwBlurMode.off),
          bookmarked: bookmarks.contains(post.postId),
          selected: state.selectedPosts.containsKey(post.postId),
          onBookmark: () => unawaited(_run(
              () => ref.read(feedActionsProvider).toggleBookmark(id, post))),
          onLongPress: () {
            final action = selecting
                ? FeedLongPressAction.select
                : prefs?.feedLongPressAction ?? FeedLongPressAction.menu;
            if (action != FeedLongPressAction.select) {
              unawaited(HapticFeedback.lightImpact());
            }
            unawaited(handlePostLongPress(this.context, ref,
                action: action,
                post: post,
                apiType: state.apiType,
                baseUrl: args.profile.server.baseUrl,
                bookmarked: bookmarks.contains(post.postId),
                blurred: shouldBlurPostRating(
                    post.rating, prefs?.nsfwBlurMode ?? NsfwBlurMode.off),
                select: () => controller.toggleSelection(post.postId),
                download: () => download([post]),
                bookmark: () => unawaited(_run(() async {
                      await ref
                          .read(feedActionsProvider)
                          .toggleBookmark(id, post);
                      if (!mounted) return;
                      ScaffoldMessenger.of(this.context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                          content: Text(bookmarks.contains(post.postId)
                              ? l.bookmarkRemovedToast
                              : l.bookmarkAddedToast),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(milliseconds: 1400),
                        ));
                    })),
                directInfo: () => _info(post),
                viewerArgs: () => collectionViewerArgs(
                    context: this.context,
                    ref: ref,
                    profile: args.profile,
                    posts: [post],
                    index: 0,
                    bookmarkedIds: bookmarks,
                    sortOrder: state.sortOrder,
                    ratingFilter: state.ratingFilter)));
          },
          onTap: () async {
            if (selecting) {
              controller.toggleSelection(post.postId);
              return;
            }
            final viewedId = await openFeedViewer(
                context: this.context,
                ref: ref,
                profile: args.profile,
                feed: feed,
                controller: controller,
                posts: posts,
                index: index,
                bookmarkedIds: bookmarks);
            if (!mounted || viewedId == null) return;
            await WidgetsBinding.instance.endOfFrame;
            if (!mounted) return;
            final latest = ref.read(feed);
            final currentPosts = displayFeedPosts(latest);
            final currentConfig =
                ref.read(effectiveFeedConfigProvider(id)).valueOrNull ??
                    config;
            await _grid.reveal(
                currentPosts.indexWhere((post) => post.postId == viewedId),
                currentConfig,
                (i) => feedCardAspectRatio(currentPosts[i], currentConfig),
                topPadding: currentConfig.cardPadding,
                horizontalPadding: currentConfig.cardPadding);
          });
    }

    return Scaffold(
      key: const Key('tag-search-feed'),
      appBar: AppBar(
          title: Text(
              _tags.isEmpty
                  ? l.feedTitle
                  : joinSearchQuery(_tags, apiType: args.profile.server.apiType),
              maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
                key: const Key('tag-feed-filters'),
                tooltip: l.filterDisplay,
                onPressed: _filters,
                icon: const Icon(Icons.tune_rounded))
          ],
          bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ActionChip(
                          key: const Key('tag-feed-search'),
                          avatar: const Icon(Icons.edit_rounded, size: 18),
                          label: Text(l.searchHint),
                          onPressed: _compose))))),
      body: Stack(alignment: Alignment.bottomCenter, children: [
        RefreshIndicator(
            onRefresh: () async {
              _grid.clearCorrection();
              await controller.refresh();
            },
            child: CustomScrollView(
                key: const Key('tag-feed-scroll'),
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (posts.isNotEmpty)
                    RetainedGridPadding(
                        position: _grid,
                        cardPadding: config.cardPadding,
                        sliver: SliverGrid(
                            key: ValueKey(
                                config.layoutType == FeedLayoutType.masonry
                                    ? 'masonry-feed'
                                    : 'regular-feed'),
                            delegate: SliverChildBuilderDelegate(
                              card,
                              childCount: posts.length,
                              findChildIndexCallback: (key) {
                                if (key is ValueKey<String> &&
                                    key.value.startsWith('tag-post-')) {
                                  return indexById[key.value.substring(9)];
                                }
                                return null;
                              },
                            ),
                            gridDelegate: config.layoutType ==
                                    FeedLayoutType.masonry
                                ? MasonrySliverGridDelegate(
                                    crossAxisCount: config.columnCount,
                                    mainAxisSpacing: config.cardSpacing,
                                    crossAxisSpacing: config.cardSpacing,
                                    aspectRatios: [
                                      for (final post in posts)
                                        feedCardAspectRatio(post, config),
                                    ],
                                    initialColumnOffsets:
                                        _grid.columnOffsetsFor(config),
                                  )
                                : SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: config.columnCount,
                                    mainAxisSpacing: config.cardSpacing,
                                    crossAxisSpacing: config.cardSpacing))),
                  if (!_started ||
                      state.isLoadingInitial ||
                      state.isLoadingMore)
                    const SliverToBoxAdapter(
                        child: Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(
                                child: CircularProgressIndicator(
                                    key: Key('tag-feed-loading')))))
                  else if (state.error case final error?)
                    SliverToBoxAdapter(
                        child: Column(children: [
                      Text(networkErrorLabel(l, error.code)),
                      TextButton(
                          onPressed: error.isPaginationError
                              ? controller.loadMore
                              : controller.loadInitial,
                          child: Text(l.actionRetry)),
                    ]))
                  else if (posts.isEmpty && !state.hasMore)
                    SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: Text(l.feedEmpty))),
                  if (_started &&
                      state.error == null &&
                      state.hasMore &&
                      !state.isLoadingInitial &&
                      !state.isLoadingMore)
                    SliverToBoxAdapter(
                        child: TextButton(
                            onPressed: controller.loadMore,
                            child: Text(l.feedContinue))),
                  if (selecting)
                    SliverToBoxAdapter(
                        child: SizedBox(
                            height: SelectionActionBar.bottomInset(context))),
                ])),
        if (selecting)
          SafeArea(
              top: false,
              child: SelectionActionBar(
                  key: const Key('selection-bar'),
                  count: state.selectedPosts.length,
                  onSelectAll: controller.selectAllVisible,
                  onClear: controller.clearSelection,
                  onCopyLinks: () {
                    copyPostLinks(
                        context,
                        state.selectedPosts.values
                            .map((post) => post.sourceUrl));
                    controller.clearSelection();
                  },
                  onBookmark: () => _run(() async {
                        await ref
                            .read(feedActionsProvider)
                            .bookmarkPosts(id, state.selectedPosts.values);
                        if (mounted) controller.clearSelection();
                      }),
                  onDownload: () {
                    download(state.selectedPosts.values);
                    controller.clearSelection();
                  })),
      ]),
    );
  }
}
