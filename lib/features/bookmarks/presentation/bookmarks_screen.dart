import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/router/download_feedback.dart';
import '../../feed/presentation/grid_scroll_position.dart';
import '../../feed/presentation/post_quick_actions_sheet.dart';
import '../../feed/presentation/selection_action_bar.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/network/booru_media_headers.dart';
import '../../booru_adapters/sankaku/sankaku_url_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../downloads/downloads.dart';
import '../../feed/presentation/nsfw_blur_overlay.dart';
import '../../feed/presentation/post_grid_card.dart'
    show MediaTypeBadge, isUsableGridImageUrl, isAvifGridImageUrl;
import '../../search/presentation/tag_search_composer.dart';
import '../../search/search.dart';
import '../../../app/router/stage4_actions.dart';
import '../../settings/settings.dart';
import '../models/bookmark_models.dart';
import '../providers/bookmarks_providers.dart';
import 'bookmark_folders_bar.dart';
import 'bookmark_site_badge.dart';
import 'bookmarks_labels.dart';

typedef OpenBookmark = FutureOr<String?> Function(
    List<BooruPost> posts, int index, int profileId, BooruApiType apiType);

class BookmarksScreen extends ConsumerStatefulWidget {
  const BookmarksScreen(
      {super.key,
      required this.labels,
      required this.onOpenBookmark,
      required this.onBulkDownload});
  final BookmarksLabels labels;
  final OpenBookmark onOpenBookmark;
  final void Function(List<BookmarkEntry> entries) onBulkDownload;

