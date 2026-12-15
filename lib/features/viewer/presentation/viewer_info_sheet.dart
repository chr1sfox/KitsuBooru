import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru.dart';
import '../../../core/network/booru_media_headers.dart';
import '../../../core/utils/format_storage_bytes.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../search/utils/search_query_utils.dart';
import '../../search/providers/favorite_tags_provider.dart';
import '../models/viewer_models.dart';

class ViewerInfoSheet extends StatefulWidget {
  const ViewerInfoSheet({
    super.key,
    required this.post,
    required this.args,
    required this.labels,
    required this.run,
    required this.loadRelatedPosts,
    required this.onOpenExternal,
    this.loadTagCategories,
    this.currentPost,
    this.needsSiteVerification,
    this.verifySite,
    this.loadMetadataWhenCategoriesKnown = false,
    this.onOpenPool,
  });

  final BooruPost post;
  final ViewerLaunchArgs args;
  final ViewerLabels labels;
  final Future<void> Function(FutureOr<void> Function()) run;
  final ViewerRelatedPostsLoader loadRelatedPosts;
  final Future<void> Function(String url) onOpenExternal;
  final ViewerTagCategoriesLoader? loadTagCategories;
  final BooruPost Function()? currentPost;
  final bool Function()? needsSiteVerification;
  final Future<bool> Function()? verifySite;
  final bool loadMetadataWhenCategoriesKnown;
  final ViewerOpenPoolAction? onOpenPool;

  @override
  State<ViewerInfoSheet> createState() => _ViewerInfoSheetState();
}

class _ViewerInfoSheetState extends State<ViewerInfoSheet> {
  List<BooruPost>? _related;
  bool _loadingRelated = false;
  bool _relatedFailed = false;
  final _tagCategories = <String, TagCategory>{};
  var _categoryCancel = CancelToken();
  final _poolsCancel = CancelToken();
  List<BooruPool> _pools = const [];
  bool _loadingCategories = false;
  bool _showUnsorted = false;
  bool _verifying = false;

