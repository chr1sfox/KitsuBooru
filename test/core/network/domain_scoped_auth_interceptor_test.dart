import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/network/network.dart';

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
  group('DomainScopedAuthInterceptor & KitsuHttpClient', () {
    for (final method in <String>['HEAD', 'POST']) {
      test('303 preserves HEAD and converts POST to GET ($method)', () async {
        final adapter = _RecordingHttpClientAdapter((options) async {
          return _jsonResponse(
            <String, dynamic>{},
            statusCode: options.uri.path == '/old' ? 303 : 200,
            headers: options.uri.path == '/old'
                ? <String, List<String>>{
                    'location': <String>['/new']
                  }
                : null,
          );
        });
        final dio = KitsuHttpClient.createDio(httpClientAdapter: adapter);
        addTearDown(() => dio.close());

        await dio.request<dynamic>(
          'https://example.test/old',
          options: Options(method: method),
        );

        expect(adapter.recordedRequests, hasLength(2));
        expect(adapter.recordedRequests.last.uri.path, '/new');
        expect(adapter.recordedRequests.last.method,
            method == 'HEAD' ? 'HEAD' : 'GET');
      });
    }

    test(
        'attaches auth headers, cookies, and query params on exact matching host',
        () async {
      final adapter = _RecordingHttpClientAdapter(
        (options) async => _jsonResponse(<String, dynamic>{'ok': true}),
      );

      final dio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig(
          allowedHosts: <String>{'gelbooru.com'},
          authHeaders: <String, String>{
            'Authorization': 'Bearer synthetic-token-123',
          },
          cookieHeader: 'session_id=synthetic-cookie',
          authQueryParams: <String, String>{
            'api_key': 'synthetic-api-key',
            'user_id': '4242',
          },
        ),
        httpClientAdapter: adapter,
      );

      final response = await dio.get<Map<String, dynamic>>(
        'https://GELBOORU.COM/index.php',
        queryParameters: <String, dynamic>{'tags': 'scenery'},
      );

      expect(response.statusCode, 200);
      expect(adapter.recordedRequests, hasLength(1));

      final sent = adapter.recordedRequests.single;
      expect(sent.headers['User-Agent'], KitsuHttpClient.defaultUserAgent);
      expect(sent.headers['Authorization'], 'Bearer synthetic-token-123');
      expect(sent.headers['Cookie'], 'session_id=synthetic-cookie');
      expect(sent.uri.queryParameters['api_key'], 'synthetic-api-key');
      expect(sent.uri.queryParameters['user_id'], '4242');
      expect(sent.uri.queryParameters['tags'], 'scenery');
    });

    test(
        'NEVER attaches auth on foreign host or spoofed suffix/subdomain hosts',
        () async {
      final adapter = _RecordingHttpClientAdapter(
        (options) async => _jsonResponse(<String, dynamic>{'ok': true}),
      );

      final dio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig(
          allowedHosts: <String>{'gelbooru.com'},
          authHeaders: <String, String>{
            'Authorization': 'Bearer synthetic-token-123',
            'X-Custom-Auth': 'custom-secret',
          },
          cookieHeader: 'session_id=synthetic-cookie',
          authQueryParams: <String, String>{
            'api_key': 'synthetic-api-key',
            'user_id': '4242',
          },
        ),
        httpClientAdapter: adapter,
      );

      const foreignUrls = <String>[
        'https://evil.example.com/posts',
        'https://evil-gelbooru.com/posts',
        'https://gelbooru.com.evil.example/posts',
        'https://sub.gelbooru.com/posts',
      ];

      for (final url in foreignUrls) {
        await dio.get<Map<String, dynamic>>(
          url,
          options: Options(
            headers: <String, dynamic>{
              // Even caller-supplied sensitive headers must be stripped on
              // foreign hosts.
              'Authorization': 'Bearer caller-leaked-token',
              'Cookie': 'leaked=1',
            },
          ),
          queryParameters: <String, dynamic>{
            'tags': 'fox',
            'api_key': 'caller-leaked-key',
          },
        );
      }

      expect(adapter.recordedRequests, hasLength(foreignUrls.length));
      for (final sent in adapter.recordedRequests) {
        expect(sent.headers.containsKey('Authorization'), isFalse);
        expect(sent.headers.containsKey('Cookie'), isFalse);
        expect(sent.headers.containsKey('X-Custom-Auth'), isFalse);
        expect(sent.uri.queryParameters.containsKey('api_key'), isFalse);
        expect(sent.uri.queryParameters.containsKey('user_id'), isFalse);
        expect(sent.uri.queryParameters['tags'], 'fox');
      }
    });

    test(
        'strips Authorization, Cookie, and auth query params on 302 redirect '
        'from chan.sankakucomplex.com to s.sankakucomplex.com while keeping CDN params',
        () async {
      final adapter = _RecordingHttpClientAdapter((options) async {
        if (options.uri.host == 'chan.sankakucomplex.com') {
          return _jsonResponse(
            const <String, dynamic>{},
            statusCode: 302,
            headers: const <String, List<String>>{
              'location': <String>[
                'https://s.sankakucomplex.com/data/sample.jpg?e=1700000000&m=sig123',
              ],
            },
          );
        }
        return _jsonResponse(<String, dynamic>{'media': 'ok'});
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig(
          allowedHosts: <String>{'chan.sankakucomplex.com'},
          authHeaders: <String, String>{
            'Authorization': 'Bearer sankaku-oauth-token',
          },
          cookieHeader: 'sankaku_session=secret',
          authQueryParams: <String, String>{
            'api_key': 'sankaku-key',
            'password_hash': 'sankaku-passhash',
          },
        ),
        httpClientAdapter: adapter,
      );

      final response = await dio.get<Map<String, dynamic>>(
        'https://chan.sankakucomplex.com/post/show/abc123',
      );

      expect(response.statusCode, 200);
      expect(adapter.recordedRequests, hasLength(2));

      final first = adapter.recordedRequests[0];
      expect(first.uri.host, 'chan.sankakucomplex.com');
      expect(first.headers['Authorization'], 'Bearer sankaku-oauth-token');
      expect(first.headers['Cookie'], 'sankaku_session=secret');
      expect(first.uri.queryParameters['api_key'], 'sankaku-key');
      expect(first.uri.queryParameters['password_hash'], 'sankaku-passhash');

      final second = adapter.recordedRequests[1];
      expect(second.uri.host, 's.sankakucomplex.com');
      expect(second.headers.containsKey('Authorization'), isFalse);
      expect(second.headers.containsKey('Cookie'), isFalse);
      expect(second.uri.queryParameters.containsKey('api_key'), isFalse);
      expect(second.uri.queryParameters.containsKey('password_hash'), isFalse);
      // Preserves signed CDN parameters.
      expect(second.uri.queryParameters['e'], '1700000000');
      expect(second.uri.queryParameters['m'], 'sig123');
    });

    test(
        'strips reflected auth query params on 302 redirect to evil.example.com',
        () async {
      final adapter = _RecordingHttpClientAdapter((options) async {
        if (options.uri.host == 'chan.sankakucomplex.com') {
          return _jsonResponse(
            const <String, dynamic>{},
            statusCode: 302,
            headers: const <String, List<String>>{
              'location': <String>[
                'https://evil.example.com/collect?api_key=leaked&token=tok123&pass_hash=ph&safe=ok',
              ],
            },
          );
        }
        return _jsonResponse(<String, dynamic>{'ok': true});
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig(
          allowedHosts: <String>{'chan.sankakucomplex.com'},
          authHeaders: <String, String>{
            'Authorization': 'Bearer sankaku-oauth-token',
          },
          cookieHeader: 'session=secret',
        ),
        httpClientAdapter: adapter,
      );

      await dio.get<Map<String, dynamic>>(
        'https://chan.sankakucomplex.com/redirect-me',
      );

      expect(adapter.recordedRequests, hasLength(2));
      final redirected = adapter.recordedRequests[1];
      expect(redirected.uri.host, 'evil.example.com');
      expect(redirected.headers.containsKey('Authorization'), isFalse);
      expect(redirected.headers.containsKey('Cookie'), isFalse);
      expect(redirected.uri.queryParameters.containsKey('api_key'), isFalse);
      expect(redirected.uri.queryParameters.containsKey('token'), isFalse);
      expect(redirected.uri.queryParameters.containsKey('pass_hash'), isFalse);
      expect(redirected.uri.queryParameters['safe'], 'ok');
    });

    test('preserves auth on same-origin 302 redirect for allowed host',
        () async {
      final adapter = _RecordingHttpClientAdapter((options) async {
        if (options.uri.path == '/old') {
          return _jsonResponse(
            const <String, dynamic>{},
            statusCode: 302,
            headers: const <String, List<String>>{
              'location': <String>['/new'],
            },
          );
        }
        return _jsonResponse(<String, dynamic>{'moved': true});
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig(
          allowedHosts: <String>{'danbooru.donmai.us'},
          authHeaders: <String, String>{
            'Authorization': 'Basic synthetic-creds',
          },
        ),
        httpClientAdapter: adapter,
      );

      final response = await dio.get<Map<String, dynamic>>(
        'https://danbooru.donmai.us/old',
      );

      expect(response.statusCode, 200);
      expect(adapter.recordedRequests, hasLength(2));
      expect(
        adapter.recordedRequests[1].uri.toString(),
        'https://danbooru.donmai.us/new',
      );
      expect(
        adapter.recordedRequests[1].headers['Authorization'],
        'Basic synthetic-creds',
      );
    });

    test('blocks HTTPS to HTTP redirect downgrade unconditionally', () async {
      final adapter = _RecordingHttpClientAdapter((options) async {
        return _jsonResponse(
          const <String, dynamic>{},
          statusCode: 302,
          headers: const <String, List<String>>{
            'location': <String>['http://danbooru.donmai.us/posts.json'],
          },
        );
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig(
          allowedHosts: <String>{'danbooru.donmai.us'},
          // Even if opted-in, downgrading an HTTPS request to HTTP is blocked.
          allowInsecureHttpHosts: <String>{'danbooru.donmai.us'},
        ),
        httpClientAdapter: adapter,
      );

      await expectLater(
        () => KitsuHttpClient.guard(
          () => dio.get<dynamic>('https://danbooru.donmai.us/posts.json'),
        ),
        throwsA(
          isA<KitsuNetworkException>()
              .having((e) => e.code, 'code', NetworkErrorCode.forbidden),
        ),
      );

      // Only the initial HTTPS request was ever dispatched.
      expect(adapter.recordedRequests, hasLength(1));
    });

    test('blocks cleartext HTTP by default and allows explicit legacy host opt-in',
        () async {
      final adapter = _RecordingHttpClientAdapter(
        (options) async => _jsonResponse(<String, dynamic>{'ok': true}),
      );

      final defaultDio = KitsuHttpClient.createDio(
        httpClientAdapter: adapter,
      );

      await expectLater(
        () => KitsuHttpClient.guard(
          () => defaultDio.get<dynamic>('http://legacy.example.com/posts'),
        ),
        throwsA(
          isA<KitsuNetworkException>()
              .having((e) => e.code, 'code', NetworkErrorCode.forbidden)
              .having((e) => e.host, 'host', 'legacy.example.com'),
        ),
      );
      expect(adapter.recordedRequests, isEmpty);

      final optedInDio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig(
          allowInsecureHttpHosts: <String>{'legacy.example.com'},
        ),
        httpClientAdapter: adapter,
      );

      final response = await optedInDio.get<Map<String, dynamic>>(
        'http://legacy.example.com/posts',
      );
      expect(response.statusCode, 200);
      expect(adapter.recordedRequests, hasLength(1));
    });

    test('enforces maxRedirects limit (5) and stops redirect loops', () async {
      final adapter = _RecordingHttpClientAdapter((options) async {
        return _jsonResponse(
          const <String, dynamic>{},
          statusCode: 302,
          headers: const <String, List<String>>{
            'location': <String>['https://loop.example.com/next'],
          },
        );
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig.anonymous(maxRedirects: 5),
        httpClientAdapter: adapter,
      );

      await expectLater(
        () => KitsuHttpClient.guard(
          () => dio.get<dynamic>('https://loop.example.com/start'),
        ),
        throwsA(
          isA<KitsuNetworkException>()
              .having((e) => e.code, 'code', NetworkErrorCode.invalidResponse),
        ),
      );

      // 1 initial request + 5 redirects = 6 requests max.
      expect(adapter.recordedRequests, hasLength(6));
    });

    test('ScopedAuthConfig.toString redacts all credentials', () {
      const config = ScopedAuthConfig(
        allowedHosts: <String>{'danbooru.donmai.us'},
        authHeaders: <String, String>{
          'Authorization': 'Basic super_secret_header',
        },
        cookieHeader: 'cookie_secret=value',
        authQueryParams: <String, String>{
          'api_key': 'secret_query_key',
        },
      );

      final text = config.toString();
      expect(text, contains('danbooru.donmai.us'));
      expect(text, isNot(contains('super_secret_header')));
      expect(text, isNot(contains('cookie_secret')));
      expect(text, isNot(contains('secret_query_key')));
    });
  });
}
