import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ScaffoldMessengerState;

import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../booru_adapters/sankaku/sankaku_url_utils.dart';

enum ViewerQuality { sample, original }

enum ViewerSwipeDirection { horizontal, vertical }

@immutable
class ViewerSettings {
  const ViewerSettings({
    this.defaultQuality = ViewerQuality.sample,
    this.swipeDirection = ViewerSwipeDirection.horizontal,
    this.autoplayVideo = true,
    this.muteVideoByDefault = true,
    this.showOverlayInitially = true,
  });

  final ViewerQuality defaultQuality;
  final ViewerSwipeDirection swipeDirection;
  final bool autoplayVideo;
  final bool muteVideoByDefault;
  final bool showOverlayInitially;

  ViewerSettings copyWith({
    ViewerQuality? defaultQuality,
    ViewerSwipeDirection? swipeDirection,
    bool? autoplayVideo,
    bool? muteVideoByDefault,
    bool? showOverlayInitially,
  }) =>
      ViewerSettings(
        defaultQuality: defaultQuality ?? this.defaultQuality,
        swipeDirection: swipeDirection ?? this.swipeDirection,
        autoplayVideo: autoplayVideo ?? this.autoplayVideo,
        muteVideoByDefault: muteVideoByDefault ?? this.muteVideoByDefault,
        showOverlayInitially: showOverlayInitially ?? this.showOverlayInitially,
      );
}

typedef ViewerPostAction = FutureOr<void> Function(BooruPost post);
typedef ViewerTagAction = FutureOr<void> Function(String tag);

typedef ViewerPostPoolsLoader = Future<List<BooruPool>> Function(BooruPost post,
    {CancelToken? cancelToken});

typedef ViewerOpenPoolAction = FutureOr<void> Function(BooruPool pool);
typedef ViewerRelatedPostsLoader = Future<List<BooruPost>> Function(
    BooruPost post);
typedef ViewerTagCategoriesLoader = Future<Map<String, TagCategory>>
    Function(List<String> tagNames, {CancelToken? cancelToken});

/// The calling collection, optionally backed by a paginating feed.
@immutable
class ViewerLaunchArgs {
  ViewerLaunchArgs({
    required List<BooruPost> posts,
    required this.initialIndex,
    required this.profileId,
    required this.apiType,
    this.baseUrl,
    this.onToggleBookmark,
    this.watchBookmarks = false,
    this.onViewed,
    this.onExitToPostId,
    this.livePosts,
    this.filterRetainedPosts,
    this.hasMorePosts,
    this.onLoadMorePosts,
    this.enqueueDownloadPost,
    this.onDownloadPost,
    this.onSearchTag,
    this.onExcludeTag,
    this.onAddTagToBlacklist,
    this.onOpenRelatedPost,
    this.loadRelatedPosts,
    this.loadTagCategories,
    this.loadPostPools,
    this.onOpenPool,
    this.onOpenPoolWithMessenger,
    this.isBookmarked,
  }) : posts = List.unmodifiable(posts) {
    if (posts.isEmpty || initialIndex < 0 || initialIndex >= posts.length) {
      throw ArgumentError.value(initialIndex, 'initialIndex');
    }
  }

  final List<BooruPost> posts;
  final int initialIndex;
  final int profileId;
  final BooruApiType apiType;
  final String? baseUrl;
  final ViewerPostAction? onToggleBookmark;
  final bool watchBookmarks;
  final ValueChanged<String>? onViewed;
  final ValueChanged<String>? onExitToPostId;
  final ValueListenable<List<BooruPost>>? livePosts;

  /// Applies current feed filters to posts the viewer still needs after trim.
  final List<BooruPost> Function(List<BooruPost>)? filterRetainedPosts;
  final bool Function()? hasMorePosts;
  final Future<void> Function()? onLoadMorePosts;

  /// Enqueues a download and returns the count for the viewer's own feedback.
  final int Function(BooruPost post)? enqueueDownloadPost;

  /// Always receives the post with its original URL, irrespective of quality.
  final ViewerPostAction? onDownloadPost;
  final ViewerTagAction? onSearchTag;
  final ViewerTagAction? onExcludeTag;
  final ViewerTagAction? onAddTagToBlacklist;
  final ViewerTagAction? onOpenRelatedPost;
  final ViewerRelatedPostsLoader? loadRelatedPosts;
  final ViewerTagCategoriesLoader? loadTagCategories;
  final ViewerPostPoolsLoader? loadPostPools;
  final ViewerOpenPoolAction? onOpenPool;
  final FutureOr<void> Function(BooruPool, ScaffoldMessengerState)?
      onOpenPoolWithMessenger;
  final bool Function(BooruPost post)? isBookmarked;
}

