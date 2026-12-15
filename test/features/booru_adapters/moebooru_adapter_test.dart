import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/booru_adapters/moebooru/moebooru.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  test('cookie authentication excludes leftover hash credentials', () async {
    const site = BooruSiteContext(
      serverId: 1, profileId: 1, apiType: BooruApiType.moebooru,
      baseUrl: 'https://moe.example.test', authType: AuthType.cookie,
    );
    const credentials = ProfileCredentials(
      login: 'synthetic_user', passHash: 'synthetic_hash', cookie: 'session=synthetic',
    );
    final http = _RecordingAdapter((_) async => _jsonResponse([]));
    final dio = KitsuHttpClient.createDio(
      authConfig: MoebooruAdapter.buildAuthConfig(site, credentials),
      httpClientAdapter: http,
    );
    await dio.get<dynamic>('https://moe.example.test/post.json');
    expect(http.requests.single.uri.queryParameters, isNot(contains('login')));
    expect(http.requests.single.uri.queryParameters, isNot(contains('password_hash')));
    expect(http.requests.single.headers['Cookie'], 'session=synthetic');
  });

  for (final authType in [AuthType.passHash, AuthType.cookie]) {
    test('validates $authType against dmail and recognizes rejection', () async {
      final site = BooruSiteContext(
        serverId: 1, profileId: 1, apiType: BooruApiType.moebooru,
        baseUrl: 'https://moe.example.test', authType: authType,
      );
      var response = _jsonResponse([]);
      final http = _RecordingAdapter((_) async => response);
      final dio = KitsuHttpClient.createDio(httpClientAdapter: http);
      final adapter = MoebooruAdapter(siteContext: site, dio: dio);
      expect(await adapter.validateCredentials(), isTrue);
      response = _jsonResponse({'success': true});
      expect(await adapter.validateCredentials(), isTrue);
      response = _jsonResponse({'success': false});
      expect(await adapter.validateCredentials(), isFalse);
      response = _jsonResponse({'success': false}, statusCode: 403);
      expect(await adapter.validateCredentials(), isFalse);
      for (final request in http.requests) {
        expect(request.uri.path, '/dmail.json');
        expect(request.uri.queryParameters, isEmpty);
      }
    });
  }

  test('anonymous validation requests public posts', () async {
    const site = BooruSiteContext(
      serverId: 1, profileId: 1, apiType: BooruApiType.moebooru,
      baseUrl: 'https://moe.example.test', authType: AuthType.anonymous,
    );
    final http = _RecordingAdapter((_) async => _jsonResponse([]));
    final dio = KitsuHttpClient.createDio(httpClientAdapter: http);
    expect(await MoebooruAdapter(siteContext: site, dio: dio).validateCredentials(), isTrue);
    expect(http.requests.single.uri.path, '/post.json');
    expect(http.requests.single.uri.queryParameters, {'limit': '1'});
  });

  group('MoebooruAdapter', () {
    const context = BooruSiteContext(
      serverId: 3,
      profileId: 30,
      apiType: BooruApiType.moebooru,
      baseUrl: 'https://yande.re',
      authType: AuthType.passHash,
      secureStorageKey: 'kitsu.profile.moebooru.creds',
    );

    const creds = ProfileCredentials(
      login: 'moe_user',
      passHash: '0123456789abcdef0123456789abcdef01234567',
    );

    test('parses /post.json array, unix created_at, protocol-relative URLs, and domain-scoped login+password_hash', () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1150002,
            'tags': 'landscape sunset clouds',
            'created_at': 1731248591,
            'md5': 'fedcba9876543210fedcba9876543210',
            'source': 'https://artist.example/work/55',
            'score': 33,
            'rating': 's',
            'status': 'active',
            'width': 3840,
            'height': 2160,
            'file_ext': 'png',
            'file_url': 'https://files.yande.re/image/fedcba/1150002.png',
            'sample_url': '//files.yande.re/sample/fedcba/1150002.jpg',
            'preview_url': '/data/preview/fe/dc/1150002.jpg',
            'parent_id': 1150000,
            'has_children': true,
          },
          <String, dynamic>{
            'id': 1150001,
            'tags': 'removed',
            'status': 'deleted',
            'file_url': 'https://files.yande.re/image/deleted.jpg',
          },
        ]);
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: MoebooruAdapter.buildAuthConfig(context, creds),
        httpClientAdapter: mockHttp,
      );
      final adapter = MoebooruAdapter.fromDependencies(
        BooruAdapterDependencies(
          siteContext: context,
          dio: dio,
          credentials: creds,
        ),
      );

      expect(adapter.capabilities.paginationMode, BooruPaginationMode.page);
      expect(adapter.capabilities.supportsIdCursorPagination, isFalse);

      final result = await adapter.fetchPosts(
        const FeedPageRequest(
          tags: <String>['landscape'],
          page: 2,
          limit: 2,
          sortOrder: PostSortOrder.score,
        ),
      );

      final sent = mockHttp.requests.single;
      expect(sent.uri.path, '/post.json');
      expect(sent.uri.queryParameters['page'], '2');
      expect(sent.uri.queryParameters['limit'], '2');
      expect(sent.uri.queryParameters['tags'], 'landscape order:score');
      expect(sent.uri.queryParameters['login'], 'moe_user');
      expect(
        sent.uri.queryParameters['password_hash'],
        '0123456789abcdef0123456789abcdef01234567',
      );

      expect(result.rawPostCount, 2);
      expect(result.rawMinPostId, 1150001);
      expect(result.nextPage, 3);
      expect(result.hasMore, isTrue);
      expect(result.posts, hasLength(1));

      final p = result.posts.single;
      expect(p.postId, '1150002');
      expect(p.rating, PostRating.general);
      expect(p.sampleUrl, 'https://files.yande.re/sample/fedcba/1150002.jpg');
      expect(p.thumbnailUrl, 'https://yande.re/data/preview/fe/dc/1150002.jpg');
      expect(p.createdAt, DateTime.fromMillisecondsSinceEpoch(1731248591 * 1000, isUtc: true));
      expect(p.parentId, '1150000');
      expect(p.hasChildren, isTrue);
      expect(p.sourceUrl, 'https://yande.re/post/show/1150002');
    });

    test('fetches single post by id:<id> and parses /tag.json autocomplete', () async {
      final mockHttp = _RecordingAdapter((options) async {
        if (options.uri.path == '/tag.json') {
          return _jsonResponse(<Map<String, dynamic>>[
            <String, dynamic>{
              'id': 5,
              'name': 'landscape',
              'count': 9500,
              'type': 0,
            },
            <String, dynamic>{
              'id': 6,
              'name': 'circle\t demo',
              'count': 300,
              'type': 5,
            },
          ]);
        }
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 555,
            'tags': 'solo',
            'file_url': 'https://files.yande.re/image/555.jpg',
            'rating': 'e',
          },
        ]);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = MoebooruAdapter(siteContext: context, dio: dio);

      final single = await adapter.fetchPostById('555');
      expect(mockHttp.requests.first.uri.queryParameters['tags'], 'id:555');
      expect(single?.postId, '555');
      expect(single?.rating, PostRating.explicit);

      final tags = await adapter.autocompleteTags('land', limit: 10);
      expect(mockHttp.requests.last.uri.path, '/tag.json');
      expect(mockHttp.requests.last.uri.queryParameters['name'], 'land*');
      expect(mockHttp.requests.last.uri.queryParameters['order'], 'count');
      expect(tags, hasLength(2));
      expect(tags[0].name, 'landscape');
      expect(tags[0].postCount, 9500);
      expect(tags[0].category, TagCategory.general);
      expect(tags[1].name, 'circle_demo');
      expect(tags[1].category, TagCategory.studio);
    });

    test('NEVER leaks login/password_hash to foreign CDN host and handles auth rejection', () async {
      final mockHttp = _RecordingAdapter((options) async {
        if (options.uri.host == 'files.yande.re') {
          return _jsonResponse(<String, dynamic>{'ok': true});
        }
        return _jsonResponse(
          <String, dynamic>{'success': false, 'reason': 'Access denied'},
          statusCode: 403,
        );
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: MoebooruAdapter.buildAuthConfig(context, creds),
        httpClientAdapter: mockHttp,
      );
      final adapter = MoebooruAdapter(siteContext: context, dio: dio);

      await dio.get<dynamic>('https://files.yande.re/image/test.jpg');
      expect(mockHttp.requests.first.uri.queryParameters.containsKey('login'), isFalse);
      expect(
        mockHttp.requests.first.uri.queryParameters.containsKey('password_hash'),
        isFalse,
      );

      expect(await adapter.validateCredentials(), isFalse);
    });

    test(
        'parses api_version=2 include_tags=1 envelope and populates tagCategories directly',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        expect(options.uri.path, '/post.json');
        expect(options.uri.queryParameters['api_version'], '2');
        expect(options.uri.queryParameters['include_tags'], '1');
        return _jsonResponse(<String, dynamic>{
          'posts': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 1273876,
              'tags':
                  'artist_demo char_demo series_demo circle_demo jpeg_artifacts solo',
              'created_at': 1796627766,
              'file_url': 'https://files.yande.re/image/1273876.jpg',
              'rating': 's',
              'status': 'active',
            },
          ],
          'tags': <String, dynamic>{
            'artist_demo': 'artist',
            'char_demo': 'character',
            'series_demo': 'copyright',
            'circle_demo': 'circle',
            'jpeg_artifacts': 'faults',
            'solo': 'general',
          },
        });
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      addTearDown(dio.close);
      final adapter = MoebooruAdapter(siteContext: context, dio: dio);
      expect(adapter.capabilities.supportsTagCategories, isTrue);

      final feed = await adapter.fetchPosts(const FeedPageRequest(limit: 1));
      expect(feed.posts, hasLength(1));
      expect(feed.posts.single.tagCategories, <String, TagCategory>{
        'artist_demo': TagCategory.artist,
        'char_demo': TagCategory.character,
        'series_demo': TagCategory.copyright,
        'circle_demo': TagCategory.studio,
        'jpeg_artifacts': TagCategory.meta,
        'solo': TagCategory.general,
      });

      final single = await adapter.fetchPostById('1273876');
      expect(single?.tagCategories['artist_demo'], TagCategory.artist);
      expect(single?.tagCategories['series_demo'], TagCategory.copyright);
    });
  });
}
