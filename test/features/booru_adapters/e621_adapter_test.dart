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
                'artist': <String>['artist\t fox'],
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
            'name': 'fox  lore',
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
      expect(full[1].name, 'fox_lore');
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

    test(
        'parses current e621/e926 top-level list, files/stats/has/flat-tags schema, single post, and pools',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        if (options.uri.path == '/posts.json' &&
            options.uri.queryParameters['tags'] == 'id:6900100,6900099') {
          return _jsonResponse(<Map<String, dynamic>>[
            <String, dynamic>{
              'id': 6900099,
              'created_at': '2026-12-07T03:00:00.000-05:00',
              'files': <String, dynamic>{
                'meta': <String, dynamic>{
                  'md5': '11111111111111111111111111111111',
                  'ext': 'jpg',
                  'has_sample': true,
                },
                'original': <String, dynamic>{
                  'width': 1500,
                  'height': 1700,
                  'url': 'https://static1.e621.net/data/11/11/6900099.jpg',
                },
                'preview': <String, dynamic>{
                  'width': 256,
                  'height': 290,
                  'jpg':
                      'https://static1.e621.net/data/preview/11/11/6900099.jpg',
                  'webp':
                      'https://static1.e621.net/data/preview/11/11/6900099.webp',
                },
                'sample': <String, dynamic>{
                  'width': 850,
                  'height': 963,
                  'jpg':
                      'https://static1.e621.net/data/sample/11/11/6900099.jpg',
                  'webp':
                      'https://static1.e621.net/data/sample/11/11/6900099.webp',
                },
              },
              'stats': <String, dynamic>{
                'score': <String, dynamic>{'up': 120, 'down': -4, 'total': 116},
              },
              'flags': <String, dynamic>{'deleted': false},
              'has': <String, dynamic>{
                'parent': false,
                'children': true,
                'active_children': true,
              },
              'relationships': <String, dynamic>{
                'parent_id': null,
                'children': <int>[6900105],
              },
              'pools': <int>[777],
              'rating': 's',
              'sources': <String>['https://example.invalid/art/6900099'],
              'tags': <String>['fox', 'solo', 'pine forest', 'pine_forest'],
            },
            <String, dynamic>{
              'id': 6900100,
              'created_at': '2026-12-07T03:01:00.000-05:00',
              'files': <String, dynamic>{
                'meta': <String, dynamic>{
                  'md5': '22222222222222222222222222222222',
                  'ext': 'webm',
                  'has_sample': true,
                },
                'original': <String, dynamic>{
                  'width': 720,
                  'height': 720,
                  'url': 'https://static1.e621.net/data/22/22/6900100.webm',
                },
                'preview': <String, dynamic>{
                  'webp':
                      'https://static1.e621.net/data/preview/22/22/6900100.webp',
                },
                'sample': <String, dynamic>{
                  'jpg':
                      'https://static1.e621.net/data/sample/22/22/6900100.jpg',
                },
                'video': <String, dynamic>{
                  'has': true,
                  'original': <String, dynamic>{
                    'url': 'https://static1.e621.net/data/22/22/6900100.webm',
                  },
                },
              },
              'stats': <String, dynamic>{
                'score': <String, dynamic>{'total': 42},
              },
              'flags': <String, dynamic>{'deleted': false},
              'has': <String, dynamic>{'children': false},
              'relationships': <String, dynamic>{
                'parent_id': 6900099,
                'children': <int>[],
              },
              'pools': <int>[777],
              'rating': 'q',
              'tags': <String>['animated', 'fox'],
            },
          ]);
        }
        if (options.uri.path == '/posts.json') {
          return _jsonResponse(<Map<String, dynamic>>[
            <String, dynamic>{
              'id': 6900100,
              'files': <String, dynamic>{
                'meta': <String, dynamic>{
                  'md5': '22222222222222222222222222222222',
                  'ext': 'webm',
                },
                'original': <String, dynamic>{
                  'width': 720,
                  'height': 720,
                  'url': 'https://static1.e621.net/data/22/22/6900100.webm',
                },
                'preview': <String, dynamic>{
                  'jpg':
                      'https://static1.e621.net/data/preview/22/22/6900100.jpg',
                },
                'sample': <String, dynamic>{
                  'webp':
                      'https://static1.e621.net/data/sample/22/22/6900100.webp',
                },
              },
              'stats': <String, dynamic>{
                'score': <String, dynamic>{'total': 42},
              },
              'flags': <String, dynamic>{'deleted': false},
              'has': <String, dynamic>{'active_children': true},
              'relationships': <String, dynamic>{'parent_id': null},
              'pools': <int>[777],
              'rating': 'e',
              'tags': <String>['fox', 'night'],
            },
            <String, dynamic>{
              'id': 6900090,
              'flags': <String, dynamic>{'deleted': true},
              'files': <String, dynamic>{},
            },
          ]);
        }
        if (options.uri.path == '/posts/6900099.json') {
          return _jsonResponse(<String, dynamic>{
            'id': 6900099,
            'files': <String, dynamic>{
              'meta': <String, dynamic>{'ext': 'png'},
              'original': <String, dynamic>{
                'width': 640,
                'height': 480,
                'url': 'https://static1.e621.net/data/11/11/6900099.png',
              },
              'preview': <String, dynamic>{
                'jpg':
                    'https://static1.e621.net/data/preview/11/11/6900099.jpg',
              },
            },
            'stats': <String, dynamic>{
              'score': <String, dynamic>{'total': 9},
            },
            'flags': <String, dynamic>{'deleted': false},
            'pools': <int>[777],
            'rating': 's',
            'tags': <String>['fox'],
          });
        }
        if (options.uri.path == '/pools.json') {
          return _jsonResponse(<Map<String, dynamic>>[
            <String, dynamic>{
              'id': 777,
              'name': 'Synthetic_Comic',
              'post_ids': <int>[6900100, 6900099],
              'post_count': 2,
              'category': 'series',
              'is_active': true,
            },
          ]);
        }
        return _jsonResponse(<dynamic>[]);
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: E621Adapter.buildAuthConfig(context, creds),
        httpClientAdapter: mockHttp,
      );
      addTearDown(dio.close);
      final adapter = E621Adapter(
        siteContext: context,
        dio: dio,
        credentials: creds,
      );

      final feed = await adapter.fetchPosts(const FeedPageRequest(limit: 2));
      expect(feed.rawPostCount, 2);
      expect(feed.rawMinPostId, 6900090);
      expect(feed.nextCursor, '6900090');
      expect(feed.posts, hasLength(1));
      final feedPost = feed.posts.single;
      expect(feedPost.postId, '6900100');
      expect(feedPost.md5, '22222222222222222222222222222222');
      expect(feedPost.originalUrl,
          'https://static1.e621.net/data/22/22/6900100.webm');
      expect(feedPost.thumbnailUrl,
          'https://static1.e621.net/data/preview/22/22/6900100.jpg');
      expect(feedPost.sampleUrl,
          'https://static1.e621.net/data/sample/22/22/6900100.webp');
      expect(feedPost.width, 720);
      expect(feedPost.height, 720);
      expect(feedPost.score, 42);
      expect(feedPost.isVideo, isTrue);
      expect(feedPost.hasChildren, isTrue);
      expect(feedPost.rating, PostRating.explicit);
      expect(feedPost.tags, <String>['fox', 'night']);
      expect(feedPost.rawMetadata?['pool_ids'], <int>[777]);

      final single = await adapter.fetchPostById('6900099');
      expect(single?.postId, '6900099');
      expect(single?.originalUrl,
          'https://static1.e621.net/data/11/11/6900099.png');
      expect(single?.score, 9);

      final pools = await adapter.fetchPoolsForPost('6900099');
      expect(pools, hasLength(1));
      expect(pools.single.id, '777');

      final poolPosts = await adapter.fetchPoolPosts(pools.single);
      expect(poolPosts.map((p) => p.postId).toList(),
          <String>['6900100', '6900099']);
      expect(poolPosts.first.thumbnailUrl,
          'https://static1.e621.net/data/preview/22/22/6900100.webp');
      expect(poolPosts.last.tags, <String>['fox', 'solo', 'pine_forest']);
      expect(poolPosts.last.hasChildren, isTrue);
      expect(poolPosts.last.score, 116);
    });

    test('validateCredentials rejects non-JSON HTML 200 payload', () async {
      final mockHttp = _RecordingAdapter(
        (_) async => ResponseBody.fromString(
          '<html><body>Challenge</body></html>',
          200,
          headers: const <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/html'],
          },
        ),
      );
      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      addTearDown(dio.close);
      final adapter = E621Adapter(siteContext: context, dio: dio);

      await expectLater(
        adapter.validateCredentials(),
        throwsA(
          isA<KitsuNetworkException>().having(
            (e) => e.code,
            'code',
            NetworkErrorCode.invalidResponse,
          ),
        ),
      );
    });

    test(
        'fetchTagCategories batches /tags.json lookup, maps all e621 categories, and caches results',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        expect(options.uri.path, '/tags.json');
        expect(options.uri.queryParameters['search[name]'],
            'rosecakes,pokemon,sue_sakamoto,fox,hi_res,folklore_(lore),solo');
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{'name': 'rosecakes', 'category': 1},
          <String, dynamic>{'name': 'pokemon', 'category': 3},
          <String, dynamic>{'name': 'sue_sakamoto', 'category': 4},
          <String, dynamic>{'name': 'fox', 'category': 5},
          <String, dynamic>{'name': 'hi_res', 'category': 7},
          <String, dynamic>{'name': 'folklore_(lore)', 'category': 8},
          <String, dynamic>{'name': 'solo', 'category': 0},
          <String, dynamic>{'name': 'unrelated_tag', 'category': 1},
        ]);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      addTearDown(dio.close);
      final adapter = E621Adapter(siteContext: context, dio: dio);

      final tags = <String>[
        'rosecakes',
        'pokemon',
        'sue_sakamoto',
        'fox',
        'hi_res',
        'folklore_(lore)',
        'solo',
      ];
      final first = await adapter.fetchTagCategories(tags);
      expect(first, <String, TagCategory>{
        'rosecakes': TagCategory.artist,
        'pokemon': TagCategory.copyright,
        'sue_sakamoto': TagCategory.character,
        'fox': TagCategory.species,
        'hi_res': TagCategory.meta,
        'folklore_(lore)': TagCategory.lore,
        'solo': TagCategory.general,
      });
      expect(mockHttp.requests, hasLength(1));

      // Second lookup hits LRU cache with zero extra HTTP requests.
      final second = await adapter.fetchTagCategories(tags);
      expect(second, first);
      expect(mockHttp.requests, hasLength(1));

      // Mixed-case / space-separated bookmark tags still hit normalized cache.
      final normalized =
          await adapter.fetchTagCategories(['ROSECAKES', 'Hi Res']);
      expect(normalized, <String, TagCategory>{
        'ROSECAKES': TagCategory.artist,
        'Hi Res': TagCategory.meta,
      });
      expect(mockHttp.requests, hasLength(1));
    });
  });
}
