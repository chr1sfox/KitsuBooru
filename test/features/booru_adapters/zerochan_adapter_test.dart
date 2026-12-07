import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/booru_adapters/zerochan/zerochan_adapter.dart';

typedef _MockFetchHandler = Future<ResponseBody> Function(
  RequestOptions options,
);

class _RecordingHttpClientAdapter implements HttpClientAdapter {
  _RecordingHttpClientAdapter(this._handler);

  final _MockFetchHandler _handler;
  final List<RequestOptions> recordedRequests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    recordedRequests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  group('ZerochanAdapter', () {
    const siteContext = BooruSiteContext(
      serverId: 3,
      profileId: 30,
      apiType: BooruApiType.zerochan,
      baseUrl: 'https://www.zerochan.net',
      authType: AuthType.anonymous,
    );

    test('declares honest capabilities for Zerochan read-only JSON API', () {
      final dio = KitsuHttpClient.createDio(
        httpClientAdapter: _RecordingHttpClientAdapter(
          (_) async => _jsonResponse(<String, dynamic>{}),
        ),
      );
      final adapter = ZerochanAdapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      expect(adapter.apiType, BooruApiType.zerochan);
      expect(adapter.capabilities.paginationMode, BooruPaginationMode.page);
      expect(adapter.capabilities.supportsTagAutocomplete, isFalse);
      expect(adapter.capabilities.supportsTagCategories, isFalse);
      expect(adapter.capabilities.supportsBatchPostLookup, isFalse);
      expect(adapter.capabilities.hasExpiringMediaUrls, isFalse);
      expect(adapter.capabilities.supportsMetatags, isFalse);
      expect(adapter.capabilities.maxPostsPerPage, 250);
      expect(
        adapter.capabilities.supportedSorts,
        <PostSortOrder>{PostSortOrder.newest, PostSortOrder.favorites},
      );
    });

    test('fetches paginated feed with descriptive User-Agent, ?json, p, l, and s params',
        () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.headers['User-Agent'], 'Kitsu/0.1 (Android) - demo_user');
        expect(options.uri.path, '/Hatsune%20Miku,VOCALOID');
        expect(options.uri.queryParameters.containsKey('json'), isTrue);
        expect(options.uri.queryParameters['p'], '2');
        expect(options.uri.queryParameters['l'], '2');
        expect(options.uri.queryParameters['s'], 'fav');

        return _jsonResponse(<String, dynamic>{
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 3793685,
              'primary': 'Hatsune Miku',
              'tags': <String>['Hatsune Miku', 'VOCALOID', 'Female'],
              'width': 1748,
              'height': 2480,
              'fav': 42,
              'source': 'https://example.org/work/1',
              'thumbnail': 'https://s1.zerochan.net/Hatsune.Miku.240.3793685.jpg',
              'large': 'https://s1.zerochan.net/Hatsune.Miku.600.3793685.jpg',
              'full': 'https://static.zerochan.net/Hatsune.Miku.full.3793685.png',
            },
            <String, dynamic>{
              'id': 3793600,
              'tag': 'VOCALOID',
              'tags': <String>['VOCALOID'],
              'width': 1200,
              'height': 800,
              'favs': 15,
              'thumbnail': 'https://s1.zerochan.net/VOCALOID.240.3793600.jpg',
            },
          ],
        });
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = ZerochanAdapter(
        BooruAdapterDependencies(
          siteContext: siteContext,
          dio: dio,
          credentials: const ProfileCredentials(login: 'demo_user'),
        ),
      );

      final result = await adapter.fetchPosts(
        const FeedPageRequest(
          tags: <String>['Hatsune Miku', 'VOCALOID'],
          page: 2,
          limit: 2,
          sortOrder: PostSortOrder.favorites,
        ),
      );

      expect(result.rawPostCount, 2);
      expect(result.rawMinPostId, 3793600);
      expect(result.hasMore, isTrue);
      expect(result.nextPage, 3);
      expect(result.posts, hasLength(2));

      final first = result.posts[0];
      expect(first.postId, '3793685');
      expect(first.numericId, 3793685);
      expect(first.rating, PostRating.unknown);
      expect(first.score, 42);
      expect(first.mediaFormat, 'png');
      expect(first.tags, <String>['Hatsune Miku', 'VOCALOID', 'Female']);
      expect(first.sourceUrl, 'https://www.zerochan.net/3793685');
      expect(first.originalUrl, contains('full.3793685.png'));
    });

    test('fetches single post via /<id>?json and returns null on 404', () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.headers['User-Agent'], contains('Kitsu/0.1'));
        if (options.uri.path == '/3793685') {
          expect(options.uri.queryParameters.containsKey('json'), isTrue);
          return _jsonResponse(<String, dynamic>{
            'id': 3793685,
            'primary': 'Hatsune Miku',
            'tags': <String>['VOCALOID'],
            'width': 1748,
            'height': 2480,
            'hash': '0123456789abcdef0123456789abcdef',
            'small': 'https://s1.zerochan.net/Hatsune.Miku.240.3793685.jpg',
            'medium': 'https://s1.zerochan.net/Hatsune.Miku.600.3793685.jpg',
            'full': 'https://static.zerochan.net/Hatsune.Miku.full.3793685.jpg',
          });
        }
        return _jsonResponse(<String, dynamic>{'error': 'not found'}, statusCode: 404);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = ZerochanAdapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      final post = await adapter.fetchPostById('3793685');
      expect(post, isNotNull);
      expect(post!.postId, '3793685');
      expect(post.md5, '0123456789abcdef0123456789abcdef');
      expect(post.tags, <String>['Hatsune Miku', 'VOCALOID']);
      expect(post.thumbnailUrl, contains('240.3793685.jpg'));
      expect(post.sampleUrl, contains('600.3793685.jpg'));
      expect(post.originalUrl, contains('full.3793685.jpg'));

      final missing = await adapter.fetchPostById('99999999');
      expect(missing, isNull);
    });

    test('autocompleteTags returns empty list with ZERO network requests', () async {
      final httpAdapter = _RecordingHttpClientAdapter(
        (_) async => throw StateError('No network call expected'),
      );
      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = ZerochanAdapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      final tags = await adapter.autocompleteTags('miku');
      expect(tags, isEmpty);
      expect(httpAdapter.recordedRequests, isEmpty);
    });

    test('anonymous profile NEVER attaches leftover cookie credentials', () {
      final authConfig = ZerochanAdapter.buildScopedAuthConfig(
        siteContext: siteContext,
        credentials: const ProfileCredentials(cookie: 'z_session=leftover'),
      );
      expect(authConfig.hasCredentials, isFalse);
      expect(authConfig.allowedHosts, isEmpty);
    });
  });
}
