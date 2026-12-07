import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_media_refresh_service.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_url_utils.dart';

class _FakeSankakuAdapter implements BooruAdapter {
  _FakeSankakuAdapter({
    required this.onRefresh,
  });

  final Future<RefreshedPostMedia> Function(String postId) onRefresh;
  int refreshCallCount = 0;
  CancelToken? lastCancelToken;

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
    refreshCallCount += 1;
    lastCancelToken = cancelToken;
    final result = onRefresh(postId);
    if (cancelToken == null) return result;
    return Future.any(<Future<RefreshedPostMedia>>[
      result,
      cancelToken.whenCancel.then((error) => throw error),
    ]);
  }

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(
    String prefix, {
    int limit = 20,
    CancelToken? cancelToken,
  }) =>
      throw UnimplementedError();

  @override
  String buildPostPageUrl(String postId) =>
      'https://chan.sankakucomplex.com/post/show/$postId';

  @override
  Future<BooruPost?> fetchPostById(
    String postId, {
    CancelToken? cancelToken,
  }) =>
      throw UnimplementedError();

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) =>
      throw UnimplementedError();

  @override
  Future<List<BooruPost>> fetchPostsByIds(
    List<String> postIds, {
    CancelToken? cancelToken,
  }) =>
      throw UnimplementedError();

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) =>
      throw UnimplementedError();
}

