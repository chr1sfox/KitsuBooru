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
  final Map<int, Dio> _dios = {};
  final Set<String> _active = {};
  bool _disposed = false;
  bool _permissionRequested = false;
  bool _backgroundServiceActive = false;
  int _backgroundInFlight = 0;
  int _backgroundProgress = 0;
  DateTime? _backgroundUpdateTime;
  int _nextNotificationId = Random().nextInt(1 << 29);
  final Map<String, int> _notificationIds = {};
  final Map<String, DateTime> _notificationTimes = {};
  final Map<String, int> _notificationProgress = {};
  @override
  DownloadQueueState build() {
    final notificationService = ref.read(downloadNotificationServiceProvider);
    ref.onDispose(() {
      if (_backgroundServiceActive) {
        _backgroundServiceActive = false;
        unawaited(notificationService.syncBackgroundService(active: false));
      }
      _disposed = true;
      for (final token in _tokens.values) {
        token.cancel();
      }
      for (final dio in _dios.values) {
        dio.close(force: true);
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
      String? baseUrl}) {
    if (!_permissionRequested) {
      _permissionRequested = true;
      unawaited(
          ref.read(downloadNotificationServiceProvider).requestPermission());
    }
    final id =
        '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 20)}';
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
    state = state.copyWith(tasks: [...state.tasks, item]);
    _syncBackgroundService(force: true);
    unawaited(_prepare(item));
    return id;
  }

  List<String> enqueuePosts(
          {required int profileId,
          required String profileName,
          required String siteName,
          required Iterable<BooruPost> posts,
          BooruApiType? apiType,
          String? baseUrl}) =>
      posts
          .map((post) => enqueuePost(
              profileId: profileId,
              profileName: profileName,
              siteName: siteName,
              post: post,
              apiType: apiType,
              baseUrl: baseUrl))
          .toList();
  void updateSettings(DownloadSettings value) {
    state = state.copyWith(settings: value);
    _pump();
  }

  void cancelTask(String taskId) {
    final notificationId = _notificationIds[taskId];
    if (notificationId != null) {
      unawaited(
          ref.read(downloadNotificationServiceProvider).cancel(notificationId));
    }
    _manualRetryTasks.remove(taskId);
    final token = _tokens[taskId];
    if (token != null) {
      token.cancel('Cancelled by user');
    } else {
      _replace(
          taskId,
          (t) => t.copyWith(
              status: DownloadStatus.cancelled,
              errorCode: DownloadErrorCode.cancelled));
    }
    _syncBackgroundService(force: true);
  }

  void retryTask(String taskId) {
    final task = state.tasks.where((t) => t.taskId == taskId).firstOrNull;
    if (task == null ||
        (task.status != DownloadStatus.failed &&
            task.status != DownloadStatus.cancelled &&
            task.status != DownloadStatus.paused)) return;
    _manualRetryTasks.add(taskId);
    _replace(
        taskId,
        (t) => t.copyWith(
            status: DownloadStatus.queued,
            clearError: true,
            receivedBytes: 0,
            progress: 0));
    _syncBackgroundService(force: true);
    if (_taskSettings.containsKey(taskId)) {
      _pump();
    } else {
      final updated = state.tasks.where((t) => t.taskId == taskId).firstOrNull;
      if (updated != null) {
        unawaited(_prepare(updated));
      }
    }
  }

  void retryAllFailed() {
    for (final item in state.tasks.where((t) =>
        t.status == DownloadStatus.failed ||
        t.status == DownloadStatus.cancelled)) {
      retryTask(item.taskId);
    }
  }

  void clearCompleted() {
    for (final task in state.tasks.where((t) =>
        t.status == DownloadStatus.completed ||
        t.status == DownloadStatus.skippedExists)) {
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
    final inFlight = state.tasks
        .where((task) =>
            task.status == DownloadStatus.downloading ||
            task.status == DownloadStatus.queued)
        .toList();
    final service = ref.read(downloadNotificationServiceProvider);
    if (inFlight.isEmpty) {
      if (_backgroundServiceActive || force) {
        _backgroundServiceActive = false;
        unawaited(service.syncBackgroundService(active: false));
      }
      return;
    }
    final downloading = inFlight
        .where((task) => task.status == DownloadStatus.downloading)
        .toList();
    final indeterminate =
        downloading.isEmpty || downloading.any((task) => task.totalBytes <= 0);
    final percent = indeterminate
        ? 0
        : (downloading.fold<double>(
                    0,
                    (sum, task) =>
                        sum +
                        (task.receivedBytes / task.totalBytes).clamp(0, 1)) *
                100 /
                downloading.length)
            .round();
    final now = DateTime.now();
    if (_backgroundServiceActive &&
        !force &&
        _backgroundInFlight == inFlight.length &&
        _backgroundUpdateTime != null &&
        now.difference(_backgroundUpdateTime!) <
            const Duration(milliseconds: 400) &&
        (percent - _backgroundProgress).abs() < 5) return;
    final localeCode = ref.exists(kitsuSettingsControllerProvider)
        ? ref.read(kitsuSettingsControllerProvider).valueOrNull?.localeCode
        : null;
    final language =
        localeCode ?? ui.PlatformDispatcher.instance.locale.languageCode;
    final labels =
        lookupAppLocalizations(ui.Locale(language == 'ru' ? 'ru' : 'en'));
    final fileName =
        downloading.length == 1 ? downloading.single.fileName.trim() : '';
    _backgroundServiceActive = true;
    _backgroundInFlight = inFlight.length;
    _backgroundProgress = percent;
    _backgroundUpdateTime = now;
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
    _syncBackgroundService(force: status != DownloadStatus.downloading);
    final notificationId = _notificationIds[id];
    if (notificationId == null) return;
    final task = state.tasks.where((t) => t.taskId == id).firstOrNull;
    final fileName = task?.fileName.trim() ?? '';
    final service = ref.read(downloadNotificationServiceProvider);
    final localeCode = ref.exists(kitsuSettingsControllerProvider)
        ? ref.read(kitsuSettingsControllerProvider).valueOrNull?.localeCode
        : null;
    final language =
        localeCode ?? ui.PlatformDispatcher.instance.locale.languageCode;
    final labels =
        lookupAppLocalizations(ui.Locale(language == 'ru' ? 'ru' : 'en'));
    if (status == DownloadStatus.downloading) {
      final percent = total != null && total > 0
          ? ((received ?? 0) * 100 ~/ total).clamp(0, 100)
          : 0;
      final now = DateTime.now();
      final previous = _notificationTimes[id];
      if (previous != null &&
          now.difference(previous) < const Duration(milliseconds: 300) &&
          (percent - (_notificationProgress[id] ?? 0)).abs() < 5) return;
      _notificationTimes[id] = now;
      _notificationProgress[id] = percent;
      unawaited(service.showProgress(
          id: notificationId,
          title: fileName.isNotEmpty ? fileName : labels.downloadsTitle,
          body: total != null && total > 0
              ? '${labels.downloadsActive} · $percent%'
              : labels.downloadsActive,
          progress: percent,
          max: 100,
          indeterminate: total == null || total <= 0));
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
                template: _taskSettings[taskId]!.filenameTemplate,
                post: post.copyWith(originalUrl: mediaUrl),
                site: t.siteName,
                profile: t.profileName),
        receivedBytes: resetProgress ? 0 : null,
        totalBytes: resetProgress ? 0 : null,
        progress: resetProgress ? 0 : null,
      ),
    );
  }

  Future<void> _prepare(DownloadTaskItem task) async {
    try {
      var apiType = task.apiType;
      var baseUrl = task.baseUrl;
      if (apiType == null || baseUrl == null) {
        final siteInfo =
            await ref.read(downloadSiteInfoResolverProvider)(task.profileId);
        if (_disposed ||
            !state.tasks.any((t) =>
                t.taskId == task.taskId && t.status == DownloadStatus.queued)) {
          return;
        }
        apiType ??= siteInfo?.apiType;
        baseUrl ??= siteInfo?.baseUrl;
      }

      if (task.mediaUrl.trim().isEmpty && apiType != BooruApiType.sankaku) {
        _set(task.taskId, DownloadStatus.failed,
            error: DownloadErrorCode.missingUrl);
        return;
      }
      final settings =
          await ref.read(downloadSettingsResolverProvider)(task.profileId);
      if (_disposed ||
          !state.tasks.any((t) =>
              t.taskId == task.taskId && t.status == DownloadStatus.queued)) {
        return;
      }
      _taskSettings[task.taskId] = settings;
      final post = _posts[task.taskId]!;
      final folder = [
        settings.baseSubfolder,
        if (settings.separateFolderPerProfile) _safeFolder(task.profileName)
      ].where((s) => s.trim().isNotEmpty).join('/');
      final sidecar = const FilenameTemplateRenderer()
          .sidecar(format: settings.sidecarFormat, post: post);
      _replace(
        task.taskId,
        (current) => current.copyWith(
          apiType: apiType,
          baseUrl: baseUrl,
          targetSubfolder: folder,
          fileName: const FilenameTemplateRenderer().render(
              template: settings.filenameTemplate,
              post: post,
              site: current.siteName,
              profile: current.profileName),
          sidecarContent: sidecar,
          clearSidecarContent: sidecar == null,
        ),
      );
      _pump();
    } catch (_) {
      if (!_disposed &&
          state.tasks.any((t) =>
              t.taskId == task.taskId && t.status == DownloadStatus.queued)) {
        _set(task.taskId, DownloadStatus.failed,
            error: DownloadErrorCode.storageError);
      }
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
      final cap = [
        _taskSettings[next.taskId]!.maxConcurrentDownloads,
        for (final id in _active) _taskSettings[id]!.maxConcurrentDownloads,
      ].reduce(min);
      if (_active.length >= max(1, cap)) return;
      _active.add(next.taskId);
      unawaited(_run(next));
    }
  }

  Future<void> _run(DownloadTaskItem task) async {
    final bridge = ref.read(mediaStoreBridgeProvider);
    String? temp;
    final token = CancelToken();
    _tokens[task.taskId] = token;
    final isManualRetry = _manualRetryTasks.remove(task.taskId);
    final previousHttpStatus = _lastHttpStatus.remove(task.taskId);
    var activeUrl = task.mediaUrl.trim();
    try {
      final settings = _taskSettings[task.taskId]!;
      _set(task.taskId, DownloadStatus.downloading);
      if (settings.wifiOnly &&
          !await ref.read(downloadNetworkPolicyCheckerProvider).isWifi()) {
        _throwIfCancelled(token, activeUrl);
        _set(task.taskId, DownloadStatus.paused,
            error: DownloadErrorCode.wifiRequired);
        return;
      }
      var resolvedApiType = task.apiType;
      var resolvedBaseUrl = task.baseUrl;
      if (resolvedApiType == null || resolvedBaseUrl == null) {
        final siteInfo =
            await ref.read(downloadSiteInfoResolverProvider)(task.profileId);
        _throwIfCancelled(token, activeUrl);
        resolvedApiType ??= siteInfo?.apiType;
        resolvedBaseUrl ??= siteInfo?.baseUrl;
        if (resolvedApiType != task.apiType ||
            resolvedBaseUrl != task.baseUrl) {
          _replace(
            task.taskId,
            (t) => t.copyWith(
              apiType: resolvedApiType,
              baseUrl: resolvedBaseUrl,
            ),
          );
        }
      }

      final effectiveApiType = resolvedApiType ?? BooruApiType.unknown;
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

      task = state.tasks.firstWhere((t) => t.taskId == task.taskId);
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

      final dio = await _dioFor(task.profileId);
      _throwIfCancelled(token, activeUrl);
      final dir = await ref.read(downloadTempDirectoryProvider)();
      _throwIfCancelled(token, activeUrl);
      temp = p.join(dir.path,
          'kitsu_download_${task.taskId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.part');
      _set(task.taskId, DownloadStatus.downloading);

      Future<void> downloadOnce(String url) => dio.download(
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
            onReceiveProgress: (received, total) => _set(
              task.taskId,
              DownloadStatus.downloading,
              received: received,
              total: total,
            ),
          );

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

      task = state.tasks.firstWhere((t) => t.taskId == task.taskId);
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
      _throwIfCancelled(token, activeUrl);
      _set(task.taskId, DownloadStatus.completed,
          received: bytes, total: bytes, saved: uri, savedMimeType: mime);
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (!CancelToken.isCancel(e) && _isExpiryHttpStatus(statusCode)) {
        _lastHttpStatus[task.taskId] = statusCode!;
      }
      _set(
          task.taskId,
          CancelToken.isCancel(e)
              ? DownloadStatus.cancelled
              : DownloadStatus.failed,
          httpStatusCode: statusCode,
          error: CancelToken.isCancel(e)
              ? DownloadErrorCode.cancelled
              : DownloadErrorCode.networkError);
    } catch (_) {
      _set(task.taskId, DownloadStatus.failed,
          error: DownloadErrorCode.storageError);
    } finally {
      _tokens.remove(task.taskId);
      if (temp != null) {
        await _deleteFileQuietly(temp);
      }
      _active.remove(task.taskId);
      _pump();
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

  Future<Dio> _dioFor(int profileId) async {
    final existing = _dios[profileId];
    if (existing != null) return existing;
    final dio = await ref.read(downloadDioResolverProvider)(profileId);
    if (_disposed) {
      dio.close(force: true);
      throw StateError('Download queue disposed');
    }
    // Concurrent preparations may resolve the same profile at once.
    final resolved = _dios[profileId];
    if (resolved != null) {
      if (!identical(resolved, dio)) dio.close(force: true);
      return resolved;
    }
    _dios[profileId] = dio;
    return dio;
  }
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
