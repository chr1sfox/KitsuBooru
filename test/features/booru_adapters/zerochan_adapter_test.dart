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

    test('parses string IDs and dimensions in feed and numeric detail payload',
        () async {
      final http = _RecordingHttpClientAdapter((options) async {
        expect(options.headers['User-Agent'], 'Kitsu/1.0 - KitsuClient');
        final item = <String, dynamic>{
          'id': options.uri.path == '/' ? '12345' : 12345,
          'width': '1600',
          'height': '900',
          'md5': '0123456789abcdef0123456789abcdef',
          'tag': 'Synthetic Series',
          'tags': ['Synthetic Series', 'Synthetic Character'],
          'thumbnail': 'https://s3.zerochan.net/240/00/00/12345.avif',
        };
        if (options.uri.path == '/') {
          return _jsonResponse({
            'items': [item]
          });
        }
        item.remove('thumbnail');
        item.remove('tag');
        item['primary'] = 'Synthetic Series';
        item['small'] = 'https://s1.zerochan.net/75/00/00/12345.jpg';
        item['medium'] = 'https://s3.zerochan.net/240/00/00/12345.avif';
        item['large'] = 'https://s1.zerochan.net/Synthetic.600.12345.jpg';
        item['full'] = 'https://static.zerochan.net/Synthetic.full.12345.jpg';
        return _jsonResponse(item);
      });
      final dio = KitsuHttpClient.createDio(httpClientAdapter: http);
      addTearDown(dio.close);
      final adapter = ZerochanAdapter(BooruAdapterDependencies(
        siteContext: siteContext,
        dio: dio,
      ));
      final feed = await adapter.fetchPosts(const FeedPageRequest(limit: 2));
      final post = feed.posts.single;
      expect(post.postId, '12345');
      expect(post.numericId, 12345);
      expect(post.width, 1600);
      expect(post.height, 900);
      expect(post.thumbnailUrl, endsWith('12345.avif'));
      expect(post.tags, ['Synthetic Series', 'Synthetic Character']);
      expect(post.sampleUrl, isNull);
      expect(post.originalUrl, isNull);
      final detail = (await adapter.fetchPostById(post.postId))!;
      expect(detail.tags, post.tags);
      expect(detail.thumbnailUrl, endsWith('12345.jpg'));
      expect(detail.sampleUrl, contains('.600.'));
      expect(detail.originalUrl, contains('.full.'));
    });

    test('builds a non-mobile identity while retaining explicit custom agents',
        () {
      expect(ZerochanAdapter.buildUserAgent(), 'Kitsu/1.0 - KitsuClient');
      expect(ZerochanAdapter.buildUserAgent(username: '  synthetic-user  '),
          'Kitsu/1.0 - synthetic-user');
      expect(ZerochanAdapter.buildUserAgent(customUserAgent: '  Custom/1.0  '),
          'Custom/1.0');
    });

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

    test(
        'fetches paginated feed with descriptive User-Agent, ?json, p, l, and s params',
        () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.headers['User-Agent'], 'Kitsu/1.0 - demo_user');
        expect(options.uri.path, '/Hatsune%20Miku,VOCALOID');
        expect(options.uri.queryParameters.containsKey('json'), isTrue);
        expect(options.uri.queryParameters['p'], '2');
        expect(options.uri.queryParameters['l'], '3');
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
              'thumbnail':
                  'https://s1.zerochan.net/Hatsune.Miku.240.3793685.jpg',
              'large': 'https://s1.zerochan.net/Hatsune.Miku.600.3793685.jpg',
              'full':
                  'https://static.zerochan.net/Hatsune.Miku.full.3793685.png',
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
            <String, dynamic>{'tags': ['Hatsune Miku']},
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
          limit: 3,
          sortOrder: PostSortOrder.favorites,
        ),
      );

      expect(result.rawPostCount, 3);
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

    test('fetches single post via /<id>?json and returns null on 404',
        () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.headers['User-Agent'], 'Kitsu/1.0 - KitsuClient');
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
        return _jsonResponse(<String, dynamic>{'error': 'not found'},
            statusCode: 404);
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

    test('autocompleteTags returns empty list with ZERO network requests',
        () async {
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

    test(
        'recovers embedded items JSON from Zerochan HTTP 500 malformed wrapper and normalizes bare host',
        () async {
      const brokenPayload = '''
{
{
  "items": [
    {
      "id": "4741464",
      "width": "5760",
      "height": "3240",
      "md5": "d7cd30411239526566921faf20e07321",
      "thumbnail": "https://s3.zerochan.net/240/19/12/4741464.avif",
      "tag": "Synthetic {Hero}",
      "tags": ["Original", "Short Hair"]
    }
  ]
}
<p>Trailing HTML error</p>
}
''';
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.host, 'www.zerochan.net');
        return ResponseBody.fromString(
          brokenPayload,
          500,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>[
              'application/json; charset=utf-8'
            ],
          },
        );
      });
      const bareContext = BooruSiteContext(
        serverId: 9,
        profileId: 19,
        apiType: BooruApiType.zerochan,
        baseUrl: 'https://zerochan.net',
        authType: AuthType.anonymous,
      );
      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = ZerochanAdapter(
        BooruAdapterDependencies(siteContext: bareContext, dio: dio),
      );

      final page = await adapter.fetchPosts(const FeedPageRequest(limit: 2));
      expect(page.posts.length, 1);
      expect(page.posts.first.postId, '4741464');
      expect(page.posts.first.tags, contains('Synthetic {Hero}'));
      expect(await adapter.validateCredentials(), isTrue);
    });

    test('still throws serverUnavailable on real HTTP 500 without items',
        () async {
      final httpAdapter = _RecordingHttpClientAdapter(
        (_) async => ResponseBody.fromString(
          '<html><body>Internal Server Error</body></html>',
          500,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/html; charset=utf-8'],
          },
        ),
      );
      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = ZerochanAdapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      await expectLater(
        adapter.fetchPosts(const FeedPageRequest(limit: 2)),
        throwsA(
          isA<KitsuNetworkException>()
              .having((e) => e.code, 'code', NetworkErrorCode.serverUnavailable)
              .having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });
  });
}
