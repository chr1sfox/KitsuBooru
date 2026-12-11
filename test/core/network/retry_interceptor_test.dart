import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/network/network.dart';

typedef _MockAdapterHandler = Future<ResponseBody> Function(
  RequestOptions options,
  int attemptNumber,
);

class _SequencedHttpClientAdapter implements HttpClientAdapter {
  _SequencedHttpClientAdapter(this._handler);

  final _MockAdapterHandler _handler;
  int callCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    callCount += 1;
    return _handler(options, callCount);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _response(
  int statusCode, {
  Object body = const <String, dynamic>{},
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
  group('RetryInterceptor & KitsuNetworkException', () {
    test('retries HTTP 429 respecting Retry-After delta-seconds header',
        () async {
      final recordedDelays = <Duration>[];
      final adapter = _SequencedHttpClientAdapter((options, attempt) async {
        if (attempt == 1) {
          return _response(
            429,
            headers: const <String, List<String>>{
              'retry-after': <String>['3'],
            },
          );
        }
        return _response(200, body: <String, dynamic>{'recovered': true});
      });

      final dio = KitsuHttpClient.createDio(
        retryDelay: (d) async => recordedDelays.add(d),
        httpClientAdapter: adapter,
      );

      final result = await dio.get<Map<String, dynamic>>(
        'https://danbooru.donmai.us/posts.json',
      );

      expect(result.statusCode, 200);
      expect(adapter.callCount, 2);
      expect(recordedDelays, <Duration>[const Duration(seconds: 3)]);
    });

    test('retries HTTP 429 respecting a short Retry-After HTTP-date header',
        () async {
      final fixedNow = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final recordedDelays = <Duration>[];

      final adapter = _SequencedHttpClientAdapter((options, attempt) async {
        if (attempt == 1) {
          // Two seconds after fixedNow.
          return _response(
            429,
            headers: const <String, List<String>>{
              'retry-after': <String>['Fri, 04 Dec 2026 12:00:02 GMT'],
            },
          );
        }
        return _response(200, body: <String, dynamic>{'ok': true});
      });

      final dio = KitsuHttpClient.createDio(
        now: () => fixedNow,
        maxRetryDelay: const Duration(seconds: 30),
        retryDelay: (d) async => recordedDelays.add(d),
        httpClientAdapter: adapter,
      );

      final result = await dio.get<Map<String, dynamic>>(
        'https://e621.net/posts.json',
      );

      expect(result.statusCode, 200);
      expect(adapter.callCount, 2);
      expect(recordedDelays, <Duration>[
        const Duration(seconds: 2),
      ]);
    });

    for (final header in <String?>[null, '0', '1.5', '3']) {
      test('HTTP 429 retries at most once with Retry-After $header', () async {
        final recordedDelays = <Duration>[];
        final adapter = _SequencedHttpClientAdapter((_, __) async => _response(
              429,
              headers: header == null ? null : {'retry-after': [header]},
            ));
        final dio = KitsuHttpClient.createDio(
          retryDelay: (d) async => recordedDelays.add(d),
          httpClientAdapter: adapter,
        );

        await expectLater(
          () => KitsuHttpClient.guard(
              () => dio.get<dynamic>('https://booru.example.test/posts.json')),
          throwsA(isA<KitsuNetworkException>()
              .having((e) => e.code, 'code', NetworkErrorCode.rateLimited)
              .having((e) => e.statusCode, 'statusCode', 429)
              .having((e) => e.retryAfter, 'retryAfter',
                  parseRetryAfterHeader(header))),
        );
        expect(adapter.callCount, 2);
        expect(recordedDelays, hasLength(1));
        if (header != null) {
          expect(recordedDelays.single, parseRetryAfterHeader(header));
        }
      });
    }

    for (final (header, expectedDelay) in <(String, Duration)>[
      ('3.001', const Duration(milliseconds: 3001)),
      ('7', const Duration(seconds: 7)),
      ('Fri, 04 Dec 2026 12:05:00 GMT', const Duration(minutes: 5)),
    ]) {
      test('HTTP 429 fails fast and preserves long Retry-After $header',
          () async {
        final recordedDelays = <Duration>[];
        final adapter = _SequencedHttpClientAdapter((_, __) async => _response(
              429,
              headers: {'retry-after': [header]},
            ));
        final dio = KitsuHttpClient.createDio(
          now: () => DateTime.utc(2026, 12, 4, 12),
          // The decision must use the server's value before clamping delay.
          maxRetryDelay: const Duration(seconds: 1),
          retryDelay: (d) async => recordedDelays.add(d),
          httpClientAdapter: adapter,
        );

        await expectLater(
          () => KitsuHttpClient.guard(
              () => dio.get<dynamic>('https://booru.example.test/posts.json')),
          throwsA(isA<KitsuNetworkException>()
              .having((e) => e.code, 'code', NetworkErrorCode.rateLimited)
              .having((e) => e.statusCode, 'statusCode', 429)
              .having((e) => e.retryAfter, 'retryAfter', expectedDelay)),
        );
        expect(adapter.callCount, 1);
        expect(recordedDelays, isEmpty);
      });
    }

    test('HTTP 429 respects disabled retries', () async {
      final recordedDelays = <Duration>[];
      final adapter = _SequencedHttpClientAdapter(
          (_, __) async => _response(429));
      final dio = KitsuHttpClient.createDio(
        maxRetries: 0,
        retryDelay: (d) async => recordedDelays.add(d),
        httpClientAdapter: adapter,
      );
      await expectLater(
        () => KitsuHttpClient.guard(
            () => dio.get<dynamic>('https://booru.example.test/posts.json')),
        throwsA(isA<KitsuNetworkException>()
            .having((e) => e.code, 'code', NetworkErrorCode.rateLimited)),
      );
      expect(adapter.callCount, 1);
      expect(recordedDelays, isEmpty);
    });

    test('mixed transient failures cannot reset the HTTP 429 retry budget',
        () async {
      final recordedDelays = <Duration>[];
      final adapter = _SequencedHttpClientAdapter((_, attempt) async =>
          _response(attempt == 2 ? 503 : 429));
      final dio = KitsuHttpClient.createDio(
        retryDelay: (d) async => recordedDelays.add(d),
        httpClientAdapter: adapter,
      );
      await expectLater(
        () => KitsuHttpClient.guard(
            () => dio.get<dynamic>('https://booru.example.test/posts.json')),
        throwsA(isA<KitsuNetworkException>()
            .having((e) => e.code, 'code', NetworkErrorCode.rateLimited)),
      );
      expect(adapter.callCount, 3);
      expect(recordedDelays, hasLength(2));
    });

    test(
        'retries HTTP 503 with bounded exponential backoff up to maxRetries '
        'and throws typed KitsuNetworkException', () async {
      final recordedDelays = <Duration>[];
      final adapter = _SequencedHttpClientAdapter(
        (options, attempt) async => _response(503),
      );

      final dio = KitsuHttpClient.createDio(
        maxRetries: 3,
        baseRetryDelay: const Duration(milliseconds: 500),
        maxRetryDelay: const Duration(seconds: 30),
        random: Random(42),
        retryDelay: (d) async => recordedDelays.add(d),
        httpClientAdapter: adapter,
      );

      await expectLater(
        () => KitsuHttpClient.guard(
          () => dio.get<dynamic>('https://gelbooru.com/index.php'),
        ),
        throwsA(
          isA<KitsuNetworkException>()
              .having((e) => e.code, 'code', NetworkErrorCode.serverUnavailable)
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.host, 'host', 'gelbooru.com'),
        ),
      );

      // 1 initial + 3 retries = 4 total attempts.
      expect(adapter.callCount, 4);
      expect(recordedDelays, hasLength(3));
      // Equal jitter bounds: attempt 1 -> [250..500], 2 -> [500..1000], 3 -> [1000..2000].
      expect(recordedDelays[0].inMilliseconds, inInclusiveRange(250, 500));
      expect(recordedDelays[1].inMilliseconds, inInclusiveRange(500, 1000));
      expect(recordedDelays[2].inMilliseconds, inInclusiveRange(1000, 2000));
    });

    test('retries transient timeout and connection errors until recovery',
        () async {
      final recordedDelays = <Duration>[];
      final adapter = _SequencedHttpClientAdapter((options, attempt) async {
        if (attempt == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionTimeout,
          );
        }
        if (attempt == 2) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        return _response(200, body: <String, dynamic>{'ok': true});
      });

      final dio = KitsuHttpClient.createDio(
        retryDelay: (d) async => recordedDelays.add(d),
        httpClientAdapter: adapter,
      );

      final response = await dio.get<Map<String, dynamic>>(
        'https://yande.re/post.json',
      );
      expect(response.statusCode, 200);
      expect(adapter.callCount, 3);
      expect(recordedDelays, hasLength(2));
    });

    test('NEVER retries HTTP 400, 401, 403, 404, 422 and maps error codes',
        () async {
      final cases = <(int, NetworkErrorCode, Map<String, List<String>>?)>[
        (400, NetworkErrorCode.invalidResponse, null),
        (401, NetworkErrorCode.unauthorized, null),
        (
          401,
          NetworkErrorCode.expiredToken,
          const <String, List<String>>{
            'www-authenticate': <String>['Bearer error="invalid_token"'],
          },
        ),
        (403, NetworkErrorCode.forbidden, null),
        (404, NetworkErrorCode.notFound, null),
        (422, NetworkErrorCode.invalidResponse, null),
      ];

      for (final (statusCode, expectedCode, headers) in cases) {
        final recordedDelays = <Duration>[];
        final adapter = _SequencedHttpClientAdapter(
          (options, attempt) async => _response(statusCode, headers: headers),
        );

        final dio = KitsuHttpClient.createDio(
          retryDelay: (d) async => recordedDelays.add(d),
          httpClientAdapter: adapter,
        );

        await expectLater(
          () => KitsuHttpClient.guard(
            () => dio.get<dynamic>('https://danbooru.donmai.us/posts.json'),
          ),
          throwsA(
            isA<KitsuNetworkException>()
                .having((e) => e.code, 'code', expectedCode)
                .having((e) => e.statusCode, 'statusCode', statusCode),
          ),
        );

        expect(
          adapter.callCount,
          1,
          reason: 'HTTP $statusCode must NOT be retried',
        );
        expect(recordedDelays, isEmpty);
      }
    });

    test('NEVER retries cancelled requests and aborts if cancelled during backoff',
        () async {
      final cancelToken = CancelToken();
      final adapter = _SequencedHttpClientAdapter((options, attempt) async {
        return _response(503);
      });

      final dio = KitsuHttpClient.createDio(
        retryDelay: (d) async {
          cancelToken.cancel('user scrolled away');
        },
        httpClientAdapter: adapter,
      );

      await expectLater(
        () => KitsuHttpClient.guard(
          () => dio.get<dynamic>(
            'https://gelbooru.com/index.php',
            cancelToken: cancelToken,
          ),
        ),
        throwsA(
          isA<KitsuNetworkException>()
              .having((e) => e.code, 'code', NetworkErrorCode.cancelled),
        ),
      );

      // Should NOT have dispatched a second attempt after cancel.
      expect(adapter.callCount, 1);
    });

    test('mapDioException and KitsuNetworkException.toString never leak secrets',
        () async {
      final adapter = _SequencedHttpClientAdapter(
        (options, attempt) async => _response(401),
      );

      final dio = KitsuHttpClient.createDio(
        authConfig: const ScopedAuthConfig(
          allowedHosts: <String>{'gelbooru.com'},
          authHeaders: <String, String>{
            'Authorization': 'Basic super_secret_auth',
          },
          authQueryParams: <String, String>{
            'api_key': 'secret_gelbooru_key_987',
            'user_id': '77777',
          },
        ),
        httpClientAdapter: adapter,
      );

      late KitsuNetworkException captured;
      try {
        await KitsuHttpClient.guard(
          () => dio.get<dynamic>('https://gelbooru.com/index.php'),
        );
      } on KitsuNetworkException catch (e) {
        captured = e;
      }

      expect(captured.code, NetworkErrorCode.unauthorized);
      expect(captured.host, 'gelbooru.com');
      final text = captured.toString();
      expect(text, isNot(contains('super_secret_auth')));
      expect(text, isNot(contains('secret_gelbooru_key_987')));
      expect(text, isNot(contains('77777')));
    });

    test('parseRetryAfterHeader handles seconds, decimals, HTTP-date, and invalid values',
        () {
      final now = DateTime.utc(2026, 12, 4, 10, 0, 0);

      expect(parseRetryAfterHeader('15', now: now), const Duration(seconds: 15));
      expect(
        parseRetryAfterHeader('1.5', now: now),
        const Duration(milliseconds: 1500),
      );
      expect(parseRetryAfterHeader('-5', now: now), Duration.zero);
      expect(
        parseRetryAfterHeader('Fri, 04 Dec 2026 10:01:30 GMT', now: now),
        const Duration(seconds: 90),
      );
      expect(
        parseRetryAfterHeader('Fri, 04 Dec 2026 09:59:00 GMT', now: now),
        Duration.zero,
      );
      expect(parseRetryAfterHeader('not-a-date', now: now), isNull);
      expect(parseRetryAfterHeader(null, now: now), isNull);
    });
  });
}
