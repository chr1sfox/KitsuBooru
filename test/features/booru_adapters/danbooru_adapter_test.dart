import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/booru_adapters/danbooru/danbooru.dart';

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
  test('cookie authentication excludes leftover Basic credentials', () async {
    const site = BooruSiteContext(
      serverId: 1, profileId: 1, apiType: BooruApiType.danbooru,
      baseUrl: 'https://danbooru.example.test', authType: AuthType.cookie,
    );
    const credentials = ProfileCredentials(
      login: 'synthetic_user', apiKey: 'synthetic_key', cookie: 'session=synthetic',
    );
    final http = _RecordingAdapter((_) async => _jsonResponse([]));
    final dio = KitsuHttpClient.createDio(
      authConfig: DanbooruAdapter.buildAuthConfig(site, credentials),
      httpClientAdapter: http,
    );
    await dio.get<dynamic>('https://danbooru.example.test/posts.json');
    expect(http.requests.single.headers['Authorization'], isNull);
    expect(http.requests.single.headers['Cookie'], 'session=synthetic');
  });

  group('DanbooruAdapter', () {
    const context = BooruSiteContext(
      serverId: 1,
      profileId: 10,
      apiType: BooruApiType.danbooru,
      baseUrl: 'https://danbooru.donmai.us',
      authType: AuthType.apiKey,
      secureStorageKey: 'kitsu.profile.danbooru.creds',
    );

    const creds = ProfileCredentials(
      login: 'synthetic_user',
      apiKey: 'synthetic-api-key-999',
    );

    test('parses posts, tag categories, media_asset fallback, deleted items, and keyset page=b<id>', () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 8000500,
            'created_at': '2025-11-12T10:20:30.000-05:00',
            'md5': '11112222333344445555666677778888',
            'rating': 's',
            'score': 120,
            'source': 'https://pixiv.example/artworks/999',
            'image_width': 2000,
            'image_height': 3000,
            'file_ext': 'png',
            'file_url': 'https://cdn.donmai.us/original/11/22/8000500.png',
            'large_file_url': 'https://cdn.donmai.us/sample/11/22/sample-8000500.jpg',
            'preview_file_url': 'https://cdn.donmai.us/180x180/11/22/8000500.jpg',
            'tag_string': 'artist_a series_b char_c 1girl highres',
            'tag_string_artist': 'artist_a',
            'tag_string_copyright': 'series_b',
            'tag_string_character': 'char_c',
            'tag_string_general': '1girl',
            'tag_string_meta': 'highres',
            'parent_id': 8000100,
            'has_children': true,
            'is_deleted': false,
          },
          <String, dynamic>{
            // Fallback to media_asset.variants when top-level file_url is absent
            'id': 8000499,
            'rating': 'g',
            'score': 14,
            'image_width': 1000,
            'image_height': 1000,
            'file_ext': 'mp4',
            'media_asset': <String, dynamic>{
              'variants': <Map<String, dynamic>>[
                <String, dynamic>{
                  'type': '360x360',
                  'url': 'https://cdn.donmai.us/360x360/8000499.webp',
                },
                <String, dynamic>{
                  'type': 'sample',
                  'url': 'https://cdn.donmai.us/sample/8000499.mp4',
                },
                <String, dynamic>{
                  'type': 'original',
                  'url': 'https://cdn.donmai.us/original/8000499.mp4',
                },
              ],
            },
            'tag_string_general': 'scenery',
            'is_deleted': false,
          },
          <String, dynamic>{
            // Deleted post: excluded from visible posts, STILL contributes to rawMinPostId & rawPostCount
            'id': 8000490,
            'rating': 'e',
            'is_deleted': true,
          },
        ]);
      });

      final authConfig = DanbooruAdapter.buildAuthConfig(context, creds);
      final dio = KitsuHttpClient.createDio(
        authConfig: authConfig,
        httpClientAdapter: mockHttp,
      );
      final adapter = DanbooruAdapter.fromDependencies(
        BooruAdapterDependencies(
          siteContext: context,
          dio: dio,
          credentials: creds,
        ),
      );

      expect(adapter.capabilities.maxTagsPerQueryAnonymous, 2);
      expect(adapter.capabilities.maxPostsPerPage, 200);
      expect(adapter.capabilities.supportsBatchPostLookup, isTrue);

      final result = await adapter.fetchPosts(
        const FeedPageRequest(
          tags: <String>['1girl'],
          cursor: '8000600',
          limit: 3,
        ),
      );

      final sent = mockHttp.requests.single;
      final expectedBasic = base64Encode(utf8.encode('synthetic_user:synthetic-api-key-999'));
      expect(sent.headers['Authorization'], 'Basic $expectedBasic');
      expect(sent.uri.path, '/posts.json');
      expect(sent.uri.queryParameters['page'], 'b8000600');
      expect(sent.uri.queryParameters['tags'], '1girl');
      expect(sent.uri.queryParameters['limit'], '3');

      expect(result.rawPostCount, 3);
      expect(result.rawMinPostId, 8000490);
      expect(result.nextCursor, '8000490');
      expect(result.hasMore, isTrue);
      expect(result.posts, hasLength(2));

      final p1 = result.posts[0];
      expect(p1.postId, '8000500');
      expect(p1.rating, PostRating.sensitive);
      expect(p1.tagCategories['artist_a'], TagCategory.artist);
      expect(p1.tagCategories['series_b'], TagCategory.copyright);
      expect(p1.tagCategories['char_c'], TagCategory.character);
      expect(p1.tagCategories['1girl'], TagCategory.general);
      expect(p1.tagCategories['highres'], TagCategory.meta);
      expect(p1.parentId, '8000100');
      expect(p1.hasChildren, isTrue);
      expect(p1.sourceUrl, 'https://danbooru.donmai.us/posts/8000500');

      final p2 = result.posts[1];
      expect(p2.postId, '8000499');
      expect(p2.rating, PostRating.general);
      expect(p2.thumbnailUrl, 'https://cdn.donmai.us/360x360/8000499.webp');
      expect(p2.sampleUrl, 'https://cdn.donmai.us/sample/8000499.mp4');
      expect(p2.originalUrl, 'https://cdn.donmai.us/original/8000499.mp4');
      expect(p2.isVideo, isTrue);
      expect(p2.isAnimated, isTrue);
    });

    test('prefers crisp grid variants while preserving the viewer sample',
        () async {
      for (final variantTypes in <List<String>>[
        ['180x180', '360x360', '720x720', 'sample'],
        ['180x180', '360x360', 'sample'],
        ['180x180', 'sample'],
        [],
      ]) {
        final mockHttp = _RecordingAdapter((_) async => _jsonResponse({
              'id': 42,
              'preview_file_url': '//cdn.example.test/preview.jpg',
              'large_file_url': '//cdn.example.test/viewer.jpg',
              'file_url': '//cdn.example.test/original.png',
              'media_asset': {
                'variants': [
                  for (final type in variantTypes)
                    {'type': type, 'url': '//cdn.example.test/$type.webp'},
                ],
              },
            }));
        final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
        final adapter = DanbooruAdapter(siteContext: context, dio: dio);
        final post = (await adapter.fetchPostById('42'))!;
        final expectedThumbnail = variantTypes.contains('720x720')
            ? '720x720.webp'
            : variantTypes.contains('360x360')
                ? '360x360.webp'
                : 'preview.jpg';
        expect(post.thumbnailUrl, 'https://cdn.example.test/$expectedThumbnail');
        expect(post.sampleUrl, 'https://cdn.example.test/viewer.jpg');
        expect(post.originalUrl, 'https://cdn.example.test/original.png');
      }
    });

    test('supports batch lookup fetchPostsByIds preserving order and fetchPostById 404 -> null', () async {
      final mockHttp = _RecordingAdapter((options) async {
        if (options.uri.path == '/posts/404.json') {
          return _jsonResponse(<String, dynamic>{'success': false}, statusCode: 404);
        }
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 200,
            'file_url': 'https://cdn.donmai.us/original/200.jpg',
            'rating': 'g',
          },
          <String, dynamic>{
            'id': 100,
            'file_url': 'https://cdn.donmai.us/original/100.jpg',
            'rating': 'q',
          },
        ]);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = DanbooruAdapter(siteContext: context, dio: dio);

      expect(await adapter.fetchPostById('404'), isNull);

      final batch = await adapter.fetchPostsByIds(<String>['100', '200', '100']);
      expect(mockHttp.requests.last.uri.queryParameters['tags'], 'id:100,200');
      expect(batch.map((p) => p.postId), <String>['100', '200']);
    });

    test('parses autocomplete.json suggestions including antecedent and category', () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'tag-word',
            'label': 'kitsune',
            'value': 'fox_girl',
            'category': 0,
            'post_count': 88000,
            'antecedent': 'kitsune',
          },
          <String, dynamic>{
            'type': 'tag',
            'label': 'artist\t demo',
            'category': 1,
            'post_count': 412,
          },
        ]);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = DanbooruAdapter(siteContext: context, dio: dio);

      final list = await adapter.autocompleteTags('kit', limit: 15);
      final sent = mockHttp.requests.single;
      expect(sent.uri.path, '/autocomplete.json');
      expect(sent.uri.queryParameters['search[query]'], 'kit');
      expect(sent.uri.queryParameters['search[type]'], 'tag_query');

      expect(list, hasLength(2));
      expect(list[0].name, 'fox_girl');
      expect(list[0].postCount, 88000);
      expect(list[0].category, TagCategory.general);
      expect(list[0].antecedentName, 'kitsune');
      expect(list[1].name, 'artist_demo');
      expect(list[1].category, TagCategory.artist);
    });

    test('validateCredentials uses /profile.json and handles valid, anonymous fallback, and 401', () async {
      var mode = 'valid';
      final mockHttp = _RecordingAdapter((options) async {
        expect(options.uri.path, '/profile.json');
        switch (mode) {
          case 'valid':
            return _jsonResponse(<String, dynamic>{
              'id': 42,
              'name': 'synthetic_user',
              'is_banned': false,
            });
          case 'anon_fallback':
            return _jsonResponse(<String, dynamic>{
              'id': null,
              'name': 'Anonymous',
            });
          default:
            return _jsonResponse(<String, dynamic>{'success': false}, statusCode: 401);
        }
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: DanbooruAdapter.buildAuthConfig(context, creds),
        httpClientAdapter: mockHttp,
      );
      final adapter = DanbooruAdapter(siteContext: context, dio: dio);

      expect(await adapter.validateCredentials(), isTrue);

      mode = 'anon_fallback';
      expect(await adapter.validateCredentials(), isFalse);

      mode = 'unauthorized';
      expect(await adapter.validateCredentials(), isFalse);
    });

    test('auth header is NEVER leaked to foreign host via DomainScopedAuthInterceptor', () async {
      final mockHttp = _RecordingAdapter(
        (options) async => _jsonResponse(<String, dynamic>{'ok': true}),
      );

      final dio = KitsuHttpClient.createDio(
        authConfig: DanbooruAdapter.buildAuthConfig(context, creds),
        httpClientAdapter: mockHttp,
      );

      await dio.get<dynamic>('https://cdn.donmai.us/original/test.jpg');
      expect(mockHttp.requests.single.headers.containsKey('Authorization'), isFalse);
    });
  });
}
