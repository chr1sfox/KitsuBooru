import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/booru_adapters/danbooru/danbooru_adapter.dart';
import 'package:kitsu/features/booru_adapters/e621/e621_adapter.dart';
import 'package:kitsu/features/booru_adapters/moebooru/moebooru_adapter.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final ResponseBody Function(RequestOptions) handler;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, {int status = 200}) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: const {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Map<String, dynamic> _post(int id, BooruApiType engine) => {
      'id': id,
      if (engine == BooruApiType.e621)
        'file': {'url': 'https://media.example/$id.jpg', 'ext': 'jpg'}
      else
        'file_url': 'https://media.example/$id.jpg',
    };

Map<String, dynamic> _pool({int id = 7}) => {
      'id': id,
      'name': ' synthetic_comic ',
      'description': 'Synthetic description',
      'post_ids': [30, 10, 20],
      'post_count': 3,
      'category': 'series',
      'updated_at': '2026-12-01T10:00:00Z',
      'is_active': false,
    };

BooruAdapter _createAdapter(BooruApiType engine, Dio dio) {
  final context = BooruSiteContext(
    serverId: 1,
    profileId: 1,
    apiType: engine,
    baseUrl: 'https://booru.example',
    apiUrl: 'https://booru.example/api',
    authType: AuthType.anonymous,
  );
  return switch (engine) {
    BooruApiType.danbooru => DanbooruAdapter(siteContext: context, dio: dio),
    BooruApiType.e621 => E621Adapter(siteContext: context, dio: dio),
    BooruApiType.moebooru => MoebooruAdapter(siteContext: context, dio: dio),
    _ => throw ArgumentError.value(engine),
  };
}

Matcher _networkError(NetworkErrorCode code) =>
    isA<KitsuNetworkException>().having((e) => e.code, 'code', code);

