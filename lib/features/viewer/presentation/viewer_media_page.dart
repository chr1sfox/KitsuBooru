import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/network/booru_media_headers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';
import '../../booru_adapters/sankaku/sankaku_media_refresh_service.dart';
import '../../booru_adapters/sankaku/sankaku_url_utils.dart';
import '../models/viewer_models.dart';
import '../providers/viewer_providers.dart';
import 'viewer_video_player.dart';

int? viewerImageDecodeWidth(
        BuildContext context, double width, ViewerQuality quality) =>
    quality == ViewerQuality.sample
        ? (width * MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(1, 4096)
        : null;

CachedNetworkImageProvider viewerImageProvider(
  String url, {
  required BooruApiType apiType,
  required String? baseUrl,
  required int profileId,
  required String postId,
  required MediaVariant variant,
}) =>
    CachedNetworkImageProvider(
      url,
      headers: buildMediaRequestHeaders(
          apiType: apiType, baseUrl: baseUrl, mediaUrl: url),
      cacheKey: apiType == BooruApiType.sankaku
          ? buildStableMediaCacheKey(
              profileId: profileId, postId: postId, variant: variant)
          : url,
    );

class ViewerMediaPage extends ConsumerStatefulWidget {
  const ViewerMediaPage({
    super.key,
    required this.post,
    required this.profileId,
    required this.apiType,
    this.baseUrl,
    required this.quality,
    required this.active,
    this.routeCovered = false,
    required this.settings,
    required this.videoLifecycle,
    required this.onToggleOverlay,
    required this.onZoomChanged,
    this.onPostRefreshed,
    required this.labels,
  });

  final BooruPost post;
  final int profileId;
  final BooruApiType apiType;
  final String? baseUrl;
  final ViewerQuality quality;
  final bool active;
  final bool routeCovered;
  final ViewerSettings settings;
  final ViewerVideoControllerLifecycle videoLifecycle;
  final VoidCallback onToggleOverlay;
  final ValueChanged<bool> onZoomChanged;
  final ValueChanged<BooruPost>? onPostRefreshed;
  final ViewerLabels labels;

  @override
  ConsumerState<ViewerMediaPage> createState() => _ViewerMediaPageState();
}

class _ViewerMediaPageState extends ConsumerState<ViewerMediaPage> {
  final _transform = TransformationController();
  final _attempted = <MediaVariant>{};
  final _failedUrls = <String>{};
  BooruPost? _refreshed;
  CancelToken? _cancel;
  Offset _tapPosition = Offset.zero;
  bool _zoomed = false;
  bool _refreshing = false;
  int _retry = 0;
  Duration? _lastVideoPosition;
  bool _videoPlaybackStarted = false;
  SankakuMediaResolutionStatus? _status;
  String? _diagnostic;

  BooruPost get _post => _refreshed ?? widget.post;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_scaleChanged);
  }

  @override
  void didUpdateWidget(ViewerMediaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.postId != widget.post.postId) {
      _lastVideoPosition = null;
      _videoPlaybackStarted = false;
    }
    if (oldWidget.active && !widget.active) {
      _cancel?.cancel();
      _transform.value = Matrix4.identity();
    }
  }

  void _scaleChanged() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.05;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    if (widget.active) widget.onZoomChanged(zoomed);
  }

  void _doubleTap() {
    if (_zoomed) {
      _transform.value = Matrix4.identity();
    } else {
      const scale = 2.5;
      _transform.value = Matrix4.identity()
        ..translate(
            -_tapPosition.dx * (scale - 1), -_tapPosition.dy * (scale - 1))
        ..scale(scale);
    }
  }

  void _mediaError(MediaVariant variant, String url, Object? error) {
    if (!widget.active || !_failedUrls.add(url)) return;
    final status = _httpStatus(error);
    final diagnostic = _safeDiagnostic(error, status);
    if (diagnostic != null) _diagnostic = diagnostic;
    if (widget.apiType != BooruApiType.sankaku ||
        _refreshing ||
        _status != null ||
        !_attempted.add(variant)) {
      _scheduleFallback();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.active) {
        unawaited(_refresh(variant, status));
      } else {
        _attempted.remove(variant);
      }
    });
  }

  int? _httpStatus(Object? error) => error is DioException
      ? error.response?.statusCode
      : error is NetworkImageLoadException
          ? error.statusCode
          : null;

  String? _safeDiagnostic(Object? error, int? status) {
    if (status != null) return 'HTTP $status';
    if (error is DioException &&
        const {
          DioExceptionType.connectionTimeout,
          DioExceptionType.sendTimeout,
          DioExceptionType.receiveTimeout,
        }.contains(error.type)) {
      return 'Network timeout';
    }
    if (error is TimeoutException) return 'Network timeout';
    return null;
  }

  void _scheduleFallback() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final remaining = ViewerMediaSource.chainForPost(_post, widget.quality)
          .any((source) =>
              source.url != null && !_failedUrls.contains(source.url));
      if (remaining) setState(() => ++_retry);
    });
  }

  Future<void> _refresh(MediaVariant variant, int? status) async {
    final cancel = CancelToken();
    _cancel?.cancel();
    _cancel = cancel;
    setState(() => _refreshing = true);
    try {
      final result = await ref
          .read(sankakuMediaRefreshServiceProvider)
          .resolveAfterMediaLoadError(
              profileId: widget.profileId,
              postId: _post.postId,
              preferredVariant: variant,
              httpStatusCode: status,
              cancelToken: cancel);
      if (!mounted || cancel.isCancelled) return;
      setState(() {
        _status = result.status;
        if (result.isSuccess) {
          _refreshed = _post.copyWith(
              sourceUrl: result.sourceUrl ?? _post.sourceUrl,
              thumbnailUrl: result.thumbnailUrl,
              sampleUrl: result.sampleUrl,
              originalUrl: result.originalUrl,
              urlExpiresAt: result.expiresAt);
          ++_retry;
        }
      });
      if (result.isSuccess) widget.onPostRefreshed?.call(_post);
      if (!result.isSuccess) _scheduleFallback();
    } catch (_) {
      if (mounted && !cancel.isCancelled) {
        setState(() => _status = SankakuMediaResolutionStatus.networkError);
        _scheduleFallback();
      }
    } finally {
      if (mounted && identical(_cancel, cancel)) {
        setState(() => _refreshing = false);
      }
    }
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _transform.removeListener(_scaleChanged);
    _transform.dispose();
    super.dispose();
  }

  Widget _error(BuildContext context, MediaVariant variant) {
    final l = AppLocalizations.of(context);
    final label = switch (_status) {
      SankakuMediaResolutionStatus.authRequired => l.errorAuth,
      SankakuMediaResolutionStatus.rateLimited => l.errorRateLimit,
      _ => widget.labels.mediaError,
    };
    return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(label, textAlign: TextAlign.center),
      if (_diagnostic case final diagnostic?)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(diagnostic,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      TextButton(
          key: const Key('viewer-media-retry'),
          onPressed: () {
            if (widget.apiType == BooruApiType.sankaku) {
              ref
                  .read(sankakuMediaRefreshServiceProvider)
                  .resetErrorRetryWindow(
                      profileId: widget.profileId, postId: _post.postId);
              _attempted
                ..clear()
                ..add(variant);
              _failedUrls.clear();
              _diagnostic = null;
              unawaited(_refresh(variant, null));
            } else {
              setState(() {
                _failedUrls.clear();
                _diagnostic = null;
                ++_retry;
              });
            }
          },
          child: Text(l.actionRetry)),
    ]));
  }

  CachedNetworkImageProvider _imageProvider(String url, MediaVariant variant) =>
      viewerImageProvider(url,
          apiType: widget.apiType,
          baseUrl: widget.baseUrl,
          profileId: widget.profileId,
          postId: _post.postId,
          variant: variant);

  Widget _imageLoading(String? thumbnailUrl, {double? progress}) {
    final indicator = Center(child: CircularProgressIndicator(value: progress));
    if (thumbnailUrl == null) return indicator;
    final preview = _imageProvider(thumbnailUrl, MediaVariant.thumbnail);
    return CachedNetworkImage(
      key: const Key('viewer-thumbnail-preview'),
      imageUrl: preview.url,
      httpHeaders: preview.headers,
      cacheKey: preview.cacheKey,
      memCacheWidth: 720,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      placeholder: (_, __) => indicator,
      errorWidget: (_, __, ___) => indicator,
    );
  }

  @override
  Widget build(BuildContext context) {
    final candidates = ViewerMediaSource.chainForPost(_post, widget.quality)
        .where((candidate) =>
            candidate.url != null && !_failedUrls.contains(candidate.url))
        .toList(growable: false);
    final source = candidates.isEmpty
        ? const ViewerMediaSource(null, MediaVariant.sample, false)
        : candidates.first;
    final url = source.url;
    final expired = widget.apiType == BooruApiType.sankaku &&
        url != null &&
        !(source.isVideo && _videoPlaybackStarted) &&
        isUrlExpiredOrExpiring(url);
    final poster = ViewerMediaSource.posterUrlForPost(_post);
    final posterUrl =
        widget.apiType == BooruApiType.sankaku && isUrlExpiredOrExpiring(poster)
            ? null
            : poster;
    final thumbnail = ViewerMediaSource.thumbnailUrlForPost(_post);
    final previewUrl = thumbnail == url ||
            _failedUrls.contains(thumbnail) ||
            (widget.apiType == BooruApiType.sankaku &&
                isUrlExpiredOrExpiring(thumbnail))
        ? null
        : thumbnail;
    final posterCacheKey = posterUrl == null
        ? null
        : _imageProvider(
                posterUrl,
                posterUrl == thumbnail
                    ? MediaVariant.thumbnail
                    : MediaVariant.sample)
            .cacheKey;
    if (expired &&
        widget.active &&
        !_refreshing &&
        _status == null &&
        _attempted.add(source.variant)) {
      // Suppress the old URL during this very frame, before refresh starts.
      _refreshing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) {
          unawaited(_refresh(source.variant, null));
        } else if (mounted) {
          setState(() => _refreshing = false);
          _attempted.remove(source.variant);
        }
      });
    }
    Widget media;
    if (widget.apiType == BooruApiType.sankaku && _refreshing) {
      media = source.isVideo
          ? ViewerVideoLoading(
              posterUrl: posterUrl,
              posterCacheKey: posterCacheKey,
              apiType: widget.apiType,
              baseUrl: widget.baseUrl)
          : _imageLoading(previewUrl);
    } else if (url == null || expired) {
      media = _error(context, source.variant);
    } else if (source.isVideo) {
      media = widget.active
          ? ViewerVideoPlayer(
              key: ValueKey('$url:$_retry'),
              url: url,
              apiType: widget.apiType,
              baseUrl: widget.baseUrl,
              posterUrl: posterUrl,
              posterCacheKey: posterCacheKey,
              lifecycle: widget.videoLifecycle,
              routeCovered: widget.routeCovered,
              initialPosition: _lastVideoPosition,
              onPositionChanged: (position) {
                _lastVideoPosition = position;
                _videoPlaybackStarted = true;
              },
              settings: widget.settings,
              labels: widget.labels,
              onMediaError: () => _mediaError(source.variant, url, null))
          : const SizedBox.expand();
    } else {
      media = LayoutBuilder(builder: (context, constraints) {
        // Samples decode near the viewport. Originals retain their full detail
        // only after explicit selection. GIF uses the same animated image codec.
        final provider = _imageProvider(url, source.variant);
        final image = CachedNetworkImage(
          key: ValueKey('$url:$_retry'),
          imageUrl: url,
          httpHeaders: provider.headers,
          cacheKey: provider.cacheKey,
          memCacheWidth: viewerImageDecodeWidth(
              context, constraints.maxWidth, widget.quality),
          fit: BoxFit.contain,
          fadeInDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 120),
          fadeOutDuration: Duration.zero,
          progressIndicatorBuilder: (_, __, progress) =>
              _imageLoading(previewUrl, progress: progress.progress),
          errorWidget: (context, _, error) {
            _mediaError(source.variant, url, error);
            return _error(context, source.variant);
          },
        );
        return ref.watch(viewerImageBuilderProvider)(context, image);
      });
    }
    return GestureDetector(
      key: ValueKey('viewer-media-${widget.post.postId}'),
      behavior: HitTestBehavior.opaque,
      onTap: widget.active ? widget.onToggleOverlay : null,
      onDoubleTapDown: (details) => _tapPosition = details.localPosition,
      onDoubleTap: widget.active ? _doubleTap : null,
      child: Stack(fit: StackFit.expand, children: [
        InteractiveViewer(
          key: ValueKey('viewer-zoom-${widget.post.postId}'),
          transformationController: _transform,
          minScale: 1,
          maxScale: 5,
          panEnabled: _zoomed,
          child: SizedBox.expand(child: media),
        ),
      ]),
    );
  }
}
