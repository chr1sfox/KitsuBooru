import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../models/viewer_models.dart';
import '../../../core/providers/core_providers.dart';

final viewerBookmarkProvider =
    StreamProvider.autoDispose.family<bool, (int, String)>((ref, key) {
  final dao = ref.watch(bookmarksDaoProvider);
  final query = dao.select(dao.bookmarks)
    ..where((b) => b.profileId.equals(key.$1))
    ..where((b) => b.postId.equals(key.$2));
  return query.watchSingleOrNull().map((row) => row != null).distinct();
});

final viewerSettingsProvider =
    NotifierProvider<ViewerSettingsController, ViewerSettings>(
        ViewerSettingsController.new);

class ViewerSettingsController extends Notifier<ViewerSettings> {
  @override
  ViewerSettings build() => const ViewerSettings();

  void update(ViewerSettings settings) => state = settings;
  void setQuality(ViewerQuality value) =>
      state = state.copyWith(defaultQuality: value);
  void setSwipeDirection(ViewerSwipeDirection value) =>
      state = state.copyWith(swipeDirection: value);
  void setAutoplayVideo(bool value) =>
      state = state.copyWith(autoplayVideo: value);
  void setMuteVideoByDefault(bool value) =>
      state = state.copyWith(muteVideoByDefault: value);
  void setShowOverlayInitially(bool value) =>
      state = state.copyWith(showOverlayInitially: value);
}

abstract interface class ViewerExternalActions {
  Future<void> openExternalUrl(String url);
  Future<void> sharePost({required String text, String? url});
}

class PlatformViewerExternalActions implements ViewerExternalActions {
  const PlatformViewerExternalActions();

  @override
  Future<void> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !const ['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Invalid external URL');
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('External action unavailable');
    }
  }

  @override
  Future<void> sharePost({required String text, String? url}) async {
    await SharePlus.instance.share(ShareParams(
        text: [text, if (url != null && url != text) url].join('\n')));
  }
}

final viewerExternalActionsProvider = Provider<ViewerExternalActions>(
    (ref) => const PlatformViewerExternalActions());

/// Keeps image loading replaceable in widget tests without disk cache channels.
typedef ViewerImageBuilder = Widget Function(
    BuildContext context, CachedNetworkImage image);
final viewerImageBuilderProvider =
    Provider<ViewerImageBuilder>((ref) => (context, image) => image);

/// Test seam around both the native decoder and its rendering surface.
abstract interface class ViewerVideoController
    implements ValueListenable<VideoPlayerValue> {
  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  Future<void> setVolume(double volume);
  Future<void> setLooping(bool looping);
  Future<void> seekTo(Duration position);
  Future<void> dispose();
  Widget buildView();
}

typedef ViewerVideoControllerFactory = ViewerVideoController Function(
    Uri url, Map<String, String> httpHeaders);

final viewerVideoControllerFactoryProvider =
    Provider<ViewerVideoControllerFactory>(
        (ref) => _NetworkVideoController.new);

class _NetworkVideoController implements ViewerVideoController {
  _NetworkVideoController(Uri url, Map<String, String> httpHeaders)
      : _delegate =
            VideoPlayerController.networkUrl(url, httpHeaders: httpHeaders);
  final VideoPlayerController _delegate;

  @override
  VideoPlayerValue get value => _delegate.value;
  @override
  void addListener(VoidCallback listener) => _delegate.addListener(listener);
  @override
  void removeListener(VoidCallback listener) =>
      _delegate.removeListener(listener);
  @override
  Future<void> initialize() => _delegate.initialize();
  @override
  Future<void> play() => _delegate.play();
  @override
  Future<void> pause() => _delegate.pause();
  @override
  Future<void> setVolume(double volume) => _delegate.setVolume(volume);
  @override
  Future<void> setLooping(bool looping) => _delegate.setLooping(looping);
  @override
  Future<void> seekTo(Duration position) => _delegate.seekTo(position);
  @override
  Future<void> dispose() => _delegate.dispose();
  @override
  Widget buildView() => VideoPlayer(_delegate);
}

/// One per viewer. Serializes native release BEFORE allocating the next decoder,
/// even if PageView mounts the new page before unmounting the previous page.
class ViewerVideoControllerLifecycle {
  ViewerVideoControllerLifecycle(this.factory);
  final ViewerVideoControllerFactory factory;
  Future<void> _pending = Future.value();
  ViewerVideoController? _active;
  bool _closed = false;

  Future<ViewerVideoController?> acquire(Uri url, bool Function() isCurrent,
      {Map<String, String> httpHeaders = const {}}) {
    final result = Completer<ViewerVideoController?>();
    _pending = _pending.then((_) async {
      if (_closed || !isCurrent()) {
        result.complete(null);
        return;
      }
      try {
        await _releaseActive();
        if (_closed || !isCurrent()) {
          result.complete(null);
          return;
        }
        final controller = factory(url, httpHeaders);
        _active = controller;
        result.complete(controller);
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  Future<void> _releaseActive() async {
    final previous = _active;
    _active = null;
    await previous?.dispose();
  }

  Future<void> release(ViewerVideoController controller) {
    return _pending = _pending.then((_) async {
      if (identical(_active, controller)) await _releaseActive();
    }).catchError((Object _) {
      // Teardown errors must not surface native error strings or block exit.
    });
  }

  Future<void> close() {
    _closed = true;
    return _pending =
        _pending.then((_) => _releaseActive()).catchError((Object _) {});
  }
}