  BooruPost get _post => widget.currentPost?.call() ?? widget.post;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCategories());
    if (widget.args.loadPostPools != null) unawaited(_loadPools());
    if (_hasRelations) {
      unawaited(_loadRelated());
    }
  }

  @override
  void dispose() {
    _categoryCancel.cancel();
    _poolsCancel.cancel();
    super.dispose();
  }

  Future<void> _loadCategories({bool retry = false}) async {
    if (_loadingCategories && !retry) return;
    if (retry) {
      _categoryCancel.cancel();
      _categoryCancel = CancelToken();
    }
    final cancel = _categoryCancel;
    final loader = widget.loadTagCategories ?? widget.args.loadTagCategories;
    if (loader == null) return;
    final known = {
      for (final entry in {..._post.tagCategories, ..._tagCategories}.entries)
        if (entry.value != TagCategory.unknown)
          PersistentTagCategoryCache.normalizeTag(entry.key),
    };
    final missing = _post.tags
        .toSet()
        .where((tag) =>
            !known.contains(PersistentTagCategoryCache.normalizeTag(tag)))
        .toList();
    if (missing.isEmpty && !widget.loadMetadataWhenCategoriesKnown && !retry) {
      return;
    }
    // Calling with no missing tags also allows rating enrichment. There is no
    // loading row for warm/known categories or an empty tag list.
    setState(() => _loadingCategories = true);
    try {
      final categories = await loader(missing, cancelToken: cancel);
      if (!mounted || cancel.isCancelled || categories.isEmpty) return;
      var changed = false;
      for (final entry in categories.entries) {
        if (entry.value == TagCategory.unknown) continue;
        if (_tagCategories[entry.key] != entry.value &&
            widget.post.tagCategories[entry.key] != entry.value) {
          changed = true;
          break;
        }
      }
      if (changed) {
        setState(() => _tagCategories.addAll(categories));
      }
    } catch (_) {
      // Tags remain usable when optional category enrichment is unavailable.
    } finally {
      if (mounted && identical(cancel, _categoryCancel)) {
        setState(() => _loadingCategories = false);
      }
    }
  }

  Future<void> _verifySite() async {
    if (_verifying || widget.verifySite == null) return;
    setState(() => _verifying = true);
    await widget.run(() async {
      if (await widget.verifySite!() && mounted) {
        // The verification callback resets cooldowns and waits for any older
        // category request before returning, so this is a fresh HTML retry.
        await _loadCategories(retry: true);
      }
    });
    if (mounted) setState(() => _verifying = false);
  }

  Future<void> _loadPools() async {
    try {
      final pools = await widget.args.loadPostPools!(widget.post,
          cancelToken: _poolsCancel);
      if (!mounted || _poolsCancel.isCancelled) return;
      setState(() => _pools = pools);
    } catch (_) {
      // Pool metadata is optional; the post and tags remain usable on failure.
    }
  }

  bool get _hasRelations =>
      widget.post.parentId != null || widget.post.hasChildren;

  bool get _hasRelatedPreview =>
      widget.args.onOpenRelatedPost != null &&
      (_related?.any((post) =>
              _httpsUrl(post.thumbnailUrl ?? post.sampleUrl) != null) ??
          false);

  Future<void> _loadRelated() async {
    if (_loadingRelated) return;
    setState(() {
      _loadingRelated = true;
      _relatedFailed = false;
    });
    try {
      final posts = await widget.loadRelatedPosts(widget.post);
      if (!mounted) return;
      setState(() {
        _related = posts;
        _relatedFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _relatedFailed = true);
    } finally {
      if (mounted) setState(() => _loadingRelated = false);
    }
  }

  void _navigate(ViewerTagAction? action, String value) {
    if (action == null) return;
    Navigator.pop(context);
    unawaited(widget.run(() => action(value)));
  }

  Future<void> _tagMenu(String tag) async {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    ProviderContainer? container;
    try {
      container = ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      // Standalone info sheets can be rendered without a ProviderScope.
    }
    final favoriteContainer = container;
    final favs = favoriteContainer?.read(favoriteTagsProvider).valueOrNull ??
        const <String>[];
    final isFav = FavoriteTagsController.containsTag(favs, tag);
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: theme.colorScheme.surfaceContainerHigh,
      builder: (sheetContext) => SingleChildScrollView(
          child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Text(tag,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ),
            Card(
              color: theme.colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                    color: theme.colorScheme.outlineVariant.withOpacity(0.4)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (favoriteContainer != null)
                  ListTile(
                    key: const Key('tag-action-favorite'),
                    leading: Icon(isFav
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded),
                    title: Text(isFav ? l.tagFavoriteRemove : l.tagFavoriteAdd),
                    onTap: () => Navigator.pop(sheetContext, 'favorite'),
                  ),
                if (widget.args.onSearchTag != null)
                  ListTile(
                      key: const Key('tag-action-search'),
                      leading: const Icon(Icons.search_rounded),
                      title: Text(l.tagSearch),
                      onTap: () => Navigator.pop(sheetContext, 'search')),
                ListTile(
                    key: const Key('tag-action-copy'),
                    leading: const Icon(Icons.copy_rounded),
                    title: Text(l.tagCopy),
                    onTap: () => Navigator.pop(sheetContext, 'copy')),
                if (widget.args.onExcludeTag != null)
                  ListTile(
                      key: const Key('tag-action-exclude'),
                      leading: const Icon(Icons.remove_circle_outline_rounded),
                      title: Text(l.tagExclude),
                      onTap: () => Navigator.pop(sheetContext, 'exclude')),
                if (widget.args.onAddTagToBlacklist != null)
                  ListTile(
                      key: const Key('tag-action-blacklist'),
                      leading: const Icon(Icons.block_rounded),
                      title: Text(l.tagBlacklist),
                      onTap: () => Navigator.pop(sheetContext, 'blacklist')),
              ]),
            ),
          ],
        ),
      )),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'favorite':
        if (favoriteContainer != null) {
          unawaited(widget.run(() => favoriteContainer
              .read(favoriteTagsProvider.notifier)
              .toggleTag(tag)));
        }
      case 'search':
        _navigate(widget.args.onSearchTag, tag);
      case 'copy':
        unawaited(widget.run(
            () => Clipboard.setData(ClipboardData(text: copySingleTag(tag)))));
      case 'exclude':
        _navigate(widget.args.onExcludeTag, tag);
      case 'blacklist':
        unawaited(widget.run(() => widget.args.onAddTagToBlacklist!(tag)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    final args = widget.args;
    final openPool = widget.onOpenPool ?? args.onOpenPool;
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final postLink = _externalLink(post.sourceUrl);
    final sourceLink = _externalLink(post.realSourceUrl);
    final rawFileSize = post.rawMetadata?['file_size'];
    final formattedFileSize =
        rawFileSize is num && rawFileSize.isFinite && rawFileSize >= 0
            ? formatStorageBytes(rawFileSize.round(), l)
            : null;
    final normalizedCategories = <String, TagCategory>{};
    void indexCategories(Map<String, TagCategory> source) {
      for (final entry in source.entries) {
        if (entry.value == TagCategory.unknown) continue;
        final exact = entry.key.trim();
        if (exact.isEmpty) continue;
        final lower = exact.toLowerCase();
        final underscored = lower.replaceAll(' ', '_');
        normalizedCategories[exact] = entry.value;
        normalizedCategories[lower] = entry.value;
        normalizedCategories[underscored] = entry.value;
      }
    }

    indexCategories(post.tagCategories);
    indexCategories(_tagCategories);

    final groups = <TagCategory, List<String>>{};
    for (final tag in post.tags.toSet()) {
      final normalized = PersistentTagCategoryCache.normalizeTag(tag);
      groups
          .putIfAbsent(
              normalizedCategories[tag] ??
                  normalizedCategories[normalized] ??
                  TagCategory.unknown,
              () => [])
          .add(tag);
    }
    for (final list in groups.values) {
      list.sort();
    }

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: ListView(
        key: PageStorageKey<String>('viewer-info-scroll-${post.postId}'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          const SizedBox(height: 4),
          Text(l.postInfo, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          SelectableText(l.postMetadata(
              post.postId,
              post.width?.round().toString() ?? '—',
              post.height?.round().toString() ?? '—',
              _rating(l, post.rating))),
          if (post.mediaFormat != null) Text(post.mediaFormat!),
          if (formattedFileSize != null)
            Text('${widget.labels.fileSize}: $formattedFileSize'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (postLink != null) _linkButton(postLink, isPost: true),
            if (sourceLink != null && sourceLink != postLink)
              _linkButton(sourceLink, isPost: false),
            _actionButton(
                icon: Icons.copy_all_rounded,
                label: l.tagsCopyAll,
                onPressed: () => widget.run(() => Clipboard.setData(
                    ClipboardData(text: copyFullTagList(post.tags))))),
            if (post.parentId != null && !_hasRelatedPreview)
              _actionButton(
                  key: const Key('viewer-parent'),
                  icon: Icons.arrow_upward_rounded,
                  label: '${widget.labels.parentPost} ${post.parentId}',
                  onPressed: args.onOpenRelatedPost == null
                      ? null
                      : () =>
                          _navigate(args.onOpenRelatedPost, post.parentId!)),
            if (post.hasChildren && !_hasRelatedPreview)
              _actionButton(
                  key: const Key('viewer-children'),
                  icon: Icons.account_tree_outlined,
                  label: widget.labels.childPosts,
                  onPressed: args.onSearchTag == null
                      ? null
                      : () =>
                          _navigate(args.onSearchTag, 'parent:${post.postId}')),
          ]),
          if (_hasRelations) _relatedSection(theme),
          if (_pools.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Row(children: [
                Icon(Icons.collections_bookmark_rounded,
                    size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(l.viewerPoolsSection,
                        style: theme.textTheme.titleSmall)),
              ]),
            ),
            for (final pool in _pools)
              Card(
                color: theme.colorScheme.surfaceContainerLow,
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: Key('viewer-pool-${pool.id}'),
                  title: Text(pool.displayName,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(l.poolsPostCount(pool.postCount)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: openPool == null
                      ? null
                      : () {
                          final run = widget.run;
                          Navigator.pop(context);
                          unawaited(run(() => openPool(pool)));
                        },
                ),
              ),
          ],
          if (!_loadingCategories &&
              groups.containsKey(TagCategory.unknown) &&
              widget.needsSiteVerification?.call() == true &&
              widget.verifySite != null)
            Card(
              key: const Key('viewer-site-verification'),
              color: theme.colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  const Icon(Icons.verified_user_outlined),
                  const SizedBox(width: 8),
                  Expanded(child: Text(l.viewerSiteVerificationNeeded)),
                  const SizedBox(width: 8),
                  Flexible(
                      child: TextButton(
                          onPressed: _verifying ? null : _verifySite,
                          child: Text(l.viewerVerifySite))),
                ]),
              ),
            ),
          if (_loadingCategories &&
              !_showUnsorted &&
              groups.isNotEmpty &&
              groups.containsKey(TagCategory.unknown))
            Card(
              key: const Key('viewer-sorting-tags'),
              color: theme.colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(l.viewerSortingTags)),
                  const SizedBox(width: 8),
                  Flexible(
                      child: TextButton(
                          onPressed: () => setState(() => _showUnsorted = true),
                          child: Text(l.viewerShowUnsorted))),
                ]),
              ),
            )
          else
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final category in const [
                    TagCategory.artist,
                    TagCategory.character,
                    TagCategory.copyright,
                    TagCategory.species,
                    TagCategory.studio,
                    TagCategory.general,
                    TagCategory.meta,
                    TagCategory.lore,
                    TagCategory.unknown,
                  ])
                    if (groups.containsKey(category)) ...[
                      Padding(
                          padding: const EdgeInsets.only(top: 16, bottom: 8),
                          child: Text(_category(l, category),
                              style: theme.textTheme.titleSmall?.copyWith(
                                  color: _categoryColor(
                                      category, theme.colorScheme)))),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in groups[category]!)
                            GestureDetector(
                              key: Key('viewer-tag-$tag'),
                              onLongPress: () => unawaited(_tagMenu(tag)),
                              child: ActionChip(
                                label: Text(tag, softWrap: true),
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                backgroundColor:
                                    _categoryColor(category, theme.colorScheme)
                                        .withOpacity(.14),
                                side: BorderSide(
                                    color: _categoryColor(
                                            category, theme.colorScheme)
                                        .withOpacity(.42)),
                                onPressed: args.onSearchTag == null
                                    ? null
                                    : () => _navigate(args.onSearchTag, tag),
                              ),
                            ),
                        ],
                      ),
                    ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Color _categoryColor(TagCategory category, ColorScheme colors) =>
      switch (category) {
        TagCategory.artist => colors.primary,
        TagCategory.character => colors.tertiary,
        TagCategory.copyright => colors.secondary,
        TagCategory.general => colors.onSurfaceVariant,
        TagCategory.meta => colors.error,
        TagCategory.species => colors.tertiary,
        TagCategory.lore || TagCategory.studio => colors.secondary,
        TagCategory.unknown => colors.outline,
      };

  Uri? _externalLink(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !const ['http', 'https'].contains(uri.scheme)) return null;
    return uri.scheme == 'http' ? uri.replace(scheme: 'https') : uri;
  }

  Widget _actionButton({
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    VoidCallback? onLongPress,
  }) =>
      OutlinedButton.icon(
        key: key,
        style: OutlinedButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.primary,
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        onLongPress: onLongPress,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );

  final _postFeedback = GlobalKey<TooltipState>();
  final _sourceFeedback = GlobalKey<TooltipState>();

  Widget _linkButton(Uri uri, {required bool isPost}) {
    final url = uri.toString();
    final feedback = isPost ? _postFeedback : _sourceFeedback;
    return Tooltip(
      key: feedback,
      triggerMode: TooltipTriggerMode.manual,
      excludeFromSemantics: true,
      message: AppLocalizations.of(context).linkCopied,
      child: Semantics(
        hint: widget.labels.openSource,
        onLongPressHint: widget.labels.copyLink,
        child: _actionButton(
          key: Key(isPost ? 'viewer-post-link' : 'viewer-source-link'),
          icon: isPost ? Icons.open_in_new_rounded : Icons.link_rounded,
          label: uri.host,
          onPressed: () => widget.run(() => widget.onOpenExternal(url)),
          onLongPress: () => widget.run(() async {
            await Clipboard.setData(ClipboardData(text: url));
            feedback.currentState?.ensureTooltipVisible();
          }),
        ),
      ),
    );
  }

  Widget _relatedSection(ThemeData theme) {
    final related = _related ?? const <BooruPost>[];
    if (!_loadingRelated && !_relatedFailed && related.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${widget.labels.parentPost} / ${widget.labels.childPosts}',
              style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_loadingRelated)
            const SizedBox(
                height: 112,
                child: Center(
                    child: SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(strokeWidth: 2))))
          else if (_relatedFailed)
            SizedBox(
              height: 56,
              child: Center(
                child: TextButton.icon(
                    onPressed: _loadRelated,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(AppLocalizations.of(context).actionRetry)),
              ),
            )
          else
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: related.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final item = related[index];
                  final url = _httpsUrl(item.thumbnailUrl ?? item.sampleUrl);
                  if (url == null) return const SizedBox.shrink();
                  return InkWell(
                    key: Key('viewer-related-${item.postId}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: widget.args.onOpenRelatedPost == null
                        ? null
                        : () => unawaited(widget.run(
                            () => widget.args.onOpenRelatedPost!(item.postId))),
                    child: SizedBox(
                      width: 132,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Stack(fit: StackFit.expand, children: [
                          CachedNetworkImage(
                            imageUrl: url,
                            fit: BoxFit.cover,
                            httpHeaders: buildMediaRequestHeaders(
                                apiType: widget.args.apiType,
                                baseUrl: widget.args.baseUrl,
                                mediaUrl: url),
                            errorWidget: (_, __, ___) => ColoredBox(
                                color:
                                    theme.colorScheme.surfaceContainerHighest,
                                child: Icon(Icons.broken_image_outlined,
                                    color: theme.colorScheme.onSurfaceVariant)),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [
                                    theme.colorScheme.scrim.withOpacity(.75),
                                    theme.colorScheme.scrim.withOpacity(0),
                                  ],
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(8, 24, 8, 6),
                                child: Text(
                                  '#${item.postId}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.brightness == Brightness.dark
                                          ? theme.colorScheme.onSurface
                                          : theme.colorScheme.surface),
                                ),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  String? _httpsUrl(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final uri = Uri.tryParse(value.trim());
    if (uri?.scheme == 'http' && uri!.host.isNotEmpty) {
      return uri.replace(scheme: 'https').toString();
    }
    return value.trim();
  }

  String _rating(AppLocalizations l, PostRating rating) => switch (rating) {
        PostRating.general => l.ratingGeneral,
        PostRating.sensitive => l.ratingSensitive,
        PostRating.questionable => l.ratingQuestionable,
        PostRating.explicit => l.ratingExplicit,
        PostRating.unknown => l.ratingUnknown,
      };

  String _category(AppLocalizations l, TagCategory category) =>
      switch (category) {
        TagCategory.general => l.categoryGeneral,
        TagCategory.artist => l.categoryArtist,
        TagCategory.character => l.categoryCharacter,
        TagCategory.copyright => l.categoryCopyright,
        TagCategory.meta => l.categoryMeta,
        TagCategory.species => l.categorySpecies,
        TagCategory.lore => l.categoryLore,
        TagCategory.studio => l.categoryStudio,
        TagCategory.unknown => l.categoryUnknown,
      };
}