  @override
  ConsumerState<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends ConsumerState<BookmarksScreen> {
  final _scrollController = ScrollController();
  late final _grid = GridScrollPosition(_scrollController);
  BookmarksLabels get labels => widget.labels;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<String?> _nameDialog(BuildContext context, String title,
      [String initial = '']) async {
    var name = initial;
    return showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(title),
                content: TextFormField(
                    initialValue: initial,
                    onChanged: (value) => name = value,
                    autofocus: true,
                    onFieldSubmitted: (value) => Navigator.pop(context, value)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(labels.cancel)),
                  TextButton(
                      onPressed: () => Navigator.pop(context, name),
                      child: Text(labels.save))
                ]));
  }

  Future<bool> _confirm(BuildContext context) async =>
      await showDialog<bool>(
          context: context,
          builder: (context) =>
              AlertDialog(content: Text(labels.confirmDelete), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(labels.cancel)),
                TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(labels.delete))
              ])) ??
      false;
  @override
  Widget build(BuildContext context) {
    final value = ref.watch(bookmarksControllerProvider);
    final controller = ref.read(bookmarksControllerProvider.notifier);
    final settings = ref.watch(kitsuSettingsControllerProvider).valueOrNull;
    final active = ref.watch(activeProfileProvider).valueOrNull;
    final filter = value.valueOrNull?.filter;
    final profileId = filter?.selectedProfileId ??
        (filter?.selectedServerId == null ||
                filter?.selectedServerId == active?.server.id
            ? active?.profile.id
            : null);
    final config = (profileId == null
            ? null
            : ref.watch(effectiveFeedConfigProvider(profileId)).valueOrNull) ??
        settings?.feedConfig ??
        const FeedViewConfig();
    final blurMode = settings?.nsfwBlurMode ?? NsfwBlurMode.off;
    final isGrid = config.layoutType == FeedLayoutType.grid;
    double aspectRatio(BooruPost post) =>
        isGrid ? 1 : (post.aspectRatio ?? 0.8).clamp(0.45, 2.2);
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: value.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(child: Text(labels.networkError)),
          data: (data) {
            final filter = data.filter;
            void download(List<BookmarkEntry> entries) {
              // The queue reuses active tasks, including across folder views.
              final active = {
                for (final task
                    in ref.read(downloadQueueControllerProvider).tasks)
                  if (task.status == DownloadStatus.downloading ||
                      task.status == DownloadStatus.queued)
                    (task.profileId, task.postId),
              };
              final added = entries
                  .where((e) => !active
                      .contains((e.bookmark.profileId, e.bookmark.postId)))
                  .length;
              widget.onBulkDownload(entries);
              showDownloadFeedback(context, added,
                  margin: data.selectedIds.isEmpty
                      ? collectionFeedbackMargin
                      : collectionFeedbackMargin +
                          const EdgeInsets.only(
                              bottom: SelectionActionBar.height));
            }

            final scroll = NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                // Horizontal filter/action strips must not trigger pagination.
                if (notification.depth == 0 &&
                    notification.metrics.axis == Axis.vertical &&
                    notification.metrics.extentAfter < 600 &&
                    data.hasMore &&
                    !data.loadingMore) {
                  controller.loadMore();
                }
                return false;
              },
              child: CustomScrollView(
                key: const Key('bookmarks-scroll'),
                controller: _scrollController,
                slivers: [
                  SliverAppBar(
                    floating: true,
                    snap: true,
                    primary: false,
                    automaticallyImplyLeading: false,
                    toolbarHeight: 56,
                    titleSpacing: 8,
                    title: Semantics(
                      label: labels.title,
                      namesRoute: true,
                      child: Row(children: [
                        ConstrainedBox(
                            constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * .34),
                            child: BookmarkFoldersBar(
                                folders: data.folders,
                                selectedFolderId: filter.selectedFolderId,
                                servers: data.servers,
                                selectedServerId: filter.selectedServerId,
                                serverBookmarkCounts: data.serverBookmarkCounts,
                                labels: labels,
                                onSelect: (id) => controller.setFilter(
                                    filter.copyWith(selectedFolderId: id)),
                                onSelectServer: (id) {
                                  final keepProfile = id == null ||
                                      data.profiles.any((p) =>
                                          p.id == filter.selectedProfileId &&
                                          p.serverId == id);
                                  controller.setFilter(filter.copyWith(
                                      selectedServerId: id,
                                      selectedProfileId: keepProfile
                                          ? filter.selectedProfileId
                                          : null));
                                },
                                onAdd: () async {
                                  final name = await _nameDialog(
                                      context, labels.addFolder);
                                  if (name != null) {
                                    await controller.createFolder(name);
                                  }
                                },
                                onRename: (folder) async {
                                  final name = await _nameDialog(context,
                                      labels.renameFolder, folder.name);
                                  if (name != null) {
                                    await controller.renameFolder(
                                        folder.id, name);
                                  }
                                },
                                onDelete: (folder) async {
                                  if (await _confirm(context)) {
                                    await controller.deleteFolder(folder.id);
                                  }
                                })),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Material(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(28),
                            child: InkWell(
                              key: const Key('bookmarks-search'),
                              borderRadius: BorderRadius.circular(28),
                              onTap: () async {
                                final result = await showTagSearchComposer(
                                  context,
                                  initialTags:
                                      tokenizeSearchQuery(filter.searchQuery),
                                  fetchSuggestions: (prefix) =>
                                      controller.suggestLocalTags(prefix),
                                  title: labels.search,
                                  hintText: labels.search,
                                );
                                if (result != null) {
                                  await controller.setFilter(filter.copyWith(
                                      searchQuery: result.join(' ')));
                                }
                              },
                              child: SizedBox(
                                height: 44,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.only(left: 14, right: 6),
                                  child: Row(children: [
                                    Icon(
                                      Icons.search_rounded,
                                      size: 20,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        filter.searchQuery.trim().isNotEmpty
                                            ? filter.searchQuery.trim()
                                            : labels.search,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: filter.searchQuery
                                                      .trim()
                                                      .isNotEmpty
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    if (filter.searchQuery.trim().isNotEmpty)
                                      IconButton(
                                        key:
                                            const Key('bookmarks-search-clear'),
                                        tooltip: labels.clear,
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 32,
                                          minHeight: 32,
                                        ),
                                        icon: const Icon(Icons.close_rounded,
                                            size: 18),
                                        onPressed: () => controller.setFilter(
                                            filter.copyWith(searchQuery: '')),
                                      ),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: labels.filters,
                          icon: Badge(
                              isLabelVisible: filter.sortMode !=
                                      BookmarkSortMode.newestAdded ||
                                  filter.applyBlacklist,
                              child: const Icon(Icons.tune_rounded)),
                          onPressed: () => _filters(context, ref),
                        ),
                      ]),
                    ),
                  ),
                  if (data.entries.isEmpty && !data.hasMore)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: Text(labels.empty)),
                    )
                  else
                    SliverPadding(
                      key: _grid.key,
                      padding: EdgeInsets.fromLTRB(
                          8 + config.cardPadding,
                          8 + config.cardPadding,
                          8 + config.cardPadding,
                          (data.selectedIds.isEmpty
                                  ? 108
                                  : SelectionActionBar.bottomInset(context)) +
                              config.cardPadding),
                      sliver: SliverMainAxisGroup(slivers: [
                        SliverMasonryGrid.count(
                          crossAxisCount: config.columnCount,
                          mainAxisSpacing: config.cardSpacing,
                          crossAxisSpacing: config.cardSpacing,
                          childCount: data.entries.length,
                          itemBuilder: (context, index) {
                            final entry = data.entries[index];
                            final post = entry.toBooruPost();
                            return AspectRatio(
                                aspectRatio: aspectRatio(post),
                                child: BookmarkScreenTile(
                                    entry: entry,
                                    labels: labels,
                                    selected: data.selectedIds
                                        .contains(entry.bookmark.id),
                                    blurred: shouldBlurPostRating(
                                        post.rating, blurMode),
                                    showMediaBadges: config.showMediaBadges,
                                    borderRadius: config.borderRadius,
                                    media: data.media[(
                                      entry.bookmark.profileId,
                                      entry.bookmark.postId
                                    )],
                                    onTap: () async {
                                      if (data.selectedIds.isNotEmpty) {
                                        controller
                                            .toggleSelection(entry.bookmark.id);
                                        return;
                                      }
                                      final sameProfile = data.entries
                                          .where((e) =>
                                              e.bookmark.profileId ==
                                              entry.bookmark.profileId)
                                          .toList();
                                      BooruPost resolvedPostFor(
                                          BookmarkEntry item) {
                                        final base = item.toBooruPost();
                                        final res = data.media[(
                                          item.bookmark.profileId,
                                          item.bookmark.postId,
                                        )]?.resolution;
                                        if (res == null || !res.isSuccess) {
                                          return base;
                                        }
                                        return base.copyWith(
                                          sourceUrl:
                                              res.sourceUrl ?? base.sourceUrl,
                                          thumbnailUrl: res.thumbnailUrl ??
                                              base.thumbnailUrl,
                                          sampleUrl:
                                              res.sampleUrl ?? base.sampleUrl,
                                          originalUrl: res.originalUrl ??
                                              base.originalUrl,
                                          urlExpiresAt: res.expiresAt ??
                                              base.urlExpiresAt,
                                        );
                                      }

                                      final viewedId =
                                          await widget.onOpenBookmark(
                                              sameProfile
                                                  .map(resolvedPostFor)
                                                  .toList(),
                                              sameProfile.indexOf(entry),
                                              entry.bookmark.profileId,
                                              entry.apiType);
                                      if (!mounted ||
                                          viewedId == null ||
                                          viewedId == post.postId) return;
                                      await WidgetsBinding.instance.endOfFrame;
                                      if (!mounted) return;
                                      final entries = ref
                                          .read(bookmarksControllerProvider)
                                          .valueOrNull
                                          ?.entries;
                                      if (entries == null) return;
                                      final index = entries.indexWhere((item) =>
                                          item.bookmark.profileId ==
                                              entry.bookmark.profileId &&
                                          item.bookmark.postId == viewedId);
                                      await _grid.reveal(
                                          index,
                                          config,
                                          (i) => aspectRatio(
                                              entries[i].toBooruPost()),
                                          topPadding: 8 + config.cardPadding,
                                          horizontalPadding:
                                              8 + config.cardPadding);
                                    },
                                    onLongPress: () => handlePostLongPress(
                                        this.context, ref,
                                        action: data.selectedIds.isNotEmpty
                                            ? FeedLongPressAction.select
                                            : settings?.feedLongPressAction ??
                                                FeedLongPressAction.menu,
                                        post: post,
                                        apiType: entry.apiType,
                                        baseUrl: entry.serverBaseUrl,
                                        bookmarked: true,
                                        blurred: shouldBlurPostRating(
                                            post.rating, blurMode),
                                        select: () => controller
                                            .toggleSelection(entry.bookmark.id),
                                        download: () => download([entry]),
                                        bookmark: () async {
                                          if (await _confirm(this.context) &&
                                              mounted) {
                                            await controller
                                                .deleteSelectedBookmarks(
                                                    only: entry.bookmark.id);
                                          }
                                        },
                                        viewerArgs: () {
                                          final profile = data.profiles
                                              .firstWhere((p) =>
                                                  p.id ==
                                                  entry.bookmark.profileId);
                                          final server = data.servers
                                              .firstWhere((s) =>
                                                  s.id == profile.serverId);
                                          return collectionViewerArgs(
                                              context: this.context,
                                              ref: ref,
                                              profile: ProfileWithServer(
                                                  profile: profile,
                                                  server: server,
                                                  alwaysIncludeTags:
                                                      parseAlwaysIncludeTags(profile
                                                          .alwaysIncludeTagsJson)),
                                              posts: [post],
                                              index: 0,
                                              bookmarkedIds: {post.postId});
                                        }),
                                    onLoadError: () => controller
                                        .refreshExpiredMediaForBookmark(entry,
                                            afterLoadError: true),
                                    onExpiredRefresh: () => controller
                                        .refreshExpiredMediaForBookmark(entry,
                                            afterLoadError: false),
                                    onRetry: () => controller
                                        .refreshExpiredMediaForBookmark(entry,
                                            forceRefresh: true)));
                          },
                        ),
                        if (data.hasMore)
                          SliverToBoxAdapter(
                            child: Center(
                              child: TextButton(
                                onPressed: data.loadingMore
                                    ? null
                                    : controller.loadMore,
                                child: data.loadingMore
                                    ? const CircularProgressIndicator()
                                    : Text(labels.loadMore),
                              ),
                            ),
                          ),
                      ]),
                    ),
                ],
              ),
            );
            return Stack(alignment: Alignment.bottomCenter, children: [
              scroll,
              if (data.selectedIds.isNotEmpty)
                SafeArea(
                    top: false,
                    child: SelectionActionBar(
                        key: const Key('selection-bar'),
                        count: data.selectedIds.length,
                        onSelectAll: controller.selectAllLoaded,
                        onClear: controller.clearSelection,
                        onCopyLinks: () {
                          final urls = {
                            for (final entry in data.entries)
                              entry.bookmark.id: entry.bookmark.sourceUrl,
                          };
                          copyPostLinks(
                              context, data.selectedIds.map((id) => urls[id]));
                          controller.clearSelection();
                        },
                        downloadLabel: labels.download,
                        moveLabel: labels.move,
                        deleteLabel: labels.delete,
                        onDownload: () => download(data.entries
                            .where(
                                (e) => data.selectedIds.contains(e.bookmark.id))
                            .toList()),
                        onMove: () async {
                          final id = await showModalBottomSheet<int>(
                              context: context,
                              useRootNavigator: true,
                              builder: (context) =>
                                  ListView(shrinkWrap: true, children: [
                                    for (final folder in data.folders)
                                      ListTile(
                                          title: Text(folder.name),
                                          onTap: () =>
                                              Navigator.pop(context, folder.id))
                                  ]));
                          if (id != null) {
                            await controller.moveBookmarksToFolder(
                                filter.selectedFolderId, id, data.selectedIds);
                          }
                        },
                        onDelete: () async {
                          if (await _confirm(context)) {
                            await controller.deleteSelectedBookmarks();
                          }
                        })),
            ]);
          },
        ),
      ),
    );
  }

  void _filters(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.78),
        builder: (context) => Consumer(builder: (context, ref, _) {
              final data = ref.watch(bookmarksControllerProvider).valueOrNull;
              if (data == null) return const SizedBox.shrink();
              final f = data.filter;
              final c = ref.read(bookmarksControllerProvider.notifier);
              final theme = Theme.of(context);
              final colors = theme.colorScheme;
              Widget sectionCard(IconData icon, String title, Widget child) =>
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
                  child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(labels.filters,
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  sectionCard(
                    Icons.sort_rounded,
                    labels.sort,
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Wrap(spacing: 8, runSpacing: 4, children: [
                        for (final mode in BookmarkSortMode.values)
                          ChoiceChip(
                            key: Key('bookmarks-sort-${mode.name}'),
                            label: Text(switch (mode) {
                              BookmarkSortMode.newestAdded => labels.newest,
                              BookmarkSortMode.oldestAdded => labels.oldest,
                              BookmarkSortMode.postIdDesc =>
                                labels.postIdDescending,
                              BookmarkSortMode.postIdAsc =>
                                labels.postIdAscending,
                            }),
                            selected: f.sortMode == mode,
                            onSelected: (_) =>
                                c.setFilter(f.copyWith(sortMode: mode)),
                          ),
                      ]),
                    ),
                  ),
                  sectionCard(
                    Icons.shield_outlined,
                    labels.applyBlacklist,
                    SwitchListTile(
                      key: const Key('bookmarks-apply-blacklist'),
                      title: Text(labels.applyBlacklist),
                      value: f.applyBlacklist,
                      onChanged: (v) =>
                          c.setFilter(f.copyWith(applyBlacklist: v)),
                    ),
                  ),
                ],
              ));
            }));
  }
}