void main() {
  late KitsuDatabase db;
  late int profileId;
  late DateTime fakeNow;

  setUp(() async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    fakeNow = DateTime.utc(2026, 6, 1, 12, 0, 0);

    final server = await db.serversDao.upsertByBaseUrl(
      ServersCompanion.insert(
        name: 'Sankaku Complex',
        apiType: BooruApiType.sankaku,
        baseUrl: 'https://chan.sankakucomplex.com',
      ),
    );
    profileId = await db.profilesDao.insertProfile(
      ProfilesCompanion.insert(
        serverId: server.id,
        name: 'Sankaku Test Profile',
        authType: const Value(AuthType.oauth),
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  int epochAt(Duration offset) =>
      fakeNow.add(offset).millisecondsSinceEpoch ~/ 1000;

  Future<Bookmark> insertBookmark({
    required String postId,
    String? sourceUrl,
    String? thumbnailUrl,
    String? sampleUrl,
    String? originalUrl,
  }) async {
    final id = await db.bookmarksDao.insertBookmark(
      BookmarksCompanion.insert(
        profileId: profileId,
        postId: postId,
        sourceUrl: Value(sourceUrl),
        cachedThumbnailUrl: Value(thumbnailUrl),
        cachedSampleUrl: Value(sampleUrl),
        cachedOriginalUrl: Value(originalUrl),
      ),
    );
    return (await db.bookmarksDao.getBookmarkById(id))!;
  }

  group('SankakuMediaRefreshService', () {
    test('auth-required media clears memory cache and preserves the bookmark',
        () async {
      final bookmark = await insertBookmark(
        postId: 'restricted',
        thumbnailUrl: 'https://cdn.example.test/synthetic-old.jpg',
      );
      final adapter = _FakeSankakuAdapter(
        onRefresh: (postId) async => RefreshedPostMedia(
          postId: postId,
          requiresAuth: true,
        ),
      );
      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => adapter,
        now: () => fakeNow,
      );
      expect(
        (await service.resolveBookmarkMedia(
          profileId: profileId,
          postId: bookmark.postId,
          bookmark: bookmark,
        ))
            .status,
        SankakuMediaResolutionStatus.cacheHit,
      );
      expect(service.memoryCacheEntryCount, 1);

      final result = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: bookmark.postId,
        forceRefresh: true,
      );
      expect(result.status, SankakuMediaResolutionStatus.authRequired);
      expect(result.errorMessage, 'Authentication required to view post');
      expect(service.memoryCacheEntryCount, 0);
      expect(await db.bookmarksDao.getBookmarkById(bookmark.id), bookmark);
      expect(adapter.refreshCallCount, 1);
    });

    for (final cancelFirst in <bool>[true, false]) {
      test(
          'cancelling ${cancelFirst ? 'first' : 'second'} caller leaves shared refresh alive',
          () async {
        final gate = Completer<RefreshedPostMedia>();
        final started = Completer<void>();
        final adapter = _FakeSankakuAdapter(onRefresh: (_) {
          started.complete();
          return gate.future;
        });
        final service = SankakuMediaRefreshService(
          bookmarksDao: db.bookmarksDao,
          adapterResolver: (_) async => adapter,
          now: () => fakeNow,
        );
        final tokenA = CancelToken();
        final tokenB = CancelToken();
        final callerA = service.resolveBookmarkMedia(
          profileId: profileId,
          postId: 'shared',
          forceRefresh: true,
          cancelToken: tokenA,
        );
        await started.future;
        final callerB = service.resolveAfterMediaLoadError(
          profileId: profileId,
          postId: 'shared',
          cancelToken: tokenB,
        );

        (cancelFirst ? tokenA : tokenB).cancel('synthetic caller cancellation');
        final cancelled = await (cancelFirst ? callerA : callerB);
        expect(cancelled.status, SankakuMediaResolutionStatus.networkError);
        expect(adapter.lastCancelToken, isNot(same(tokenA)));
        expect(adapter.lastCancelToken, isNot(same(tokenB)));
        expect(adapter.lastCancelToken!.isCancelled, isFalse);
        gate.complete(const RefreshedPostMedia(
          postId: 'shared',
          thumbnailUrl: 'https://cdn.example.test/fresh.jpg',
        ));
        final other = await (cancelFirst ? callerB : callerA);
        expect(other.status, SankakuMediaResolutionStatus.refreshed);
        expect(adapter.refreshCallCount, 1);
      });
    }

    test('LRU cap evicts the least recently used entry and touches cache hits',
        () async {
      final adapter = _FakeSankakuAdapter(
          onRefresh: (postId) async => RefreshedPostMedia(
                postId: postId,
                thumbnailUrl: 'https://cdn.example.test/$postId.jpg',
              ));
      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => adapter,
        maxMemoryCacheEntries: 2,
        now: () => fakeNow,
      );
      Future<SankakuMediaResolution> resolve(String id) =>
          service.resolveBookmarkMedia(
            profileId: profileId,
            postId: id,
          );
      await resolve('a');
      await resolve('b');
      expect(service.memoryCacheEntryCount, 2);
      expect(
          (await resolve('a')).status, SankakuMediaResolutionStatus.cacheHit);
      await resolve('c');
      expect(service.memoryCacheEntryCount, 2);
      expect(
          (await resolve('a')).status, SankakuMediaResolutionStatus.cacheHit);
      expect(adapter.refreshCallCount, 3);
      // These posts have no SQLite row: an evicted entry requires an API call.
      expect(
          (await resolve('b')).status, SankakuMediaResolutionStatus.refreshed);
      expect(adapter.refreshCallCount, 4);
      expect(service.memoryCacheEntryCount, 2);
    });

    test('SQLite cache fills also respect the memory cache cap', () async {
      final adapter = _FakeSankakuAdapter(
          onRefresh: (_) async => throw StateError('Unexpected API call'));
      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => adapter,
        maxMemoryCacheEntries: 2,
        now: () => fakeNow,
      );
      for (var i = 0; i < 4; i++) {
        final bookmark = await insertBookmark(
            postId: 'db-$i',
            thumbnailUrl: 'https://cdn.example.test/db-$i.jpg');
        expect(
            (await service.resolveBookmarkMedia(
              profileId: profileId,
              postId: bookmark.postId,
              bookmark: bookmark,
            ))
                .status,
            SankakuMediaResolutionStatus.cacheHit);
        expect(service.memoryCacheEntryCount, lessThanOrEqualTo(2));
      }
      expect(service.memoryCacheEntryCount, 2);
      expect(adapter.refreshCallCount, 0);
    });

    test('cache hits prune expired retry windows and cooldowns across profiles',
        () async {
      final adapter = _FakeSankakuAdapter(onRefresh: (postId) async {
        if (postId == 'rate') {
          throw const KitsuNetworkException(
              code: NetworkErrorCode.rateLimited,
              retryAfter: Duration(seconds: 30));
        }
        return RefreshedPostMedia(
            postId: postId,
            thumbnailUrl: 'https://cdn.example.test/$postId.jpg');
      });
      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => adapter,
        now: () => fakeNow,
      );
      for (final id in <int>[profileId, profileId + 1]) {
        await service.resolveAfterMediaLoadError(
            profileId: id, postId: 'retry');
        await service.resolveBookmarkMedia(profileId: id, postId: 'rate');
      }
      expect(service.errorRetryWindowCount, 2);
      expect(service.rateLimitCooldownCount, 2);
      fakeNow = fakeNow.add(const Duration(seconds: 30));
      expect(
          (await service.resolveBookmarkMedia(
            profileId: profileId,
            postId: 'retry',
          ))
              .status,
          SankakuMediaResolutionStatus.cacheHit);
      expect(service.rateLimitCooldownCount, 0);
      expect(service.errorRetryWindowCount, 2);
      fakeNow = fakeNow.add(const Duration(seconds: 90));
      await service.resolveBookmarkMedia(profileId: profileId, postId: 'retry');
      expect(service.errorRetryWindowCount, 0);
      expect(adapter.refreshCallCount, 4);
      expect(
          (await service.resolveAfterMediaLoadError(
            profileId: profileId,
            postId: 'retry',
          ))
              .status,
          SankakuMediaResolutionStatus.refreshed);
    });

    test('clearProfileState removes only the target profile cache and windows',
        () async {
      final adapter = _FakeSankakuAdapter(onRefresh: (postId) async {
        if (postId == 'rate') {
          throw const KitsuNetworkException(code: NetworkErrorCode.rateLimited);
        }
        return RefreshedPostMedia(
            postId: postId,
            thumbnailUrl: 'https://cdn.example.test/$postId.jpg');
      });
      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => adapter,
        now: () => fakeNow,
      );
      for (final id in <int>[profileId, profileId + 1]) {
        await service.resolveAfterMediaLoadError(
            profileId: id, postId: 'retry');
        await service.resolveBookmarkMedia(profileId: id, postId: 'rate');
      }
      service.clearProfileState(profileId);
      expect(service.memoryCacheEntryCount, 1);
      expect(service.errorRetryWindowCount, 1);
      expect(service.rateLimitCooldownCount, 1);
      expect(
          (await service.resolveBookmarkMedia(
            profileId: profileId + 1,
            postId: 'retry',
          ))
              .status,
          SankakuMediaResolutionStatus.cacheHit);
      expect(
          (await service.resolveAfterMediaLoadError(
            profileId: profileId,
            postId: 'retry',
          ))
              .status,
          SankakuMediaResolutionStatus.refreshed);
      expect(
          (await service.resolveAfterMediaLoadError(
            profileId: profileId + 1,
            postId: 'retry',
          ))
              .status,
          SankakuMediaResolutionStatus.retryLimitReached);
    });

    test(
        'clearProfileState cancels pending refreshes without repopulating cache',
        () async {
      final gate = Completer<RefreshedPostMedia>();
      final started = Completer<void>();
      final adapter = _FakeSankakuAdapter(onRefresh: (_) {
        started.complete();
        return gate.future;
      });
      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => adapter,
        now: () => fakeNow,
      );
      final pending = service.resolveBookmarkMedia(
          profileId: profileId, postId: 'pending', forceRefresh: true);
      await started.future;
      service.clearProfileState(profileId);
      expect((await pending).status, SankakuMediaResolutionStatus.networkError);
      gate.complete(const RefreshedPostMedia(
          postId: 'pending',
          thumbnailUrl: 'https://cdn.example.test/pending.jpg'));
      expect(service.memoryCacheEntryCount, 0);
    });

    test('returns valid unexpired cached URL with ZERO API requests', () async {
      final validEpoch = epochAt(const Duration(hours: 2));
      final bookmark = await insertBookmark(
        postId: 'XbayejlPvaG',
        thumbnailUrl:
            'https://s.sankakucomplex.com/preview/1.jpg?e=$validEpoch&m=sig1',
        sampleUrl:
            'https://s.sankakucomplex.com/sample/1.jpg?e=$validEpoch&m=sig2',
        originalUrl:
            'https://s.sankakucomplex.com/file/1.png?e=$validEpoch&m=sig3',
      );

      final fakeAdapter = _FakeSankakuAdapter(
        onRefresh: (_) async => throw StateError('Should not call API'),
      );

      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => fakeAdapter,
        now: () => fakeNow,
      );

      final first = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: bookmark.postId,
        preferredVariant: MediaVariant.thumbnail,
      );
      expect(first.status, SankakuMediaResolutionStatus.cacheHit);
      expect(first.fromCache, isTrue);
      expect(first.isSuccess, isTrue);
      expect(first.thumbnailUrl, bookmark.cachedThumbnailUrl);
      expect(fakeAdapter.refreshCallCount, 0);

      // Second call hits in-memory cache with 0 API calls as well.
      final second = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: bookmark.postId,
        preferredVariant: MediaVariant.sample,
      );
      expect(second.status, SankakuMediaResolutionStatus.cacheHit);
      expect(second.urlFor(MediaVariant.sample), bookmark.cachedSampleUrl);
      expect(fakeAdapter.refreshCallCount, 0);
    });

    test(
        'refreshes expired e=<past> URL once and updates SQLite bookmark IN-PLACE without duplicating',
        () async {
      final expiredEpoch = epochAt(const Duration(minutes: -10));
      final freshEpoch = epochAt(const Duration(hours: 3));

      final originalBookmark = await insertBookmark(
        postId: '123456',
        sourceUrl: 'https://chan.sankakucomplex.com/post/show/123456',
        thumbnailUrl:
            'https://s.sankakucomplex.com/preview/old.jpg?e=$expiredEpoch&m=old1',
        sampleUrl:
            'https://s.sankakucomplex.com/sample/old.jpg?e=$expiredEpoch&m=old2',
        originalUrl:
            'https://s.sankakucomplex.com/file/old.png?e=$expiredEpoch&m=old3',
      );

      // Attach bookmark to a folder to verify folder membership survives refresh.
      final folder = await db.bookmarksDao.upsertFolderByName('Favorites');
      await db.bookmarksDao.addBookmarkToFolder(
        folderId: folder.id,
        bookmarkId: originalBookmark.id,
      );

      final freshThumb =
          'https://s.sankakucomplex.com/preview/new.jpg?e=$freshEpoch&m=new1';
      final freshSample =
          'https://s.sankakucomplex.com/sample/new.jpg?e=$freshEpoch&m=new2';
      final freshOriginal =
          'https://s.sankakucomplex.com/file/new.png?e=$freshEpoch&m=new3';

      final fakeAdapter = _FakeSankakuAdapter(
        onRefresh: (postId) async {
          expect(postId, '123456');
          return RefreshedPostMedia(
            postId: 'TestHash0a1',
            sourceUrl: 'https://chan.sankakucomplex.com/posts/TestHash0a1',
            thumbnailUrl: freshThumb,
            sampleUrl: freshSample,
            originalUrl: freshOriginal,
          );
        },
      );

      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => fakeAdapter,
        now: () => fakeNow,
      );

      final resolved = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: '123456',
      );

      expect(resolved.status, SankakuMediaResolutionStatus.refreshed);
      expect(resolved.postId, '123456');
      expect(resolved.sourceUrl,
          'https://chan.sankakucomplex.com/posts/TestHash0a1');
      expect(resolved.fromCache, isFalse);
      expect(resolved.thumbnailUrl, freshThumb);
      expect(resolved.sampleUrl, freshSample);
      expect(resolved.originalUrl, freshOriginal);
      expect(fakeAdapter.refreshCallCount, 1);

      // Verify SQLite updated IN-PLACE: count == 1, same PK id, folder intact!
      expect(await db.bookmarksDao.countBookmarks(profileId: profileId), 1);
      final updatedRow = await db.bookmarksDao.getBookmarkByProfileAndPostId(
        profileId,
        '123456',
      );
      expect(updatedRow, isNotNull);
      expect(updatedRow!.id, originalBookmark.id);
      expect(updatedRow.postId, originalBookmark.postId);
      expect(updatedRow.sourceUrl, resolved.sourceUrl);
      expect(updatedRow.cachedThumbnailUrl, freshThumb);
      expect(updatedRow.cachedSampleUrl, freshSample);
      expect(updatedRow.cachedOriginalUrl, freshOriginal);

      final inFolder = await db.bookmarksDao.getBookmarksInFolder(folder.id);
      expect(inFolder, hasLength(1));
      expect(inFolder.single.id, originalBookmark.id);

      // Both cache paths retain the upgraded URL without a second API call.
      final memoryHit = await service.resolveBookmarkMedia(
          profileId: profileId, postId: '123456');
      expect(memoryHit.status, SankakuMediaResolutionStatus.cacheHit);
      expect(memoryHit.sourceUrl, resolved.sourceUrl);
      service.clearMemoryCache();
      final dbHit = await service.resolveBookmarkMedia(
          profileId: profileId, postId: '123456');
      expect(dbHit.status, SankakuMediaResolutionStatus.cacheHit);
      expect(dbHit.sourceUrl, resolved.sourceUrl);
      expect(fakeAdapter.refreshCallCount, 1);
    });

    test('source-only updates preserve media and reject empty page URLs',
        () async {
      final bookmark = await insertBookmark(
          postId: '123456',
          sourceUrl: 'https://sankaku.app/posts/123456',
          sampleUrl: 'https://cdn.example.test/synthetic.jpg');
      const canonical = 'https://sankaku.app/posts/TestHash0a1';
      await db.bookmarksDao.updateCachedUrls(
          profileId: profileId, postId: bookmark.postId, sourceUrl: canonical);
      for (final url in <String?>[null, '', '   ']) {
        await db.bookmarksDao.updateCachedUrls(
            profileId: profileId, postId: bookmark.postId, sourceUrl: url);
      }
      final updated = (await db.bookmarksDao.getBookmarkById(bookmark.id))!;
      expect(updated.sourceUrl, canonical);
      expect(updated.cachedSampleUrl, bookmark.cachedSampleUrl);
      expect(updated.postId, bookmark.postId);
      expect(await db.bookmarksDao.countBookmarks(), 1);
    });

    test(
        'coalesces 10 concurrent widget-rebuild calls for same (profileId, postId) into EXACTLY 1 API call',
        () async {
      final expiredEpoch = epochAt(const Duration(minutes: -5));
      final freshEpoch = epochAt(const Duration(hours: 1));
      await insertBookmark(
        postId: 'coalesce-post',
        thumbnailUrl: 'https://s.sankakucomplex.com/old.jpg?e=$expiredEpoch',
      );

      final gate = Completer<RefreshedPostMedia>();
      final fakeAdapter = _FakeSankakuAdapter(
        onRefresh: (_) => gate.future,
      );

      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => fakeAdapter,
        now: () => fakeNow,
      );

      final futures = List<Future<SankakuMediaResolution>>.generate(
        10,
        (_) => service.resolveBookmarkMedia(
          profileId: profileId,
          postId: 'coalesce-post',
        ),
      );

      // Allow all 10 calls to reach the in-flight map.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakeAdapter.refreshCallCount, 1);

      gate.complete(
        RefreshedPostMedia(
          postId: 'coalesce-post',
          thumbnailUrl: 'https://s.sankakucomplex.com/fresh.jpg?e=$freshEpoch',
        ),
      );

      final results = await Future.wait(futures);
      expect(fakeAdapter.refreshCallCount, 1);
      for (final result in results) {
        expect(result.status, SankakuMediaResolutionStatus.refreshed);
        expect(
          result.thumbnailUrl,
          'https://s.sankakucomplex.com/fresh.jpg?e=$freshEpoch',
        );
      }
    });

    test(
        'enforces bounded concurrency queue (6 expired bookmarks with maxConcurrent: 2 never exceeds 2 active)',
        () async {
      final expiredEpoch = epochAt(const Duration(minutes: -1));
      final freshEpoch = epochAt(const Duration(hours: 2));
      for (var i = 1; i <= 6; i++) {
        await insertBookmark(
          postId: 'post-$i',
          thumbnailUrl:
              'https://s.sankakucomplex.com/old-$i.jpg?e=$expiredEpoch',
        );
      }

      var active = 0;
      var peakActive = 0;
      final fakeAdapter = _FakeSankakuAdapter(
        onRefresh: (postId) async {
          active += 1;
          if (active > peakActive) {
            peakActive = active;
          }
          await Future<void>.delayed(const Duration(milliseconds: 25));
          active -= 1;
          return RefreshedPostMedia(
            postId: postId,
            thumbnailUrl:
                'https://s.sankakucomplex.com/$postId.jpg?e=$freshEpoch',
          );
        },
      );

      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => fakeAdapter,
        maxConcurrent: 2,
        now: () => fakeNow,
      );

      final results = await Future.wait(
        List<Future<SankakuMediaResolution>>.generate(
          6,
          (i) => service.resolveBookmarkMedia(
            profileId: profileId,
            postId: 'post-${i + 1}',
          ),
        ),
      );

      expect(fakeAdapter.refreshCallCount, 6);
      expect(peakActive, 2);
      expect(
        results
            .every((r) => r.status == SankakuMediaResolutionStatus.refreshed),
        isTrue,
      );
    });

    test(
        'resolveAfterMediaLoadError on 403/410 refreshes once and blocks infinite retry loop',
        () async {
      final futureEpoch = epochAt(const Duration(hours: 1));
      await insertBookmark(
        postId: 'retry-guard-post',
        thumbnailUrl: 'https://s.sankakucomplex.com/v1.jpg?e=$futureEpoch',
      );

      var version = 1;
      final fakeAdapter = _FakeSankakuAdapter(
        onRefresh: (postId) async {
          version += 1;
          return RefreshedPostMedia(
            postId: postId,
            thumbnailUrl:
                'https://s.sankakucomplex.com/v$version.jpg?e=$futureEpoch',
          );
        },
      );

      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => fakeAdapter,
        mediaErrorRetryWindow: const Duration(minutes: 2),
        maxRefreshesPerErrorWindow: 1,
        now: () => fakeNow,
      );

      // 1st CDN 403 error triggers 1 forced refresh despite non-expired `e=`.
      final first = await service.resolveAfterMediaLoadError(
        profileId: profileId,
        postId: 'retry-guard-post',
        httpStatusCode: 403,
      );
      expect(first.status, SankakuMediaResolutionStatus.refreshed);
      expect(first.thumbnailUrl, contains('v2.jpg'));
      expect(fakeAdapter.refreshCallCount, 1);

      // 2nd CDN 410 error inside the same window is blocked (0 API calls).
      final blocked = await service.resolveAfterMediaLoadError(
        profileId: profileId,
        postId: 'retry-guard-post',
        httpStatusCode: 410,
      );
      expect(blocked.status, SankakuMediaResolutionStatus.retryLimitReached);
      expect(fakeAdapter.refreshCallCount, 1);

      // Advancing clock beyond retry window allows a fresh attempt again.
      fakeNow = fakeNow.add(const Duration(minutes: 3));
      final afterWindow = await service.resolveAfterMediaLoadError(
        profileId: profileId,
        postId: 'retry-guard-post',
        httpStatusCode: 403,
      );
      expect(afterWindow.status, SankakuMediaResolutionStatus.refreshed);
      expect(afterWindow.thumbnailUrl, contains('v3.jpg'));
      expect(fakeAdapter.refreshCallCount, 2);
    });

    test(
        'returns typed errors for 401 auth, 429 rate-limit cooldown, 404 deleted, and network failure while NEVER deleting local bookmarks',
        () async {
      final expiredEpoch = epochAt(const Duration(minutes: -10));
      for (final id in <String>['p-401', 'p-429', 'p-404', 'p-net']) {
        await insertBookmark(
          postId: id,
          thumbnailUrl: 'https://s.sankakucomplex.com/$id.jpg?e=$expiredEpoch',
        );
      }

      final fakeAdapter = _FakeSankakuAdapter(
        onRefresh: (postId) async {
          switch (postId) {
            case 'p-401':
              throw const KitsuNetworkException(
                code: NetworkErrorCode.unauthorized,
                statusCode: 401,
                message: 'Authentication required',
              );
            case 'p-429':
              throw const KitsuNetworkException(
                code: NetworkErrorCode.rateLimited,
                statusCode: 429,
                retryAfter: Duration(seconds: 45),
                message: 'Rate limit exceeded',
              );
            case 'p-404':
              return RefreshedPostMedia(postId: postId, isDeleted: true);
            default:
              throw const KitsuNetworkException(
                code: NetworkErrorCode.timeout,
                message: 'Request timed out',
              );
          }
        },
      );

      final service = SankakuMediaRefreshService(
        bookmarksDao: db.bookmarksDao,
        adapterResolver: (_) async => fakeAdapter,
        now: () => fakeNow,
      );

      final authRes = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: 'p-401',
      );
      expect(authRes.status, SankakuMediaResolutionStatus.authRequired);

      final deletedRes = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: 'p-404',
      );
      expect(
          deletedRes.status, SankakuMediaResolutionStatus.deletedOrUnavailable);

      final netRes = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: 'p-net',
      );
      expect(netRes.status, SankakuMediaResolutionStatus.networkError);

      final rateRes = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: 'p-429',
      );
      expect(rateRes.status, SankakuMediaResolutionStatus.rateLimited);
      expect(rateRes.retryAfter, const Duration(seconds: 45));

      // During active 429 cooldown, subsequent calls do NOT hit the API!
      final callsBeforeCooldownCheck = fakeAdapter.refreshCallCount;
      fakeNow = fakeNow.add(const Duration(seconds: 10));
      final cooledRes = await service.resolveBookmarkMedia(
        profileId: profileId,
        postId: 'p-429',
      );
      expect(cooledRes.status, SankakuMediaResolutionStatus.rateLimited);
      expect(cooledRes.retryAfter, const Duration(seconds: 35));
      expect(fakeAdapter.refreshCallCount, callsBeforeCooldownCheck);

      // All 4 local bookmarks MUST remain intact in SQLite!
      expect(await db.bookmarksDao.countBookmarks(profileId: profileId), 4);
    });

    test(
        'stable cache key ignores signed URL query tokens and isolates profiles and variants',
        () {
      final keyA = SankakuMediaRefreshService.buildStableMediaCacheKey(
        profileId: 1,
        postId: 'XbayejlPvaG',
        variant: MediaVariant.thumbnail,
      );
      final keyA2 = buildStableMediaCacheKey(
        profileId: 1,
        postId: 'XbayejlPvaG',
        variant: MediaVariant.thumbnail,
      );
      final keySample = buildStableMediaCacheKey(
        profileId: 1,
        postId: 'XbayejlPvaG',
        variant: MediaVariant.sample,
      );
      final keyOtherProfile = buildStableMediaCacheKey(
        profileId: 2,
        postId: 'XbayejlPvaG',
        variant: MediaVariant.thumbnail,
      );

      expect(keyA, keyA2);
      expect(keyA, 'kitsu_media:p1:post:XbayejlPvaG:thumbnail');
      expect(keyA, isNot(keySample));
      expect(keyA, isNot(keyOtherProfile));
      expect(keyA, isNot(contains('?')));
      expect(keyA, isNot(contains('e=')));
    });
  });
}
