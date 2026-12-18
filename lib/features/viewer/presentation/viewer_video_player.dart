import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/network/booru_media_headers.dart';
import 'package:video_player/video_player.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../models/viewer_models.dart';
import '../../../core/models/booru_api_type.dart';
import '../providers/viewer_providers.dart';

/// Mounted only for the active page. The shared lifecycle also guards against
/// overlapping decoder allocations during asynchronous native teardown.
class ViewerVideoPlayer extends StatefulWidget {
  const ViewerVideoPlayer({
    super.key,
    required this.url,
    required this.apiType,
    this.baseUrl,
    this.posterUrl,
    this.posterCacheKey,
    required this.lifecycle,
    this.routeCovered = false,
    this.overlayVisible = true,
    this.initialPosition,
    this.onPositionChanged,
    required this.settings,
    required this.labels,
    this.onMediaError,
    this.onRetry,
  });

  final String url;
  final BooruApiType apiType;
  final String? baseUrl;
  final String? posterUrl;
  final String? posterCacheKey;
  final ViewerVideoControllerLifecycle lifecycle;
  final bool routeCovered;
  final bool overlayVisible;
  final Duration? initialPosition;
  final ValueChanged<Duration>? onPositionChanged;
  final ViewerSettings settings;
  final ViewerLabels labels;
  final VoidCallback? onMediaError;
  final VoidCallback? onRetry;

  @override
  State<ViewerVideoPlayer> createState() => _ViewerVideoPlayerState();
}

