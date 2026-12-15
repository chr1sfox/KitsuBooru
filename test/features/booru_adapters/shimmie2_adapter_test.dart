import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/booru_adapters/shimmie2/shimmie2_adapter.dart';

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

ResponseBody _xmlResponse(String xml, {int statusCode = 200}) {
  return ResponseBody.fromString(
    xml,
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/xml; charset=utf-8'],
    },
  );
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
  group('Shimmie2Adapter', () {
    const siteContext = BooruSiteContext(
      serverId: 4,
      profileId: 40,
      apiType: BooruApiType.shimmie2,
      baseUrl: 'https://rule34.paheal.net',
      authType: AuthType.anonymous,
    );

    test('declares truthful capabilities for Shimmie2 XML API', () {
      final dio = KitsuHttpClient.createDio(
        httpClientAdapter: _RecordingHttpClientAdapter(
          (_) async => _xmlResponse('<posts count="0" offset="0"/>'),
        ),
      );
      final adapter = Shimmie2Adapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      expect(adapter.apiType, BooruApiType.shimmie2);
      expect(adapter.capabilities.paginationMode, BooruPaginationMode.page);
      expect(adapter.capabilities.supportsIdCursorPagination, isFalse);
      expect(adapter.capabilities.hasExpiringMediaUrls, isFalse);
      expect(adapter.capabilities.supportsTagCategories, isFalse);
      expect(adapter.capabilities.supportsBatchPostLookup, isFalse);
      expect(adapter.capabilities.maxPostsPerPage, 100);
      expect(
        adapter.buildPostPageUrl('555123'),
        'https://rule34.paheal.net/post/view/555123',
      );
    });

    test('parses verified /api/danbooru/find_posts XML with <tag .../> and <post .../> elements, entities, and relative URLs',
        () async {
      const sampleXml = '''
<?xml version="1.0" encoding="UTF-8"?>
<posts count="120" offset="0">
  <tag id="555123"
       md5="aabbccddeeff00112233445566778899"
       file_name="555123 - art.png"
       file_url="/_images/aabbccddeeff00112233445566778899/555123.png"
       preview_url="//thumbs.rule34.paheal.net/_thumbs/aabbcc/thumb.jpg"
       width="1600"
       height="1200"
       rating="e"
       score="12"
       date="2025-11-01 10:20:30"
       source="https://example.org/p?a=1&amp;b=2"
       tags="fox_girl rock&amp;roll high_res"
       author="uploader_a" />
  <post id="555120"
        md5="11223344556677889900aabbccddeeff"
        file_url="https://iris.paheal.net/_images/112233/clip.mp4"
        preview_url="https://thumbs.rule34.paheal.net/_thumbs/112233/thumb.jpg"
        width="1280"
        height="720"
        file_ext="mp4"
        rating="s"
        tags="animated video" />
  <post id="0" />
</posts>
''';

      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.path, '/api/danbooru/find_posts');
        expect(options.uri.queryParameters['tags'], 'fox_girl');
        expect(options.uri.queryParameters['limit'], '20');
        expect(options.uri.queryParameters['page'], '1');
        return _xmlResponse(sampleXml);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = Shimmie2Adapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      final page = await adapter.fetchPosts(
        const FeedPageRequest(
          tags: <String>['fox_girl'],
          page: 1,
          limit: 20,
        ),
      );

      expect(page.rawPostCount, 3);
      expect(page.rawMinPostId, 555120);
      expect(page.hasMore, isTrue); // offset 0 + 3 < count 120
      expect(page.nextPage, 2);
      expect(page.posts, hasLength(2));

      final first = page.posts[0];
      expect(first.postId, '555123');
      expect(first.numericId, 555123);
      expect(first.rating, PostRating.explicit);
      expect(first.score, 12);
      expect(first.mediaFormat, 'png');
      expect(first.isVideo, isFalse);
      expect(first.realSourceUrl, 'https://example.org/p?a=1&b=2');
      expect(first.tags, <String>['fox_girl', 'rock&roll', 'high_res']);
      expect(
        first.originalUrl,
        'https://rule34.paheal.net/_images/aabbccddeeff00112233445566778899/555123.png',
      );
      expect(
        first.thumbnailUrl,
        'https://thumbs.rule34.paheal.net/_thumbs/aabbcc/thumb.jpg',
      );
      expect(first.createdAt, DateTime.utc(2025, 11, 1, 10, 20, 30));

      final second = page.posts[1];
      expect(second.postId, '555120');
      expect(second.rating, PostRating.general);
      expect(second.mediaFormat, 'mp4');
      expect(second.isVideo, isTrue);
      expect(second.isAnimated, isTrue);
    });

    test('fetches single post by id via /api/danbooru/find_posts?id=<id> and returns null when empty',
        () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.path, '/api/danbooru/find_posts');
        if (options.uri.queryParameters['id'] == '555123') {
          return _xmlResponse(
            '<posts count="1" offset="0">'
            '<tag id="555123" file_url="https://rule34.paheal.net/_images/a/1.jpg" width="800" height="600" tags="solo"/>'
            '</posts>',
          );
        }
        return _xmlResponse('<posts count="0" offset="0"/>');
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = Shimmie2Adapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      final found = await adapter.fetchPostById('555123');
      expect(found, isNotNull);
      expect(found!.postId, '555123');
      expect(found.mediaFormat, 'jpg');

      final missing = await adapter.fetchPostById('999999');
      expect(missing, isNull);
    });

    test('throws KitsuNetworkException(invalidResponse) on malformed XML', () async {
      final httpAdapter = _RecordingHttpClientAdapter(
        (_) async => _xmlResponse('<html>Not XML posts</html>'),
      );
      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = Shimmie2Adapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      await expectLater(
        () => adapter.fetchPosts(const FeedPageRequest()),
        throwsA(
          isA<KitsuNetworkException>().having(
            (e) => e.code,
            'code',
            NetworkErrorCode.invalidResponse,
          ),
        ),
      );
    });

    test('parses /api/internal/autocomplete map & list formats and returns [] on 404',
        () async {
      var mode = 'map';
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.path, '/api/internal/autocomplete');
        expect(options.uri.queryParameters['s'], 'fox');
        if (mode == 'map') {
          return _jsonResponse(<String, dynamic>{
            'fox  girl': 2500,
            'fox_ears': 1200,
          });
        }
        if (mode == 'list') {
          return _jsonResponse(<Object>[
            <String, dynamic>{'name': 'fox\t tail', 'count': 900, 'old': 'foxtail'},
            'fox  ears',
          ]);
        }
        return _jsonResponse(<String, dynamic>{'error': 'disabled'}, statusCode: 404);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = Shimmie2Adapter(
        BooruAdapterDependencies(siteContext: siteContext, dio: dio),
      );

      final fromMap = await adapter.autocompleteTags('fox');
      expect(fromMap, hasLength(2));
      expect(fromMap[0].name, 'fox_girl');
      expect(fromMap[0].postCount, 2500);

      mode = 'list';
      final fromList = await adapter.autocompleteTags('fox');
      expect(fromList.map((tag) => tag.name), ['fox_tail', 'fox_ears']);
      expect(fromList[0].name, 'fox_tail');
      expect(fromList[0].postCount, 900);
      expect(fromList[0].antecedentName, 'foxtail');

      mode = '404';
      final on404 = await adapter.autocompleteTags('fox');
      expect(on404, isEmpty);
    });

    test('anonymous profile NEVER attaches leftover cookie credentials', () {
      final authConfig = Shimmie2Adapter.buildScopedAuthConfig(
        siteContext: siteContext,
        credentials: const ProfileCredentials(cookie: 'shm_session=leftover'),
      );
      expect(authConfig.hasCredentials, isFalse);
      expect(authConfig.allowedHosts, isEmpty);
    });
  });
}
