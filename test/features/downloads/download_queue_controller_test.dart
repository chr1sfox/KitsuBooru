import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/auth_type.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/models/profile_credentials.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku.dart';
import 'package:kitsu/features/downloads/downloads.dart';
import 'package:kitsu/features/settings/settings.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.bytes, {this.delay});
  final List<int> bytes;
  final Duration? delay;
  int active = 0;
  int maxActive = 0;
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    active++;
    if (active > maxActive) maxActive = active;
    if (delay != null) await Future<void>.delayed(delay!);
    active--;
    return ResponseBody.fromBytes(bytes, 200);
  }

  @override
  void close({bool force = false}) {}
}

class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter(this._responder);

  final Future<ResponseBody> Function(RequestOptions options) _responder;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _responder(options);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeSankakuAdapter implements BooruAdapter {
  _FakeSankakuAdapter(this._onRefresh);

  final Future<RefreshedPostMedia> Function(
    String postId,
    CancelToken? cancelToken,
  ) _onRefresh;
  int refreshCalls = 0;

  @override
  BooruApiType get apiType => BooruApiType.sankaku;

  @override
  BooruCapabilities get capabilities => const BooruCapabilities(
        supportedAuthTypes: <AuthType>{AuthType.anonymous, AuthType.oauth},
        paginationMode: BooruPaginationMode.tokenCursor,
        supportsIdCursorPagination: false,
        supportedSorts: <PostSortOrder>{PostSortOrder.newest},
        supportsTagAutocomplete: true,
        supportsTagCategories: true,
        supportsTagAliases: false,
        supportsMetatags: true,
        supportsServerFavorites: true,
        supportsBatchPostLookup: false,
        hasExpiringMediaUrls: true,
        maxPostsPerPage: 100,
        supportsAnonymousBrowsing: true,
      );

  @override
  Future<RefreshedPostMedia> refreshPostMedia(
    String postId, {
    CancelToken? cancelToken,
  }) async {
    refreshCalls++;
    return _onRefresh(postId, cancelToken);
  }

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) =>
      throw UnimplementedError();

  @override
  Future<BooruPost?> fetchPostById(String postId, {CancelToken? cancelToken}) =>
      throw UnimplementedError();

  @override
  Future<List<BooruPost>> fetchPostsByIds(List<String> postIds,
          {CancelToken? cancelToken}) =>
      throw UnimplementedError();

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(String prefix,
          {int limit = 20, CancelToken? cancelToken}) =>
      throw UnimplementedError();

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) =>
      throw UnimplementedError();

  @override
  String buildPostPageUrl(String postId) =>
      'https://chan.sankakucomplex.com/posts/$postId';
}

String _signedSankakuUrl(String file, DateTime expiresAtUtc, String sig) {
  final epoch = expiresAtUtc.toUtc().millisecondsSinceEpoch ~/ 1000;
  return 'https://s.sankakucomplex.com/data/$file?e=$epoch&m=$sig';
}

class _Wifi implements DownloadNetworkPolicyChecker {
  _Wifi(this.connected);
  final bool connected;
  @override
  Future<bool> isWifi() async => connected;
}

const _post = BooruPost(
    postId: '77',
    md5: 'md5',
    originalUrl: 'https://cdn.invalid/file.jpg',
    mediaFormat: 'jpg',
    tags: ['tag']);