class _ViewerVideoPlayerState extends State<ViewerVideoPlayer>
    with WidgetsBindingObserver {
  ViewerVideoController? _controller;
  int _generation = 0;
  bool _ready = false;
  bool _failed = false;
  bool _reportedError = false;
  bool _wasPlayingBeforeRouteCover = false;
  Duration? _scrubPosition;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void didUpdateWidget(ViewerVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.apiType != widget.apiType ||
        oldWidget.baseUrl != widget.baseUrl ||
        oldWidget.lifecycle != widget.lifecycle) {
      _release(oldWidget.lifecycle);
      unawaited(_start());
    } else if (oldWidget.routeCovered != widget.routeCovered) {
      final controller = _controller;
      if (widget.routeCovered) {
        _wasPlayingBeforeRouteCover = controller?.value.isPlaying ?? false;
        if (controller != null) unawaited(_run(controller.pause));
      } else {
        final resume = _wasPlayingBeforeRouteCover;
        _wasPlayingBeforeRouteCover = false;
        if (resume && controller != null && _appIsResumed) {
          unawaited(_run(controller.play));
        }
      }
    }
  }

  bool get _appIsResumed =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Future<void> _start() async {
    final generation = ++_generation;
    bool current() => mounted && generation == _generation;
    _ready = false;
    _failed = false;
    _reportedError = false;
    _wasPlayingBeforeRouteCover = false;
    try {
      final lifecycle = widget.lifecycle;
      final controller = await lifecycle.acquire(Uri.parse(widget.url), current,
          httpHeaders: buildMediaRequestHeaders(
              apiType: widget.apiType,
              baseUrl: widget.baseUrl,
              mediaUrl: widget.url));
      if (controller == null) return;
      if (!current()) {
        unawaited(lifecycle.release(controller));
        return;
      }
      _controller = controller;
      controller.addListener(_listen);
      await controller.initialize();
      if (!current()) return;
      final resumePos = widget.initialPosition;
      final duration = controller.value.duration;
      if (resumePos != null &&
          resumePos > Duration.zero &&
          (duration == Duration.zero || resumePos < duration)) {
        await controller.seekTo(resumePos);
        if (!current()) return;
      }
      await controller.setVolume(widget.settings.muteVideoByDefault ? 0 : 1);
      if (!current()) return;
      await controller.setLooping(true);
      if (!current()) return;
      if (widget.settings.autoplayVideo && _appIsResumed) {
        if (widget.routeCovered) {
          _wasPlayingBeforeRouteCover = true;
        } else {
          await controller.play();
          if (current() && widget.routeCovered) {
            _wasPlayingBeforeRouteCover = true;
            await controller.pause();
          }
        }
      }
      if (current()) setState(() => _ready = true);
    } catch (_) {
      if (current()) _fail();
    }
  }

  void _listen() {
    final controller = _controller;
    if (controller == null) return;
    if (controller.value.hasError) {
      _fail();
      return;
    }
    if (controller.value.isInitialized &&
        controller.value.position > Duration.zero) {
      widget.onPositionChanged?.call(controller.value.position);
    }
  }

  void _fail() {
    if (!mounted || _reportedError) return;
    _reportedError = true;
    final generation = _generation;
    // Decoder notifications can arrive during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _generation) return;
      setState(() => _failed = true);
      widget.onMediaError?.call();
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      _fail();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state != AppLifecycleState.resumed && controller != null) {
      _wasPlayingBeforeRouteCover = false;
      unawaited(_run(controller.pause));
    }
  }

  void _release(ViewerVideoControllerLifecycle lifecycle) {
    ++_generation;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_listen);
      unawaited(lifecycle.release(controller));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release(widget.lifecycle);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Stack(fit: StackFit.expand, children: [
        if (widget.posterUrl case final posterUrl?)
          Opacity(
            opacity: 0.3,
            child: _VideoPoster(
                url: posterUrl,
                cacheKey: widget.posterCacheKey,
                apiType: widget.apiType,
                baseUrl: widget.baseUrl),
          ),
        Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.labels.mediaError),
          TextButton(
              onPressed: widget.onRetry ??
                  () {
                    _release(widget.lifecycle);
                    setState(() {});
                    unawaited(_start());
                  },
              child: Text(AppLocalizations.of(context).actionRetry)),
        ])),
      ]);
    }
    final controller = _controller;
    if (!_ready || controller == null) {
      return ViewerVideoLoading(
          posterUrl: widget.posterUrl,
          posterCacheKey: widget.posterCacheKey,
          apiType: widget.apiType,
          baseUrl: widget.baseUrl);
    }
    final mediaQuery = MediaQuery.of(context);
    final padding = mediaQuery.padding;
    final isLandscape = mediaQuery.size.width > mediaQuery.size.height;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final controlsBottom = isLandscape
        ? padding.bottom + (widget.overlayVisible ? 56 : 8)
        : padding.bottom + (widget.overlayVisible ? 84 : 12);
    final iconConstraints = isLandscape
        ? const BoxConstraints.tightFor(width: 34, height: 34)
        : null;
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) => Stack(
              fit: StackFit.expand,
              children: [
                Center(
                    child: AspectRatio(
                        aspectRatio: value.aspectRatio,
                        child: controller.buildView())),
                if (value.isBuffering) const Center(child: _VideoLoadingPill()),
                AnimatedPositioned(
                  key: const Key('viewer-video-controls'),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  left: padding.left + 12,
                  right: padding.right + 12,
                  bottom: controlsBottom,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isLandscape ? 560 : double.infinity,
                      ),
                      child: Material(
                        color: colors.surfaceContainerHigh
                            .withOpacity(isLandscape ? 0.82 : 0.92),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(isLandscape ? 16 : 20),
                          side: BorderSide(
                              color: colors.outlineVariant.withOpacity(0.45)),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: 6, vertical: isLandscape ? 0 : 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              IconButton(
                                key: const Key('viewer-video-play'),
                                visualDensity: VisualDensity.compact,
                                iconSize: isLandscape ? 20 : 24,
                                padding: isLandscape ? EdgeInsets.zero : null,
                                constraints: iconConstraints,
                                tooltip: value.isPlaying
                                    ? widget.labels.pause
                                    : widget.labels.play,
                                onPressed: () => _run(value.isPlaying
                                    ? controller.pause
                                    : controller.play),
                                icon: Icon(value.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded),
                              ),
                              IconButton(
                                key: const Key('viewer-video-mute'),
                                visualDensity: VisualDensity.compact,
                                iconSize: isLandscape ? 20 : 24,
                                padding: isLandscape ? EdgeInsets.zero : null,
                                constraints: iconConstraints,
                                tooltip: value.volume == 0
                                    ? widget.labels.unmute
                                    : widget.labels.mute,
                                onPressed: () => _run(() => controller
                                    .setVolume(value.volume == 0 ? 1 : 0)),
                                icon: Icon(value.volume == 0
                                    ? Icons.volume_off_rounded
                                    : Icons.volume_up_rounded),
                              ),
                              Text(
                                _formatTime(_scrubPosition ?? value.position),
                                key: const Key('viewer-video-position'),
                                maxLines: 1,
                                softWrap: false,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                              Expanded(
                                child: SizedBox(
                                  height: isLandscape ? 32 : 40,
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: isLandscape ? 2.5 : 3,
                                      thumbShape: RoundSliderThumbShape(
                                          enabledThumbRadius:
                                              isLandscape ? 5 : 6),
                                      overlayShape: RoundSliderOverlayShape(
                                          overlayRadius: isLandscape ? 10 : 14),
                                    ),
                                    child: Semantics(
                                      label: widget.labels.seek,
                                      child: Slider(
                                        key: const Key('viewer-video-seek'),
                                        value: (_scrubPosition ?? value.position)
                                            .inMilliseconds
                                            .toDouble()
                                            .clamp(
                                                0,
                                                value.duration.inMilliseconds
                                                    .toDouble()),
                                        max: value.duration.inMilliseconds > 0
                                            ? value.duration.inMilliseconds
                                                .toDouble()
                                            : 1,
                                        onChanged:
                                            value.duration.inMilliseconds <= 0
                                                ? null
                                                : (position) => setState(() {
                                                      _scrubPosition = Duration(
                                                          milliseconds:
                                                              position.round());
                                                    }),
                                        onChangeEnd:
                                            value.duration.inMilliseconds <= 0
                                                ? null
                                                : (position) {
                                                    final target = Duration(
                                                        milliseconds:
                                                            position.round());
                                                    unawaited(_run(() async {
                                                      await controller
                                                          .seekTo(target);
                                                      if (mounted) {
                                                        setState(() =>
                                                            _scrubPosition =
                                                                null);
                                                      }
                                                    }));
                                                  },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  _formatTime(value.duration),
                                  key: const Key('viewer-video-duration'),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ));
  }

  String _formatTime(Duration duration) {
    final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    String two(int value) => value.toString().padLeft(2, '0');
    return hours > 0
        ? '$hours:${two(minutes)}:${two(seconds)}'
        : '$minutes:${two(seconds)}';
  }
}

/// Shared loading surface for decoder initialization and signed URL refresh.
class ViewerVideoLoading extends StatelessWidget {
  const ViewerVideoLoading({
    super.key,
    this.posterUrl,
    this.posterCacheKey,
    required this.apiType,
    this.baseUrl,
  });

  final String? posterUrl;
  final String? posterCacheKey;
  final BooruApiType apiType;
  final String? baseUrl;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          if (posterUrl case final url?)
            _VideoPoster(
                url: url,
                cacheKey: posterCacheKey,
                apiType: apiType,
                baseUrl: baseUrl),
          const Center(child: _VideoLoadingPill()),
        ],
      );
}

class _VideoPoster extends StatelessWidget {
  const _VideoPoster(
      {required this.url, this.cacheKey, required this.apiType, this.baseUrl});

  final String url;
  final String? cacheKey;
  final BooruApiType apiType;
  final String? baseUrl;

  @override
  Widget build(BuildContext context) => CachedNetworkImage(
        imageUrl: url,
        cacheKey: cacheKey,
        httpHeaders: buildMediaRequestHeaders(
            apiType: apiType, baseUrl: baseUrl, mediaUrl: url),
        fit: BoxFit.contain,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        errorWidget: (_, __, ___) => const SizedBox.shrink(),
      );
}

class _VideoLoadingPill extends StatelessWidget {
  const _VideoLoadingPill();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: const Key('viewer-video-loading'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh.withOpacity(0.9),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withOpacity(0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(AppLocalizations.of(context).viewerLoadingVideo,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: colors.onSurface)),
          ),
        ]),
      ),
    );
  }
}