class BookmarkScreenTile extends StatefulWidget {
  const BookmarkScreenTile(
      {super.key,
      required this.entry,
      required this.labels,
      required this.selected,
      this.blurred = false,
      this.showMediaBadges = true,
      this.borderRadius = 14,
      required this.onTap,
      required this.onLongPress,
      required this.onRetry,
      required this.onLoadError,
      this.onExpiredRefresh,
      this.media});
  final BookmarkEntry entry;
  final BookmarksLabels labels;
  final bool selected;
  final bool blurred;
  final bool showMediaBadges;
  final double borderRadius;
  final BookmarkMediaState? media;
  final VoidCallback onTap, onLongPress, onRetry, onLoadError;
  final VoidCallback? onExpiredRefresh;

  @override
  State<BookmarkScreenTile> createState() => _BookmarkScreenTileState();
}

class _BookmarkScreenTileState extends State<BookmarkScreenTile> {
  bool _refreshScheduled = false;

  @override
  void didUpdateWidget(covariant BookmarkScreenTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.bookmark.id != widget.entry.bookmark.id ||
        (oldWidget.media != null && widget.media == null)) {
      _refreshScheduled = false;
    }
  }

  void _scheduleRefresh({bool isError = false}) {
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.media != null) return;
      if (!isError && widget.onExpiredRefresh != null) {
        widget.onExpiredRefresh!();
      } else {
        widget.onLoadError();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final media = widget.media;
    final labels = widget.labels;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final post = entry.toBooruPost();
    final urls = <(String, MediaVariant)>[];
    void add(String? raw, MediaVariant variant) {
      final url = BookmarkEntry.secureUrl(raw);
      if (url != null &&
          isUsableGridImageUrl(url, entry.apiType) &&
          (entry.apiType != BooruApiType.sankaku ||
              !isUrlExpiredOrExpiring(url)) &&
          !urls.any((item) => item.$1 == url)) {
        urls.add((url, variant));
      }
    }

    add(media?.resolution?.urlFor(MediaVariant.sample), MediaVariant.sample);
    add(media?.resolution?.urlFor(MediaVariant.thumbnail),
        MediaVariant.thumbnail);
    add(post.sampleUrl, MediaVariant.sample);
    add(post.thumbnailUrl, MediaVariant.thumbnail);
    add(post.originalUrl, MediaVariant.original);
    final avif = urls.where((item) => isAvifGridImageUrl(item.$1)).toList();
    urls.removeWhere((item) => isAvifGridImageUrl(item.$1));
    urls.addAll(avif);
    if (entry.apiType == BooruApiType.sankaku &&
        urls.isEmpty &&
        media == null) {
      _scheduleRefresh(isError: false);
    }
    final status = media?.authRequired == true
        ? labels.authRequired
        : media?.rateLimited == true
            ? labels.rateLimited
            : media?.deletedOrUnavailable == true
                ? labels.unavailable
                : media?.networkError == true
                    ? labels.networkError
                    : null;
    final statusIcon = media?.authRequired == true
        ? Icons.lock_outline_rounded
        : media?.rateLimited == true
            ? Icons.hourglass_top_rounded
            : media?.networkError == true
                ? Icons.wifi_off_rounded
                : Icons.image_not_supported_outlined;
    return Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(widget.borderRadius)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            child: Stack(fit: StackFit.expand, children: [
              LayoutBuilder(builder: (context, constraints) {
                final size = (constraints.maxWidth *
                        MediaQuery.devicePixelRatioOf(context))
                    .round()
                    .clamp(64, 1024);
                Widget imageAt(int index) {
                  if (index >= urls.length) {
                    if (entry.apiType == BooruApiType.sankaku && urls.isEmpty) {
                      return ColoredBox(color: colors.surfaceContainerHighest);
                    }
                    return Icon(Icons.broken_image_outlined,
                        color: colors.onSurfaceVariant);
                  }
                  final (url, variant) = urls[index];
                  return CachedNetworkImage(
                    imageUrl: url,
                    httpHeaders: buildMediaRequestHeaders(
                        apiType: entry.apiType,
                        baseUrl: entry.serverBaseUrl,
                        mediaUrl: url),
                    cacheKey: entry.apiType == BooruApiType.sankaku
                        ? buildStableMediaCacheKey(
                            profileId: entry.bookmark.profileId,
                            postId: entry.bookmark.postId,
                            variant: variant)
                        : url,
                    memCacheWidth: size,
                    fit: BoxFit.cover,
                    fadeInDuration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 120),
                    fadeOutDuration: Duration.zero,
                    placeholder: (_, __) =>
                        ColoredBox(color: colors.surfaceContainerHighest),
                    errorWidget: (_, __, ___) {
                      if (media == null &&
                          (entry.apiType == BooruApiType.sankaku
                              ? index == 0
                              : index == urls.length - 1)) {
                        _scheduleRefresh(isError: true);
                      }
                      return imageAt(index + 1);
                    },
                  );
                }

                return NsfwBlurOverlay(
                    blurred: widget.blurred, child: imageAt(0));
              }),
              if (status != null)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh.withOpacity(0.88)),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 28, 10, 36),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 164),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(statusIcon,
                                      size: 22, color: colors.onSurfaceVariant),
                                  const SizedBox(height: 4),
                                  Text(status,
                                      maxLines: 2,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                              fontWeight: FontWeight.w600)),
                                ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.showMediaBadges &&
                  (post.isVideo ||
                      post.isAnimated ||
                      post.mediaFormat?.trim().toLowerCase() == 'gif'))
                Positioned(
                  left: 6,
                  top: 6,
                  child: MediaTypeBadge(
                    key: const Key('bookmark-media-badge'),
                    isVideo: post.isVideo,
                    isGif: post.mediaFormat?.trim().toLowerCase() == 'gif',
                  ),
                ),
              Positioned(
                  left: 6,
                  right: 44,
                  bottom: 6,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: BookmarkSiteBadge(
                      serverBaseUrl: entry.serverBaseUrl,
                      serverName: entry.serverName,
                      apiType: entry.apiType,
                    ),
                  )),
              if (widget.selected)
                Positioned(
                    top: 4,
                    right: 4,
                    child: Icon(Icons.check_circle_rounded,
                        color: colors.primary)),
              if (media?.loading == true)
                const Center(
                    child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))),
              if (status != null || entry.apiType == BooruApiType.sankaku)
                Positioned(
                    bottom: 6,
                    right: 6,
                    child: IconButton(
                        tooltip: labels.retry,
                        onPressed: widget.onRetry,
                        iconSize: 16,
                        constraints: const BoxConstraints.tightFor(
                            width: 30, height: 30),
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          backgroundColor: status != null
                              ? colors.secondaryContainer
                              : colors.scrim.withOpacity(0.62),
                          foregroundColor: status != null
                              ? colors.onSecondaryContainer
                              : (theme.brightness == Brightness.dark
                                  ? colors.onSurface
                                  : colors.onInverseSurface),
                          shape: const CircleBorder(),
                        ),
                        icon: const Icon(Icons.refresh_rounded))),
            ])));
  }
}
