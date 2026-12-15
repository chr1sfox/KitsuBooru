import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/core/security/security.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_adapter.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_url_utils.dart';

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

ResponseBody _jsonResponse(
  Object body, {
  int statusCode = 200,
  Map<String, List<String>>? headers,
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      if (headers != null) ...headers,
    },
  );
}

void main() {
  test('recognizes only numeric Sankaku post page links', () {
    for (final host in ['chan.sankakucomplex.com', 'sankaku.app']) {
      for (final path in [
        '/posts/123456',
        '/post/show/123456',
        '/post/123456',
        '/en/posts/123456/',
        '/ru/post/show/123456',
        '/ja/post/123456?tags=synthetic',
      ]) {
        expect(isLegacyNumericSankakuPostUrl('https://$host$path'), isTrue);
      }
    }
    for (final url in [
      null,
      '',
      'invalid URL',
      'https://sankaku.app/posts/TestHash0a1',
      'https://sankaku.app/posts/123abc',
      'https://sankaku.app/posts/123/extra',
      'https://sankaku.app/posts/-123',
      'https://sankaku.app/posts/',
      'https://booru.example.test/posts/123',
      'https://sankaku.app.example.test/posts/123',
    ]) {
      expect(isLegacyNumericSankakuPostUrl(url), isFalse);
    }
  });

  group('SankakuAdapter', () {
    const chanSiteContext = BooruSiteContext(
      serverId: 1,
      profileId: 10,
      apiType: BooruApiType.sankaku,
      baseUrl: 'https://chan.sankakucomplex.com',
      authType: AuthType.oauth,
      secureStorageKey: 'kitsu.profile.sankaku-test.creds',
    );

    const appSiteContext = BooruSiteContext(
      serverId: 2,
      profileId: 11,
      apiType: BooruApiType.sankaku,
      baseUrl: 'https://sankaku.app',
      apiUrl: 'https://sankakuapi.com',
      authType: AuthType.oauth,
      secureStorageKey: 'kitsu.profile.sankaku-app.creds',
    );

    SankakuAdapter createAdapter(
      ProfileCredentials? credentials,
      _RecordingHttpClientAdapter http, {
      BooruSiteContext siteContext = chanSiteContext,
    }) {
      final dio = createScopedDioForSite(
        siteContext: siteContext,
        credentials: credentials,
        httpClientAdapter: http,
      );
      addTearDown(() => dio.close());
      return SankakuAdapter(BooruAdapterDependencies(
        siteContext: siteContext,
        dio: dio,
        credentials: credentials,
      ));
    }

    final operations = <String, Future<void> Function(SankakuAdapter)>{
      'fetchPostById': (adapter) async {
        expect((await adapter.fetchPostById('123'))?.postId, '123');
      },
      'refreshPostMedia': (adapter) async {
        final media = await adapter.refreshPostMedia('123');
        expect(media.originalUrl, 'https://cdn.example.test/123.jpg');
        expect(media.isDeleted, isFalse);
      },
      'fetchPosts': (adapter) async {
        expect((await adapter.fetchPosts(const FeedPageRequest())).posts,
            hasLength(1));
      },
      'autocompleteTags': (adapter) async {
        expect((await adapter.autocompleteTags('fox')).single.name, 'fox');
      },
      'validateCredentials': (adapter) async {
        expect(await adapter.validateCredentials(), isTrue);
      },
    };

    ResponseBody successResponse(RequestOptions options) {
      switch (options.uri.path) {
        case '/users/me':
          return _jsonResponse(<String, dynamic>{'id': 42});
        case '/tags/autosuggestCreating':
          return _jsonResponse(<Object>[
            <String, dynamic>{'name': 'fox'},
          ]);
        case '/posts/keyset':
          return _jsonResponse(<String, dynamic>{
            'meta': <String, dynamic>{'next': null},
            'data': <Object>[
              <String, dynamic>{'id': 123},
            ],
          });
        default:
          expect(options.uri.path, startsWith('/posts/'));
          return _jsonResponse(<String, dynamic>{
            'id': options.uri.pathSegments.last,
            'file_url': 'https://cdn.example.test/123.jpg',
          });
      }
    }

    for (final operation in operations.entries) {
      test('${operation.key} auto-authenticates with login/password', () async {
        var exchanges = 0;
        final http = _RecordingHttpClientAdapter((options) async {
          if (options.uri.path == '/auth/token') {
            exchanges++;
            expect(options.method, 'POST');
            expect(options.data, <String, dynamic>{
              'login': 'synthetic-user',
              'password': 'synthetic-password',
            });
            return _jsonResponse(<String, dynamic>{
              'access_token': 'synthetic-new-access',
            });
          }
          expect(
              options.headers['Authorization'], 'Bearer synthetic-new-access');
          return successResponse(options);
        });
        final adapter = createAdapter(
          const ProfileCredentials(
            login: 'synthetic-user',
            password: 'synthetic-password',
          ),
          http,
        );
        await operation.value(adapter);
        expect(exchanges, 1);
        expect(http.recordedRequests, hasLength(2));
      });

      for (final fallback in <bool>[false, true]) {
        test(
            '${operation.key} recovers once via ${fallback ? 'password after rejected refresh' : 'refresh token'}',
            () async {
          var exchanges = 0;
          var requests = 0;
          final http = _RecordingHttpClientAdapter((options) async {
            if (options.uri.path == '/auth/token') {
              exchanges++;
              final body = options.data as Map;
              if (exchanges == 1) {
                expect(body['refresh_token'], 'synthetic-old-refresh');
                if (fallback) {
                  return _jsonResponse(<String, dynamic>{'success': false},
                      statusCode: 401);
                }
              } else {
                expect(body, <String, dynamic>{
                  'login': 'synthetic-user',
                  'password': 'synthetic-password',
                });
              }
              return _jsonResponse(<String, dynamic>{
                'access_token': 'synthetic-new-access',
                'refresh_token': 'synthetic-new-refresh',
              });
            }
            requests++;
            if (requests == 1) {
              expect(options.headers['Authorization'],
                  'Bearer synthetic-old-access');
              return _jsonResponse(
                <String, dynamic>{},
                statusCode: 401,
                headers: fallback
                    ? null
                    : <String, List<String>>{
                        'www-authenticate': <String>[
                          'Bearer error="invalid_token", error_description="expired"',
                        ],
                      },
              );
            }
            expect(options.headers['Authorization'],
                'Bearer synthetic-new-access');
            return successResponse(options);
          });
          final adapter = createAdapter(
            const ProfileCredentials(
              login: 'synthetic-user',
              password: 'synthetic-password',
              oauthAccessToken: 'synthetic-old-access',
              oauthRefreshToken: 'synthetic-old-refresh',
            ),
            http,
          );
          await operation.value(adapter);
          expect(exchanges, fallback ? 2 : 1);
          expect(requests, 2);
        });
      }
    }

    test('concurrent fetchPostById calls share one initial token exchange',
        () async {
      final started = Completer<void>();
      final release = Completer<void>();
      var exchanges = 0;
      final http = _RecordingHttpClientAdapter((options) async {
        if (options.uri.path == '/auth/token') {
          exchanges++;
          started.complete();
          await release.future;
          return _jsonResponse(<String, dynamic>{
            'access_token': 'synthetic-new-access',
          });
        }
        expect(options.headers['Authorization'], 'Bearer synthetic-new-access');
        return successResponse(options);
      });
      final adapter = createAdapter(
        const ProfileCredentials(
          login: 'synthetic-user',
          password: 'synthetic-password',
        ),
        http,
      );
      final first = adapter.fetchPostById('123');
      await started.future;
      final second = adapter.fetchPostById('456');
      release.complete();
      final posts = await Future.wait([first, second]);
      expect(posts.map((post) => post?.postId), ['123', '456']);
      expect(exchanges, 1);
    });

    for (final delayedFailure in <bool>[false, true]) {
      test(
          'concurrent 401s share recovery with ${delayedFailure ? 'late' : 'overlapping'} failure',
          () async {
        final bothStarted = Completer<void>();
        final firstRetried = Completer<void>();
        var failures = 0;
        var exchanges = 0;
        final http = _RecordingHttpClientAdapter((options) async {
          if (options.uri.path == '/auth/token') {
            exchanges++;
            await bothStarted.future;
            return _jsonResponse(<String, dynamic>{
              'access_token': 'synthetic-new-access',
            });
          }
          if (options.headers['Authorization'] ==
              'Bearer synthetic-old-access') {
            failures++;
            if (failures == 2) bothStarted.complete();
            if (delayedFailure && options.uri.path == '/posts/456') {
              await firstRetried.future;
            }
            return _jsonResponse(<String, dynamic>{}, statusCode: 401);
          }
          expect(
              options.headers['Authorization'], 'Bearer synthetic-new-access');
          if (options.uri.path == '/posts/123') firstRetried.complete();
          return successResponse(options);
        });
        final adapter = createAdapter(
          const ProfileCredentials(
            oauthAccessToken: 'synthetic-old-access',
            oauthRefreshToken: 'synthetic-old-refresh',
          ),
          http,
        );
        final posts = await Future.wait([
          adapter.fetchPostById('123'),
          adapter.fetchPostById('456'),
        ]);
        expect(posts.map((post) => post?.postId), ['123', '456']);
        expect(failures, 2);
        expect(exchanges, 1);
      });
    }

    for (final recovery in <bool>[false, true]) {
      for (final cancelFirst in <bool>[true, false]) {
        test(
            'cancelling ${cancelFirst ? 'first' : 'second'} caller preserves shared ${recovery ? 'recovery' : 'initial auth'}',
            () async {
          final started = Completer<void>();
          final release = Completer<void>();
          final bothFailed = Completer<void>();
          var failures = 0;
          var exchanges = 0;
          final http = _RecordingHttpClientAdapter((options) async {
            if (options.uri.path == '/auth/token') {
              exchanges++;
              started.complete();
              await release.future;
              return _jsonResponse(<String, dynamic>{
                'access_token': 'synthetic-new-access',
              });
            }
            if (options.headers['Authorization'] ==
                'Bearer synthetic-old-access') {
              if (++failures == 2) bothFailed.complete();
              return _jsonResponse(<String, dynamic>{}, statusCode: 401);
            }
            expect(options.headers['Authorization'],
                'Bearer synthetic-new-access');
            return successResponse(options);
          });
          final adapter = createAdapter(
            ProfileCredentials(
              login: 'synthetic-user',
              password: 'synthetic-password',
              oauthAccessToken: recovery ? 'synthetic-old-access' : null,
              oauthRefreshToken: recovery ? 'synthetic-old-refresh' : null,
            ),
            http,
          );
          final tokenA = CancelToken();
          final tokenB = CancelToken();
          final first = adapter.fetchPostById('123', cancelToken: tokenA);
          final second = adapter.fetchPostById('456', cancelToken: tokenB);
          final cancelled = cancelFirst ? first : second;
          final cancelledExpectation = expectLater(
            cancelled,
            throwsA(isA<KitsuNetworkException>().having(
              (e) => e.code,
              'code',
              NetworkErrorCode.cancelled,
            )),
          );
          await started.future;
          if (recovery) await bothFailed.future;
          (cancelFirst ? tokenA : tokenB).cancel();
          await cancelledExpectation;
          release.complete();
          final other = await (cancelFirst ? second : first);
          expect(other?.postId, cancelFirst ? '456' : '123');
          expect(exchanges, 1);
        });
      }
    }

    test(
        '401 without refresh token falls back to login and legacy apiKey password',
        () async {
      var exchanges = 0;
      var requests = 0;
      final http = _RecordingHttpClientAdapter((options) async {
        if (options.uri.path == '/auth/token') {
          exchanges++;
          expect(options.data, <String, dynamic>{
            'login': 'synthetic-user',
            'password': 'synthetic-password',
          });
          return _jsonResponse(<String, dynamic>{
            'access_token': 'synthetic-new-access',
          });
        }
        if (++requests == 1) {
          return _jsonResponse(<String, dynamic>{}, statusCode: 401);
        }
        return successResponse(options);
      });
      final adapter = createAdapter(
        const ProfileCredentials(
          login: 'synthetic-user',
          apiKey: 'synthetic-password',
          oauthAccessToken: 'synthetic-old-access',
        ),
        http,
      );
      expect((await adapter.fetchPostById('123'))?.postId, '123');
      expect(exchanges, 1);
      expect(requests, 2);
    });

    test('a second 401 is propagated without another recovery attempt',
        () async {
      var exchanges = 0;
      var requests = 0;
      final http = _RecordingHttpClientAdapter((options) async {
        if (options.uri.path == '/auth/token') {
          exchanges++;
          return _jsonResponse(<String, dynamic>{
            'access_token': 'synthetic-new-access',
          });
        }
        requests++;
        return _jsonResponse(<String, dynamic>{}, statusCode: 401);
      });
      final adapter = createAdapter(
        const ProfileCredentials(
          oauthAccessToken: 'synthetic-old-access',
          oauthRefreshToken: 'synthetic-old-refresh',
        ),
        http,
      );
      await expectLater(
          adapter.fetchPostById('123'),
          throwsA(isA<KitsuNetworkException>().having(
            (e) => e.code,
            'code',
            NetworkErrorCode.unauthorized,
          )));
      expect(exchanges, 1);
      expect(requests, 2);
    });

    test('validateCredentials returns false when password is rejected',
        () async {
      final http = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.path, '/auth/token');
        return _jsonResponse(<String, dynamic>{'success': false},
            statusCode: 401);
      });
      final adapter = createAdapter(
        const ProfileCredentials(
          login: 'synthetic-user',
          password: 'synthetic-rejected-password',
        ),
        http,
      );
      expect(await adapter.validateCredentials(), isFalse);
      expect(http.recordedRequests, hasLength(1));
    });

    test('failed initial authentication allows a later token exchange',
        () async {
      var exchanges = 0;
      final http = _RecordingHttpClientAdapter((options) async {
        if (options.uri.path == '/auth/token') {
          if (++exchanges == 1) {
            return _jsonResponse(<String, dynamic>{'success': false},
                statusCode: 401);
          }
          return _jsonResponse(<String, dynamic>{
            'access_token': 'synthetic-new-access',
          });
        }
        return successResponse(options);
      });
      final adapter = createAdapter(
        const ProfileCredentials(
          login: 'synthetic-user',
          password: 'synthetic-password',
          oauthAccessToken: '   ',
        ),
        http,
      );
      expect(await adapter.validateCredentials(), isFalse);
      expect(await adapter.validateCredentials(), isTrue);
      expect(exchanges, 2);
    });

    test('failed recovery preserves the original 401 and allows later recovery',
        () async {
      var exchanges = 0;
      var requests = 0;
      final http = _RecordingHttpClientAdapter((options) async {
        if (options.uri.path == '/auth/token') {
          if (++exchanges <= 2) {
            return _jsonResponse(<String, dynamic>{'success': false},
                statusCode: 403);
          }
          return _jsonResponse(<String, dynamic>{
            'access_token': 'synthetic-new-access',
          });
        }
        requests++;
        if (options.headers['Authorization'] == 'Bearer synthetic-old-access') {
          return _jsonResponse(<String, dynamic>{}, statusCode: 401);
        }
        return successResponse(options);
      });
      final adapter = createAdapter(
        const ProfileCredentials(
          login: 'synthetic-user',
          password: 'synthetic-password',
          oauthAccessToken: 'synthetic-old-access',
          oauthRefreshToken: 'synthetic-old-refresh',
        ),
        http,
      );
      await expectLater(
        adapter.fetchPostById('123'),
        throwsA(isA<KitsuNetworkException>()
            .having((e) => e.code, 'code', NetworkErrorCode.unauthorized)
            .having((e) => e.statusCode, 'statusCode', 401)),
      );
      expect((await adapter.fetchPostById('123'))?.postId, '123');
      expect(exchanges, 3);
      expect(requests, 3);
    });

    for (final credentials in <ProfileCredentials?>[
      null,
      const ProfileCredentials(),
      const ProfileCredentials(oauthAccessToken: '   '),
      const ProfileCredentials(login: 'synthetic-user', apiKey: 'x'),
    ]) {
      test(
          'non-anonymous validation rejects missing usable credentials ($credentials)',
          () async {
        final http = _RecordingHttpClientAdapter((_) async =>
            throw StateError('Validation must not make an anonymous request'));
        final adapter = createAdapter(credentials, http);
        expect(await adapter.validateCredentials(), isFalse);
        expect(http.recordedRequests, isEmpty);
      });
    }

    test(
        'signup redirect without URLs requires authentication instead of deletion',
        () async {
      final http = _RecordingHttpClientAdapter(
          (_) async => _jsonResponse(<String, dynamic>{
                'id': 123,
                'redirect_to_signup': true,
                'file_url': null,
                'sample_url': null,
                'preview_url': null,
              }));
      final adapter = createAdapter(null, http);
      expect(
          (await adapter.fetchPostById('123'))
              ?.rawMetadata?['redirect_to_signup'],
          isTrue);
      final media = await adapter.refreshPostMedia('123');
      const expected = RefreshedPostMedia(
          postId: '123',
          sourceUrl: 'https://chan.sankakucomplex.com/posts/123',
          requiresAuth: true);
      expect(media, expected);
      expect(media.isDeleted, isFalse);
      expect(media, isNot(const RefreshedPostMedia(postId: '123')));
      expect(media,
          isNot(const RefreshedPostMedia(postId: '123', requiresAuth: true)));
      expect(media.hashCode, expected.hashCode);
      expect(media.toString(), contains('requiresAuth: true'));
      expect(media.toString(), contains('sourceUrl: ${expected.sourceUrl}'));
    });

    for (final siteContext in <BooruSiteContext>[
      chanSiteContext,
      appSiteContext
    ]) {
      test(
          'token exchange and rotation update the active scoped Dio (${siteContext.baseUrl})',
          () async {
        const credentials = ProfileCredentials(
          oauthAccessToken: 'synthetic-access-0',
          oauthRefreshToken: 'synthetic-refresh-0',
        );
        final store = InMemorySecureCredentialStore();
        await store.writeCredentials(
            siteContext.secureStorageKey!, credentials);
        var rotations = 0;
        final http = _RecordingHttpClientAdapter((options) async {
          if (options.uri.path == '/auth/token') {
            expect(options.headers['Authorization'],
                'Bearer synthetic-access-$rotations');
            if (rotations > 0) {
              expect((options.data as Map)['refresh_token'],
                  'synthetic-refresh-$rotations');
            }
            rotations++;
            return _jsonResponse(<String, dynamic>{
              'access_token': 'synthetic-access-$rotations',
              'refresh_token': 'synthetic-refresh-$rotations',
            });
          }
          return _jsonResponse(<String, dynamic>{'ok': true});
        });
        final dio = createScopedDioForSite(
          siteContext: siteContext,
          credentials: credentials,
          httpClientAdapter: http,
        );
        addTearDown(() => dio.close());
        final adapter = SankakuAdapter(BooruAdapterDependencies(
          siteContext: siteContext,
          dio: dio,
          credentials: credentials,
          credentialStore: store,
        ));

        for (var i = 1; i <= 3; i++) {
          if (i == 1) {
            await adapter.authenticateWithCredentials(
                login: 'synthetic-user', password: 'synthetic-password');
          } else {
            await adapter.refreshAccessToken();
          }
          // The very next request on this same Dio must use the rotated token.
          await dio.get<dynamic>('${adapter.apiBaseUrl}/posts/123');
          expect(http.recordedRequests.last.headers['Authorization'],
              'Bearer synthetic-access-$i');
          final saved =
              await store.readCredentials(siteContext.secureStorageKey!);
          expect(saved?.oauthAccessToken, 'synthetic-access-$i');
          expect(saved?.oauthRefreshToken, 'synthetic-refresh-$i');
          for (final host in <String>[
            's.sankakucomplex.com',
            'v.sankakucomplex.com'
          ]) {
            await dio.get<dynamic>('https://$host/media.jpg',
                options: Options(
                  headers: <String, dynamic>{
                    'Authorization': 'Bearer synthetic-access-$i'
                  },
                ));
            expect(http.recordedRequests.last.headers['Authorization'], isNull);
          }
        }
      });
    }

    test('API v2 keyset pagination keeps canonical hash post URLs', () async {
      var calls = 0;
      final http = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.path, '/posts/keyset');
        expect(options.headers['Api-Version'], '2');
        expect(options.uri.queryParameters['next'],
            calls == 0 ? null : 'synthetic-next');
        ++calls;
        return _jsonResponse({
          'meta': {'next': calls == 1 ? 'synthetic-next' : null},
          'data': [
            {'id': calls == 1 ? 'TestHash0a1' : 'TestHash0a2'},
          ],
        });
      });
      final adapter = SankakuAdapter(BooruAdapterDependencies(
          siteContext: appSiteContext,
          dio: KitsuHttpClient.createDio(httpClientAdapter: http)));
      final first = await adapter.fetchPosts(const FeedPageRequest());
      expect(first.posts.single.sourceUrl,
          'https://sankaku.app/posts/TestHash0a1');
      expect(first.hasMore, isTrue);
      final second =
          await adapter.fetchPosts(FeedPageRequest(cursor: first.nextCursor));
      expect(second.posts.single.sourceUrl,
          'https://sankaku.app/posts/TestHash0a2');
      expect(second.hasMore, isFalse);
      expect(calls, 2);
    });

    test('searches legacy tag tokens and follows a cursor on an unparsed page',
        () async {
      final http = _RecordingHttpClientAdapter((options) async {
        switch (options.uri.queryParameters['next']) {
          case null:
            return _jsonResponse({
              'meta': {'next': 'synthetic-next'},
              'data': [
                {'status': 'deleted'},
              ],
            });
          case 'synthetic-next':
            return _jsonResponse({
              'meta': {'next': 'synthetic-last'},
              'data': [],
            });
          case 'synthetic-last':
            return _jsonResponse({
              'meta': {'next': ' '},
              'data': [
                {'id': 'TestHash0a1', 'status': 'deleted'},
                {'id': 42, 'is_premium': true},
              ],
            });
          default:
            throw StateError('Unexpected cursor');
        }
      });
      final dio = KitsuHttpClient.createDio(httpClientAdapter: http);
      addTearDown(dio.close);
      final adapter = SankakuAdapter(
          BooruAdapterDependencies(siteContext: chanSiteContext, dio: dio));
      const tags = [' Example  Artist\t(Studio) ', '-Extra Tag'];

      final first = await adapter.fetchPosts(
          const FeedPageRequest(tags: tags, limit: 2));
      expect(first.posts, isEmpty);
      expect(first.rawPostCount, 1);
      expect(first.hasMore, isTrue);
      expect(first.nextCursor, 'synthetic-next');

      final empty = await adapter.fetchPosts(
          FeedPageRequest(tags: tags, limit: 2, cursor: first.nextCursor));
      expect(empty.posts, isEmpty);
      expect(empty.rawPostCount, 0);
      expect(empty.hasMore, isTrue);
      expect(empty.nextCursor, 'synthetic-last');

      final last = await adapter.fetchPosts(
          FeedPageRequest(tags: tags, limit: 2, cursor: empty.nextCursor));
      expect(last.posts.map((post) => post.postId), ['TestHash0a1', '42']);
      expect(last.rawPostCount, 2);
      expect(last.hasMore, isFalse);
      expect(last.nextCursor, isNull);
      for (final request in http.recordedRequests) {
        expect(request.uri.path, '/posts/keyset');
        expect(request.uri.queryParameters['lang'], 'en');
        expect(request.uri.queryParameters['tags'],
            'Example_Artist_(Studio) -Extra_Tag');
      }
    });

    test('a full legacy list without a next cursor cannot continue', () async {
      final dio = KitsuHttpClient.createDio(
        httpClientAdapter: _RecordingHttpClientAdapter(
          (_) async => _jsonResponse([{'id': 42}]),
        ),
      );
      addTearDown(dio.close);
      final adapter = SankakuAdapter(
          BooruAdapterDependencies(siteContext: chanSiteContext, dio: dio));

      final page = await adapter.fetchPosts(const FeedPageRequest(limit: 1));
      expect(page.posts.single.postId, '42');
      expect(page.rawPostCount, 1);
      expect(page.nextCursor, isNull);
      expect(page.hasMore, isFalse);
    });

    test('keeps canonical tag tokens and legacy display category keys',
        () async {
      final dio = KitsuHttpClient.createDio(
        httpClientAdapter: _RecordingHttpClientAdapter((_) async {
          return _jsonResponse({
            'id': 'TestHash0a1',
            'tags': [
              {
                'tagName': 'example_artist_(studio)',
                'name': 'Example Artist (Studio)',
                'type': 1,
              },
              {'name': 'Fantasy\t\tWorld', 'tagName': ' ', 'type': 3},
              {'tagName': 'canonical_only', 'type': 4},
              ' string  tag ',
              {'name': ' ', 'tagName': ''},
            ],
          });
        }),
      );
      addTearDown(dio.close);
      final adapter = SankakuAdapter(
          BooruAdapterDependencies(siteContext: chanSiteContext, dio: dio));
      final post = (await adapter.fetchPostById('TestHash0a1'))!;

      expect(post.tags, [
        'example_artist_(studio)',
        'Fantasy_World',
        'canonical_only',
        'string_tag',
      ]);
      expect(post.tagCategories, {
        'example_artist_(studio)': TagCategory.artist,
        'Example Artist (Studio)': TagCategory.artist,
        'Fantasy_World': TagCategory.copyright,
        'Fantasy\t\tWorld': TagCategory.copyright,
        'canonical_only': TagCategory.character,
      });
    });

    test('API v2 upgrades numeric lookup and refreshed source URLs', () async {
      final http = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.path, '/posts/123456');
        expect(options.headers['Api-Version'], '2');
        return _jsonResponse({
          'id': 'TestHash0a1',
          'sample_url': 'https://cdn.example.test/synthetic-sample.jpg',
          'file_url': 'https://cdn.example.test/synthetic-original.png',
        });
      });
      final adapter = SankakuAdapter(BooruAdapterDependencies(
          siteContext: chanSiteContext,
          dio: KitsuHttpClient.createDio(httpClientAdapter: http)));
      final post = await adapter.fetchPostById('123456');
      expect(post!.postId, 'TestHash0a1');
      expect(
          post.sourceUrl, 'https://chan.sankakucomplex.com/posts/TestHash0a1');
      final refreshed = await adapter.refreshPostMedia('123456');
      expect(refreshed.sourceUrl, post.sourceUrl);
      expect(refreshed.postId, 'TestHash0a1');
      expect(refreshed.sampleUrl, post.sampleUrl);
      expect(refreshed.originalUrl, post.originalUrl);
    });

    test('declares truthful Sankaku v2 capabilities', () {
      final dio = KitsuHttpClient.createDio(
        httpClientAdapter: _RecordingHttpClientAdapter(
          (_) async => _jsonResponse(<String, dynamic>{}),
        ),
      );
      final adapter = SankakuAdapter(
        BooruAdapterDependencies(siteContext: chanSiteContext, dio: dio),
      );

      expect(adapter.apiType, BooruApiType.sankaku);
      expect(adapter.apiBaseUrl, 'https://sankakuapi.com');
      expect(
          adapter.capabilities.paginationMode, BooruPaginationMode.tokenCursor);
      expect(adapter.capabilities.supportsIdCursorPagination, isFalse);
      expect(adapter.capabilities.hasExpiringMediaUrls, isTrue);
      expect(adapter.capabilities.supportsTagAutocomplete, isTrue);
      expect(adapter.capabilities.supportsTagCategories, isTrue);
      expect(adapter.capabilities.supportsBatchPostLookup, isFalse);
      expect(adapter.capabilities.maxPostsPerPage, 100);
    });

    test(
        'fetches keyset-paginated posts with meta.next cursor and parses signed expiry, ratings, categories, and video/gif flags',
        () async {
      const expiryEpoch = 1767225600; // 2026-01-01T00:00:00Z
      const earlierThumbEpoch = 1767222000; // 2025-12-31T23:00:00Z

      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.host, 'sankakuapi.com');
        expect(options.uri.path, '/posts/keyset');
        expect(options.uri.queryParameters['limit'], '20');
        expect(
          options.uri.queryParameters['tags'],
          'scenery rating:s order:popular',
        );
        expect(options.uri.queryParameters['next'], 'cursor-token-abc');

        return _jsonResponse(<String, dynamic>{
          'meta': <String, dynamic>{
            'next': 'cursor-token-def',
            'prev': 'cursor-token-prev',
          },
          'data': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 123456,
              'rating': 's',
              'status': 'active',
              'md5': 'ABCDEF0123456789ABCDEF0123456789',
              'file_url':
                  'https://s.sankakucomplex.com/data/ab/cd/file.png?e=$expiryEpoch&m=sig1',
              'sample_url':
                  'https://s.sankakucomplex.com/data/sample/ab/cd/sample.jpg?e=$expiryEpoch&m=sig2',
              'preview_url':
                  'https://s.sankakucomplex.com/data/preview/ab/cd/preview.jpg?e=$earlierThumbEpoch&m=sig3',
              'width': 1920,
              'height': 1080,
              'file_type': 'image/png',
              'total_score': 88,
              'source': 'https://example.org/art/123',
              'created_at': <String, dynamic>{
                'json_class': 'Time',
                's': 1700000000,
                'n': 0
              },
              'parent_id': 123400,
              'has_children': true,
              'is_premium': false,
              'tags': <Map<String, dynamic>>[
                <String, dynamic>{'id': 1, 'name': 'artist_name', 'type': 1},
                <String, dynamic>{'id': 2, 'name': 'studio_x', 'type': 2},
                <String, dynamic>{'id': 3, 'name': 'series_y', 'type': 3},
                <String, dynamic>{'id': 4, 'name': 'char_z', 'type': 4},
                <String, dynamic>{'id': 5, 'name': 'fox_girl', 'type': 5},
                <String, dynamic>{'id': 6, 'name': 'highres', 'type': 9},
                <String, dynamic>{'id': 7, 'name': 'scenery', 'type': 0},
              ],
            },
            <String, dynamic>{
              'id': 'XbayejlPvaG',
              'rating': 'q',
              'status': 'active',
              'md5': '00112233445566778899AABBCCDDEEFF',
              'file_url':
                  'https://v.sankakucomplex.com/data/00/11/clip.mp4?e=$expiryEpoch&m=vsig',
              'preview_url':
                  'https://s.sankakucomplex.com/data/preview/00/11/thumb.jpg?e=$expiryEpoch&m=tsig',
              'file_width': 1280,
              'file_height': 720,
              'file_type': 'video/mp4',
              'is_premium': true,
              'tags': <Map<String, dynamic>>[
                <String, dynamic>{'name': 'animated', 'type': 9},
              ],
            },
          ],
        });
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: SankakuAdapter.buildScopedAuthConfig(
          siteContext: chanSiteContext,
          credentials: const ProfileCredentials(
            oauthAccessToken: 'synthetic-bearer-token',
          ),
        ),
        httpClientAdapter: httpAdapter,
      );

      final adapter = SankakuAdapter(
        BooruAdapterDependencies(siteContext: chanSiteContext, dio: dio),
      );

      final result = await adapter.fetchPosts(
        const FeedPageRequest(
          tags: <String>['scenery'],
          cursor: 'cursor-token-abc',
          limit: 20,
          sortOrder: PostSortOrder.favorites,
          ratingFilter: PostRating.general,
        ),
      );

      expect(result.rawPostCount, 2);
      expect(result.rawMinPostId, 123456);
      expect(result.nextCursor, 'cursor-token-def');
      expect(result.hasMore, isTrue);
      expect(result.posts, hasLength(2));

      final first = result.posts[0];
      expect(first.postId, '123456');
      expect(first.numericId, 123456);
      expect(first.rating, PostRating.general);
      expect(first.mediaFormat, 'png');
      expect(first.isVideo, isFalse);
      expect(first.isAnimated, isFalse);
      expect(first.width, 1920);
      expect(first.height, 1080);
      expect(first.score, 88);
      expect(first.parentId, '123400');
      expect(first.hasChildren, isTrue);
      expect(
        first.urlExpiresAt,
        DateTime.fromMillisecondsSinceEpoch(
          earlierThumbEpoch * 1000,
          isUtc: true,
        ),
      );
      expect(
        first.createdAt,
        DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000, isUtc: true),
      );
      expect(first.tagCategories['artist_name'], TagCategory.artist);
      expect(first.tagCategories['studio_x'], TagCategory.studio);
      expect(first.tagCategories['series_y'], TagCategory.copyright);
      expect(first.tagCategories['char_z'], TagCategory.character);
      expect(first.tagCategories['fox_girl'], TagCategory.species);
      expect(first.tagCategories['highres'], TagCategory.meta);
      expect(first.tagCategories['scenery'], TagCategory.general);
      expect(
        first.sourceUrl,
        'https://chan.sankakucomplex.com/posts/123456',
      );

      final second = result.posts[1];
      expect(second.postId, 'XbayejlPvaG');
      expect(second.numericId, isNull);
      expect(second.rating, PostRating.questionable);
      expect(second.mediaFormat, 'mp4');
      expect(second.isVideo, isTrue);
      expect(second.isAnimated, isTrue);
      expect(second.rawMetadata?['is_premium'], isTrue);
    });

    test(
        'supports both legacy numeric IDs and alphanumeric sankaku.app hash IDs in fetchPostById',
        () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        if (options.uri.path == '/posts/987654') {
          return _jsonResponse(<String, dynamic>{
            'id': 987654,
            'rating': 'e',
            'status': 'active',
            'file_url':
                'https://s.sankakucomplex.com/data/file.gif?e=1767225600',
            'file_type': 'image/gif',
          });
        }
        if (options.uri.path == '/posts/XbayejlPvaG') {
          return _jsonResponse(<String, dynamic>{
            'id': 'XbayejlPvaG',
            'rating': 's',
            'status': 'active',
            'file_url':
                'https://s.sankakucomplex.com/data/hash.webp?e=1767229200',
            'file_type': 'image/webp',
          });
        }
        return _jsonResponse(<String, dynamic>{'error': 'not_found'},
            statusCode: 404);
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: SankakuAdapter.buildScopedAuthConfig(
          siteContext: appSiteContext,
          credentials: const ProfileCredentials(oauthAccessToken: 'tok-abc'),
        ),
        httpClientAdapter: httpAdapter,
      );

      final adapter = SankakuAdapter(
        BooruAdapterDependencies(siteContext: appSiteContext, dio: dio),
      );
      expect(adapter.apiBaseUrl, 'https://sankakuapi.com');

      final numericPost = await adapter.fetchPostById('987654');
      expect(numericPost, isNotNull);
      expect(numericPost!.postId, '987654');
      expect(numericPost.numericId, 987654);
      expect(numericPost.rating, PostRating.explicit);
      expect(numericPost.isAnimated, isTrue);
      expect(numericPost.isVideo, isFalse);

      final hashPost = await adapter.fetchPostById('XbayejlPvaG');
      expect(hashPost, isNotNull);
      expect(hashPost!.postId, 'XbayejlPvaG');
      expect(hashPost.numericId, isNull);
      expect(hashPost.sourceUrl, 'https://sankaku.app/posts/XbayejlPvaG');
      expect(adapter.buildPostPageUrl('XbayejlPvaG'),
          'https://sankaku.app/posts/XbayejlPvaG');

      final missing = await adapter.fetchPostById('doesNotExist');
      expect(missing, isNull);
    });

    test(
        'scopes Bearer auth STRICTLY to Sankaku API host and NEVER leaks to CDN hosts',
        () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        return _jsonResponse(<String, dynamic>{'ok': true});
      });

      final authConfig = SankakuAdapter.buildScopedAuthConfig(
        siteContext: chanSiteContext,
        credentials: const ProfileCredentials(
          oauthAccessToken: 'secret-sankaku-bearer-xyz',
        ),
      );

      expect(authConfig.allowedHosts, <String>{'sankakuapi.com'});
      expect(
          authConfig.toString(), isNot(contains('secret-sankaku-bearer-xyz')));

      final dio = KitsuHttpClient.createDio(
        authConfig: authConfig,
        httpClientAdapter: httpAdapter,
      );

      // 1. API host receives Bearer token.
      await dio.get<dynamic>('https://sankakuapi.com/posts/123');
      // 2. CDN hosts MUST NOT receive Authorization header.
      await dio.get<dynamic>(
        'https://s.sankakucomplex.com/data/ab/cd/file.jpg?e=1767225600&m=sig',
      );
      await dio.get<dynamic>(
        'https://v.sankakucomplex.com/data/ab/cd/video.mp4?e=1767225600&m=sig',
      );
      // 3. Web host MUST NOT receive API Bearer token either.
      await dio.get<dynamic>('https://chan.sankakucomplex.com/post/show/123');

      expect(httpAdapter.recordedRequests, hasLength(4));
      expect(
        httpAdapter.recordedRequests[0].headers['Authorization'],
        'Bearer secret-sankaku-bearer-xyz',
      );
      expect(
        httpAdapter.recordedRequests[1].headers['Authorization'],
        isNull,
      );
      expect(
        httpAdapter.recordedRequests[2].headers['Authorization'],
        isNull,
      );
      expect(
        httpAdapter.recordedRequests[3].headers['Authorization'],
        isNull,
      );
    });

    test(
        'exchanges credentials via POST /auth/token and persists tokens to SecureCredentialStore without leaking secrets',
        () async {
      final store = InMemorySecureCredentialStore();
      await store.writeCredentials(
        chanSiteContext.secureStorageKey!,
        const ProfileCredentials(login: 'synthetic_user'),
      );

      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.method, 'POST');
        expect(options.uri.toString(), 'https://sankakuapi.com/auth/token');
        final body = options.data as Map<String, dynamic>;
        expect(body['login'], 'synthetic_user');
        expect(body['password'], 'synthetic-pass-123');

        return _jsonResponse(<String, dynamic>{
          'success': true,
          'access_token': 'fresh-access-token-001',
          'refresh_token': 'fresh-refresh-token-002',
          'token_type': 'Bearer',
          'expires_in': 86400,
        });
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = SankakuAdapter(
        BooruAdapterDependencies(
          siteContext: chanSiteContext,
          dio: dio,
          credentialStore: store,
        ),
      );

      final tokenResult = await adapter.authenticateWithCredentials(
        login: 'synthetic_user',
        password: 'synthetic-pass-123',
      );

      expect(tokenResult.accessToken, 'fresh-access-token-001');
      expect(tokenResult.refreshToken, 'fresh-refresh-token-002');
      expect(tokenResult.expiresInSeconds, 86400);
      expect(tokenResult.toString(), isNot(contains('fresh-access-token-001')));
      expect(
          tokenResult.toString(), isNot(contains('fresh-refresh-token-002')));

      final saved =
          await store.readCredentials(chanSiteContext.secureStorageKey!);
      expect(saved, isNotNull);
      expect(saved!.login, 'synthetic_user');
      expect(saved.oauthAccessToken, 'fresh-access-token-001');
      expect(saved.oauthRefreshToken, 'fresh-refresh-token-002');
    });

    test('parses tag autocomplete from /tags/autosuggestCreating', () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.path, '/tags/autosuggestCreating');
        expect(options.uri.queryParameters['tag'], 'kits');
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 10,
            'name': 'kitsune',
            'type': 0,
            'post_count': 4200,
          },
          <String, dynamic>{
            'id': 11,
            'tagName': 'kitsune_artist',
            'name': 'Kitsune Artist',
            'type': 1,
            'count': 150,
          },
          <String, dynamic>{'name': 'Kitsune\t  Spirit', 'tagName': ''},
          <String, dynamic>{'tag': ' kitsune  lore '},
        ]);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = SankakuAdapter(
        BooruAdapterDependencies(siteContext: chanSiteContext, dio: dio),
      );

      final suggestions = await adapter.autocompleteTags('kits', limit: 10);
      expect(suggestions.map((suggestion) => suggestion.name),
          ['kitsune', 'kitsune_artist', 'Kitsune_Spirit', 'kitsune_lore']);
      expect(suggestions[0].name, 'kitsune');
      expect(suggestions[0].postCount, 4200);
      expect(suggestions[0].category, TagCategory.general);
      expect(suggestions[1].name, 'kitsune_artist');
      expect(suggestions[1].postCount, 150);
      expect(suggestions[1].category, TagCategory.artist);
    });

    test('handles deleted posts (status=deleted, 404, 410) in refreshPostMedia',
        () async {
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        if (options.uri.path == '/posts/del-status') {
          return _jsonResponse(<String, dynamic>{
            'id': 'del-status',
            'status': 'deleted',
            'rating': 's',
          });
        }
        if (options.uri.path == '/posts/del-404') {
          return _jsonResponse(<String, dynamic>{'error': 'not_found'},
              statusCode: 404);
        }
        if (options.uri.path == '/posts/del-410') {
          return _jsonResponse(<String, dynamic>{'error': 'gone'},
              statusCode: 410);
        }
        return _jsonResponse(<String, dynamic>{
          'id': 'ok-1',
          'status': 'active',
          'preview_url': 'https://s.sankakucomplex.com/p.jpg?e=1800000000',
          'sample_url': 'https://s.sankakucomplex.com/s.jpg?e=1800000000',
          'file_url': 'https://s.sankakucomplex.com/f.png?e=1800000000',
        });
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = SankakuAdapter(
        BooruAdapterDependencies(siteContext: chanSiteContext, dio: dio),
      );

      expect((await adapter.refreshPostMedia('del-status')).isDeleted, isTrue);
      expect((await adapter.refreshPostMedia('del-404')).isDeleted, isTrue);
      expect((await adapter.refreshPostMedia('del-410')).isDeleted, isTrue);

      final ok = await adapter.refreshPostMedia('ok-1');
      expect(ok.isDeleted, isFalse);
      expect(ok.thumbnailUrl, contains('p.jpg?e=1800000000'));
      expect(
        ok.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(1800000000 * 1000, isUtc: true),
      );
    });

    test(
        'parseSignedUrlExpiry handles e=, Expires=, missing params, and safety margin',
        () {
      final now = DateTime.utc(2026, 6, 1, 12, 0, 0);
      final in10Min =
          now.add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/ 1000;
      final in2Min =
          now.add(const Duration(minutes: 2)).millisecondsSinceEpoch ~/ 1000;
      final past =
          now.subtract(const Duration(minutes: 1)).millisecondsSinceEpoch ~/
              1000;

      expect(
        isUrlExpiredOrExpiring(
          'https://s.sankakucomplex.com/img.jpg?e=$in10Min&m=abc',
          now: now,
        ),
        isFalse,
      );
      expect(
        isUrlExpiredOrExpiring(
          'https://s.sankakucomplex.com/img.jpg?e=$in2Min&m=abc',
          now: now,
        ),
        isTrue,
      );
      expect(
        isUrlExpiredOrExpiring(
          'https://s.sankakucomplex.com/img.jpg?Expires=$past',
          now: now,
        ),
        isTrue,
      );
      expect(
        isUrlExpiredOrExpiring(
          'https://s.sankakucomplex.com/static.jpg',
          now: now,
        ),
        isFalse,
      );
      expect(isUrlExpiredOrExpiring(null, now: now), isTrue);
    });

    test('validateCredentials returns true on 200 and false on 401/403',
        () async {
      var status = 200;
      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.path, '/users/me');
        if (status == 200) {
          return _jsonResponse(<String, dynamic>{'id': 42, 'name': 'demo'});
        }
        return _jsonResponse(<String, dynamic>{'error': 'unauthorized'},
            statusCode: status);
      });

      const creds = ProfileCredentials(oauthAccessToken: 'tok-validate');
      final dio = KitsuHttpClient.createDio(
        authConfig: SankakuAdapter.buildScopedAuthConfig(
          siteContext: chanSiteContext,
          credentials: creds,
        ),
        httpClientAdapter: httpAdapter,
      );
      final adapter = SankakuAdapter(
        BooruAdapterDependencies(
          siteContext: chanSiteContext,
          dio: dio,
          credentials: creds,
        ),
      );

      expect(await adapter.validateCredentials(), isTrue);
      status = 401;
      expect(await adapter.validateCredentials(), isFalse);
      status = 403;
      expect(await adapter.validateCredentials(), isFalse);
    });

    test(
        'refreshAccessToken exchanges refresh_token and updates SecureCredentialStore',
        () async {
      final store = InMemorySecureCredentialStore();
      await store.writeCredentials(
        chanSiteContext.secureStorageKey!,
        const ProfileCredentials(
          login: 'synthetic_user',
          oauthAccessToken: 'expired-token',
          oauthRefreshToken: 'existing-refresh-token',
        ),
      );

      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.method, 'POST');
        expect(options.uri.path, '/auth/token');
        final body = options.data as Map<String, dynamic>;
        expect(body['refresh_token'], 'existing-refresh-token');
        return _jsonResponse(<String, dynamic>{
          'access_token': 'rotated-access-token',
          'refresh_token': 'rotated-refresh-token',
          'expires_in': 3600,
        });
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: httpAdapter);
      final adapter = SankakuAdapter(
        BooruAdapterDependencies(
          siteContext: chanSiteContext,
          dio: dio,
          credentials: const ProfileCredentials(
            login: 'synthetic_user',
            oauthRefreshToken: 'existing-refresh-token',
          ),
          credentialStore: store,
        ),
      );

      final refreshed = await adapter.refreshAccessToken();
      expect(refreshed.accessToken, 'rotated-access-token');
      expect(refreshed.refreshToken, 'rotated-refresh-token');

      final persisted =
          await store.readCredentials(chanSiteContext.secureStorageKey!);
      expect(persisted?.oauthAccessToken, 'rotated-access-token');
      expect(persisted?.oauthRefreshToken, 'rotated-refresh-token');
      expect(persisted?.login, 'synthetic_user');
    });

    test(
        'anonymous profile NEVER attaches leftover Bearer token and validates against /posts/keyset',
        () async {
      const anonContext = BooruSiteContext(
        serverId: 1,
        profileId: 12,
        apiType: BooruApiType.sankaku,
        baseUrl: 'https://chan.sankakucomplex.com',
        authType: AuthType.anonymous,
        secureStorageKey: 'kitsu.profile.anon-leftover.creds',
      );
      const leftoverCreds = ProfileCredentials(
        oauthAccessToken: 'leftover-secret-token',
      );

      final authConfig = SankakuAdapter.buildScopedAuthConfig(
        siteContext: anonContext,
        credentials: leftoverCreds,
      );
      expect(authConfig.hasCredentials, isFalse);
      expect(authConfig.allowedHosts, isEmpty);

      final httpAdapter = _RecordingHttpClientAdapter((options) async {
        expect(options.headers['Authorization'], isNull);
        expect(options.uri.path, '/posts/keyset');
        expect(options.uri.queryParameters['limit'], '1');
        return _jsonResponse(<String, dynamic>{
          'meta': <String, dynamic>{'next': null},
          'data': <dynamic>[],
        });
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: authConfig,
        httpClientAdapter: httpAdapter,
      );
      final adapter = SankakuAdapter(
        BooruAdapterDependencies(
          siteContext: anonContext,
          dio: dio,
          credentials: leftoverCreds,
        ),
      );

      expect(await adapter.validateCredentials(), isTrue);
      expect(httpAdapter.recordedRequests, hasLength(1));
    });
  });
}
