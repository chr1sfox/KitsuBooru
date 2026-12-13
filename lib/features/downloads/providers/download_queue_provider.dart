import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/network/network.dart';
import '../../../core/providers/core_providers.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';
import '../../booru_adapters/sankaku/sankaku.dart';
import '../models/download_models.dart';
import '../../settings/providers/settings_providers.dart';
import '../platform/media_store_bridge.dart';
import '../platform/download_notification_service.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../utils/filename_template_renderer.dart';
import '../utils/download_media.dart';

abstract interface class DownloadNetworkPolicyChecker {
  Future<bool> isWifi();
}

class ConnectivityDownloadNetworkPolicyChecker
    implements DownloadNetworkPolicyChecker {
  ConnectivityDownloadNetworkPolicyChecker([Connectivity? connectivity])
      : _connectivity = connectivity ?? Connectivity();
  final Connectivity _connectivity;
  @override
  Future<bool> isWifi() async {
    final results = await _connectivity.checkConnectivity();
    if (results.contains(ConnectivityResult.wifi)) return true;
    if (!results.contains(ConnectivityResult.vpn) ||
        defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      // VPN-only capabilities omit the underlying transport on some devices.
      return await const MethodChannel('com.kitsubooru.kitsu/media_store')
              .invokeMethod<bool>('isWifiConnection') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

final downloadNotificationServiceProvider =
    Provider<DownloadNotificationService>(
        (ref) => AndroidDownloadNotificationService());

final mediaStoreBridgeProvider =
    Provider<MediaStoreBridge>((ref) => MethodChannelMediaStoreBridge());
final downloadNetworkPolicyCheckerProvider =
    Provider<DownloadNetworkPolicyChecker>(
        (ref) => ConnectivityDownloadNetworkPolicyChecker());
final downloadTempDirectoryProvider =
    Provider<Future<Directory> Function()>((ref) => getTemporaryDirectory);

@immutable
class DownloadSiteInfo {
  const DownloadSiteInfo({
    required this.apiType,
    this.baseUrl,
  });

  final BooruApiType apiType;
  final String? baseUrl;
}

final downloadSiteInfoResolverProvider =
    Provider<Future<DownloadSiteInfo?> Function(int)>((ref) =>
        (profileId) async {
          try {
            final profile =
                await ref.read(profilesDaoProvider).getProfileById(profileId);
            if (profile == null) return null;
            final server = await ref
                .read(serversDaoProvider)
                .getServerById(profile.serverId);
            if (server == null) return null;
            return DownloadSiteInfo(
              apiType: server.apiType,
              baseUrl: server.baseUrl,
            );
          } catch (_) {
            return null;
          }
        });

final downloadDioResolverProvider =
    Provider<Future<Dio> Function(int)>((ref) => (profileId) async {
          final profiles = ref.read(profilesDaoProvider);
          final servers = ref.read(serversDaoProvider);
          final repo = ref.read(profileRepositoryProvider);
          final profile = await profiles.getProfileById(profileId);
          if (profile == null) throw StateError('Profile unavailable');
          final server = await servers.getServerById(profile.serverId);
          if (server == null) throw StateError('Server unavailable');
          final context =
              buildSiteContextFromEntities(server: server, profile: profile);
          final creds = await repo.readCredentials(profile);
          return createScopedDioForSite(
              siteContext: context,
              credentials: creds,
              httpClientAdapter: ref.read(booruHttpClientAdapterProvider));
        });
final downloadSettingsResolverProvider =
    Provider<Future<DownloadSettings> Function(int)>(
  (ref) => (profileId) async {
    final provider = effectiveDownloadSettingsProvider(profileId);
    // Queue preparation can outlive a screen; retain inherited settings until
    // both the global row and profile/server layers have resolved.
    final subscription = ref.listen(provider, (_, __) {});
    try {
      return await ref.read(provider.future);
    } finally {
      subscription.close();
    }
  },
);

final downloadRetryDelayProvider =
    Provider<Duration>((ref) => const Duration(milliseconds: 450));

bool _inFlight(DownloadTaskItem t) =>
    t.status == DownloadStatus.queued || t.status == DownloadStatus.downloading;

final downloadQueueControllerProvider =
    NotifierProvider<DownloadQueueController, DownloadQueueState>(
        DownloadQueueController.new);

class DownloadQueueState {
  const DownloadQueueState(
      {this.tasks = const [], this.settings = const DownloadSettings()});
  final List<DownloadTaskItem> tasks;
  final DownloadSettings settings;
  DownloadQueueState copyWith(
          {List<DownloadTaskItem>? tasks, DownloadSettings? settings}) =>
      DownloadQueueState(
          tasks: tasks ?? this.tasks, settings: settings ?? this.settings);
}

class DownloadEnqueueRequest {
  const DownloadEnqueueRequest(
      {required this.profileId,
      required this.profileName,
      required this.siteName,
      required this.post,
      this.apiType,
      this.baseUrl});
  final int profileId;
  final String profileName;
  final String siteName;
  final BooruPost post;
  final BooruApiType? apiType;
  final String? baseUrl;
}

class DownloadQueueController extends Notifier<DownloadQueueState> {
  final Map<String, CancelToken> _tokens = {};
  final Map<String, BooruPost> _posts = {};
  final Map<String, DownloadSettings> _taskSettings = {};
  final Map<String, int> _lastHttpStatus = {};
  final Set<String> _manualRetryTasks = {};
  final Set<String> _active = {};
  bool _disposed = false;
  bool _permissionRequested = false;
  bool _backgroundServiceActive = false;
  final _serviceClock = Stopwatch();
  Timer? _pendingSync;
  int _total = 0;
  int _completed = 0;
  int _failed = 0;
  int? _progressId;
  int _nextNotificationId = 10000 + Random().nextInt(1 << 29);
  final Map<String, int> _notificationIds = {};
  final Map<String, DateTime> _notificationTimes = {};

  @override
  DownloadQueueState build() {
    final notificationService = ref.read(downloadNotificationServiceProvider);
    ref.onDispose(() {
      _pendingSync?.cancel();
      if (_progressId case final id?) {
        unawaited(notificationService.cancel(id));
      }
      if (_backgroundServiceActive) {
        _backgroundServiceActive = false;
        unawaited(notificationService.syncBackgroundService(active: false));
      }
      _disposed = true;
      for (final token in _tokens.values) {
        token.cancel();
      }
    });
    return const DownloadQueueState();
  }

  String enqueuePost(
          {required int profileId,
          required String profileName,
          required String siteName,
          required BooruPost post,
          BooruApiType? apiType,
          String? baseUrl}) =>
      enqueuePosts(
              profileId: profileId,
              profileName: profileName,
              siteName: siteName,
              posts: [post],
              apiType: apiType,
              baseUrl: baseUrl)
          .single;

  List<String> enqueuePosts(
      {required int profileId,
      required String profileName,
      required String siteName,
      required Iterable<BooruPost> posts,
      BooruApiType? apiType,
      String? baseUrl}) {
    final existing = {
      for (final task in state.tasks)
        if (task.profileId == profileId && _inFlight(task))
          task.postId: task.taskId,
    };
    final items = <DownloadTaskItem>[];
    final ids = <String>[];
    for (final post in posts) {
      final match = existing[post.postId];
      if (match != null) {
        ids.add(match);
        continue;
      }
      final id =
          '${DateTime.now().microsecondsSinceEpoch}-$_nextNotificationId';
      _notificationIds[id] = _nextNotificationId++;
      final settings = state.settings;
      final folder = <String>[
        settings.baseSubfolder,
        if (settings.separateFolderPerProfile) _safeFolder(profileName)
      ].where((s) => s.trim().isNotEmpty).join('/');
      final name = const FilenameTemplateRenderer().render(
          template: settings.filenameTemplate,
          post: post,
          site: siteName,
          profile: profileName);
      final now = DateTime.now();
      final item = DownloadTaskItem(
          taskId: id,
          profileId: profileId,
          profileName: profileName,
          siteName: siteName,
          apiType: apiType,
          baseUrl: baseUrl,
          postId: post.postId,
          mediaUrl: resolveDownloadUrl(post),
          thumbnailUrl: post.bestPreviewUrl,
          targetSubfolder: folder,
          fileName: name,
          sidecarContent: const FilenameTemplateRenderer()
              .sidecar(format: settings.sidecarFormat, post: post),
          status: DownloadStatus.queued,
          createdAt: now,
          updatedAt: now);
      _posts[id] = post;
      existing[post.postId] = id;
      items.add(item);
      ids.add(id);
    }
    if (items.isNotEmpty) {
      _total += items.length;
      state = state.copyWith(tasks: [...state.tasks, ...items]);
      _syncBackgroundService(force: true);
      if (!_permissionRequested) {
        _permissionRequested = true;
        unawaited(_requestPermission());
      }
      unawaited(_prepare(items));
    }
    return ids;
  }

  Future<void> _requestPermission() async {
    try {
      await ref.read(downloadNotificationServiceProvider).requestPermission();
      if (!_disposed && _backgroundServiceActive) _syncBackgroundService();
    } catch (_) {
      // Permission is optional.
    }
  }

  void updateSettings(DownloadSettings value) {
    state = state.copyWith(settings: value);
    _pump();
  }

  DownloadTaskItem? _task(String id) =>
      _disposed ? null : state.tasks.where((t) => t.taskId == id).firstOrNull;

  void cancelTask(String taskId) {
    final task = _task(taskId);
    if (task == null ||
        task.status == DownloadStatus.completed ||
        task.status == DownloadStatus.skippedExists ||
        task.status == DownloadStatus.cancelled) return;
    _manualRetryTasks.remove(taskId);
    if (task.status == DownloadStatus.downloading) {
      _tokens[taskId]?.cancel('Cancelled by user');
      return;
    }
    _taskSettings.remove(taskId);
    _set(taskId, DownloadStatus.cancelled, error: DownloadErrorCode.cancelled);
    _pump();
  }

  void retryTask(String taskId) => _retry(taskId);
  void retryAllFailed() => _retry(null);

  void _retry(String? id) {
    final busy = {
      for (final t in state.tasks.where(_inFlight)) (t.profileId, t.postId)
    };
    final batches = <int, List<DownloadTaskItem>>{};
    final tasks = state.tasks.map((t) {
      if ((id != null && id != t.taskId) ||
          !(t.status == DownloadStatus.failed ||
              t.status == DownloadStatus.cancelled ||
              (id != null && t.status == DownloadStatus.paused)) ||
          !busy.add((t.profileId, t.postId))) return t;
      _taskSettings.remove(t.taskId);
      _manualRetryTasks.add(t.taskId);
      final queued = t.copyWith(
          status: DownloadStatus.queued,
          clearError: true,
          receivedBytes: 0,
          totalBytes: 0,
          progress: 0);
      (batches[t.profileId] ??= []).add(queued);
      _total++;
      return queued;
    }).toList();
    if (batches.isEmpty) return;
    state = state.copyWith(tasks: tasks);
    _syncBackgroundService(force: true);
    for (final batch in batches.values) {
      unawaited(_prepare(batch));
    }
  }

  void clearCompleted() {
    for (final task in state.tasks.where((t) =>
        t.status == DownloadStatus.completed ||
        t.status == DownloadStatus.skippedExists)) {
      _notificationIds.remove(task.taskId);
      _posts.remove(task.taskId);
      _taskSettings.remove(task.taskId);
      _lastHttpStatus.remove(task.taskId);
      _manualRetryTasks.remove(task.taskId);
    }
    state = state.copyWith(
        tasks: state.tasks
            .where((t) =>
                t.status != DownloadStatus.completed &&
                t.status != DownloadStatus.skippedExists)
            .toList());
  }

  void _replace(String id, DownloadTaskItem Function(DownloadTaskItem) fn) {
    if (_disposed) return;
    state = state.copyWith(
        tasks: state.tasks.map((t) => t.taskId == id ? fn(t) : t).toList());
  }

  void _syncBackgroundService({bool force = false}) {
    if (_disposed) return;
    final service = ref.read(downloadNotificationServiceProvider);
    if (!state.tasks.any(_inFlight)) {
      _pendingSync?.cancel();
      _pendingSync = null;
      if (_backgroundServiceActive) {
        _backgroundServiceActive = false;
        unawaited(service.syncBackgroundService(active: false));
      }
      return;
    }
    if (force && _total > 1 && _progressId != null) {
      unawaited(service.cancel(_progressId!));
      _progressId = null;
    }
    // Only a new foreground session bypasses the interval. Always deliver the
    // latest snapshot, including a permission result with no further bytes.
    const interval = Duration(milliseconds: 550);
    final remaining = interval - _serviceClock.elapsed;
    if (_backgroundServiceActive && remaining > Duration.zero) {
      _pendingSync ??= Timer(remaining, () {
        _pendingSync = null;
        _syncBackgroundService();
      });
      return;
    }
    _pendingSync?.cancel();
    _pendingSync = null;
    _serviceClock
      ..reset()
      ..start();
    final inFlight = state.tasks.where(_inFlight).toList();
    final finished = _total - inFlight.length;
    final fraction = inFlight.fold<double>(
        0, (sum, t) => sum + (t.totalBytes > 0 ? t.progress.clamp(0, 1) : 0));
    final percent = ((finished + fraction) * 100 / _total).floor().clamp(0, 99);
    final indeterminate =
        finished == 0 && !inFlight.any((t) => t.totalBytes > 0);
    final localeCode = ref.exists(kitsuSettingsControllerProvider)
        ? ref.read(kitsuSettingsControllerProvider).valueOrNull?.localeCode
        : null;
    final language =
        localeCode ?? ui.PlatformDispatcher.instance.locale.languageCode;
    final labels =
        lookupAppLocalizations(ui.Locale(language == 'ru' ? 'ru' : 'en'));
    final fileName =
        _total == 1 && inFlight.single.status == DownloadStatus.downloading
            ? inFlight.single.fileName.trim()
            : '';
    _backgroundServiceActive = true;
    unawaited(service.syncBackgroundService(
      active: true,
      title: fileName.isNotEmpty ? fileName : labels.downloadsBackgroundTitle,
      body: labels.downloadsBackgroundBody(inFlight.length),
      progress: percent,
      indeterminate: indeterminate,
    ));
  }

  void _set(String id, DownloadStatus status,
      {int? received,
      int? total,
      DownloadErrorCode? error,
      String? saved,
      String? savedMimeType,
      int? httpStatusCode}) {
    if (_disposed) return;
    final notificationId = _notificationIds[id];
    if (notificationId == null) return;
    final task = _task(id);
    if (task == null) return;
    _replace(
        id,
        (t) => t.copyWith(
            status: status,
            receivedBytes: received,
            totalBytes: total,
            progress: total != null && total > 0
                ? (received ?? 0) / total
                : t.progress,
            errorCode: error,
            httpStatusCode: httpStatusCode,
            savedUriOrPath: saved,
            savedMimeType: savedMimeType));

    final service = ref.read(downloadNotificationServiceProvider);
    final bulk = _total > 2;
    final multiple = _total > 1;
    if (status == DownloadStatus.completed) _completed++;
    if (status == DownloadStatus.failed) _failed++;
    _syncBackgroundService();
    final finished = !_backgroundServiceActive;
    final completed = _completed;
    final failed = _failed;
    if (finished) {
      _total = _completed = _failed = 0;
      _progressId = null;
    }
    if (status != DownloadStatus.downloading) {
      _notificationTimes.remove(id);
      if (_progressId == notificationId) _progressId = null;
    } else if (multiple || total == null || total <= 0) {
      return;
    }
    if (bulk && (!finished || completed + failed == 0)) return;
    final fileName = task.fileName.trim();
    final localeCode = ref.exists(kitsuSettingsControllerProvider)
        ? ref.read(kitsuSettingsControllerProvider).valueOrNull?.localeCode
        : null;
    final language =
        localeCode ?? ui.PlatformDispatcher.instance.locale.languageCode;
    final labels =
        lookupAppLocalizations(ui.Locale(language == 'ru' ? 'ru' : 'en'));
    if (bulk) {
      final body = [
        if (completed > 0) '${labels.downloadsCompleted} $completed',
        if (failed > 0) '${labels.downloadsFailed} $failed',
      ].join(' \u00b7 ');
      final summaryId = _nextNotificationId++;
      unawaited(failed > 0
          ? service.showFailed(
              id: summaryId, title: labels.downloadsTitle, body: body)
          : service.showCompleted(
              id: summaryId, title: labels.downloadsTitle, body: body));
      return;
    }
    if (status == DownloadStatus.downloading) {
      final percent = ((received ?? 0) * 100 ~/ total!).clamp(0, 100);
      final now = DateTime.now();
      final previous = _notificationTimes[id];
      if (previous != null &&
          now.difference(previous) < const Duration(milliseconds: 650)) return;
      _notificationTimes[id] = now;
      _progressId = notificationId;
      unawaited(service.showProgress(
          id: notificationId,
          title: fileName.isNotEmpty ? fileName : labels.downloadsTitle,
          body: '${labels.downloadsActive} \u00b7 $percent%',
          progress: percent,
          max: 100,
          indeterminate: false));
    } else if (status == DownloadStatus.completed) {
      unawaited(service.showCompleted(
          id: notificationId,
          title: fileName.isNotEmpty ? fileName : labels.downloadsTitle,
          body: labels.downloadsCompleted,
          contentUri: saved != null && Uri.tryParse(saved)?.scheme == 'content'
              ? saved
              : null));
    } else if (status == DownloadStatus.failed) {
      final detail = switch (error) {
        DownloadErrorCode.insufficientSpace =>
          labels.downloadsInsufficientSpace,
        DownloadErrorCode.missingUrl => labels.downloadsMissingUrl,
        DownloadErrorCode.networkError => labels.downloadsNetworkError,
        _ => labels.downloadsStorageError,
      };
      final code = httpStatusCode != null &&
              httpStatusCode >= 100 &&
              httpStatusCode <= 599
          ? ' (HTTP $httpStatusCode)'
          : '';
      unawaited(service.showFailed(
          id: notificationId,
          title: fileName.isNotEmpty ? fileName : labels.downloadsFailed,
          body: fileName.isNotEmpty
              ? '${labels.downloadsFailed}: $detail$code'
              : '$detail$code'));
    } else if (status == DownloadStatus.cancelled ||
        status == DownloadStatus.paused ||
        status == DownloadStatus.skippedExists) {
      unawaited(service.cancel(notificationId));
    }
  }

  void _updateTaskMediaUrl(
    String taskId,
    String mediaUrl, {
    bool resetProgress = false,
  }) {
    final settings = _taskSettings[taskId];
    if (settings == null) return;
    final post = _posts[taskId];
    if (post != null) {
      _posts[taskId] = post.copyWith(originalUrl: mediaUrl);
    }
    _replace(
      taskId,
      (t) => t.copyWith(
        mediaUrl: mediaUrl,
        fileName: post == null
            ? null
            : const FilenameTemplateRenderer().render(
                template: settings.filenameTemplate,
                post: post.copyWith(originalUrl: mediaUrl),
                site: t.siteName,
                profile: t.profileName),
        receivedBytes: resetProgress ? 0 : null,
        totalBytes: resetProgress ? 0 : null,
        progress: resetProgress ? 0 : null,
      ),
    );
  }

  // A queued snapshot belongs to exactly one attempt. Cancelling and retrying
  // replaces it, so late profile lookups cannot overwrite the new policy.
  Future<void> _prepare(List<DownloadTaskItem> batch) async {
    final profileId = batch.first.profileId;
    try {
      final site = batch.any((t) => t.apiType == null || t.baseUrl == null)
          ? await ref.read(downloadSiteInfoResolverProvider)(profileId)
          : null;
      if (_disposed) return;
      final pending = batch.toSet()..retainAll(state.tasks);
      pending.removeWhere((task) {
        if (task.mediaUrl.isNotEmpty ||
            (task.apiType ?? site?.apiType) == BooruApiType.sankaku) {
          return false;
        }
        _set(task.taskId, DownloadStatus.failed,
            error: DownloadErrorCode.missingUrl);
        return true;
      });
      if (pending.isEmpty) return;
      final settings =
          await ref.read(downloadSettingsResolverProvider)(profileId);
      if (_disposed) return;

      final errors = <String, DownloadErrorCode>{};
      final tasks = state.tasks.map((task) {
        if (!pending.contains(task)) return task;
        final id = task.taskId;
        final post = _posts[id];
        final apiType = task.apiType ?? site?.apiType;
        if (post == null) {
          errors[id] = DownloadErrorCode.missingUrl;
          return task;
        }
        try {
          final folder = [
            settings.baseSubfolder,
            if (settings.separateFolderPerProfile) _safeFolder(task.profileName)
          ].where((s) => s.trim().isNotEmpty).join('/');
          const renderer = FilenameTemplateRenderer();
          final sidecar =
              renderer.sidecar(format: settings.sidecarFormat, post: post);
          final prepared = task.copyWith(
              apiType: apiType,
              baseUrl: task.baseUrl ?? site?.baseUrl,
              targetSubfolder: folder,
              fileName: renderer.render(
                  template: settings.filenameTemplate,
                  post: post,
                  site: task.siteName,
                  profile: task.profileName),
              sidecarContent: sidecar,
              clearSidecarContent: sidecar == null);
          _taskSettings[id] = settings;
          return prepared;
        } catch (_) {
          errors[id] = DownloadErrorCode.storageError;
          return task;
        }
      }).toList();
      state = state.copyWith(tasks: tasks);
      for (final task in batch) {
        final error = errors[task.taskId];
        if (error != null && identical(_task(task.taskId), task)) {
          _set(task.taskId, DownloadStatus.failed, error: error);
        }
      }
    } catch (_) {
      for (final task in batch) {
        if (identical(_task(task.taskId), task)) {
          _set(task.taskId, DownloadStatus.failed,
              error: DownloadErrorCode.storageError);
        }
      }
    } finally {
      _pump();
    }
  }

  void _pump() {
    if (_disposed) return;
    while (true) {
      final next = state.tasks
          .where((t) =>
              t.status == DownloadStatus.queued &&
              !_active.contains(t.taskId) &&
              _taskSettings.containsKey(t.taskId))
          .firstOrNull;
      if (next == null) return;
      final settings = _taskSettings[next.taskId];
      if (settings == null) return;
      final cap = [
        settings.maxConcurrentDownloads,
        for (final id in _active)
          if (_taskSettings[id] case final active?)
            active.maxConcurrentDownloads,
      ].reduce(min);
      if (_active.length >= max(1, cap)) return;
      _active.add(next.taskId);
      unawaited(_run(next, settings));
    }
  }

  Future<void> _run(DownloadTaskItem task, DownloadSettings settings) async {
    String? temp;
    Dio? attemptClient;
    final token = CancelToken();
    _tokens[task.taskId] = token;
    final isManualRetry = _manualRetryTasks.remove(task.taskId);
    final previousHttpStatus = _lastHttpStatus.remove(task.taskId);
    var activeUrl = task.mediaUrl.trim();
    try {
      _set(task.taskId, DownloadStatus.downloading);
      final bridge = ref.read(mediaStoreBridgeProvider);
      if (settings.wifiOnly &&
          !await ref.read(downloadNetworkPolicyCheckerProvider).isWifi()) {
        _throwIfCancelled(token, activeUrl);
        _set(task.taskId, DownloadStatus.paused,
            error: DownloadErrorCode.wifiRequired);
        return;
      }
      _throwIfCancelled(token, activeUrl);
      final resolvedBaseUrl = task.baseUrl;
      final effectiveApiType = task.apiType ?? BooruApiType.unknown;
      final isSankaku = effectiveApiType == BooruApiType.sankaku;
      var attemptedLiveSankakuRefresh = false;

      if (isSankaku) {
        final refreshService = ref.read(sankakuMediaRefreshServiceProvider);
        if (isManualRetry) {
          refreshService.resetErrorRetryWindow(
            profileId: task.profileId,
            postId: task.postId,
          );
        }
        final forceAfterHttpError =
            isManualRetry && _isExpiryHttpStatus(previousHttpStatus);
        final needsProactiveRefresh = forceAfterHttpError ||
            SankakuMediaRefreshService.isUrlExpiredOrExpiring(activeUrl);
        if (needsProactiveRefresh) {
          final resolution = await _refreshSankakuOriginalUrl(
            refreshService: refreshService,
            profileId: task.profileId,
            postId: task.postId,
            afterHttpStatus: forceAfterHttpError ? previousHttpStatus : null,
            cancelToken: token,
          );
          _throwIfCancelled(token, activeUrl);
          if (resolution != null) {
            attemptedLiveSankakuRefresh = !resolution.fromCache;
            final refreshedUrl = normalizeDownloadUrl(
                resolution.urlFor(MediaVariant.original) ?? '');
            if (resolution.isSuccess && refreshedUrl.isNotEmpty) {
              activeUrl = normalizeDownloadUrl(refreshedUrl);
              _updateTaskMediaUrl(task.taskId, activeUrl);
            } else {
              if (previousHttpStatus != null) {
                _lastHttpStatus[task.taskId] = previousHttpStatus;
              }
              _set(
                task.taskId,
                DownloadStatus.failed,
                error: activeUrl.isEmpty
                    ? DownloadErrorCode.missingUrl
                    : DownloadErrorCode.networkError,
              );
              return;
            }
          } else {
            if (previousHttpStatus != null) {
              _lastHttpStatus[task.taskId] = previousHttpStatus;
            }
            _set(
              task.taskId,
              DownloadStatus.failed,
              error: activeUrl.isEmpty
                  ? DownloadErrorCode.missingUrl
                  : DownloadErrorCode.networkError,
            );
            return;
          }
        }
      }

      if (activeUrl.isEmpty) {
        _set(task.taskId, DownloadStatus.failed,
            error: DownloadErrorCode.missingUrl);
        return;
      }

      final prepared = _task(task.taskId);
      if (prepared == null) return;
      task = prepared;
      var mime =
          downloadMimeType(p.extension(task.fileName).replaceFirst('.', ''));
      var isVideo = mime.startsWith('video/');
      final treeUri = settings.customDownloadTreeUri?.trim();
      final useSaf = treeUri != null && treeUri.isNotEmpty;
      if (settings.skipExisting &&
          (useSaf
              ? await bridge.existsInSafTree(
                  treeUri: treeUri, fileName: task.fileName)
              : await bridge.fileExists(
                  relativeFolder:
                      downloadMediaFolder(task.targetSubfolder, mime),
                  fileName: task.fileName,
                  isVideo: isVideo))) {
        _throwIfCancelled(token, activeUrl);
        _set(task.taskId, DownloadStatus.skippedExists);
        return;
      }
      _throwIfCancelled(token, activeUrl);

      // Resolve current credentials per transfer, including manual retries.
      final dio = await ref.read(downloadDioResolverProvider)(task.profileId);
      attemptClient = dio;
      // The queue owns the retry budget, including failures mid-stream.
      dio.interceptors.removeWhere((i) => i is RetryInterceptor);
      _throwIfCancelled(token, activeUrl);
      final dir = await ref.read(downloadTempDirectoryProvider)();
      _throwIfCancelled(token, activeUrl);
      temp = p.join(dir.path,
          'kitsu_download_${task.taskId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.part');
      final progressClock = Stopwatch();
      var retried = false;
      Future<void> downloadOnce(String url) async {
        while (true) {
          _throwIfCancelled(token, url);
          try {
            await dio.download(
              url,
              temp!,
              cancelToken: token,
              options: Options(
                receiveDataWhenStatusError: false,
                validateStatus: (status) =>
                    status != null && status >= 200 && status < 300,
                headers: {
                  'Accept': '*/*',
                  ...buildMediaRequestHeaders(
                    apiType: effectiveApiType,
                    baseUrl: resolvedBaseUrl,
                    mediaUrl: url,
                  ),
                },
              ),
              onReceiveProgress: (received, total) {
                if (token.isCancelled ||
                    _disposed ||
                    (received != total &&
                        progressClock.isRunning &&
                        progressClock.elapsedMilliseconds < 80)) return;
                progressClock
                  ..reset()
                  ..start();
                _set(task.taskId, DownloadStatus.downloading,
                    received: received, total: total);
              },
            );
            return;
          } on DioException catch (e) {
            if (retried || token.isCancelled || !_transient(e)) rethrow;
            retried = true;
            final delay = ref.read(downloadRetryDelayProvider);
            await _deleteFileQuietly(temp!);
            _throwIfCancelled(token, url);
            _replace(
                task.taskId,
                (t) =>
                    t.copyWith(receivedBytes: 0, totalBytes: 0, progress: 0));
            progressClock.stop();
            await Future.any([Future<void>.delayed(delay), token.whenCancel]);
            _throwIfCancelled(token, url);
            if (settings.wifiOnly &&
                !await ref
                    .read(downloadNetworkPolicyCheckerProvider)
                    .isWifi()) {
              _throwIfCancelled(token, url);
              throw const _WifiRequired();
            }
          }
        }
      }

      try {
        await downloadOnce(activeUrl);
      } on DioException catch (e) {
        final statusCode = e.response?.statusCode;
        if (!CancelToken.isCancel(e) &&
            isSankaku &&
            !attemptedLiveSankakuRefresh &&
            _isExpiryHttpStatus(statusCode)) {
          attemptedLiveSankakuRefresh = true;
          await _deleteFileQuietly(temp);
          final resolution = await _refreshSankakuOriginalUrl(
            refreshService: ref.read(sankakuMediaRefreshServiceProvider),
            profileId: task.profileId,
            postId: task.postId,
            afterHttpStatus: statusCode,
            cancelToken: token,
          );
          _throwIfCancelled(token, activeUrl);
          final refreshedUrl = normalizeDownloadUrl(
              resolution?.urlFor(MediaVariant.original) ?? '');
          if (resolution != null &&
              resolution.isSuccess &&
              refreshedUrl.isNotEmpty) {
            activeUrl = normalizeDownloadUrl(refreshedUrl);
            _updateTaskMediaUrl(
              task.taskId,
              activeUrl,
              resetProgress: true,
            );
            await downloadOnce(activeUrl);
          } else {
            if (statusCode != null) {
              _lastHttpStatus[task.taskId] = statusCode;
            }
            rethrow;
          }
        } else {
          if (!CancelToken.isCancel(e) && _isExpiryHttpStatus(statusCode)) {
            _lastHttpStatus[task.taskId] = statusCode!;
          }
          rethrow;
        }
      }

      final downloaded = _task(task.taskId);
      if (downloaded == null) return;
      task = downloaded;
      mime = downloadMimeType(p.extension(task.fileName).replaceFirst('.', ''));
      isVideo = mime.startsWith('video/');
      final bytes = await File(temp).length();
      // SAF providers may target removable or remote storage; local free space
      // cannot describe their capacity. The provider reports write failures.
      final space = useSaf ? null : await bridge.getAvailableSpaceBytes();
      _throwIfCancelled(token, activeUrl);
      if (space != null && space < bytes) {
        _set(task.taskId, DownloadStatus.failed,
            error: DownloadErrorCode.insufficientSpace);
        return;
      }
      final sidecarName = task.sidecarContent == null
          ? null
          : '${p.basenameWithoutExtension(task.fileName)}.${settings.sidecarFormat == SidecarMetadataFormat.json ? 'json' : 'txt'}';
      final uri = useSaf
          ? await bridge.saveFileToSafTree(
              treeUri: treeUri,
              tempFilePath: temp,
              fileName: task.fileName,
              mimeType: mime,
              sidecarFileName: sidecarName,
              sidecarContent: task.sidecarContent)
          : await bridge.saveFileToMediaStore(
              tempFilePath: temp,
              relativeFolder: downloadMediaFolder(task.targetSubfolder, mime),
              fileName: task.fileName,
              mimeType: mime,
              isVideo: isVideo,
              sidecarFileName: sidecarName,
              sidecarContent: task.sidecarContent);
      // A completed native save cannot be rolled back by a late cancel.
      _set(task.taskId, DownloadStatus.completed,
          received: bytes, total: bytes, saved: uri, savedMimeType: mime);
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final cancelled = token.isCancelled || CancelToken.isCancel(e);
      if (!cancelled && _isExpiryHttpStatus(statusCode)) {
        _lastHttpStatus[task.taskId] = statusCode!;
      }
      _set(task.taskId,
          cancelled ? DownloadStatus.cancelled : DownloadStatus.failed,
          httpStatusCode: statusCode,
          error: cancelled
              ? DownloadErrorCode.cancelled
              : DownloadErrorCode.networkError);
    } on _WifiRequired {
      _set(task.taskId, DownloadStatus.paused,
          error: DownloadErrorCode.wifiRequired);
    } catch (_) {
      _set(task.taskId,
          token.isCancelled ? DownloadStatus.cancelled : DownloadStatus.failed,
          error: token.isCancelled
              ? DownloadErrorCode.cancelled
              : DownloadErrorCode.storageError);
    } finally {
      try {
        attemptClient?.close();
      } catch (_) {
        // A transport teardown failure must not retain the slot or temp file.
      }
      _tokens.remove(task.taskId);
      if (temp != null) {
        await _deleteFileQuietly(temp);
      }
      _active.remove(task.taskId);
      scheduleMicrotask(_pump);
    }
  }

  Future<SankakuMediaResolution?> _refreshSankakuOriginalUrl({
    required SankakuMediaRefreshService refreshService,
    required int profileId,
    required String postId,
    required int? afterHttpStatus,
    required CancelToken cancelToken,
  }) async {
    try {
      if (afterHttpStatus != null) {
        return await refreshService.resolveAfterMediaLoadError(
          profileId: profileId,
          postId: postId,
          httpStatusCode: afterHttpStatus,
          preferredVariant: MediaVariant.original,
          cancelToken: cancelToken,
        );
      }
      return await refreshService.resolveBookmarkMedia(
        profileId: profileId,
        postId: postId,
        preferredVariant: MediaVariant.original,
        cancelToken: cancelToken,
      );
    } catch (_) {
      return null;
    }
  }
}

class _WifiRequired implements Exception {
  const _WifiRequired();
}

bool _transient(DioException e) {
  if (CancelToken.isCancel(e)) return false;
  final status = e.response?.statusCode;
  if (status != null && status >= 400) {
    return const {502, 503, 504}.contains(status);
  }
  return const {
    DioExceptionType.connectionTimeout,
    DioExceptionType.receiveTimeout,
    DioExceptionType.connectionError,
    DioExceptionType.sendTimeout,
  }.contains(e.type);
}

bool _isExpiryHttpStatus(int? statusCode) =>
    statusCode == 403 || statusCode == 404 || statusCode == 410;

void _throwIfCancelled(CancelToken token, String path) {
  if (!token.isCancelled) return;
  throw token.cancelError ??
      DioException.requestCancelled(
        requestOptions: RequestOptions(path: path),
        reason: 'Cancelled by user',
      );
}

Future<void> _deleteFileQuietly(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {}
}

String _safeFolder(String value) =>
    value.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').replaceAll('..', '').trim();

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final it = iterator;
    return it.moveNext() ? it.current : null;
  }
}