/// Localized labels supplied at the route boundary.
/// Pass translated values at the route boundary; raw tags never pass here.
@immutable
class ViewerLabels {
  const ViewerLabels({
    required this.sample,
    required this.loadOriginal,
    required this.downloadOriginal,
    required this.openSource,
    required this.share,
    required this.copyLink,
    required this.fullscreen,
    required this.play,
    required this.pause,
    required this.mute,
    required this.unmute,
    required this.seek,
    required this.parentPost,
    required this.childPosts,
    required this.mediaError,
    required this.actionError,
    required this.fileSize,
  });

  final String sample;
  final String loadOriginal;
  final String downloadOriginal;
  final String openSource;
  final String share;
  final String copyLink;
  final String fullscreen;
  final String play;
  final String pause;
  final String mute;
  final String unmute;
  final String seek;
  final String parentPost;
  final String childPosts;
  final String mediaError;
  final String actionError;
  final String fileSize;
}

/// Keeps the actual cache variant aligned with URL fallback selection.
@immutable
class ViewerMediaSource {
  const ViewerMediaSource(this.url, this.variant, this.isVideo);

  factory ViewerMediaSource.forPost(BooruPost post, ViewerQuality quality) {
    final candidates = chainForPost(post, quality);
    if (candidates.isNotEmpty) return candidates.first;
    return const ViewerMediaSource(null, MediaVariant.sample, false);
  }

  static List<ViewerMediaSource> chainForPost(
      BooruPost post, ViewerQuality quality) {
    var candidates = quality == ViewerQuality.original
        ? <(String?, MediaVariant)>[
            (post.originalUrl, MediaVariant.original),
            (post.sampleUrl, MediaVariant.sample),
            (post.thumbnailUrl, MediaVariant.thumbnail),
          ]
        : <(String?, MediaVariant)>[
            (post.sampleUrl, MediaVariant.sample),
            (post.originalUrl, MediaVariant.original),
            (post.thumbnailUrl, MediaVariant.thumbnail),
          ];
    final isVideoPost = post.isVideo ||
        [post.originalUrl, post.sampleUrl, post.thumbnailUrl].any((rawUrl) {
          final url = _httpsUrl(rawUrl);
          return url != null && _hasVideoExtension(url);
        });
    if (isVideoPost) {
      final videos = candidates.where((candidate) {
        final url = _httpsUrl(candidate.$1);
        return url != null && _isVideo(post, url);
      }).toList();
      // A video failure must remain visible instead of becoming a still image.
      if (videos.isNotEmpty) candidates = videos;
    } else if (_extension(post.originalUrl) == 'gif' &&
        _extension(post.sampleUrl) != 'gif') {
      candidates = [
        (post.originalUrl, MediaVariant.original),
        (post.sampleUrl, MediaVariant.sample),
        (post.thumbnailUrl, MediaVariant.thumbnail),
      ];
    }
    final seen = <String>{};
    return [
      for (final (rawUrl, variant) in candidates)
        if (_httpsUrl(rawUrl) case final url?)
          if (seen.add(url))
            ViewerMediaSource(url, variant, _isVideo(post, url)),
    ];
  }

  static String? posterUrlForPost(BooruPost post) {
    String? avif;
    for (final rawUrl in [post.sampleUrl, post.thumbnailUrl]) {
      final url = _httpsUrl(rawUrl);
      if (url == null || _isVideo(post, url)) continue;
      if (_extension(url) != 'avif') return url;
      avif ??= url;
    }
    return avif;
  }

  static String? thumbnailUrlForPost(BooruPost post) {
    final url = _httpsUrl(post.thumbnailUrl);
    return url != null && !_isVideo(post, url) ? url : null;
  }

  static String? _httpsUrl(String? rawUrl) {
    final value = rawUrl?.trim();
    if (value == null || value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    if (uri.scheme.toLowerCase() == 'http') {
      return uri.replace(scheme: 'https').toString();
    }
    return uri.scheme.toLowerCase() == 'https' ? value : null;
  }

  static bool _isVideo(BooruPost post, String url) {
    final extension = _extension(url);
    return _hasVideoExtension(url)
        ? true
        : const ['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif']
                .contains(extension)
            ? false
            : post.isVideo ||
                const ['mp4', 'webm', 'm4v', 'mov', 'mkv', 'avi']
                    .contains(post.mediaFormat?.toLowerCase());
  }

  static String? _extension(String? url) => url == null
      ? null
      : Uri.tryParse(url)?.path.toLowerCase().split('.').last;

  static bool _hasVideoExtension(String url) => const [
        'mp4',
        'webm',
        'm4v',
        'mov',
        'mkv',
        'avi'
      ].contains(_extension(url));

  final String? url;
  final MediaVariant variant;
  final bool isVideo;
}