void main() {
  test('pool keeps raw name, formats display name, and copies ordered lists',
      () {
    final ids = ['30', '10'];
    final posts = [const BooruPost(postId: '30')];
    final pool = BooruPool(
      id: '7',
      name: ' _synthetic_comic_ ',
      postIds: ids,
      preloadedPosts: posts,
    );
    ids.clear();
    posts.clear();
    expect(pool.name, ' _synthetic_comic_ ');
    expect(pool.displayName, 'synthetic comic');
    expect(pool.postIds, ['30', '10']);
    expect(pool.preloadedPosts.single.postId, '30');
    expect(() => pool.postIds.add('20'), throwsUnsupportedError);
    expect(() => pool.preloadedPosts.clear(), throwsUnsupportedError);
    final empty = BooruPool(id: '8', name: 'empty');
    expect(empty.preloadedPosts, isEmpty);
    expect(empty.isActive, isTrue);
    final pools = [pool];
    final page = PoolPageResult(pools: pools, hasMore: false, page: 1);
    pools.clear();
    expect(page.pools.single, same(pool));
    expect(() => page.pools.clear(), throwsUnsupportedError);
  });

  for (final engine in [
    BooruApiType.danbooru,
    BooruApiType.e621,
    BooruApiType.moebooru,
  ]) {
    group(engine.name, () {
      final isMoe = engine == BooruApiType.moebooru;
      final isE621 = engine == BooruApiType.e621;
      late _StubAdapter http;
      late Dio dio;
      late BooruAdapter base;
      late PoolCapableAdapter adapter;

      void setup(ResponseBody Function(RequestOptions) handler) {
        http = _StubAdapter(handler);
        // A bare Dio exercises e621's per-request User-Agent fallback.
        dio = Dio()..httpClientAdapter = http;
        base = _createAdapter(engine, dio);
        adapter = base as PoolCapableAdapter;
      }

      tearDown(() => dio.close(force: true));

      test('fetchPools uses verified endpoint, filters, and metadata',
          () async {
        setup((_) => _json([_pool()]));
        final token = CancelToken();
        final result = await adapter.fetchPools(page: 3, cancelToken: token);
        final sent = http.requests.single;
        expect(sent.method, 'GET');
        expect(sent.uri.host, 'booru.example');
        expect(sent.uri.path, isMoe ? '/api/pool.json' : '/api/pools.json');
        expect(sent.queryParameters, {
          'page': 3,
          if (!isMoe) 'limit': 20,
          if (!isMoe) 'search[order]': 'updated_at',
          if (engine == BooruApiType.danbooru) 'search[is_deleted]': false,
        });
        expect(sent.cancelToken, same(token));
        if (isE621) {
          expect(sent.headers['User-Agent'], KitsuHttpClient.defaultUserAgent);
        }
        expect(result.page, 3);
        expect(result.hasMore, isFalse);
        final pool = result.pools.single;
        expect(pool.id, '7');
        expect(pool.name, ' synthetic_comic ');
        expect(pool.displayName, 'synthetic comic');
        expect(pool.description, 'Synthetic description');
        expect(pool.postCount, 3);
        expect(pool.updatedAt, DateTime.utc(2026, 12, 1, 10));
        expect(pool.isActive, isFalse);
        expect(pool.category, isMoe ? isNull : 'series');
        expect(pool.postIds, isMoe ? isEmpty : ['30', '10', '20']);
        expect(pool.preloadedPosts, isEmpty);
      });

      test('fetchPools trims query and omits blank queries', () async {
        setup((_) => _json([]));
        await adapter.fetchPools(query: '  synthetic_comic  ');
        final key = isMoe ? 'query' : 'search[name_matches]';
        expect(http.requests.last.queryParameters[key], 'synthetic_comic');
        await adapter.fetchPools(query: ' \t ');
        expect(http.requests.last.queryParameters.containsKey(key), isFalse);
      });

      test('pagination uses raw count and engine pool limits', () async {
        final maxLimit = isE621 ? 75 : 100;
        final count = isMoe ? 20 : maxLimit;
        setup((_) => _json(List.generate(count, (i) => _pool(id: i + 1))));
        final result = await adapter.fetchPools(limit: 1000);
        expect(result.hasMore, isTrue);
        expect(result.pools, hasLength(count));
        expect(http.requests.single.queryParameters['limit'],
            isMoe ? isNull : maxLimit);
      });

      test('small limit is clamped, Moebooru retains default page size',
          () async {
        setup((_) => _json([_pool()]));
        final result = await adapter.fetchPools(limit: 0);
        expect(
            http.requests.single.queryParameters['limit'], isMoe ? isNull : 1);
        expect(result.hasMore, !isMoe);
      });

      test('fetchPoolsForPost uses verified membership contract', () async {
        setup((options) {
          if (isE621 && options.uri.path == '/api/posts/30.json') {
            // Membership does not require the post to have accessible media.
            return _json({
              'post': {
                'id': 30,
                'pools': [7, 9]
              }
            });
          }
          return _json(isMoe
              ? {
                  'pools': [_pool()]
                }
              : [_pool()]);
        });
        final token = CancelToken();
        final result =
            await adapter.fetchPoolsForPost('30', cancelToken: token);
        expect(result.single.id, '7');
        if (isE621) {
          expect(http.requests, hasLength(2));
          expect(http.requests.first.uri.path, '/api/posts/30.json');
          expect(http.requests.last.uri.path, '/api/pools.json');
          expect(http.requests.last.queryParameters, {
            'search[id]': '7,9',
            'limit': 2,
          });
        } else if (isMoe) {
          expect(http.requests.single.uri.path, '/api/post.json');
          expect(http.requests.single.queryParameters, {
            'tags': 'id:30',
            'api_version': 2,
            'include_pools': 1,
          });
        } else {
          expect(http.requests.single.uri.path, '/api/pools.json');
          expect(http.requests.single.queryParameters, {
            'search[post_ids_include_all]': '30',
            'search[is_deleted]': false,
            'limit': 20,
          });
        }
        for (final request in http.requests) {
          expect(request.cancelToken, same(token));
          if (isE621) {
            expect(request.headers['User-Agent'],
                KitsuHttpClient.defaultUserAgent);
          }
        }
      });

      test('no memberships returns empty without extra requests', () async {
        setup((_) => _json(isE621
            ? {
                'post': {'id': 30, 'pools': []}
              }
            : isMoe
                ? {'pools': []}
                : []));
        expect(await adapter.fetchPoolsForPost('30'), isEmpty);
        expect(http.requests, hasLength(1));
      });

      test('fetchPoolById parses ordered IDs and preloaded Moebooru posts',
          () async {
        setup((_) => _json({
              ..._pool(),
              if (isMoe)
                'posts': [30, 10, 20].map((id) => _post(id, engine)).toList(),
            }));
        final token = CancelToken();
        final pool = (await adapter.fetchPoolById('7', cancelToken: token))!;
        final sent = http.requests.single;
        expect(
            sent.uri.path, isMoe ? '/api/pool/show.json' : '/api/pools/7.json');
        expect(sent.queryParameters, isMoe ? {'id': 7} : isEmpty);
        expect(sent.cancelToken, same(token));
        expect(pool.postIds, ['30', '10', '20']);
        expect(pool.preloadedPosts.map((p) => p.postId),
            isMoe ? ['30', '10', '20'] : isEmpty);
        if (isE621) {
          expect(sent.headers['User-Agent'], KitsuHttpClient.defaultUserAgent);
        }
      });

      test('pool lookup returns null on 404', () async {
        setup((_) => _json({'error': 'missing'}, status: 404));
        expect(await adapter.fetchPoolById('7'), isNull);
        expect(http.requests, hasLength(1));
      });

      test('pool lookup propagates forbidden errors', () async {
        setup((_) => _json({'error': 'denied'}, status: 403));
        await expectLater(adapter.fetchPoolById('7'),
            throwsA(_networkError(NetworkErrorCode.forbidden)));
      });

      test('invalid lookup IDs never become request paths', () async {
        setup((_) => throw StateError('Unexpected request'));
        for (final id in [
          '',
          '0',
          '-1',
          '../foreign',
          'https://foreign.example'
        ]) {
          expect(await adapter.fetchPoolById(id), isNull);
        }
        expect(http.requests, isEmpty);
      });

      test('fetchPoolPosts preserves exact pool order and limit', () async {
        setup((options) {
          if (isMoe) {
            return _json({
              ..._pool(),
              'posts': [30, 10, 20].map((id) => _post(id, engine)).toList(),
            });
          }
          // The API intentionally returns the requested posts out of order.
          final posts = [10, 30].map((id) => _post(id, engine)).toList();
          return _json(isE621 ? {'posts': posts} : posts);
        });
        final token = CancelToken();
        final posts = await adapter.fetchPoolPosts(
          BooruPool(id: '7', name: 'comic', postIds: const ['30', '10', '20']),
          limit: 2,
          cancelToken: token,
        );
        expect(posts.map((p) => p.postId), ['30', '10']);
        expect(http.requests, hasLength(1));
        expect(http.requests.single.cancelToken, same(token));
        if (!isMoe) {
          expect(http.requests.single.queryParameters,
              {'tags': 'id:30,10', 'limit': 2});
        }
      });

      test('fetchPoolPosts loads missing IDs and skips unavailable posts',
          () async {
        setup((options) {
          if (isMoe || options.uri.path == '/api/pools/7.json') {
            return _json({
              ..._pool(),
              if (isMoe)
                'posts': [
                  _post(30, engine),
                  {'id': 10},
                  _post(20, engine)
                ],
            });
          }
          final posts = [_post(20, engine), _post(30, engine)];
          return _json(isE621 ? {'posts': posts} : posts);
        });
        final token = CancelToken();
        final posts = await adapter.fetchPoolPosts(
          BooruPool(id: '7', name: 'comic'),
          cancelToken: token,
        );
        expect(posts.map((p) => p.postId), ['30', '20']);
        expect(http.requests, hasLength(isMoe ? 1 : 2));
        for (final request in http.requests) {
          expect(request.cancelToken, same(token));
        }
      });

      test('fetchPoolPosts handles missing pool', () async {
        setup((_) => _json({}, status: 404));
        expect(await adapter.fetchPoolPosts(BooruPool(id: '7', name: 'gone')),
            isEmpty);
        expect(http.requests, hasLength(1));
      });

      test('zero post limit does not fetch metadata or posts', () async {
        setup((_) => throw StateError('Unexpected request'));
        expect(
            await adapter.fetchPoolPosts(BooruPool(id: '7', name: 'comic'),
                limit: 0),
            isEmpty);
        expect(http.requests, isEmpty);
      });

      test('cancellation is propagated as a domain network error', () async {
        setup((_) => _json([]));
        final token = CancelToken()..cancel();
        await expectLater(adapter.fetchPools(cancelToken: token),
            throwsA(_networkError(NetworkErrorCode.cancelled)));
        expect(http.requests, isEmpty);
      });

      if (engine == BooruApiType.danbooru) {
        test('deleted pools are filtered without changing raw pagination',
            () async {
          setup((_) => _json([
                _pool(),
                {..._pool(id: 8), 'is_deleted': true}
              ]));
          final result = await adapter.fetchPools(limit: 2);
          expect(result.pools.map((p) => p.id), ['7']);
          expect(result.hasMore, isTrue);
          expect(
              (await adapter.fetchPoolsForPost('30')).map((p) => p.id), ['7']);
        });
      }

      if (!isMoe) {
        test('repeated page IDs retain their exact positions', () async {
          setup((_) {
            final posts = [_post(10, engine), _post(30, engine)];
            return _json(isE621 ? {'posts': posts} : posts);
          });
          final posts = await adapter.fetchPoolPosts(BooruPool(
            id: '7',
            name: 'comic',
            postIds: const ['30', '10', '30'],
          ));
          expect(posts.map((p) => p.postId), ['30', '10', '30']);
          expect(http.requests.single.queryParameters['tags'], 'id:30,10');
        });
      }

      if (isE621) {
        test(
            'post parser preserves integer pool IDs including empty membership',
            () async {
          setup((_) => _json({
                'post': {
                  ..._post(30, engine),
                  'pools': [7, 9]
                }
              }));
          final post = (await base.fetchPostById('30'))!;
          expect(post.rawMetadata?['pool_ids'], <int>[7, 9]);
          expect(post.rawMetadata?['pool_ids'], isA<List<int>>());
          dio.close(force: true);
          setup((_) => _json({
                'post': {..._post(30, engine), 'pools': []}
              }));
          expect((await base.fetchPostById('30'))!.rawMetadata?['pool_ids'],
              isEmpty);
        });

        test('membership pool request clamps limit to 75', () async {
          final ids = List.generate(80, (index) => index + 1);
          setup((options) => options.uri.path == '/api/posts/30.json'
              ? _json({
                  'post': {'pools': ids}
                })
              : _json([]));
          await adapter.fetchPoolsForPost('30');
          expect(http.requests.last.queryParameters, {
            'search[id]': ids.join(','),
            'limit': 75,
          });
        });

        test('existing descriptive User-Agent is retained on pool requests',
            () async {
          setup((_) => _json([]));
          dio.options.headers['User-Agent'] = 'SyntheticClient/1.0';
          await adapter.fetchPools();
          expect(http.requests.single.headers['User-Agent'],
              'SyntheticClient/1.0');
        });
      }

      if (isMoe) {
        test('preloaded posts avoid network and keep page order', () async {
          setup((_) => throw StateError('Unexpected request'));
          final pool = BooruPool(id: '7', name: 'comic', preloadedPosts: const [
            BooruPost(postId: '30'),
            BooruPost(postId: '10'),
            BooruPost(postId: '20'),
          ]);
          final posts = await adapter.fetchPoolPosts(pool, limit: 2);
          expect(posts.map((p) => p.postId), ['30', '10']);
          expect(http.requests, isEmpty);
        });

        test(
            'epoch update timestamp and missing optional metadata are supported',
            () async {
          setup((_) =>
              _json({'id': 7, 'name': 'comic', 'updated_at': 1800000000}));
          final pool = (await adapter.fetchPoolById('7'))!;
          expect(pool.updatedAt,
              DateTime.fromMillisecondsSinceEpoch(1800000000000, isUtc: true));
          expect(pool.description, isNull);
          expect(pool.category, isNull);
          expect(pool.postCount, 0);
          expect(pool.isActive, isTrue);
        });
      }
    });
  }
}
