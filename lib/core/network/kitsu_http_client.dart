import 'dart:math';

import 'package:dio/dio.dart';

import 'domain_scoped_auth_interceptor.dart';
import 'network_exception.dart';
import 'retry_interceptor.dart';

/// Factory for creating configured [Dio] instances with Kitsu's default
/// headers, timeouts, domain-scoped auth isolation, and bounded retry policy.
abstract final class KitsuHttpClient {
  /// Default User-Agent sent with all Kitsu HTTP requests.
  static const String defaultUserAgent = 'Kitsu/0.1 (Android)';

  /// Public engine-specific identities, also safe for unauthenticated media.
  static const String zerochanUserAgent = 'Kitsu/1.0 - KitsuClient';
  static const String e621UserAgent = 'Kitsu/1.0 (KitsuClient)';

  static const Duration defaultConnectTimeout = Duration(seconds: 15);
  static const Duration defaultReceiveTimeout = Duration(seconds: 30);
  static const Duration defaultSendTimeout = Duration(seconds: 15);

  /// Creates a configured [Dio] instance with:
  /// - `User-Agent: Kitsu/0.1 (Android)` (overridable via [userAgent])
  /// - Sensible connect/receive/send timeouts
  /// - [DomainScopedAuthInterceptor] enforcing HTTPS-only, exact-host
  ///   credential scoping, and safe cross-origin redirect stripping
  /// - [RetryInterceptor] providing bounded exponential backoff + jitter
  ///   and `Retry-After` handling
  /// - Optional injectable [httpClientAdapter] for deterministic unit tests
  static Dio createDio({
    String? baseUrl,
    ScopedAuthConfig authConfig = const ScopedAuthConfig.anonymous(),
    String userAgent = defaultUserAgent,
    Duration connectTimeout = defaultConnectTimeout,
    Duration receiveTimeout = defaultReceiveTimeout,
    Duration sendTimeout = defaultSendTimeout,
    int maxRetries = RetryInterceptor.defaultMaxRetries,
    Duration baseRetryDelay = RetryInterceptor.defaultBaseDelay,
    Duration maxRetryDelay = RetryInterceptor.defaultMaxDelay,
    RetryDelayCallback? retryDelay,
    DateTime Function()? now,
    Random? random,
    Map<String, String>? defaultHeaders,
    HttpClientAdapter? httpClientAdapter,
  }) {
    final headers = <String, dynamic>{
      'User-Agent': userAgent,
      'Accept': 'application/json',
      if (defaultHeaders != null) ...defaultHeaders,
    };

    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl ?? '',
        connectTimeout: connectTimeout,
        receiveTimeout: receiveTimeout,
        sendTimeout: sendTimeout,
        headers: headers,
        followRedirects: true,
        maxRedirects: authConfig.maxRedirects,
      ),
    );

    if (httpClientAdapter != null) {
      dio.httpClientAdapter = httpClientAdapter;
    }

    dio.interceptors.addAll(<Interceptor>[
      DomainScopedAuthInterceptor(
        dio: dio,
        config: authConfig,
      ),
      RetryInterceptor(
        dio: dio,
        maxRetries: maxRetries,
        baseDelay: baseRetryDelay,
        maxDelay: maxRetryDelay,
        delay: retryDelay,
        now: now,
        random: random,
      ),
    ]);

    return dio;
  }

  /// Applies rotated credentials to an existing scoped client immediately.
  static void updateAuthConfig(Dio dio, ScopedAuthConfig config) {
    for (final interceptor
        in dio.interceptors.whereType<DomainScopedAuthInterceptor>()) {
      interceptor.updateConfig(config);
    }
  }

  /// Executes [operation] and converts any [DioException] into a secret-safe
  /// [KitsuNetworkException].
  static Future<T> guard<T>(
    Future<T> Function() operation, {
    DateTime? now,
  }) async {
    try {
      return await operation();
    } on KitsuNetworkException {
      rethrow;
    } on DioException catch (e) {
      throw mapDioException(e, now: now);
    }
  }
}
