import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/download_feedback.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/models.dart';
import '../../../core/network/network.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/site_verification_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';
import '../../booru_adapters/sankaku/sankaku_url_utils.dart';
import '../models/viewer_models.dart';
import '../../settings/settings.dart';
import '../providers/viewer_providers.dart';
import 'viewer_info_sheet.dart';
import 'viewer_media_page.dart';

class FullscreenViewerScreen extends ConsumerStatefulWidget {
  const FullscreenViewerScreen({
    super.key,
    required this.args,
    required this.labels,
    this.restoreSystemUiMode = SystemUiMode.edgeToEdge,
  });

  final ViewerLaunchArgs args;
  final ViewerLabels labels;

  /// Flutter exposes no getter for the previous system UI mode. Callers using
  /// a mode other than the app's edge-to-edge default can supply it here.
  final SystemUiMode restoreSystemUiMode;

  @override
  ConsumerState<FullscreenViewerScreen> createState() =>
      _FullscreenViewerScreenState();
}

class _FullscreenViewerScreenState
    extends ConsumerState<FullscreenViewerScreen> {
  late PageController _pages;
  late final ViewerVideoControllerLifecycle _videos;
  late int _index;
  late List<BooruPost> _posts;
  List<BooruPost>? _pendingPosts;
  bool _loadingMore = false;
  bool _reanchoring = false;
  bool _exiting = false;
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late bool _overlay;
  bool _settingsInitialized = false;
  bool _immersive = true;
  bool _zoomed = false;
  final _quality = <String, ViewerQuality>{};
  final _refreshed = <String, BooruPost>{};
  final _tagCategoryCache = <String, Map<String, TagCategory>>{};
  final _inFlightCategoryLoads = <String,
      ({Future<Map<String, TagCategory>> future, CancelToken token})>{};
  CancelToken _prefetchCancel = CancelToken();
  Timer? _categorySettleTimer;
  Timer? _imageSettleTimer;
  bool _imagePrecacheInFlight = false;
  static final _categoryCooldowns = <String, DateTime>{};
  final _bookmarks = <String, bool>{};
  final _bookmarkPending = <String>{};
  final _ratingPending = <String>{};
  SiteHtmlVerificationAware? _verificationAdapter;
  final _forceHtmlReload = <String>{};
  final _infoRevision = ValueNotifier<int>(0);

  BooruPost _postAt(int index) {
    final post = _posts[index];
    return _refreshed[post.postId] ?? post;
  }

  BooruPost? get _post => _posts.isEmpty ? null : _postAt(_index);

  String get _serverCacheKey => PersistentTagCategoryCache.serverKeyFor(
        apiType: widget.args.apiType,
        baseUrl: widget.args.baseUrl ?? widget.args.apiType.name,
      );

  String get _categoryHost {
    final host = Uri.tryParse(widget.args.baseUrl ?? '')?.host.toLowerCase();
    return host == null || host.isEmpty ? _serverCacheKey : host;
  }

  bool get _categoryHostCoolingDown {
    final until = _categoryCooldowns[_categoryHost];
    if (until == null) return false;
    if (DateTime.now().isBefore(until)) return true;
    _categoryCooldowns.remove(_categoryHost);
    return false;
  }

  @override
  void initState() {
    super.initState();
    _posts = widget.args.posts;
    _index = widget.args.initialIndex;
    _pages = PageController(initialPage: _index, keepPage: false);
    _overlay = true;
    _videos = ViewerVideoControllerLifecycle(
        ref.read(viewerVideoControllerFactoryProvider));
    unawaited(_setSystemUi(SystemUiMode.immersiveSticky));
    unawaited(_scheduleCategoryPrefetch(_index));
    widget.args.livePosts?.addListener(_onLivePosts);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _exiting) return;
      if (widget.args.livePosts case final live?) {
        if (!listEquals(live.value, _posts)) _onLivePosts();
      }
    });
  }

  void _onLivePosts() {
    if (_exiting) return;
    _pendingPosts = widget.args.livePosts!.value;
    if (!_pages.hasClients || !_pages.position.isScrollingNotifier.value) {
      _applyLivePosts();
    }
  }

  void _applyLivePosts() {
    final next = _pendingPosts;
    if (next == null || _exiting) return;
    _pendingPosts = null;
    final currentId = _post?.postId;
    final nextIds = next.map((post) => post.postId).toSet();
    // A small feed window can evict the entire old page before its last
    // posts were reached. Keep the unread tail ahead of the new window.
    final tail = _posts
        .skip(_index)
        .takeWhile((post) => !nextIds.contains(post.postId))
        .toList();
    final ids = <String>{};
    final retained = [
      for (final post in [
        ...(widget.args.filterRetainedPosts?.call(tail) ?? tail),
        ...next,
      ])
        if (ids.add(post.postId)) post,
    ];
    if (listEquals(_posts, retained)) return;
    final anchorId = _posts
        .skip(_index)
        .where((post) => ids.contains(post.postId))
        .firstOrNull
        ?.postId;
    final index = retained.indexWhere((post) => post.postId == anchorId);
    final target = index < 0 ? 0 : index;
    _imageSettleTimer?.cancel();
    _reanchoring = true;
    setState(() {
      _posts = retained;
      _index = target;
      if (_post?.postId != currentId) _zoomed = false;
      _quality.removeWhere((id, _) => !ids.contains(id));
      _refreshed.removeWhere((id, _) => !ids.contains(id));
      _tagCategoryCache.removeWhere((id, _) => !ids.contains(id));
      _forceHtmlReload.removeWhere((id) => !ids.contains(id));
      _bookmarks.removeWhere((id, _) => !ids.contains(id));
    });
    if (_pages.hasClients) {
      if (retained.isNotEmpty && _pages.page != target) {
        _pages.jumpToPage(target);
      }
    } else if (_pages.initialPage != target) {
      _pages.dispose();
      _pages = PageController(initialPage: target, keepPage: false);
    }
    _reanchoring = false;
    if (retained.isEmpty) {
      _categorySettleTimer?.cancel();
      _prefetchCancel.cancel();
      return;
    }
    unawaited(_scheduleCategoryPrefetch(target));
    _scheduleNextImage();
  }

  Future<void> _loadMoreIfNeeded() async {
    final load = widget.args.onLoadMorePosts;
    if (_exiting ||
        _loadingMore ||
        _pendingPosts != null ||
        load == null ||
        _index < _posts.length - 5 ||
        widget.args.hasMorePosts?.call() != true) return;
    setState(() => _loadingMore = true);
    try {
      await _run(load);
    } finally {
      if (mounted && !_exiting) setState(() => _loadingMore = false);
    }
  }

  bool get _canDownload =>
      widget.args.enqueueDownloadPost != null ||
      widget.args.onDownloadPost != null;

  Future<void> _download(BooruPost post) => _run(() async {
        if (widget.args.enqueueDownloadPost case final enqueue?) {
          final messenger = _messenger.currentState;
          if (messenger == null) return;
          showDownloadFeedback(context, enqueue(post),
              margin: viewerFeedbackMargin, messenger: messenger);
        } else {
          await widget.args.onDownloadPost?.call(post);
        }
      });

  Future<void> _setSystemUi(SystemUiMode mode) async {
    try {
      await SystemChrome.setEnabledSystemUIMode(mode);
    } catch (_) {
      // Unsupported platforms must still be able to view and close media.
    }
  }

  void _scheduleNextImage() {
    _imageSettleTimer?.cancel();
    final nextIndex = _index + 1;
    if (nextIndex >= _posts.length) return;
    _imageSettleTimer = Timer(const Duration(milliseconds: 250), () async {
      if (!mounted ||
          _imagePrecacheInFlight ||
          nextIndex != _index + 1 ||
          !TickerMode.of(context) ||
          !_pages.hasClients) return;
      final settings = ref
          .read(effectiveViewerSettingsProvider(widget.args.profileId))
          .valueOrNull;
      final size = _pages.position.context.storageContext.size;
      if (settings == null || size == null || size.isEmpty) return;
      final post = _postAt(nextIndex);
      final quality = _quality[post.postId] ?? settings.defaultQuality;
      final source = ViewerMediaSource.forPost(post, quality);
      final url = source.url;
      final decodeWidth = viewerImageDecodeWidth(context, size.width, quality);
      if (post.isVideo ||
          source.isVideo ||
          url == null ||
          (decodeWidth == null && !_canPrecacheFullSize(post)) ||
          (widget.args.apiType == BooruApiType.sankaku &&
              isUrlExpiredOrExpiring(url))) return;
      final provider = viewerImageProvider(url,
          apiType: widget.args.apiType,
          baseUrl: widget.args.baseUrl,
          profileId: widget.args.profileId,
          postId: post.postId,
          variant: source.variant);
      _imagePrecacheInFlight = true;
      try {
        await precacheImage(
          ResizeImage.resizeIfNeeded(decodeWidth, null, provider),
          context,
          onError: (_, __) {}, // Foreground loading handles CDN failures.
        );
      } finally {
        _imagePrecacheInFlight = false;
      }
    });
  }

  bool _canPrecacheFullSize(BooruPost post) {
    final width = post.width;
    final height = post.height;
    // Allow at most a 16 MiB RGBA frame using known original dimensions.
    return width != null &&
        height != null &&
        width > 0 &&
        height > 0 &&
        width * height <= 4 * 1024 * 1024;
  }

  @override
  void dispose() {
    widget.args.livePosts?.removeListener(_onLivePosts);
    _categorySettleTimer?.cancel();
    _imageSettleTimer?.cancel();
    _prefetchCancel.cancel();
    unawaited(_videos.close());
    _pages.dispose();
    _infoRevision.dispose();
    unawaited(_setSystemUi(widget.restoreSystemUiMode));
    super.dispose();
  }

  Future<void> _run(FutureOr<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted && !_exiting) {
        _messenger.currentState?.showSnackBar(SnackBar(
          content: Text(widget.labels.actionError),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 2200),
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 88),
        ));
      }
    }
  }

  bool _isBookmarked(BooruPost post) {
    if (widget.args.watchBookmarks && mounted && post.postId == _post?.postId) {
      final saved = ref
          .read(viewerBookmarkProvider((widget.args.profileId, post.postId)))
          .valueOrNull;
      if (saved != null) return saved;
    }
    return _bookmarks[post.postId] ??
        widget.args.isBookmarked?.call(post) ??
        false;
  }

  Future<bool> _bookmark(BooruPost post) async {
    final action = widget.args.onToggleBookmark;
    if (action == null || !_bookmarkPending.add(post.postId)) return false;
    var changed = false;
    final before = _isBookmarked(post);
    setState(() {});
    await _run(() async {
      await action(post);
      changed = true;
      if (mounted) setState(() => _bookmarks[post.postId] = !before);
    });
    _bookmarkPending.remove(post.postId);
    if (mounted) setState(() {});
    return changed;
  }

  Future<void> _handleLongPress(
      BooruPost post, ViewerLongPressAction action) async {
    switch (action) {
      case ViewerLongPressAction.none:
        return;
      case ViewerLongPressAction.bookmark:
        if (widget.args.onToggleBookmark == null ||
            _bookmarkPending.contains(post.postId)) return;
        unawaited(HapticFeedback.lightImpact());
        final wasBookmarked = _isBookmarked(post);
        final changed = await _bookmark(post);
        if (!mounted || !changed) return;
        final l = AppLocalizations.of(context);
        final messenger = _messenger.currentState!;
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(
          content: Text(
              wasBookmarked ? l.bookmarkRemovedToast : l.bookmarkAddedToast),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1400),
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 88),
        ));
      case ViewerLongPressAction.download:
        if (!_canDownload) return;
        unawaited(HapticFeedback.lightImpact());
        await _download(post);
      case ViewerLongPressAction.info:
        unawaited(HapticFeedback.lightImpact());
        _info(post);
    }
  }

  bool _needsPostPageResolution(BooruPost post) =>
      widget.args.apiType == BooruApiType.sankaku &&
      (post.sourceUrl == null || isLegacyNumericSankakuPostUrl(post.sourceUrl));

  Future<String?> _resolvePostPageUrl(BooruPost post) async {
    if (!_needsPostPageResolution(post)) return post.sourceUrl;
    final cancel = CancelToken();
    try {
      final fetched = await (() async {
        final adapter = await ref
            .read(booruAdapterForProfileProvider(widget.args.profileId).future);
        if (cancel.isCancelled) return null;
        return adapter.fetchPostById(post.postId, cancelToken: cancel);
      })()
          .timeout(const Duration(seconds: 2));
      final sourceUrl = fetched?.sourceUrl;
      if (sourceUrl == null ||
          sourceUrl.trim().isEmpty ||
          isLegacyNumericSankakuPostUrl(sourceUrl)) {
        return post.sourceUrl;
      }
      if (mounted) {
        if (fetched != null && fetched.tagCategories.isNotEmpty) {
          _tagCategoryCache[post.postId] = fetched.tagCategories;
        }
        final index = _posts.indexWhere((p) => p.postId == post.postId);
        if (index >= 0) {
          setState(() {
            final current = _postAt(index);
            _refreshed[post.postId] = current.copyWith(
              sourceUrl: sourceUrl,
              tagCategories: fetched != null && fetched.tagCategories.isNotEmpty
                  ? fetched.tagCategories
                  : null,
              realSourceUrl: current.realSourceUrl ?? fetched?.realSourceUrl,
              rating: fetched?.rating != PostRating.unknown
                  ? fetched?.rating
                  : null,
            );
          });
        }
        try {
          if (ProviderScope.containerOf(context, listen: false)
              .exists(kitsuDatabaseProvider)) {
            await ref
                .read(bookmarksDaoProvider)
                .updateCachedUrls(
                    profileId: widget.args.profileId,
                    postId: post.postId,
                    sourceUrl: sourceUrl)
                .timeout(const Duration(seconds: 1));
          }
        } catch (_) {
          // A storage failure must not block a usable canonical page link.
        }
      }
      return sourceUrl;
    } catch (_) {
      return post.sourceUrl;
    } finally {
      cancel.cancel();
    }
  }

  bool get _supportsTagCategoryLookup => const <BooruApiType>{
        BooruApiType.danbooru,
        BooruApiType.e621,
        BooruApiType.sankaku,
        BooruApiType.gelbooru,
        BooruApiType.gelbooruV2,
        BooruApiType.moebooru,
      }.contains(widget.args.apiType);

  Future<void> _scheduleCategoryPrefetch(int centerIndex) async {
    _categorySettleTimer?.cancel();
    _prefetchCancel.cancel();
    final cancel = CancelToken();
    _prefetchCancel = cancel;

    final persistent = ref.read(tagCategoryCacheProvider);
    final serverKey = _serverCacheKey;
    await persistent.hydrate(serverKey);
    if (!mounted || cancel.isCancelled) return;

    // Neighbors only seed the local cache; they never trigger network traffic.
    final indices = <int>[
      centerIndex,
      if (centerIndex + 1 < _posts.length) centerIndex + 1,
      if (centerIndex - 1 >= 0) centerIndex - 1,
    ];

    // Passively seed persistent cache with any categories already returned by the API.
    for (final i in indices) {
      if (i < 0 || i >= _posts.length) continue;
      final post = _postAt(i);
      if (post.tagCategories.isNotEmpty) {
        unawaited(persistent.putAll(serverKey, post.tagCategories));
      }
    }

    if (!_supportsTagCategoryLookup || widget.args.loadTagCategories != null) {
      return;
    }

    // Only prefetch remotely when a full app ProviderScope with DB is present.
    if (!ProviderScope.containerOf(context, listen: false)
        .exists(kitsuDatabaseProvider)) {
      return;
    }

    _categorySettleTimer = Timer(const Duration(milliseconds: 450), () {
      unawaited(() async {
        if (!mounted ||
            cancel.isCancelled ||
            centerIndex != _index ||
            !TickerMode.of(context) ||
            _categoryHostCoolingDown) return;
        final post = _postAt(centerIndex);
        if (post.tags.isEmpty) return;
        try {
          await _loadTagCategories(post, post.tags,
              cancelToken: cancel, background: true);
        } catch (_) {
          // Prefetch is best-effort. Rate limits are recorded by the resolver.
        }
      }());
    });
  }

  BooruPost _enrichPostWithWarmCategories(BooruPost post) {
    final persistent = ref.read(tagCategoryCacheProvider);
    final warm = persistent.lookupSync(_serverCacheKey, post.tags);
    final local = _tagCategoryCache[post.postId];
    if (warm.isEmpty && (local == null || local.isEmpty)) return post;
    return post.copyWith(
      tagCategories: <String, TagCategory>{
        ...warm,
        if (local != null) ...local,
        for (final entry in post.tagCategories.entries)
          if (entry.value != TagCategory.unknown) entry.key: entry.value,
      },
    );
  }

  Future<void> _info(BooruPost post) async {
    _categorySettleTimer?.cancel();
    final postId = post.postId;
    if (_needsPostPageResolution(post)) {
      await _resolvePostPageUrl(post);
      if (!mounted || postId != _post?.postId) return;
      post = _refreshed[postId] ?? post;
    }
    final enriched = _enrichPostWithWarmCategories(post);
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => ValueListenableBuilder<int>(
            valueListenable: _infoRevision,
            builder: (_, __, ___) => ViewerInfoSheet(
                post: enriched,
                currentPost: () => _enrichPostWithWarmCategories(
                    _refreshed[postId] ?? enriched),
                needsSiteVerification: () {
                  final adapter = _verificationAdapter ??
                      ref
                          .read(booruAdapterForProfileProvider(
                              widget.args.profileId))
                          .valueOrNull;
                  return adapter is SiteHtmlVerificationAware &&
                      adapter.needsHtmlVerification;
                },
                verifySite: () => _verifySiteForPost(enriched),
                loadMetadataWhenCategoriesKnown: _isBookmarked(enriched) &&
                    enriched.rating == PostRating.unknown,
                args: widget.args,
                labels: widget.labels,
                run: _run,
                onOpenPool: widget.args.onOpenPoolWithMessenger == null
                    ? null
                    : (pool) async {
                        final messenger = _messenger.currentState;
                        if (messenger == null || _exiting) return;
                        await widget.args.onOpenPoolWithMessenger!(
                            pool, messenger);
                      },
                onOpenExternal:
                    ref.read(viewerExternalActionsProvider).openExternalUrl,
                loadTagCategories: (_supportsTagCategoryLookup ||
                        (_isBookmarked(enriched) &&
                            enriched.rating == PostRating.unknown))
                    ? (tagNames, {CancelToken? cancelToken}) =>
                        _loadTagCategories(enriched, tagNames,
                            cancelToken: cancelToken)
                    : widget.args.loadTagCategories,
                loadRelatedPosts: _loadRelatedPosts)));
  }

  Future<bool> _verifySiteForPost(BooruPost post) async {
    final adapter = await ref
        .read(booruAdapterForProfileProvider(widget.args.profileId).future);
    final aware = _verificationAdapter ??
        (adapter is SiteHtmlVerificationAware
            ? adapter as SiteHtmlVerificationAware
            : null);
    final base = aware?.htmlVerificationBaseUrl;
    if (!mounted || aware == null || base == null) return false;
    final uri = Uri.parse(base);
    final url = '${base.replaceFirst(RegExp(r"/$"), "")}/index.php?'
        '${Uri(queryParameters: {
          'page': 'post',
          's': 'view',
          'id': post.postId
        }).query}';
    final verified = await ref
        .read(siteVerificationServiceProvider)
        .verifySite(context, url, expectedHost: uri.host);
    if (verified == null || !mounted) return false;
    final pending = _inFlightCategoryLoads[post.postId];
    if (pending != null) {
      pending.token.cancel();
      try {
        await pending.future;
      } catch (_) {/* Optional old lookup. */}
    }
    if (!mounted) return false;
    aware.clearHtmlVerificationCooldown();
    if (adapter is SiteHtmlVerificationAware && !identical(adapter, aware)) {
      (adapter as SiteHtmlVerificationAware).clearHtmlVerificationCooldown();
    }
    _categoryCooldowns.remove(_categoryHost);
    final categories = verified.pageTagCategories;
    final merged = <String, TagCategory>{
      ...post.tagCategories,
      ...?_tagCategoryCache[post.postId],
      ...categories,
    };
    if (categories.isNotEmpty) {
      _tagCategoryCache[post.postId] = merged;
      unawaited(ref
          .read(tagCategoryCacheProvider)
          .putAll(_serverCacheKey, categories));
    }
    final index = _posts.indexWhere((item) => item.postId == post.postId);
    if (index >= 0) {
      setState(() {
        final current = _postAt(index);
        _refreshed[post.postId] = current.copyWith(
          tagCategories: {...current.tagCategories, ...merged},
          rating: verified.pageRating ?? current.rating,
        );
      });
      _infoRevision.value++;
    }
    if (_isBookmarked(post)) {
      try {
        await ref.read(bookmarksDaoProvider).updateBookmarkTagCategories(
            profileId: widget.args.profileId,
            postId: post.postId,
            tagCategories: {
              for (final entry in merged.entries)
                if (entry.value != TagCategory.unknown)
                  entry.key: entry.value.name
            },
            rating: verified.pageRating);
      } catch (_) {
        // Public metadata remains usable if optional bookmark persistence fails.
      }
    }
    final known = {
      for (final entry in merged.entries)
        if (entry.value != TagCategory.unknown)
          PersistentTagCategoryCache.normalizeTag(entry.key)
    };
    if (post.tags.any((tag) =>
        !known.contains(PersistentTagCategoryCache.normalizeTag(tag)))) {
      _forceHtmlReload.add(post.postId);
    } else {
      _forceHtmlReload.remove(post.postId);
    }
    return true;
  }

  Future<void> _rememberRating(BooruPost post, PostRating? rating) async {
    if (rating == null || rating == PostRating.unknown || !mounted) return;
    final index = _posts.indexWhere((item) => item.postId == post.postId);
    if (index >= 0) {
      setState(() {
        final current = _postAt(index);
        _refreshed[post.postId] = current.copyWith(rating: rating);
      });
      _infoRevision.value++;
    }
    if (_isBookmarked(post)) {
      try {
        await ref.read(bookmarksDaoProvider).updateBookmarkTagCategories(
            profileId: widget.args.profileId,
            postId: post.postId,
            rating: rating);
      } catch (_) {
        // A DB failure must not hide an already resolved rating.
      }
    }
  }

  Future<void> _enrichBookmarkRating(
      BooruPost post, CancelToken? cancel) async {
    final current = _refreshed[post.postId] ?? post;
    if (!_isBookmarked(post) ||
        current.rating != PostRating.unknown ||
        (cancel?.isCancelled ?? false) ||
        !_ratingPending.add(post.postId)) return;
    try {
      final adapter = await ref
          .read(booruAdapterForProfileProvider(widget.args.profileId).future);
      if (cancel?.isCancelled ?? false) return;
      PostRating? rating;
      if (adapter is SiteHtmlVerificationAware) {
        final aware = adapter as SiteHtmlVerificationAware;
        _verificationAdapter = aware;
        rating = aware.htmlRatingForPost(post.postId);
      }
      if ((rating == null || rating == PostRating.unknown) &&
          !_categoryHostCoolingDown &&
          !(adapter is SiteHtmlVerificationAware &&
              (adapter as SiteHtmlVerificationAware).isMetadataRateLimited)) {
        final fetched =
            await adapter.fetchPostById(post.postId, cancelToken: cancel);
        rating = fetched?.rating;
      }
      if (!(cancel?.isCancelled ?? false)) await _rememberRating(post, rating);
    } on KitsuNetworkException catch (error) {
      if (error.code == NetworkErrorCode.rateLimited) {
        _categoryCooldowns[_categoryHost] =
            DateTime.now().add(const Duration(seconds: 60));
      }
    } catch (_) {
      // Unknown remains honest; reopening info can retry optional metadata.
    } finally {
      _ratingPending.remove(post.postId);
    }
  }

  Future<({Map<String, TagCategory> categories, String? realSourceUrl})>
      _resolveCategoriesFromAdapter(
    BooruAdapter adapter,
    BooruPost post,
    List<String> tagNames, {
    CancelToken? cancelToken,
    bool background = false,
  }) async {
    try {
      if (adapter is PostTagCategoryResolver) {
        final resolved = await (adapter as PostTagCategoryResolver)
            .fetchPostTagCategories(post.postId, tagNames,
                background: background, cancelToken: cancelToken);
        return (categories: resolved, realSourceUrl: null);
      }
      if (adapter is TagCategoryResolver) {
        final resolved = await (adapter as TagCategoryResolver)
            .fetchTagCategories(
                background ? tagNames.take(100).toList() : tagNames,
                cancelToken: cancelToken);
        return (categories: resolved, realSourceUrl: null);
      }
      if (background) {
        return (categories: const <String, TagCategory>{}, realSourceUrl: null);
      }
      final fetched =
          await adapter.fetchPostById(post.postId, cancelToken: cancelToken);
      await _rememberRating(post, fetched?.rating);
      return (
        categories: fetched?.tagCategories ?? const <String, TagCategory>{},
        realSourceUrl: fetched?.realSourceUrl,
      );
    } on KitsuNetworkException catch (error) {
      if (error.code == NetworkErrorCode.rateLimited) {
        _categoryCooldowns[_categoryHost] =
            DateTime.now().add(const Duration(seconds: 60));
      }
      rethrow;
    }
  }

  Future<Map<String, TagCategory>> _loadTagCategories(
    BooruPost post,
    List<String> tagNames, {
    CancelToken? cancelToken,
    bool background = false,
  }) async {
    try {
      final custom = widget.args.loadTagCategories;
      return custom == null
          ? await _loadTagCategoryValues(post, tagNames,
              cancelToken: cancelToken, background: background)
          : await custom(tagNames, cancelToken: cancelToken);
    } finally {
      if (!background && mounted) {
        // Rating refresh is independent of category loading. An open sheet
        // observes _infoRevision and updates as soon as the rating arrives.
        unawaited(_enrichBookmarkRating(post, cancelToken));
      }
    }
  }

  Future<Map<String, TagCategory>> _loadTagCategoryValues(
    BooruPost post,
    List<String> tagNames, {
    CancelToken? cancelToken,
    bool background = false,
  }) async {
    final persistent = ref.read(tagCategoryCacheProvider);
    final serverKey = _serverCacheKey;
    final fromPersistent = await persistent.lookup(serverKey, tagNames);
    if (cancelToken?.isCancelled ?? false) return {};

    final localCached = _tagCategoryCache[post.postId];
    final known = <String, TagCategory>{
      ...fromPersistent,
      if (localCached != null) ...localCached,
      for (final entry in post.tagCategories.entries)
        if (entry.value != TagCategory.unknown) entry.key: entry.value,
    };

    List<String> missingTags() {
      final normalized = {
        for (final entry in known.entries)
          if (entry.value != TagCategory.unknown)
            PersistentTagCategoryCache.normalizeTag(entry.key): entry.value,
      };
      return tagNames
          .toSet()
          .where((tag) => !normalized
              .containsKey(PersistentTagCategoryCache.normalizeTag(tag)))
          .toList(growable: false);
    }

    var stillMissing = missingTags();
    final forceHtmlReload = _forceHtmlReload.remove(post.postId);
    if (stillMissing.isEmpty && !forceHtmlReload) {
      return known;
    }
    // Verification may already have supplied part of the sidebar. Retry HTML
    // for unresolved tags without overwriting freshly verified categories.

    final existingInFlight = _inFlightCategoryLoads[post.postId];
    if (existingInFlight != null && !existingInFlight.token.isCancelled) {
      try {
        known.addAll(await existingInFlight.future);
      } catch (_) {
        // A failed/cancelled prefetch must not abort an explicit info lookup.
        if (background) return known;
      }
      if (cancelToken?.isCancelled ?? false) return {};
      stillMissing = missingTags();
      // A background request may deliberately skip single-tag DAPI fallback.
      // Foreground info must finish its missing tags after coalescing with it.
      if (background || stillMissing.isEmpty) return known;
    }

    final effectiveToken = cancelToken ?? CancelToken();
    final future = _fetchMissingTagCategories(
      post: post,
      missingTagNames: stillMissing,
      serverKey: serverKey,
      persistent: persistent,
      cancelToken: effectiveToken,
      background: background,
    );
    final entry = (future: future, token: effectiveToken);
    _inFlightCategoryLoads[post.postId] = entry;
    try {
      final fetched = await future;
      return <String, TagCategory>{...known, ...fetched};
    } catch (_) {
      // Keep warm/earlier categories visible even if the remaining lookup fails.
      if (!background) return known;
      rethrow;
    } finally {
      if (identical(_inFlightCategoryLoads[post.postId]?.future, future)) {
        _inFlightCategoryLoads.remove(post.postId);
      }
    }
  }

  Future<Map<String, TagCategory>> _fetchMissingTagCategories({
    required BooruPost post,
    required List<String> missingTagNames,
    required String serverKey,
    required PersistentTagCategoryCache persistent,
    CancelToken? cancelToken,
    bool background = false,
  }) async {
    final adapter = await ref
        .read(booruAdapterForProfileProvider(widget.args.profileId).future);
    if (adapter is SiteHtmlVerificationAware) {
      _verificationAdapter = adapter as SiteHtmlVerificationAware;
    }
    if (cancelToken?.isCancelled ?? false) return {};
    if (background && _categoryHostCoolingDown) return {};

    var resolved = await _resolveCategoriesFromAdapter(
      adapter,
      post,
      missingTagNames,
      cancelToken: cancelToken,
      background: background,
    );

    // If an imported/anonymous bookmark profile cannot fetch categories (e.g.
    // Gelbooru/Rule34 DAPI auth), retry with an authenticated sibling profile
    // on the exact same serverId so credentials never cross servers.
    if (!background &&
        mounted &&
        !(cancelToken?.isCancelled ?? false) &&
        ProviderScope.containerOf(context, listen: false)
            .exists(kitsuDatabaseProvider) &&
        resolved.categories.isEmpty) {
      try {
        final profilesDao = ref.read(profilesDaoProvider);
        final currentProfile =
            await profilesDao.getProfileById(widget.args.profileId);
        if (currentProfile != null &&
            currentProfile.authType == AuthType.anonymous) {
          final allProfiles = await profilesDao.getAllProfiles();
          for (final sibling in allProfiles) {
            if (sibling.id == currentProfile.id ||
                sibling.serverId != currentProfile.serverId ||
                sibling.authType == AuthType.anonymous) {
              continue;
            }
            if (cancelToken?.isCancelled ?? false) return {};
            final siblingAdapter = await ref
                .read(booruAdapterForProfileProvider(sibling.id).future);
            if (cancelToken?.isCancelled ?? false) return {};
            resolved = await _resolveCategoriesFromAdapter(
              siblingAdapter,
              post,
              missingTagNames,
              cancelToken: cancelToken,
            );
            if (resolved.categories.isNotEmpty) break;
          }
        }
      } catch (_) {
        // Optional sibling fallback must never block viewing tags.
      }
    }

    final categories = resolved.categories;
    if (categories.isNotEmpty) {
      unawaited(persistent.putAll(serverKey, categories));
      final merged = <String, TagCategory>{
        ...post.tagCategories,
        ...?_tagCategoryCache[post.postId],
        ...categories,
      };
      _tagCategoryCache[post.postId] = merged;
      final index = _posts.indexWhere((item) => item.postId == post.postId);
      if (mounted && index >= 0) {
        setState(() {
          final current = _postAt(index);
          _refreshed[post.postId] = current.copyWith(
            tagCategories: <String, TagCategory>{
              ...current.tagCategories,
              ...categories,
            },
            realSourceUrl: current.realSourceUrl ?? resolved.realSourceUrl,
          );
        });
      }
      if (mounted && _isBookmarked(post)) {
        final encoded = <String, String>{
          for (final entry in merged.entries)
            if (entry.value != TagCategory.unknown) entry.key: entry.value.name,
        };
        if (encoded.isNotEmpty) {
          unawaited(() async {
            try {
              await ref.read(bookmarksDaoProvider).updateBookmarkTagCategories(
                    profileId: widget.args.profileId,
                    postId: post.postId,
                    tagCategories: encoded,
                  );
            } catch (_) {
              // Persisting resolved categories is best-effort.
            }
          }());
        }
      }
    }
    return categories;
  }

  Future<List<BooruPost>> _loadRelatedPosts(BooruPost post) async {
    final adapter = await ref
        .read(booruAdapterForProfileProvider(widget.args.profileId).future);
    final related = <BooruPost>[];
    final parentId = post.parentId;
    if (parentId != null) {
      final parent = await adapter.fetchPostById(parentId);
      if (parent != null) related.add(parent);
    }
    if (post.hasChildren) {
      final children = await adapter.fetchPosts(
          FeedPageRequest(tags: ['parent:${post.postId}'], limit: 12));
      for (final child in children.posts) {
        if (child.postId != post.postId &&
            !related.any((item) => item.postId == child.postId)) {
          related.add(child);
        }
      }
    }
    return related.take(12).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final effective =
        ref.watch(effectiveViewerSettingsProvider(widget.args.profileId));
    final settings = effective.valueOrNull;
    final l = AppLocalizations.of(context);
    var viewerLongPressAction = ViewerLongPressAction.none;
    // Standalone viewers may only supply effective settings. Avoid starting
    // app storage just to resolve an optional gesture preference in that case.
    if (ProviderScope.containerOf(context, listen: false)
        .exists(kitsuSettingsControllerProvider)) {
      viewerLongPressAction = ref.watch(kitsuSettingsControllerProvider.select(
          (value) =>
              value.valueOrNull?.viewerLongPressAction ??
              ViewerLongPressAction.none));
    }
    final post = _post;
    if (settings == null || post == null) {
      return Scaffold(
        appBar: AppBar(
            leading: IconButton(
                tooltip: l.actionClose,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.maybePop(context))),
        body: Center(
            child: post == null
                ? Text(l.feedEmpty)
                : effective.hasError
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(l.errorStorage),
                    TextButton(
                        onPressed: () => ref.invalidate(
                            effectiveViewerSettingsProvider(
                                widget.args.profileId)),
                        child: Text(l.actionRetry)),
                  ])
                : const CircularProgressIndicator()),
      );
    }
    if (!_settingsInitialized) {
      _overlay = settings.showOverlayInitially;
      _settingsInitialized = true;
      _scheduleNextImage();
    }
    final colors = Theme.of(context).colorScheme;
    final routeCovered = !TickerMode.of(context);
    final quality = _quality[post.postId] ?? settings.defaultQuality;
    final source = post.sourceUrl;
    final external = ref.watch(viewerExternalActionsProvider);
    if (widget.args.watchBookmarks) {
      ref.watch(viewerBookmarkProvider((widget.args.profileId, post.postId)));
    }
    final dockForeground = colors.brightness == Brightness.dark
        ? colors.onSurface
        : colors.surface;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _exiting = true;
          if (_post case final current?) {
            widget.args.onExitToPostId?.call(current.postId);
          }
          _imageSettleTimer?.cancel();
          unawaited(_videos.close());
        }
      },
      child: ScaffoldMessenger(
        key: _messenger,
        child: Scaffold(
          backgroundColor: colors.surface,
          body: Stack(fit: StackFit.expand, children: [
            GestureDetector(
              onLongPress: viewerLongPressAction == ViewerLongPressAction.none
                  ? null
                  : () =>
                      unawaited(_handleLongPress(post, viewerLongPressAction)),
              child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification.depth == 0) {
                      if (notification is ScrollStartNotification) {
                        _imageSettleTimer?.cancel();
                        if (notification.dragDetails != null &&
                            _index == _posts.length - 1) {
                          unawaited(_loadMoreIfNeeded());
                        }
                      } else if (notification is ScrollEndNotification &&
                          !_reanchoring) {
                        _scheduleNextImage();
                        if (_pendingPosts != null) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted &&
                                _pages.hasClients &&
                                !_pages.position.isScrollingNotifier.value) {
                              _applyLivePosts();
                            }
                          });
                        }
                      }
                    }
                    return false;
                  },
                  // Keep offscreen requests under the next-image precache budget.
                  child: PageView.builder(
                    key: const Key('viewer-pages'),
                    controller: _pages,
                    scrollDirection: settings.swipeDirection ==
                            ViewerSwipeDirection.horizontal
                        ? Axis.horizontal
                        : Axis.vertical,
                    physics: _zoomed
                        ? const NeverScrollableScrollPhysics()
                        : widget.args.livePosts == null
                            ? const PageScrollPhysics()
                            : const PageScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics()),
                    itemCount: _posts.length,
                    findChildIndexCallback: widget.args.livePosts == null
                        ? null
                        : (key) {
                            final index = _posts.indexWhere((post) =>
                                post.postId == (key as ValueKey<String>).value);
                            return index < 0 ? null : index;
                          },
                    onPageChanged: (index) {
                      if (_reanchoring ||
                          _exiting ||
                          index == _index ||
                          index < 0 ||
                          index >= _posts.length) return;
                      _imageSettleTimer?.cancel();
                      setState(() {
                        _index = index;
                        _zoomed = false;
                      });
                      widget.args.onViewed?.call(_posts[index].postId);
                      unawaited(_scheduleCategoryPrefetch(index));
                      unawaited(_loadMoreIfNeeded());
                    },
                    itemBuilder: (_, index) {
                      final item = _postAt(index);
                      return ViewerMediaPage(
                        key: ValueKey(widget.args.livePosts == null
                            ? 'viewer-page-$index'
                            : item.postId),
                        post: item,
                        profileId: widget.args.profileId,
                        apiType: widget.args.apiType,
                        baseUrl: widget.args.baseUrl,
                        quality:
                            _quality[item.postId] ?? settings.defaultQuality,
                        active: index == _index,
                        routeCovered: routeCovered,
                        overlayVisible: _overlay,
                        settings: settings,
                        labels: widget.labels,
                        videoLifecycle: _videos,
                        onToggleOverlay: () =>
                            setState(() => _overlay = !_overlay),
                        onZoomChanged: (zoomed) {
                          if (mounted &&
                              item.postId == _post?.postId &&
                              zoomed != _zoomed) {
                            setState(() => _zoomed = zoomed);
                          }
                        },
                        onPostRefreshed: (post) {
                          if (mounted &&
                              _posts.any((p) => p.postId == post.postId)) {
                            setState(() => _refreshed[post.postId] = post);
                            unawaited(_rememberRating(post, post.rating));
                          }
                        },
                      );
                    },
                  )),
            ),
            if (_overlay) ...[
              Align(
                  alignment: Alignment.topCenter,
                  child: Material(
                      key: const Key('viewer-top-overlay'),
                      color: colors.surface.withOpacity(.9),
                      child: SafeArea(
                          bottom: false,
                          child: Row(children: [
                            IconButton(
                                key: const Key('viewer-close'),
                                tooltip: l.actionClose,
                                onPressed: () => Navigator.maybePop(context),
                                icon: const Icon(Icons.close_rounded)),
                            Expanded(
                                child: Text('${_index + 1} / ${_posts.length}',
                                    key: const Key('viewer-position'))),
                            if (_loadingMore)
                              const SizedBox.square(
                                dimension: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            TextButton(
                                key: const Key('viewer-quality'),
                                onPressed: () => setState(() =>
                                    _quality[post.postId] =
                                        quality == ViewerQuality.sample
                                            ? ViewerQuality.original
                                            : ViewerQuality.sample),
                                child: Text(quality == ViewerQuality.sample
                                    ? widget.labels.loadOriginal
                                    : widget.labels.sample)),
                            IconButton(
                                key: const Key('viewer-fullscreen'),
                                tooltip: widget.labels.fullscreen,
                                onPressed: () {
                                  setState(() => _immersive = !_immersive);
                                  unawaited(_setSystemUi(_immersive
                                      ? SystemUiMode.immersiveSticky
                                      : SystemUiMode.edgeToEdge));
                                },
                                icon: Icon(_immersive
                                    ? Icons.fullscreen_exit_rounded
                                    : Icons.fullscreen_rounded)),
                          ])))),
              Align(
                alignment: Alignment.bottomCenter,
                child: Builder(builder: (context) {
                  final isLandscape = MediaQuery.sizeOf(context).width >
                      MediaQuery.sizeOf(context).height;
                  return SafeArea(
                    top: false,
                    minimum: EdgeInsets.fromLTRB(
                        16, 0, 16, isLandscape ? 6 : 12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                            child: Material(
                                key: const Key('viewer-bottom-overlay'),
                                color: colors.scrim.withOpacity(.64),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(28),
                                  side: BorderSide(
                                      color: dockForeground.withOpacity(.18)),
                                ),
                                child: IconButtonTheme(
                                    data: IconButtonThemeData(
                                        style: IconButton.styleFrom(
                                      foregroundColor: dockForeground,
                                      disabledForegroundColor:
                                          dockForeground.withOpacity(.38),
                                      fixedSize: isLandscape
                                          ? const Size(40, 40)
                                          : null,
                                      padding:
                                          isLandscape ? EdgeInsets.zero : null,
                                      tapTargetSize: isLandscape
                                          ? MaterialTapTargetSize.shrinkWrap
                                          : null,
                                    )),
                                    child: Padding(
                                        padding: EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: isLandscape ? 0 : 4),
                                        child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceEvenly,
                                            children: [
                                              IconButton(
                                                  key: const Key(
                                                      'viewer-bookmark'),
                                                  tooltip: l.bookmarkToggle,
                                                  onPressed: widget.args
                                                                  .onToggleBookmark ==
                                                              null ||
                                                          _bookmarkPending
                                                              .contains(
                                                                  post.postId)
                                                      ? null
                                                      : () => _bookmark(post),
                                                  icon: Icon(_isBookmarked(post)
                                                      ? Icons.bookmark_rounded
                                                      : Icons
                                                          .bookmark_border_rounded)),
                                              IconButton(
                                                  key: const Key(
                                                      'viewer-download'),
                                                  tooltip: widget
                                                      .labels.downloadOriginal,
                                                  onPressed: _canDownload
                                                      ? () => _download(post)
                                                      : null,
                                                  icon: const Icon(
                                                      Icons.download_rounded)),
                                              IconButton(
                                                  key: const Key(
                                                      'viewer-open-source'),
                                                  tooltip:
                                                      widget.labels.openSource,
                                                  onPressed: (source == null ||
                                                              source.isEmpty) &&
                                                          !_needsPostPageResolution(
                                                              post)
                                                      ? null
                                                      : () => _run(() async {
                                                            final url =
                                                                await _resolvePostPageUrl(
                                                                    post);
                                                            if (url != null &&
                                                                url.isNotEmpty) {
                                                              await external
                                                                  .openExternalUrl(
                                                                      url);
                                                            }
                                                          }),
                                                  icon: const Icon(Icons
                                                      .open_in_new_rounded)),
                                              IconButton(
                                                  key:
                                                      const Key('viewer-share'),
                                                  tooltip: widget.labels.share,
                                                  onPressed: () => _run(() async =>
                                                      external.sharePost(
                                                          text: post.postId,
                                                          url:
                                                              await _resolvePostPageUrl(
                                                                  post))),
                                                  icon: const Icon(
                                                      Icons.share_rounded)),
                                              IconButton(
                                                  key:
                                                      const Key('viewer-info'),
                                                  tooltip: l.postInfo,
                                                  onPressed: () => _info(post),
                                                  icon: const Icon(Icons
                                                      .info_outline_rounded)),
                                            ]))))),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
