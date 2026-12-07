import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/booru_adapters/e621/e621.dart';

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
  for (final inherited in [
    null,
    KitsuHttpClient.defaultUserAgent,
    'Custom/2.0'
  ]) {
    test(
        'e926 replaces inherited generic UA but preserves custom UA: $inherited',
        () async {
      final http = _RecordingAdapter((_) async => _jsonResponse({'posts': []}));
      final dio = Dio(BaseOptions(headers: {
        if (inherited != null) 'user-agent': inherited,
      }));
      dio.httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = E621Adapter(
        siteContext: const BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: BooruApiType.e621,
          baseUrl: 'https://e926.net',
          authType: AuthType.apiKey,
        ),
        dio: dio,
        credentials: const ProfileCredentials(
            login: 'synthetic-user', apiKey: 'synthetic-key'),
      );
      await adapter.fetchPosts(const FeedPageRequest());
      final headers = http.requests.single.headers;
      final userAgents =
          headers.entries.where((e) => e.key.toLowerCase() == 'user-agent');
      expect(userAgents, hasLength(1));
      expect(
          userAgents.single.value,
          inherited == 'Custom/2.0'
              ? inherited
              : 'Kitsu/1.0 (by synthetic-user on e621)');
    });
  }

  test('anonymous e621 identity excludes leftover account credentials',
      () async {
    final http = _RecordingAdapter((_) async => _jsonResponse({'posts': []}));
    final dio = KitsuHttpClient.createDio(httpClientAdapter: http);
    addTearDown(dio.close);
    final adapter = E621Adapter.fromDependencies(BooruAdapterDependencies(
      siteContext: const BooruSiteContext(
        serverId: 1,
        profileId: 1,
        apiType: BooruApiType.e621,
        baseUrl: 'https://e621.net',
        authType: AuthType.anonymous,
      ),
      dio: dio,
      credentials: const ProfileCredentials(
          login: 'synthetic-user', apiKey: 'synthetic-key'),
    ));
    await adapter.fetchPosts(const FeedPageRequest());
    expect(
        http.requests.single.headers['User-Agent'], 'Kitsu/1.0 (KitsuClient)');
    expect(http.requests.single.headers, isNot(contains('Authorization')));
    expect(await adapter.fetchAccountBlacklist(), isEmpty);
    expect(http.requests, hasLength(1));
  });

  group('E621Adapter', () {
    const context = BooruSiteContext(
      serverId: 2,
      profileId: 20,
      apiType: BooruApiType.e621,
      baseUrl: 'https://e621.net',
      authType: AuthType.apiKey,
      secureStorageKey: 'kitsu.profile.e621.creds',
    );

    const creds = ProfileCredentials(
      login: 'fox_tester',
      apiKey: 'synthetic-e621-key-123',
    );

    test(
        'parses nested file/preview/sample/score/tags/relationships/flags and sends Basic Auth + User-Agent',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<String, dynamic>{
          'posts': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 4500100,
              'created_at': '2025-10-01T12:00:00.000-04:00',
              'file': <String, dynamic>{
                'width': 1600,
                'height': 1200,
                'ext': 'webm',
                'md5': 'abcdef0123456789abcdef0123456789',
                'url': 'https://static1.e621.net/data/ab/cd/4500100.webm',
              },
              'preview': <String, dynamic>{
                'url':
                    'https://static1.e621.net/data/preview/ab/cd/4500100.jpg',
              },
              'sample': <String, dynamic>{
                'has': true,
                'url': 'https://static1.e621.net/data/sample/ab/cd/4500100.jpg',
              },
              'score': <String, dynamic>{'up': 80, 'down': -5, 'total': 75},
              'rating': 's',
              'tags': <String, dynamic>{
                'general': <String>['solo', 'forest'],
                'artist': <String>['artist_fox'],
                'character': <String>['kitsu_chan'],
                'copyright': <String>['original'],
                'species': <String>['canid', 'fox'],
                'meta': <String>['hi_res'],
                'lore': <String>['folklore_(lore)'],
              },
              'relationships': <String, dynamic>{
                'parent_id': 4500001,
                'has_children': true,
              },
              'flags': <String, dynamic>{'deleted': false},
              'sources': <String>['https://artist.example/post/1'],
            },
            <String, dynamic>{
              'id': 4500090,
              'file': <String, dynamic>{'url': null},
              'preview': <String, dynamic>{'url': null},
              'sample': <String, dynamic>{'url': null},
              'flags': <String, dynamic>{'deleted': true},
            },
          ],
        });
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: E621Adapter.buildAuthConfig(context, creds),
        httpClientAdapter: mockHttp,
      );
      final adapter = E621Adapter.fromDependencies(
        BooruAdapterDependencies(
          siteContext: context,
          dio: dio,
          credentials: creds,
        ),
      );

      final result = await adapter.fetchPosts(
        const FeedPageRequest(
          tags: <String>['fox'],
          cursor: '4500200',
          limit: 2,
        ),
      );

      final sent = mockHttp.requests.single;
      final expectedBasic =
          base64Encode(utf8.encode('fox_tester:synthetic-e621-key-123'));
      expect(sent.headers['Authorization'], 'Basic $expectedBasic');
      expect(sent.headers['User-Agent'], 'Kitsu/1.0 (by fox_tester on e621)');
      expect(sent.uri.queryParameters['page'], 'b4500200');

      expect(result.rawPostCount, 2);
      expect(result.rawMinPostId, 4500090);
      expect(result.nextCursor, '4500090');
      expect(result.hasMore, isTrue);
      expect(result.posts, hasLength(1));

      final p = result.posts.single;
      expect(p.postId, '4500100');
      expect(p.rating, PostRating.general);
      expect(p.score, 75);
      expect(p.mediaFormat, 'webm');
      expect(p.isVideo, isTrue);
      expect(p.isAnimated, isTrue);
      expect(p.parentId, '4500001');
      expect(p.hasChildren, isTrue);
      expect(p.realSourceUrl, 'https://artist.example/post/1');
      expect(p.tagCategories['artist_fox'], TagCategory.artist);
      expect(p.tagCategories['fox'], TagCategory.species);
      expect(p.tagCategories['folklore_(lore)'], TagCategory.lore);
      expect(p.tagCategories['hi_res'], TagCategory.meta);
      expect(p.sourceUrl, 'https://e621.net/posts/4500100');
    });

    test(
        'autocompleteTags handles <3 char prefix gracefully without hitting network and parses >=3 char response',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'name': 'fox',
            'post_count': 250000,
            'category': 5,
            'antecedent_name': 'vulpes',
          },
          <String, dynamic>{
            'id': 2,
            'name': 'fox_lore',
            'post_count': 120,
            'category': 8,
          },
        ]);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = E621Adapter(siteContext: context, dio: dio);

      // < 3 characters -> immediate empty list, 0 network requests!
      final short = await adapter.autocompleteTags('fo');
      expect(short, isEmpty);
      expect(mockHttp.requests, isEmpty);

      // >= 3 characters -> queries /tags/autocomplete.json
      final full = await adapter.autocompleteTags('fox');
      expect(mockHttp.requests, hasLength(1));
      expect(mockHttp.requests.single.uri.path, '/tags/autocomplete.json');
      expect(
          mockHttp.requests.single.uri.queryParameters['search[name_matches]'],
          'fox');
      expect(full, hasLength(2));
      expect(full[0].name, 'fox');
      expect(full[0].category, TagCategory.species);
      expect(full[0].antecedentName, 'vulpes');
      expect(full[1].category, TagCategory.lore);
    });

    test(
        'fetchPostById unwraps {post: ...}, refreshPostMedia marks deleted, and validateCredentials checks auth',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        if (options.uri.path == '/posts/10.json') {
          return _jsonResponse(<String, dynamic>{
            'post': <String, dynamic>{
              'id': 10,
              'file': <String, dynamic>{
                'url': 'https://static1.e621.net/data/10.png',
                'ext': 'png',
              },
              'rating': 'q',
              'flags': <String, dynamic>{'deleted': false},
            },
          });
        }
        if (options.uri.path == '/posts/11.json') {
          return _jsonResponse(<String, dynamic>{'success': false},
              statusCode: 404);
        }
        if (options.uri.path == '/favorites.json') {
          return _jsonResponse(<String, dynamic>{'success': false},
              statusCode: 401);
        }
        return _jsonResponse(<String, dynamic>{'posts': <dynamic>[]});
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: E621Adapter.buildAuthConfig(context, creds),
        httpClientAdapter: mockHttp,
      );
      final adapter = E621Adapter(siteContext: context, dio: dio);

      final post = await adapter.fetchPostById('10');
      expect(post?.postId, '10');
      expect(post?.rating, PostRating.questionable);

      final refreshedDeleted = await adapter.refreshPostMedia('11');
      expect(refreshedDeleted.isDeleted, isTrue);

      expect(await adapter.validateCredentials(), isFalse);
    });
  });
}