Future<void> _until(
    ProviderContainer container, bool Function(DownloadQueueState) test) async {
  for (var i = 0; i < 1000; i++) {
    if (test(container.read(downloadQueueControllerProvider))) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('Download queue did not reach expected state.');
}

void main() {
  late Directory tempDir;
  late InMemoryMediaStoreBridge bridge;
  late _Adapter adapter;
  late ProviderContainer container;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('kitsu_download_test_');
    bridge = InMemoryMediaStoreBridge();
    adapter = _Adapter([1, 2, 3, 4], delay: const Duration(milliseconds: 5));
    container = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(true)),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = adapter),
    ]);
  });
  tearDown(() async {
    container.dispose();
    await tempDir.delete(recursive: true);
  });

  test(
      'Sankaku refresh supplies a missing original and correct video extension',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final freshUrl = _signedSankakuUrl('original.mp4',
        DateTime.now().toUtc().add(const Duration(hours: 2)), 'synthetic');
    final fake = _FakeSankakuAdapter((postId, _) async =>
        RefreshedPostMedia(postId: postId, originalUrl: freshUrl));
    final refresh = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao, adapterResolver: (_) async => fake);
    container.dispose();
    container = ProviderContainer(overrides: [
      downloadSettingsResolverProvider
          .overrideWithValue((_) async => const DownloadSettings()),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = adapter),
      sankakuMediaRefreshServiceProvider.overrideWithValue(refresh),
    ]);
    container.read(downloadQueueControllerProvider.notifier).enqueuePost(
        profileId: 1,
        profileName: 'Main',
        siteName: 'Example',
        apiType: BooruApiType.sankaku,
        baseUrl: 'https://site.example.test',
        post: const BooruPost(postId: '1'));
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.completed);
    expect(bridge.files.keys.single, 'Movies/Kitsu/Main/Example_1_.mp4');
    expect(fake.refreshCalls, 1);
  });

  test(
      'site lookup failures become visible failed tasks instead of uncaught futures',
      () async {
    container.dispose();
    container = ProviderContainer(overrides: [
      downloadSiteInfoResolverProvider.overrideWithValue(
          (_) async => throw StateError('synthetic lookup failure')),
    ]);
    container.read(downloadQueueControllerProvider.notifier).enqueuePost(
        profileId: 1, profileName: 'Main', siteName: 'Example', post: _post);
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.failed);
    expect(
        container.read(downloadQueueControllerProvider).tasks.single.errorCode,
        DownloadErrorCode.storageError);
  });

  test('upgrades HTTP fallback URLs and preserves signed CDN queries',
      () async {
    final capture =
        _CapturingAdapter((_) async => ResponseBody.fromBytes([1, 2], 200));
    final dio =
        KitsuHttpClient.createDio(httpClientAdapter: capture, maxRetries: 0);
    container.dispose();
    container = ProviderContainer(overrides: [
      downloadSettingsResolverProvider
          .overrideWithValue((_) async => const DownloadSettings()),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue((_) async => dio),
    ]);
    container.read(downloadQueueControllerProvider.notifier).enqueuePost(
        profileId: 1,
        profileName: 'Main',
        siteName: 'Example',
        post: const BooruPost(
            postId: '1',
            originalUrl: '',
            sampleUrl: 'http://cdn.example.test/art.webm?sig=synthetic%2Bvalue',
            mediaFormat: ''));
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.completed);
    expect(capture.requests.single.uri.toString(),
        'https://cdn.example.test/art.webm?sig=synthetic%2Bvalue');
    expect(capture.requests.single.headers['Accept'], '*/*');
    expect(bridge.files.keys.single, 'Movies/Kitsu/Main/Example_1_.webm');
  });

  test('HTTP failures retain only a numeric status and retry clears it',
      () async {
    var status = 403;
    final capture = _CapturingAdapter(
        (_) async => ResponseBody.fromString('synthetic private body', status));
    container.dispose();
    container = ProviderContainer(overrides: [
      downloadSettingsResolverProvider
          .overrideWithValue((_) async => const DownloadSettings()),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = capture),
    ]);
    final queue = container.read(downloadQueueControllerProvider.notifier);
    final id = queue.enqueuePost(
        profileId: 1, profileName: 'Main', siteName: 'Example', post: _post);
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.failed);
    final task = container.read(downloadQueueControllerProvider).tasks.single;
    expect(task.httpStatusCode, 403);
    expect(task.errorCode, DownloadErrorCode.networkError);
    expect(bridge.files, isEmpty);
    status = 200;
    queue.retryTask(id);
    expect(
        container
            .read(downloadQueueControllerProvider)
            .tasks
            .single
            .httpStatusCode,
        isNull);
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.completed);
  });

  test(
      'unknown extensions use Downloads and skip-existing queries the same folder',
      () async {
    final queue = container.read(downloadQueueControllerProvider.notifier);
    const post = BooruPost(
        postId: '1',
        originalUrl: 'https://cdn.example.test/art',
        mediaFormat: '');
    queue.enqueuePost(
        profileId: 1, profileName: 'Main', siteName: 'Example', post: post);
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.completed);
    expect(bridge.files.keys.single, 'Download/Kitsu/Main/Example_1_.bin');
    queue.enqueuePost(
        profileId: 1, profileName: 'Main', siteName: 'Example', post: post);
    await _until(
        container, (s) => s.tasks.last.status == DownloadStatus.skippedExists);
  });

  test('download follows redirects with auth isolation and streamed bytes',
      () async {
    final capture = _CapturingAdapter(
        (request) async => request.uri.host == 'site.example.test'
            ? ResponseBody.fromString('', 302, headers: {
                'location': ['https://cdn.example.test/art.png']
              })
            : ResponseBody.fromBytes([8, 9], 200));
    final dio = KitsuHttpClient.createDio(
        httpClientAdapter: capture,
        maxRetries: 0,
        authConfig: const ScopedAuthConfig(
            allowedHosts: {'site.example.test'},
            authHeaders: {'Authorization': 'Bearer synthetic-placeholder'},
            cookieHeader: 'session=synthetic-placeholder'));
    container.dispose();
    container = ProviderContainer(overrides: [
      downloadSettingsResolverProvider
          .overrideWithValue((_) async => const DownloadSettings()),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue((_) async => dio),
    ]);
    container.read(downloadQueueControllerProvider.notifier).enqueuePost(
        profileId: 1,
        profileName: 'Main',
        siteName: 'Example',
        post: const BooruPost(
            postId: '1', originalUrl: 'https://site.example.test/art.png'));
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.completed);
    expect(capture.requests, hasLength(2));
    expect(capture.requests.first.headers['Authorization'], isNotNull);
    expect(capture.requests.last.headers.keys.map((k) => k.toLowerCase()),
        isNot(anyOf(contains('authorization'), contains('cookie'))));
    expect(bridge.files.values.single, [8, 9]);
  });

  test(
      'queue resolves persisted profile settings before filenames, policies and concurrency',
      () async {
    container.dispose();
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final server = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Synthetic',
        apiType: BooruApiType.gelbooru,
        baseUrl: 'https://site.example.test'));
    final profile = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
        serverId: server,
        name: 'Synthetic',
        customSettingsJson: Value(jsonEncode({
          'download': {
            'filenameTemplate': 'profile_{id}',
            'maxConcurrentDownloads': 1,
            'separateFolderPerProfile': false,
            'sidecarFormat': 'txt'
          }
        }))));
    container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      settingsImageCacheProvider.overrideWithValue(ImageCache()),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(true)),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = adapter),
    ]);
    await container.read(kitsuSettingsControllerProvider.future);
    await container
        .read(kitsuSettingsControllerProvider.notifier)
        .setDownloadSettings(const DownloadSettings(
            baseSubfolder: 'Persisted',
            filenameTemplate: 'global_{id}',
            maxConcurrentDownloads: 3));
    container.read(downloadQueueControllerProvider.notifier).enqueuePosts(
        profileId: profile,
        profileName: 'Synthetic',
        siteName: 'Synthetic',
        posts: [_post, _post.copyWith(postId: '78')]);
    for (var i = 0;
        i < 200 &&
            !container
                .read(downloadQueueControllerProvider)
                .tasks
                .every((t) => t.status == DownloadStatus.completed);
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final tasks = container.read(downloadQueueControllerProvider).tasks;
    expect(tasks.every((t) => t.status == DownloadStatus.completed), isTrue,
        reason: tasks
            .map((t) => "${t.status}/${t.errorCode}/${t.fileName}")
            .join(", "));
    expect(tasks.map((t) => t.fileName), ['profile_77.jpg', 'profile_78.jpg']);
    expect(tasks.every((t) => t.targetSubfolder == 'Persisted'), isTrue);
    expect(tasks.every((t) => t.sidecarContent != null), isTrue);
    expect(adapter.maxActive, 1);
    container.dispose();
  });

  test('streams to a temp file, commits to MediaStore bridge, and cleans temp',
      () async {
    final controller = container.read(downloadQueueControllerProvider.notifier);
    controller.enqueuePost(
        profileId: 1, profileName: 'Main', siteName: 'Example', post: _post);
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.completed);
    expect(bridge.files.values.single, [1, 2, 3, 4]);
    expect(await tempDir.list().isEmpty, isTrue);
    expect(
        container.read(downloadQueueControllerProvider).tasks.single.progress,
        1);
  });

  test('one atomic batch shares lookups and reuses queued and active IDs',
      () async {
    var sites = 0, settings = 0;
    container.dispose();
    final ready = Completer<DownloadSettings>();
    container = ProviderContainer(overrides: [
      downloadSiteInfoResolverProvider.overrideWithValue((_) async {
        sites++;
        return null;
      }),
      downloadSettingsResolverProvider.overrideWithValue((_) {
        settings++;
        return ready.future;
      }),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = adapter),
    ]);
    final lengths = <int>[];
    container.listen(
        downloadQueueControllerProvider, (_, s) => lengths.add(s.tasks.length));
    final queue = container.read(downloadQueueControllerProvider.notifier);
    final posts = List.generate(24, (i) => _post.copyWith(postId: '$i'));
    final ids = queue.enqueuePosts(
        profileId: 1,
        profileName: 'A',
        siteName: 'B',
        posts: [...posts, posts.first]);
    String add(int profile, BooruPost post) => queue.enqueuePost(
        profileId: profile,
        profileName: 'P$profile',
        siteName: 'B',
        post: post);
    expect(ids.first, ids.last);
    expect(add(1, posts.last), ids[23]);
    expect(lengths, [24]);
    ready.complete(const DownloadSettings(maxConcurrentDownloads: 1));
    await _until(
        container, (s) => s.tasks.first.status == DownloadStatus.downloading);
    expect(add(1, posts.first), ids.first);
    expect([sites, settings], [1, 1]);
    expect(add(2, posts.first), isNot(ids.first));
    await _until(container,
        (s) => s.tasks.every((t) => t.status == DownloadStatus.completed));
    expect(bridge.files, hasLength(25));
    expect([sites, settings], [2, 2]);
  });

  test('late preparation cannot override policy after cancellation and retry',
      () async {
    final old = Completer<DownloadSettings>();
    var reads = 0;
    container.dispose();
    container = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWithValue((_) async =>
          ++reads == 1 ? old.future : const DownloadSettings(wifiOnly: true)),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(false)),
    ]);
    final queue = container.read(downloadQueueControllerProvider.notifier);
    final id = queue.enqueuePost(
        profileId: 1, profileName: 'P', siteName: 'S', post: _post);
    await _until(container, (_) => reads == 1);
    queue.cancelTask(id);
    queue.retryAllFailed();
    old.complete(const DownloadSettings());
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.paused);
    expect(reads, 2);
  });

  test(
      'one retry per transfer, permanent errors and cancellation release the slot',
      () async {
    final attempts = <String, int>{};
    final blocked = Completer<ResponseBody>();
    final last = Completer<ResponseBody>();
    final capture = _CapturingAdapter((o) async {
      final name = o.uri.pathSegments.last;
      final n = attempts.update(name, (x) => x + 1, ifAbsent: () => 1);
      if (name == '0.jpg') return blocked.future;
      if (name == '5.jpg') return last.future;
      if (name == '1.jpg' && n == 1) {
        throw DioException(
            requestOptions: o, type: DioExceptionType.connectionError);
      }
      if (name == '2.jpg') return ResponseBody.fromString('', 503);
      if (name == '3.jpg') return ResponseBody.fromString('', 404);
      if (name == '4.jpg' && n == 1) return ResponseBody.fromString('', 502);
      return ResponseBody.fromBytes([1, 2], 200);
    });
    container.dispose();
    container = ProviderContainer(overrides: [
      downloadRetryDelayProvider.overrideWithValue(Duration.zero),
      downloadSettingsResolverProvider.overrideWithValue(
          (_) async => const DownloadSettings(maxConcurrentDownloads: 1)),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue(
          (_) async => KitsuHttpClient.createDio(httpClientAdapter: capture)),
    ]);
    final queue = container.read(downloadQueueControllerProvider.notifier);
    final ids = queue.enqueuePosts(
        profileId: 1,
        profileName: 'P',
        siteName: 'S',
        posts: List.generate(
            6,
            (i) => _post.copyWith(
                postId: '$i', originalUrl: 'https://example.test/$i.jpg')));
    await _until(container, (_) => attempts.isNotEmpty);
    queue.cancelTask(ids.first);
    blocked.complete(ResponseBody.fromBytes([1], 200));
    await _until(
        container, (s) => s.tasks[1].status == DownloadStatus.completed);
    queue.clearCompleted();
    queue.cancelTask(ids[1]);
    queue.retryTask(ids[1]);
    last.complete(ResponseBody.fromBytes([2], 200));
    await _until(
        container, (s) => s.tasks.last.status == DownloadStatus.completed);
    expect(attempts.values, [1, 2, 2, 1, 2, 1]);
    expect(container.read(downloadQueueControllerProvider).tasks.first.status,
        DownloadStatus.cancelled);
    expect(bridge.files, hasLength(3));
    await _until(container, (_) => tempDir.listSync().isEmpty);
  });

  test('enforces concurrency cap and supports bulk enqueue', () async {
    final controller = container.read(downloadQueueControllerProvider.notifier);
    controller
        .updateSettings(const DownloadSettings(maxConcurrentDownloads: 1));
    controller.enqueuePosts(
        profileId: 1,
        profileName: 'Main',
        siteName: 'Example',
        posts: [_post, _post.copyWith(postId: '78')]);
    await _until(container,
        (s) => s.tasks.every((t) => t.status == DownloadStatus.completed));
    expect(adapter.maxActive, 1);
    expect(container.read(downloadQueueControllerProvider).tasks, hasLength(2));
  });

  test('skips existing files and blocks non Wi-Fi downloads', () async {
    bridge.files['Pictures/Kitsu/Main/Example_77_md5.jpg'] = [0];
    final controller = container.read(downloadQueueControllerProvider.notifier);
    controller.enqueuePost(
        profileId: 1, profileName: 'Main', siteName: 'Example', post: _post);
    await _until(container,
        (s) => s.tasks.single.status == DownloadStatus.skippedExists);
    container.read(downloadNetworkPolicyCheckerProvider);
    container.dispose();
    container = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      downloadSiteInfoResolverProvider.overrideWithValue((_) async => null),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(false)),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider
          .overrideWithValue((_) async => Dio()..httpClientAdapter = adapter),
    ]);
    container
        .read(downloadQueueControllerProvider.notifier)
        .updateSettings(const DownloadSettings(wifiOnly: true));
    container.read(downloadQueueControllerProvider.notifier).enqueuePost(
        profileId: 1, profileName: 'Main', siteName: 'Other', post: _post);
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.paused);
    expect(
        container.read(downloadQueueControllerProvider).tasks.single.errorCode,
        DownloadErrorCode.wifiRequired);
  });

  test(
      'reports insufficient space and retries successfully after space is freed',
      () async {
    bridge.availableSpaceBytes = 0;
    final controller = container.read(downloadQueueControllerProvider.notifier);
    final id = controller.enqueuePost(
        profileId: 1, profileName: 'Main', siteName: 'Example', post: _post);
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.failed);
    expect(
        container.read(downloadQueueControllerProvider).tasks.single.errorCode,
        DownloadErrorCode.insufficientSpace);
    bridge.availableSpaceBytes = 1024;
    controller.retryTask(id);
    await _until(
        container, (s) => s.tasks.single.status == DownloadStatus.completed);
    expect(bridge.files.values.single, [1, 2, 3, 4]);
  });

  test('bulk queue exposes cancel and retry states', () async {
    bridge.error = StateError('synthetic storage failure');
    final controller = container.read(downloadQueueControllerProvider.notifier);
    final ids = controller.enqueuePosts(
        profileId: 1,
        profileName: 'Main',
        siteName: 'Example',
        posts: [_post, _post.copyWith(postId: '88')]);
    await _until(container,
        (s) => s.tasks.every((t) => t.status == DownloadStatus.failed));
    controller.retryAllFailed();
    await _until(container,
        (s) => s.tasks.every((t) => t.status == DownloadStatus.failed));
    controller.cancelTask(ids.first);
    expect(container.read(downloadQueueControllerProvider).tasks.first.status,
        DownloadStatus.cancelled);
  });

  test(
      'sends public User-Agent and Referer media headers with zero auth headers or cookies to foreign CDN hosts',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final serverId = await db.serversDao.insertServer(ServersCompanion.insert(
      name: 'Synthetic Gelbooru',
      apiType: BooruApiType.gelbooru,
      baseUrl: 'https://gelbooru.com/index.php?page=post&s=list',
    ));
    final profileId = await db.profilesDao.insertProfile(
      ProfilesCompanion.insert(
        serverId: serverId,
        name: 'Synthetic User',
        authType: const Value(AuthType.apiKey),
      ),
    );
    final capturingAdapter = _CapturingAdapter(
      (_) async => ResponseBody.fromBytes(<int>[9, 8, 7, 6], 200),
    );
    final siteContext = BooruSiteContext(
      serverId: serverId,
      profileId: profileId,
      apiType: BooruApiType.gelbooru,
      baseUrl: 'https://gelbooru.com/index.php?page=post&s=list',
      authType: AuthType.apiKey,
    );
    const syntheticCreds = ProfileCredentials(
      login: '99901',
      apiKey: 'synthetic_api_key_placeholder',
      cookie: 'synthetic_session=placeholder_value',
    );
    final scopedDio = createScopedDioForSite(
      siteContext: siteContext,
      credentials: syntheticCreds,
      httpClientAdapter: capturingAdapter,
    );
    addTearDown(() => scopedDio.close(force: true));

    final localContainer = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(true)),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue((_) async => scopedDio),
    ]);
    addTearDown(localContainer.dispose);

    const cdnUrl = 'https://img3.gelbooru.com/images/aa/bb/synthetic.jpg';
    localContainer.read(downloadQueueControllerProvider.notifier).enqueuePost(
          profileId: profileId,
          profileName: 'Synthetic User',
          siteName: 'Synthetic Gelbooru',
          post: const BooruPost(
            postId: '101',
            md5: 'abc123',
            originalUrl: cdnUrl,
            mediaFormat: 'jpg',
          ),
        );

    await _until(
      localContainer,
      (s) => s.tasks.single.status == DownloadStatus.completed,
    );

    final task =
        localContainer.read(downloadQueueControllerProvider).tasks.single;
    expect(task.apiType, BooruApiType.gelbooru);
    expect(task.baseUrl, 'https://gelbooru.com/index.php?page=post&s=list');
    expect(capturingAdapter.requests, hasLength(1));

    final req = capturingAdapter.requests.single;
    final lowerHeaders = <String, dynamic>{
      for (final entry in req.headers.entries)
        entry.key.toLowerCase(): entry.value,
    };
    final expectedHeaders = buildMediaRequestHeaders(
      apiType: BooruApiType.gelbooru,
      baseUrl: 'https://gelbooru.com/index.php?page=post&s=list',
      mediaUrl: cdnUrl,
    );
    expect(lowerHeaders['user-agent'], expectedHeaders['User-Agent']);
    expect(lowerHeaders['user-agent'], 'Kitsu/0.1 (Android)');
    expect(lowerHeaders['referer'], 'https://gelbooru.com/');
    expect(lowerHeaders.containsKey('authorization'), isFalse);
    expect(lowerHeaders.containsKey('cookie'), isFalse);
    expect(req.uri.queryParameters.containsKey('api_key'), isFalse);
    expect(req.uri.queryParameters.containsKey('user_id'), isFalse);
    // Completion is published before the asynchronous finally-block cleanup.
    final cleanupDeadline = DateTime.now().add(const Duration(seconds: 5));
    while (!await tempDir.list().isEmpty &&
        DateTime.now().isBefore(cleanupDeadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await tempDir.list().isEmpty, isTrue);
  });

  test('proactively refreshes expired Sankaku URL before downloading',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now().toUtc();
    final expiredUrl = _signedSankakuUrl(
      'original.jpg',
      now.subtract(const Duration(minutes: 10)),
      'expired_sig',
    );
    final freshExpiry = now.add(const Duration(hours: 2));
    final freshUrl = _signedSankakuUrl('original.jpg', freshExpiry, 'fresh_1');

    final fakeAdapter = _FakeSankakuAdapter((postId, _) async {
      return RefreshedPostMedia(
        postId: postId,
        originalUrl: freshUrl,
        expiresAt: freshExpiry,
      );
    });
    final refreshService = SankakuMediaRefreshService(
      bookmarksDao: db.bookmarksDao,
      adapterResolver: (_) async => fakeAdapter,
    );
    final capturingAdapter = _CapturingAdapter(
      (_) async => ResponseBody.fromBytes(<int>[4, 5, 6, 7], 200),
    );
    final scopedDio = createScopedDioForSite(
      siteContext: const BooruSiteContext(
        serverId: 1,
        profileId: 10,
        apiType: BooruApiType.sankaku,
        baseUrl: 'https://chan.sankakucomplex.com',
        authType: AuthType.oauth,
      ),
      credentials: const ProfileCredentials(
        oauthAccessToken: 'synthetic_bearer_token',
      ),
      httpClientAdapter: capturingAdapter,
    );
    addTearDown(() => scopedDio.close(force: true));

    final localContainer = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      downloadSiteInfoResolverProvider.overrideWithValue(
        (_) async => const DownloadSiteInfo(
          apiType: BooruApiType.sankaku,
          baseUrl: 'https://chan.sankakucomplex.com',
        ),
      ),
      sankakuMediaRefreshServiceProvider.overrideWithValue(refreshService),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(true)),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue((_) async => scopedDio),
    ]);
    addTearDown(localContainer.dispose);

    localContainer.read(downloadQueueControllerProvider.notifier).enqueuePost(
          profileId: 10,
          profileName: 'SankakuMain',
          siteName: 'Sankaku',
          post: BooruPost(
            postId: '5001',
            md5: 'sankaku_md5',
            originalUrl: expiredUrl,
            mediaFormat: 'jpg',
          ),
        );

    await _until(
      localContainer,
      (s) => s.tasks.single.status == DownloadStatus.completed,
    );

    expect(fakeAdapter.refreshCalls, 1);
    expect(capturingAdapter.requests, hasLength(1));
    expect(capturingAdapter.requests.single.uri.toString(), freshUrl);
    final lowerHeaders = <String, dynamic>{
      for (final entry in capturingAdapter.requests.single.headers.entries)
        entry.key.toLowerCase(): entry.value,
    };
    expect(lowerHeaders['referer'], 'https://sankaku.app/');
    expect(lowerHeaders.containsKey('authorization'), isFalse);
    expect(lowerHeaders.containsKey('cookie'), isFalse);
    expect(
      localContainer
          .read(downloadQueueControllerProvider)
          .tasks
          .single
          .mediaUrl,
      freshUrl,
    );
    expect(bridge.files.values.single, <int>[4, 5, 6, 7]);
    expect(await tempDir.list().isEmpty, isTrue);
  });

  test(
      'HTTP 403 during Sankaku download triggers one bounded refresh and succeeds on retry',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now().toUtc();
    final futureExpiry = now.add(const Duration(hours: 2));
    final staleUrl = _signedSankakuUrl('art.png', futureExpiry, 'stale_sig');
    final freshUrl = _signedSankakuUrl('art.png', futureExpiry, 'fresh_sig');

    final fakeAdapter = _FakeSankakuAdapter((postId, _) async {
      return RefreshedPostMedia(
        postId: postId,
        originalUrl: freshUrl,
        expiresAt: futureExpiry,
      );
    });
    final refreshService = SankakuMediaRefreshService(
      bookmarksDao: db.bookmarksDao,
      adapterResolver: (_) async => fakeAdapter,
    );
    final capturingAdapter = _CapturingAdapter((options) async {
      if (options.uri.toString() == staleUrl) {
        return ResponseBody.fromString('Forbidden', 403);
      }
      return ResponseBody.fromBytes(<int>[11, 22, 33], 200);
    });

    final localContainer = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      downloadSiteInfoResolverProvider.overrideWithValue(
        (_) async => const DownloadSiteInfo(
          apiType: BooruApiType.sankaku,
          baseUrl: 'https://chan.sankakucomplex.com',
        ),
      ),
      sankakuMediaRefreshServiceProvider.overrideWithValue(refreshService),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(true)),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue(
        (_) async => Dio()..httpClientAdapter = capturingAdapter,
      ),
    ]);
    addTearDown(localContainer.dispose);

    localContainer.read(downloadQueueControllerProvider.notifier).enqueuePost(
          profileId: 11,
          profileName: 'SankakuMain',
          siteName: 'Sankaku',
          post: BooruPost(
            postId: '5002',
            md5: 'sankaku_403',
            originalUrl: staleUrl,
            mediaFormat: 'png',
          ),
        );

    await _until(
      localContainer,
      (s) => s.tasks.single.status == DownloadStatus.completed,
    );

    expect(fakeAdapter.refreshCalls, 1);
    expect(
      capturingAdapter.requests.map((r) => r.uri.toString()).toList(),
      <String>[staleUrl, freshUrl],
    );
    expect(
      localContainer
          .read(downloadQueueControllerProvider)
          .tasks
          .single
          .mediaUrl,
      freshUrl,
    );
    expect(bridge.files.values.single, <int>[11, 22, 33]);
    expect(await tempDir.list().isEmpty, isTrue);
  });

  test(
      'persistent HTTP 410 during Sankaku download stops after one bounded refresh without infinite loop',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now().toUtc();
    final futureExpiry = now.add(const Duration(hours: 2));
    final staleUrl = _signedSankakuUrl('gone.jpg', futureExpiry, 'sig_a');
    final freshUrl = _signedSankakuUrl('gone.jpg', futureExpiry, 'sig_b');

    final fakeAdapter = _FakeSankakuAdapter((postId, _) async {
      return RefreshedPostMedia(
        postId: postId,
        originalUrl: freshUrl,
        expiresAt: futureExpiry,
      );
    });
    final refreshService = SankakuMediaRefreshService(
      bookmarksDao: db.bookmarksDao,
      adapterResolver: (_) async => fakeAdapter,
    );
    final capturingAdapter = _CapturingAdapter(
      (_) async => ResponseBody.fromString('Gone', 410),
    );

    final localContainer = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      downloadSiteInfoResolverProvider.overrideWithValue(
        (_) async => const DownloadSiteInfo(
          apiType: BooruApiType.sankaku,
          baseUrl: 'https://chan.sankakucomplex.com',
        ),
      ),
      sankakuMediaRefreshServiceProvider.overrideWithValue(refreshService),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(true)),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue(
        (_) async => Dio()..httpClientAdapter = capturingAdapter,
      ),
    ]);
    addTearDown(localContainer.dispose);

    localContainer.read(downloadQueueControllerProvider.notifier).enqueuePost(
          profileId: 12,
          profileName: 'SankakuMain',
          siteName: 'Sankaku',
          post: BooruPost(
            postId: '5003',
            md5: 'sankaku_410',
            originalUrl: staleUrl,
            mediaFormat: 'jpg',
          ),
        );

    await _until(
      localContainer,
      (s) => s.tasks.single.status == DownloadStatus.failed,
    );

    final task =
        localContainer.read(downloadQueueControllerProvider).tasks.single;
    expect(task.errorCode, DownloadErrorCode.networkError);
    expect(task.mediaUrl, freshUrl);
    expect(fakeAdapter.refreshCalls, 1);
    expect(
      capturingAdapter.requests.map((r) => r.uri.toString()).toList(),
      <String>[staleUrl, freshUrl],
    );
    expect(await tempDir.list().isEmpty, isTrue);
  });

  test(
      'manual retryTask resets Sankaku error retry window and refreshes expired or rejected URLs',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now().toUtc();
    final futureExpiry = now.add(const Duration(hours: 2));
    final expiredUrl = _signedSankakuUrl(
      'retry.jpg',
      now.subtract(const Duration(minutes: 15)),
      'expired_initial',
    );
    final rejectedUrl =
        _signedSankakuUrl('retry.jpg', futureExpiry, 'rejected_first');
    final workingUrl =
        _signedSankakuUrl('retry.jpg', futureExpiry, 'working_second');

    var nextRefreshUrl = rejectedUrl;
    final fakeAdapter = _FakeSankakuAdapter((postId, _) async {
      return RefreshedPostMedia(
        postId: postId,
        originalUrl: nextRefreshUrl,
        expiresAt: futureExpiry,
      );
    });
    final refreshService = SankakuMediaRefreshService(
      bookmarksDao: db.bookmarksDao,
      adapterResolver: (_) async => fakeAdapter,
    );
    final capturingAdapter = _CapturingAdapter((options) async {
      if (options.uri.toString() == workingUrl) {
        return ResponseBody.fromBytes(<int>[77, 88, 99], 200);
      }
      return ResponseBody.fromString('Gone', 410);
    });

    final localContainer = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      downloadSiteInfoResolverProvider.overrideWithValue(
        (_) async => const DownloadSiteInfo(
          apiType: BooruApiType.sankaku,
          baseUrl: 'https://chan.sankakucomplex.com',
        ),
      ),
      sankakuMediaRefreshServiceProvider.overrideWithValue(refreshService),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(_Wifi(true)),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue(
        (_) async => Dio()..httpClientAdapter = capturingAdapter,
      ),
    ]);
    addTearDown(localContainer.dispose);

    final controller =
        localContainer.read(downloadQueueControllerProvider.notifier);

    // 1. First attempt: proactive refresh gets rejectedUrl, CDN returns 410 -> fails cleanly.
    final taskId = controller.enqueuePost(
      profileId: 13,
      profileName: 'SankakuMain',
      siteName: 'Sankaku',
      apiType: BooruApiType.sankaku,
      baseUrl: 'https://chan.sankakucomplex.com',
      post: BooruPost(
        postId: '5004',
        md5: 'sankaku_retry',
        originalUrl: expiredUrl,
        mediaFormat: 'jpg',
      ),
    );

    await _until(
      localContainer,
      (s) => s.tasks.single.status == DownloadStatus.failed,
    );
    expect(fakeAdapter.refreshCalls, 1);
    expect(
      localContainer
          .read(downloadQueueControllerProvider)
          .tasks
          .single
          .mediaUrl,
      rejectedUrl,
    );

    // 2. Manual retry: resets error retry window, forces fresh URL, and succeeds.
    nextRefreshUrl = workingUrl;
    controller.retryTask(taskId);
    await _until(
      localContainer,
      (s) => s.tasks.single.status == DownloadStatus.completed,
    );

    expect(fakeAdapter.refreshCalls, 2);
    expect(
      localContainer
          .read(downloadQueueControllerProvider)
          .tasks
          .single
          .mediaUrl,
      workingUrl,
    );
    expect(bridge.files.values.single, <int>[77, 88, 99]);
    expect(await tempDir.list().isEmpty, isTrue);
  });

  test('manual retryTask refreshes expired Sankaku URL after Wi-Fi pause',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now().toUtc();
    final expiredUrl = _signedSankakuUrl(
      'paused.jpg',
      now.subtract(const Duration(minutes: 20)),
      'expired_paused',
    );
    final freshExpiry = now.add(const Duration(hours: 2));
    final freshUrl = _signedSankakuUrl('paused.jpg', freshExpiry, 'fresh_wifi');

    final fakeAdapter = _FakeSankakuAdapter((postId, _) async {
      return RefreshedPostMedia(
        postId: postId,
        originalUrl: freshUrl,
        expiresAt: freshExpiry,
      );
    });
    final refreshService = SankakuMediaRefreshService(
      bookmarksDao: db.bookmarksDao,
      adapterResolver: (_) async => fakeAdapter,
    );
    final capturingAdapter = _CapturingAdapter(
      (_) async => ResponseBody.fromBytes(<int>[5, 4, 3, 2, 1], 200),
    );
    var wifiConnected = false;

    final localContainer = ProviderContainer(overrides: [
      downloadSettingsResolverProvider.overrideWith((ref) =>
          (_) async => ref.read(downloadQueueControllerProvider).settings),
      downloadSiteInfoResolverProvider.overrideWithValue(
        (_) async => const DownloadSiteInfo(
          apiType: BooruApiType.sankaku,
          baseUrl: 'https://chan.sankakucomplex.com',
        ),
      ),
      sankakuMediaRefreshServiceProvider.overrideWithValue(refreshService),
      mediaStoreBridgeProvider.overrideWithValue(bridge),
      downloadNetworkPolicyCheckerProvider.overrideWithValue(
        _DynamicWifi(() => wifiConnected),
      ),
      downloadTempDirectoryProvider.overrideWithValue(() async => tempDir),
      downloadDioResolverProvider.overrideWithValue(
        (_) async => Dio()..httpClientAdapter = capturingAdapter,
      ),
    ]);
    addTearDown(localContainer.dispose);

    final controller =
        localContainer.read(downloadQueueControllerProvider.notifier);
    controller.updateSettings(const DownloadSettings(wifiOnly: true));
    final taskId = controller.enqueuePost(
      profileId: 14,
      profileName: 'SankakuMain',
      siteName: 'Sankaku',
      post: BooruPost(
        postId: '5005',
        md5: 'sankaku_wifi',
        originalUrl: expiredUrl,
        mediaFormat: 'jpg',
      ),
    );

    await _until(
      localContainer,
      (s) => s.tasks.single.status == DownloadStatus.paused,
    );
    expect(fakeAdapter.refreshCalls, 0);
    expect(capturingAdapter.requests, isEmpty);

    wifiConnected = true;
    controller.retryTask(taskId);
    await _until(
      localContainer,
      (s) => s.tasks.single.status == DownloadStatus.completed,
    );

    expect(fakeAdapter.refreshCalls, 1);
    expect(capturingAdapter.requests, hasLength(1));
    expect(capturingAdapter.requests.single.uri.toString(), freshUrl);
    expect(
      localContainer
          .read(downloadQueueControllerProvider)
          .tasks
          .single
          .mediaUrl,
      freshUrl,
    );
    expect(bridge.files.values.single, <int>[5, 4, 3, 2, 1]);
    expect(await tempDir.list().isEmpty, isTrue);
  });
}

class _DynamicWifi implements DownloadNetworkPolicyChecker {
  _DynamicWifi(this._isWifi);
  final bool Function() _isWifi;
  @override
  Future<bool> isWifi() async => _isWifi();
}
