import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';
import '../../../app/router/app_router.dart';
import '../../settings/settings.dart';
import '../../settings/presentation/feed_setting_source.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/auth_type.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../blacklist/blacklist.dart';
import '../../booru_adapters/booru_adapters.dart';
import '../../search/presentation/tag_search_composer.dart';
import '../../search/search.dart';
import '../feed.dart';
import '../providers/feed_actions_provider.dart';
import 'feed_labels.dart';
import 'nsfw_blur_overlay.dart';
import 'post_grid_card.dart';
import 'post_info_sheet.dart';
import '../../../app/router/stage4_actions.dart';
import '../../downloads/downloads.dart';
import 'profile_switcher.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key, required this.profile});
  final ProfileWithServer profile;
  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final _scroll = ScrollController();
  bool _scrollRestored = false;
  bool _compensatingTrim = false;
  double _pendingShift = 0;
  int _lastTrim = 0;

  // Match the grid's column placement so a retained post near the top
  // stays at the same height when preceding pages leave the RAM window.
  void _preservePosition(
      FeedState? old, FeedState next, FeedViewConfig config) {
    final revision = controller.trimRevision;
    if (_lastTrim == revision) return;
    _lastTrim = revision;
    if (old == null || !_scroll.hasClients || _scroll.offset <= 0) return;
    final before = old.isShowingHidden ? old.rawPosts : old.visiblePosts;
    final after = next.isShowingHidden ? next.rawPosts : next.visiblePosts;
    final removed = before.length - after.length;
    if (removed <= 0 ||
        after.isEmpty ||
        before[removed].postId != after.first.postId) return;

    final columns = config.columnCount;
    final spacing = config.cardSpacing;
    final viewport = _scroll.position.context.storageContext.size;
    if (viewport == null) return;
    final width =
        (viewport.width - 2 * config.cardPadding - (columns - 1) * spacing) /
            columns;
    if (width <= 0) return;
    final heights = List.filled(columns, 0.0);
    double place(BooruPost post) {
      var column = 0;
      for (var i = 1; i < columns; i++) {
        if (heights[i] < heights[column]) column = i;
      }
      final top = heights[column];
      final ratio =
          config.layoutType == FeedLayoutType.grid ? 1 : post.aspectRatio ?? 1;
      heights[column] += width / ratio + spacing;
      return top;
    }

    var anchor = 0;
    var oldTop = 0.0;
    for (; anchor < before.length; anchor++) {
      oldTop = place(before[anchor]);
      if (anchor >= removed && oldTop >= _scroll.offset - _pendingShift) break;
    }
    heights.fillRange(0, columns, 0);
    var newTop = 0.0;
    for (final post in after.take(anchor - removed + 1)) {
      newTop = place(post);
    }
    _pendingShift += oldTop - newTop;
    if (_compensatingTrim) return;
    _compensatingTrim = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        final target = (_scroll.offset - _pendingShift)
            .clamp(0.0, _scroll.position.maxScrollExtent);
        _scroll.jumpTo(target);
      }
      _pendingShift = 0;
      _compensatingTrim = false;
    });
  }

  bool _atScrollEnd = false;
  Timer? _saveTimer;
  int get id => widget.profile.profile.id;
  FeedController get controller =>
      ref.read(feedControllerProvider(id).notifier);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      final state = ref.read(feedControllerProvider(id));
      if (!_compensatingTrim &&
          position.pixels >= position.maxScrollExtent - 600 &&
          state.error == null &&
          !state.autoSkipStoppedByLimit) {
        unawaited(controller.loadMore());
      }
      final atEnd = position.maxScrollExtent > 0 &&
          position.pixels >= position.maxScrollExtent - 32;
      if (atEnd != _atScrollEnd &&
          (atEnd || position.pixels < position.maxScrollExtent - 100)) {
        setState(() => _atScrollEnd = atEnd);
      }
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(milliseconds: 350), () {
        if (!mounted || !_scroll.hasClients) return;
        controller.updateScrollAnchor(
            visiblePostId: null, scrollOffset: _scroll.offset);
      });
    });
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context).errorStorage)));
      }
    }
  }

  Future<void> _applyQuery(String rawQuery) async {
    if (_atScrollEnd) setState(() => _atScrollEnd = false);
    await _run(() async {
      await ref
          .read(profileSearchControllerProvider(id).notifier)
          .setQuery(rawQuery);
      final query = ref.read(profileSearchControllerProvider(id)).requireValue;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      await controller.search(query.effectiveTags,
          sortOrder: query.sortOrder,
          ratingFilter: query.ratingFilter,
          clearRatingFilter: query.ratingFilter == null);
    });
  }

  Future<void> _submitCurrentQuery() async {
    if (_atScrollEnd) setState(() => _atScrollEnd = false);
    await _run(() async {
      final query = ref.read(profileSearchControllerProvider(id)).requireValue;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      await controller.search(query.effectiveTags,
          sortOrder: query.sortOrder,
          ratingFilter: query.ratingFilter,
          clearRatingFilter: query.ratingFilter == null);
    });
  }

  void _showInfo(BooruPost post) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => PostInfoSheet(
        post: post,
        profileId: id,
        serverId: widget.profile.server.id,
        apiType: widget.profile.server.apiType,
        onSearchTag: (tag, exclude) {
          final current = ref
                  .read(profileSearchControllerProvider(id))
                  .valueOrNull
                  ?.rawQuery ??
              '';
          unawaited(_applyQuery(exclude
              ? toggleExcludeTag(current, tag)
              : toggleIncludeTag(current, tag)));
        },
      ),
    );
  }

  Future<void> _toggleBookmarkWithToast(BooruPost post, bool wasBookmarked) =>
      _run(() async {
        await ref.read(feedActionsProvider).toggleBookmark(id, post);
        if (!mounted) return;
        final l = AppLocalizations.of(context);
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(
          content: Text(
              wasBookmarked ? l.bookmarkRemovedToast : l.bookmarkAddedToast),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1400),
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 88),
        ));
      });

  Future<void> _openSearchComposer(
    BooruAdapter adapter,
    SearchQueryState query,
  ) async {
    final selectedTags = await showTagSearchComposer(
      context,
      initialTags: query.tags,
      onPrefixChanged: (prefix) =>
          ref.read(tagAutocompleteControllerProvider.notifier).search(
                serverId: widget.profile.server.id,
                adapter: adapter,
                prefix: prefix,
              ),
      suggestionsBuilder: (context, ref) {
        final suggestions = ref.watch(tagAutocompleteControllerProvider);
        return TagComposerSuggestions(
          suggestions: suggestions.suggestions,
          isLoading: suggestions.isLoading,
          hasError: suggestions.errorCode != null,
        );
      },
      tagLimitWarningBuilder: (context, tags) {
        final effective = mergeAlwaysIncludeTags(
          tags,
          widget.profile.alwaysIncludeTags,
        );
        final warning = checkTagLimit(
          effectiveTags: effective,
          capabilities: adapter.capabilities,
          isAuthenticated:
              widget.profile.profile.authType != AuthType.anonymous,
        );
        if (warning == null) return null;
        return AppLocalizations.of(context).tagLimitWarning(
          warning.currentTagCount,
          warning.maxAllowedTags,
        );
      },
    );
    if (!mounted || selectedTags == null) return;
    await _applyQuery(selectedTags.join(' '));
  }

  Future<void> _updateFeed(
          FeedSettingsOverrides Function(FeedSettingsOverrides) change) =>
      _run(() => ref.read(settingsOverrideStoreProvider).updateProfile(
          id,
          (layer) => SettingsOverrideLayer(
              feed: change(layer.feed),
              viewer: layer.viewer,
              download: layer.download)));

  void _showFilters() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => Consumer(builder: (context, ref, _) {
        final l = AppLocalizations.of(context);
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final config = ref.watch(effectiveFeedConfigProvider(id)).valueOrNull ??
            const FeedViewConfig();
        final state = ref.watch(feedControllerProvider(id));
        final query =
            ref.watch(profileSearchControllerProvider(id)).valueOrNull;
        final adapter =
            ref.watch(booruAdapterForProfileProvider(id)).valueOrNull;
        Widget badge(IconData icon) => Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.secondaryContainer.withOpacity(0.75),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: colors.onSecondaryContainer),
            );

        Widget sectionCard({
          required IconData icon,
          required String title,
          required Widget child,
        }) =>
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                    child: Row(children: [
                      Icon(icon, size: 18, color: colors.primary),
                      const SizedBox(width: 8),
                      Text(title,
                          style: theme.textTheme.titleSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  Card(
                    margin: EdgeInsets.zero,
                    color: colors.surfaceContainerLow,
                    surfaceTintColor: colors.surfaceContainerLow,
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                          color: colors.outlineVariant.withOpacity(0.4)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: child,
                  ),
                ],
              ),
            );

        return SafeArea(
            child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
          child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(l.filterDisplay,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                if (adapter is PoolCapableAdapter)
                  Card(
                    color: colors.surfaceContainerLow,
                    clipBehavior: Clip.antiAlias,
                    margin: const EdgeInsets.only(bottom: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    child: ListTile(
                      key: const Key('feed-open-pools'),
                      leading: badge(Icons.collections_bookmark_rounded),
                      title: Text(l.poolsTitle),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        this.context.push(AppRoutes.pools, extra: id);
                      },
                    ),
                  ),
                if (adapter != null && query != null) ...[
                  sectionCard(
                    icon: Icons.sort_rounded,
                    title: l.sortLabel,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final sort in const [
                            PostSortOrder.newest,
                            PostSortOrder.oldest,
                            PostSortOrder.score,
                            PostSortOrder.favorites,
                            PostSortOrder.random,
                          ].where(adapter.capabilities.supportedSorts.contains))
                            ChoiceChip(
                              key: Key('feed-sort-${sort.name}'),
                              label: Text(sortLabel(l, sort)),
                              selected: query.sortOrder == sort,
                              onSelected: (selected) async {
                                if (!selected) return;
                                ref
                                    .read(profileSearchControllerProvider(id)
                                        .notifier)
                                    .setSortOrder(sort);
                                await _submitCurrentQuery();
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                  sectionCard(
                    icon: Icons.filter_alt_rounded,
                    title: l.feedRatingSection,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          ChoiceChip(
                            key: const Key('feed-rating-all'),
                            label: Text(l.ratingAll),
                            selected: query.ratingFilter == null,
                            onSelected: (selected) async {
                              if (!selected) return;
                              ref
                                  .read(profileSearchControllerProvider(id)
                                      .notifier)
                                  .setRatingFilter(null);
                              await _submitCurrentQuery();
                            },
                          ),
                          for (final rating in PostRating.values
                              .where((rating) => rating != PostRating.unknown))
                            ChoiceChip(
                              key: Key('feed-rating-${rating.name}'),
                              label: Text(ratingLabel(l, rating)),
                              selected: query.ratingFilter == rating,
                              onSelected: (selected) async {
                                if (!selected) return;
                                ref
                                    .read(profileSearchControllerProvider(id)
                                        .notifier)
                                    .setRatingFilter(rating);
                                await _submitCurrentQuery();
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                sectionCard(
                  icon: Icons.grid_view_rounded,
                  title: l.settingsLayout,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l.feedProfileHint,
                            style: theme.textTheme.bodySmall),
                        const SizedBox(height: 8),
                        SegmentedButton<FeedLayoutType>(
                          key: const Key('layout-toggle'),
                          segments: [
                            ButtonSegment(
                              value: FeedLayoutType.masonry,
                              label: Text(l.layoutMasonry,
                                  key: const Key('layout-masonry')),
                              icon: const Icon(Icons.view_agenda_rounded),
                            ),
                            ButtonSegment(
                              value: FeedLayoutType.grid,
                              label: Text(l.layoutGrid,
                                  key: const Key('layout-grid')),
                              icon: const Icon(Icons.grid_view_rounded),
                            ),
                          ],
                          selected: {config.layoutType},
                          onSelectionChanged: (selection) => _updateFeed(
                              (v) => FeedSettingsOverrides.fromJson({
                                    ...v.toJson(),
                                    'layoutType': selection.single.name,
                                  })),
                        ),
                        FeedSettingSource(FeedSettingField.layoutType,
                            profile: widget.profile),
                        const SizedBox(height: 8),
                        SegmentedButton<int>(
                          key: const Key('feed-columns'),
                          segments: [
                            for (final count in [2, 3, 4])
                              ButtonSegment(
                                value: count,
                                label:
                                    Text('$count', key: Key('columns-$count')),
                              ),
                          ],
                          selected: {config.columnCount},
                          onSelectionChanged: (selection) => _updateFeed(
                              (v) => FeedSettingsOverrides.fromJson({
                                    ...v.toJson(),
                                    'columnCount': selection.single,
                                  })),
                        ),
                        FeedSettingSource(FeedSettingField.columnCount,
                            profile: widget.profile),
                      ],
                    ),
                  ),
                ),
                sectionCard(
                  icon: Icons.visibility_rounded,
                  title: l.feedVisibilitySection,
                  child: Column(children: [
                    ListTile(
                      key: const Key('feed-start-select'),
                      leading: const Icon(Icons.checklist_rounded),
                      title: Text(l.feedSelectPosts),
                      onTap: (state.isShowingHidden
                                  ? state.rawPosts
                                  : state.visiblePosts)
                              .isEmpty
                          ? null
                          : () {
                              final posts = state.isShowingHidden
                                  ? state.rawPosts
                                  : state.visiblePosts;
                              Navigator.pop(sheetContext);
                              if (state.selectedPostIds.isEmpty) {
                                controller.toggleSelection(posts.first.postId);
                              }
                            },
                    ),
                    SwitchListTile(
                      key: const Key('hide-bookmarked'),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      secondary: badge(Icons.bookmark_border_rounded),
                      title: Text(l.hideBookmarked),
                      value: config.hideBookmarked,
                      onChanged: (value) => _updateFeed((v) =>
                          FeedSettingsOverrides.fromJson(
                              {...v.toJson(), 'hideBookmarked': value})),
                    ),
                    Padding(
                        padding: const EdgeInsets.only(left: 64),
                        child: FeedSettingSource(
                            FeedSettingField.hideBookmarked,
                            profile: widget.profile)),
                    Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 68,
                        endIndent: 16,
                        color: colors.outlineVariant.withOpacity(0.4)),
                    SwitchListTile(
                      key: const Key('hide-viewed'),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      secondary: badge(Icons.visibility_off_rounded),
                      title: Text(l.hideViewed),
                      value: config.hideViewed,
                      onChanged: (value) => _updateFeed((v) =>
                          FeedSettingsOverrides.fromJson(
                              {...v.toJson(), 'hideViewed': value})),
                    ),
                    Padding(
                        padding: const EdgeInsets.only(left: 64),
                        child: FeedSettingSource(FeedSettingField.hideViewed,
                            profile: widget.profile)),
                    Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 68,
                        endIndent: 16,
                        color: colors.outlineVariant.withOpacity(0.4)),
                    SwitchListTile(
                      key: const Key('blacklist-bypass'),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      secondary: badge(Icons.remove_red_eye_rounded),
                      title: Text(l.blacklistBypass),
                      value: ref.watch(blacklistSessionBypassProvider(id)),
                      onChanged: (_) => ref
                          .read(blacklistManagerControllerProvider.notifier)
                          .toggleSessionBypass(id),
                    ),
                    Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 68,
                        endIndent: 16,
                        color: colors.outlineVariant.withOpacity(0.4)),
                    SwitchListTile(
                      key: const Key('blacklist-reveal'),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      secondary: badge(Icons.filter_alt_rounded),
                      title: Text(l.blacklistReveal),
                      value: state.isShowingHidden,
                      onChanged: controller.setShowingHidden,
                    ),
                  ]),
                ),
                sectionCard(
                  icon: Icons.block_rounded,
                  title: l.blacklistTitle,
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: badge(Icons.block_rounded),
                    title: Text(l.blacklistTitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      this.context.push(AppRoutes.blacklists);
                    },
                  ),
                ),
              ]),
        ));
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final config = ref.watch(effectiveFeedConfigProvider(id)).valueOrNull ??
        const FeedViewConfig();
    final bypassed = ref.watch(blacklistSessionBypassProvider(id));
    final state = ref.watch(feedControllerProvider(id));
    ref.listen(feedControllerProvider(id),
        (old, next) => _preservePosition(old, next, config));
    final adapter = ref.watch(booruAdapterForProfileProvider(id));
    final blacklist = ref.watch(effectiveBlacklistProvider(id));
    final search = ref.watch(profileSearchControllerProvider(id));
    final query = search.valueOrNull;
    ref.listen(feedNavCommandProvider, (_, command) {
      if (command == null) return;
      if (command.type == FeedNavCommandType.resetSearch &&
          query != null &&
          query.tags.isNotEmpty) {
        unawaited(_applyQuery(''));
      }
      if (_scroll.hasClients && _scroll.offset > 0) {
        if (ref
                .read(kitsuSettingsControllerProvider)
                .valueOrNull
                ?.reduceAnimations ==
            true) {
          _scroll.jumpTo(0);
          return;
        }
        unawaited(_scroll.animateTo(0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic));
      }
    });
    final bookmarks =
        ref.watch(feedBookmarkIdsProvider(id)).valueOrNull ?? const <String>{};
    ref.listen(feedBookmarkIdsProvider(id), (_, next) {
      final ids = next.asData?.value;
      if (ids != null) controller.setBookmarkedPostIds(ids);
    });
    if (!_scrollRestored && state.rawPosts.isNotEmpty) {
      _scrollRestored = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(
              state.scrollOffset.clamp(0, _scroll.position.maxScrollExtent));
        }
      });
    }
    final ready = blacklist.hasValue &&
        !blacklist.hasError &&
        adapter.asData != null &&
        search.asData != null;
    final posts = state.isShowingHidden ? state.rawPosts : state.visiblePosts;
    String errorText(FeedErrorInfo error) {
      final base = networkErrorLabel(l, error.code);
      final status = error.statusCode;
      if (status != null && status >= 100 && status <= 599) {
        return '$base (HTTP $status)';
      }
      return '$base (${error.code.name})';
    }

    Widget buildInlineFooter() {
      if (state.isLoadingMore) {
        return const Padding(
          key: Key('feed-loading-more'),
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
        );
      }
      if (state.error case final error? when error.isPaginationError) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(errorText(error), textAlign: TextAlign.center),
              TextButton(
                key: const Key('feed-retry'),
                onPressed: controller.retryLoadMore,
                child: Text(l.actionRetry),
              ),
            ],
          ),
        );
      }
      if (state.hasMore &&
          !state.isLoadingInitial &&
          (state.autoSkipStoppedByLimit || _atScrollEnd)) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: TextButton(
              key: const Key('feed-load-more'),
              onPressed: controller.loadMore,
              child: Text(l.feedContinue),
            ),
          ),
        );
      }
      return const SizedBox.shrink();
    }

    final appPrefs = ref.watch(kitsuSettingsControllerProvider).valueOrNull;
    final blurMode = appPrefs?.nsfwBlurMode ?? NsfwBlurMode.off;
    final viewerSettings =
        ref.watch(effectiveViewerSettingsProvider(id)).valueOrNull;
    final preferredGridQuality =
        viewerSettings?.defaultQuality == ViewerQuality.original
            ? GridThumbnailQuality.high
            : GridThumbnailQuality.medium;
    final maxDecodePx = appPrefs?.ramBudgetConfig.maxThumbnailDecodePx ?? 720;
    final feedLongPressAction = ref.watch(
        kitsuSettingsControllerProvider.select((value) =>
            value.valueOrNull?.feedLongPressAction ??
            FeedLongPressAction.select));
    final bookmarkButtonMode = ref.watch(kitsuSettingsControllerProvider.select(
        (value) =>
            value.valueOrNull?.feedBookmarkButtonMode ??
            FeedBookmarkButtonMode.always));

    Widget card(BuildContext context, int index) {
      final post = posts[index];
      return AspectRatio(
          aspectRatio: config.layoutType == FeedLayoutType.grid
              ? 1
              : (post.aspectRatio ?? 1),
          child: PostGridCard(
              key: ValueKey('post-${post.postId}'),
              post: post,
              profileId: id,
              apiType: state.apiType,
              baseUrl: widget.profile.server.baseUrl,
              showMediaBadges: config.showMediaBadges,
              borderRadius: config.borderRadius,
              thumbnailQuality: preferredGridQuality,
              columnCount: config.columnCount,
              maxThumbnailDecodePx: maxDecodePx,
              blurred: shouldBlurPostRating(post.rating, blurMode),
              bookmarked: bookmarks.contains(post.postId),
              bookmarkButtonMode: bookmarkButtonMode,
              selected: state.selectedPostIds.contains(post.postId),
              onLongPress: () {
                if (state.selectedPostIds.isNotEmpty ||
                    feedLongPressAction == FeedLongPressAction.select) {
                  controller.toggleSelection(post.postId);
                  return;
                }
                unawaited(HapticFeedback.lightImpact());
                switch (feedLongPressAction) {
                  case FeedLongPressAction.select:
                    break;
                  case FeedLongPressAction.bookmark:
                    unawaited(_toggleBookmarkWithToast(
                        post, bookmarks.contains(post.postId)));
                  case FeedLongPressAction.download:
                    ref
                        .read(downloadQueueControllerProvider.notifier)
                        .enqueuePost(
                          profileId: id,
                          profileName: widget.profile.profile.name,
                          siteName: widget.profile.server.name,
                          apiType: state.apiType,
                          baseUrl: widget.profile.server.baseUrl,
                          post: post,
                        );
                  case FeedLongPressAction.info:
                    _showInfo(post);
                }
              },
              onBookmark: () => _run(
                  () => ref.read(feedActionsProvider).toggleBookmark(id, post)),
              onTap: () {
                if (state.selectedPostIds.isNotEmpty) {
                  controller.toggleSelection(post.postId);
                  return;
                }
                controller.markPostViewed(post.postId);
                context.push(AppRoutes.viewer,
                    extra: collectionViewerArgs(
                        context: context,
                        ref: ref,
                        profile: widget.profile,
                        onViewed: controller.markPostViewed,
                        posts: posts,
                        index: index,
                        bookmarkedIds: bookmarks,
                        sortOrder: state.sortOrder,
                        ratingFilter: state.ratingFilter));
              }));
    }

    final searchHeader = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(children: [
        ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .28),
          child: ActionChip(
            key: const Key('profile-switcher'),
            avatar: const Icon(Icons.person_rounded, size: 18),
            label: Text(widget.profile.profile.name,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            onPressed: () => showProfileSwitcher(context),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Material(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(28),
            child: InkWell(
              key: const Key('feed-search'),
              borderRadius: BorderRadius.circular(28),
              onTap: ready
                  ? () => _openSearchComposer(adapter.requireValue, query!)
                  : null,
              child: SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.only(left: 14, right: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          query != null && query.tags.isNotEmpty
                              ? query.tags.join(' ')
                              : l.searchHint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: query != null && query.tags.isNotEmpty
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (ready && query != null && query.tags.isNotEmpty)
                        IconButton(
                          key: const Key('feed-search-clear'),
                          tooltip: l.selectionClear,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => _applyQuery(''),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          key: const Key('filter-display'),
          tooltip: l.filterDisplay,
          onPressed: _showFilters,
          icon: Badge(
              isLabelVisible: query?.sortOrder != null &&
                      query!.sortOrder != PostSortOrder.newest ||
                  query?.ratingFilter != null ||
                  bypassed ||
                  state.isShowingHidden,
              child: const Icon(Icons.tune_rounded)),
        ),
      ]),
    );

    final statusPills = state.uniqueHiddenCount > 0 ||
            bypassed ||
            state.isShowingHidden
        ? PreferredSize(
            preferredSize: const Size.fromHeight(44),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (state.uniqueHiddenCount > 0)
                      ActionChip(
                        key: const Key('hidden-counter'),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: theme.colorScheme.surfaceContainerHigh,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        avatar: Icon(Icons.filter_alt_rounded,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant),
                        label: Text(
                            l.blacklistHiddenSummary(state.uniqueHiddenCount)),
                        onPressed: _showFilters,
                      ),
                    if (bypassed && state.uniqueHiddenCount > 0)
                      const SizedBox(width: 8),
                    if (bypassed)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: theme.colorScheme.surfaceContainerHigh,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        label: Text(l.blacklistBypass),
                        onPressed: _showFilters,
                      ),
                    if (state.isShowingHidden &&
                        (state.uniqueHiddenCount > 0 || bypassed))
                      const SizedBox(width: 8),
                    if (state.isShowingHidden)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: theme.colorScheme.surfaceContainerHigh,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        label: Text(l.blacklistReveal),
                        onPressed: _showFilters,
                      ),
                  ],
                ),
              ),
            ),
          )
        : null;

    return Scaffold(
      body: SafeArea(
          bottom: false,
          child: Column(children: [
            if (state.selectedPostIds.isNotEmpty)
              SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(key: const Key('selection-bar'), children: [
                    Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                            l.selectionCount(state.selectedPostIds.length))),
                    TextButton(
                        onPressed: () {
                          for (final post in posts) {
                            if (!state.selectedPostIds.contains(post.postId)) {
                              controller.toggleSelection(post.postId);
                            }
                          }
                        },
                        child: Text(l.selectAll)),
                    TextButton(
                        onPressed: controller.clearSelection,
                        child: Text(l.selectionClear)),
                    TextButton(
                        onPressed: () => _run(() async {
                              await ref.read(feedActionsProvider).bookmarkPosts(
                                  id,
                                  state.rawPosts.where((p) => state
                                      .selectedPostIds
                                      .contains(p.postId)));
                              if (mounted) controller.clearSelection();
                            }),
                        child: Text(l.bulkBookmark)),
                    TextButton(
                        onPressed: () {
                          ref
                              .read(downloadQueueControllerProvider.notifier)
                              .enqueuePosts(
                                  profileId: id,
                                  profileName: widget.profile.profile.name,
                                  siteName: widget.profile.server.name,
                                  posts: state.rawPosts.where((p) => state
                                      .selectedPostIds
                                      .contains(p.postId)));
                          controller.clearSelection();
                        },
                        child: Text(l.bulkDownload)),
                  ])),
            if (posts.isNotEmpty &&
                state.error != null &&
                !state.error!.isPaginationError)
              Material(
                key: const Key('feed-error-banner'),
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_rounded,
                        size: 18,
                        color: theme.colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          errorText(state.error!),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('feed-retry'),
                        onPressed: controller.refresh,
                        child: Text(l.actionRetry),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
                child: RefreshIndicator(
                    onRefresh: () async {
                      if (_atScrollEnd) setState(() => _atScrollEnd = false);
                      await controller.refresh();
                    },
                    child: NotificationListener<OverscrollNotification>(
                      onNotification: (notification) {
                        if (notification.overscroll > 0 && !_atScrollEnd) {
                          setState(() => _atScrollEnd = true);
                        }
                        return false;
                      },
                      child: CustomScrollView(
                        key: const Key('feed-scroll'),
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverAppBar(
                            floating: true,
                            snap: true,
                            primary: false,
                            automaticallyImplyLeading: false,
                            toolbarHeight: 60,
                            titleSpacing: 0,
                            title: searchHeader,
                            bottom: statusPills,
                          ),
                          if (query?.tagLimitWarning case final warning?)
                            SliverToBoxAdapter(
                                child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                        l.tagLimitWarning(
                                            warning.currentTagCount,
                                            warning.maxAllowedTags),
                                        style: TextStyle(
                                            color: theme.colorScheme.error)))),
                          if (!ready)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(
                                  child: blacklist.hasError ||
                                          adapter.hasError ||
                                          search.hasError
                                      ? Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                              Text(blacklist.hasError
                                                  ? l.errorBlacklistLoad
                                                  : l.errorNetwork),
                                              TextButton(
                                                  onPressed: () {
                                                    ref.invalidate(
                                                        effectiveBlacklistProvider(
                                                            id));
                                                    ref.invalidate(
                                                        booruAdapterForProfileProvider(
                                                            id));
                                                    ref.invalidate(
                                                        profileSearchControllerProvider(
                                                            id));
                                                  },
                                                  child: Text(l.actionRetry))
                                            ])
                                      : const CircularProgressIndicator()),
                            )
                          else ...[
                            SliverPadding(
                              padding: EdgeInsets.all(config.cardPadding),
                              sliver: config.layoutType ==
                                      FeedLayoutType.masonry
                                  ? SliverMasonryGrid.count(
                                      key: const Key('masonry-feed'),
                                      crossAxisCount: config.columnCount,
                                      mainAxisSpacing: config.cardSpacing,
                                      crossAxisSpacing: config.cardSpacing,
                                      childCount: posts.length,
                                      itemBuilder: card,
                                    )
                                  : SliverGrid(
                                      key: const Key('regular-feed'),
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: config.columnCount,
                                        mainAxisSpacing: config.cardSpacing,
                                        crossAxisSpacing: config.cardSpacing,
                                      ),
                                      delegate: SliverChildBuilderDelegate(
                                        card,
                                        childCount: posts.length,
                                      ),
                                    ),
                            ),
                            if (posts.isEmpty)
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: state.isLoadingInitial
                                        ? const CircularProgressIndicator()
                                        : state.error != null
                                            ? Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    errorText(state.error!),
                                                    textAlign: TextAlign.center,
                                                  ),
                                                  const SizedBox(height: 8),
                                                  TextButton(
                                                    key:
                                                        const Key('feed-retry'),
                                                    onPressed: state.error!
                                                            .isPaginationError
                                                        ? controller
                                                            .retryLoadMore
                                                        : controller
                                                            .loadInitial,
                                                    child: Text(l.actionRetry),
                                                  ),
                                                ],
                                              )
                                            : Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    l.feedEmpty,
                                                    textAlign: TextAlign.center,
                                                  ),
                                                  if (state.hasMore &&
                                                      !state.isLoadingMore &&
                                                      !state.isRefreshing) ...[
                                                    const SizedBox(height: 8),
                                                    TextButton(
                                                      key: const Key(
                                                          'feed-load-more'),
                                                      onPressed:
                                                          controller.loadMore,
                                                      child:
                                                          Text(l.feedContinue),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                  ),
                                ),
                              )
                            else
                              SliverPadding(
                                padding: const EdgeInsets.only(bottom: 104),
                                sliver: SliverToBoxAdapter(
                                    child: buildInlineFooter()),
                              ),
                          ],
                        ],
                      ),
                    ))),
          ])),
    );
  }
}
