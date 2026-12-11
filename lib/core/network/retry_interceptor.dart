import 'dart:math';

import 'package:dio/dio.dart';

import 'network_exception.dart';

/// Injectable async delay callback used by [RetryInterceptor] so unit tests
/// can verify retry schedules without real sleeps.
typedef RetryDelayCallback = Future<void> Function(Duration duration);

/// Bounded retry interceptor with exponential backoff, jitter, and
/// `Retry-After` support for transient HTTP and transport failures.
///
/// Retries:
/// - `connectionTimeout`, `receiveTimeout`, `sendTimeout`, `connectionError`
/// - HTTP `429`, `500`, `502`, `503`, `504`
/// - HTTP `429` gets at most one retry, only for absent/short `Retry-After`.
///
/// NEVER retries:
/// - HTTP `400`, `401`, `403`, `404`, `422`
/// - Cancelled requests (`CancelToken` / [DioExceptionType.cancel])
/// - Security policy rejections (e.g. cleartext HTTP or HTTPS downgrade)
///
/// On terminal failure, attaches a secret-safe [KitsuNetworkException] as
/// `DioException.error`.
class RetryInterceptor extends Interceptor {
  RetryInterceptor({
    required Dio dio,
    this.maxRetries = defaultMaxRetries,
    this.baseDelay = defaultBaseDelay,
    this.maxDelay = defaultMaxDelay,
    RetryDelayCallback? delay,
    DateTime Function()? now,
    Random? random,
  })  : assert(maxRetries >= 0, 'maxRetries must be non-negative'),
        _dio = dio,
        _delay = delay ?? Future<void>.delayed,
        _now = now ?? DateTime.now,
        _random = random ?? Random();

  static const int defaultMaxRetries = 3;
  static const Duration defaultBaseDelay = Duration(milliseconds: 500);
  static const Duration defaultMaxDelay = Duration(seconds: 30);
  static const Duration _maxRateLimitRetryAfter = Duration(seconds: 3);

  static const Set<int> retryableStatusCodes = <int>{
    429,
    500,
    502,
    503,
    504,
  };

  static const Set<int> nonRetryableStatusCodes = <int>{
    400,
    401,
    403,
    404,
    422,
  };

  static const String _retryAttemptExtraKey = '_kitsu_retry_attempt';
  static const String _rateLimitRetryExtraKey = '_kitsu_rate_limit_retry';

  final Dio _dio;
  final int maxRetries;
  final Duration baseDelay;
  final Duration maxDelay;
  final RetryDelayCallback _delay;
  final DateTime Function() _now;
  final Random _random;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final requestOptions = err.requestOptions;
    final attempt = (requestOptions.extra[_retryAttemptExtraKey] as int?) ?? 0;
    final rateLimitAttempt =
        (requestOptions.extra[_rateLimitRetryExtraKey] as int?) ?? 0;
    final isRateLimited = err.response?.statusCode == 429;

    if (attempt >= maxRetries ||
        (isRateLimited && rateLimitAttempt >= 1) ||
        !_shouldRetry(err)) {
      handler.reject(_wrapWithKitsuException(err));
      return;
    }

    final nextAttempt = attempt + 1;
    final waitDuration = _computeDelay(err, nextAttempt);

    if (requestOptions.cancelToken?.isCancelled == true) {
      handler.reject(_wrapCancelled(requestOptions));
      return;
    }

    await _delay(waitDuration);

    if (requestOptions.cancelToken?.isCancelled == true) {
      handler.reject(_wrapCancelled(requestOptions));
      return;
    }

    final nextExtra = Map<String, dynamic>.from(requestOptions.extra)
      ..[_retryAttemptExtraKey] = nextAttempt;
    if (isRateLimited) {
      nextExtra[_rateLimitRetryExtraKey] = rateLimitAttempt + 1;
    }
    final retryOptions = requestOptions.copyWith(extra: nextExtra);

    try {
      final response = await _dio.fetch<dynamic>(retryOptions);
      handler.resolve(response);
    } on DioException catch (retryErr) {
      handler.reject(
        retryErr.error is KitsuNetworkException
            ? retryErr
            : _wrapWithKitsuException(retryErr),
      );
    }
  }

  bool _shouldRetry(DioException err) {
    if (err.type == DioExceptionType.cancel ||
        err.requestOptions.cancelToken?.isCancelled == true) {
      return false;
    }

    if (err.response?.statusCode == 429) {
      final retryAfter = parseRetryAfterHeader(
        err.response?.headers.value('retry-after'),
        now: _now(),
      );
      if (retryAfter != null && retryAfter > _maxRateLimitRetryAfter) {
        return false;
      }
    }

    final innerError = err.error;
    if (innerError is KitsuNetworkException) {
      return innerError.isRetryable;
    }

    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.connectionError:
        return true;
      case DioExceptionType.badResponse:
        final statusCode = err.response?.statusCode;
        if (statusCode == null) return false;
        if (nonRetryableStatusCodes.contains(statusCode)) return false;
        return retryableStatusCodes.contains(statusCode);
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.unknown:
        return false;
    }
  }

  Duration _computeDelay(DioException err, int attempt) {
    final retryAfter = parseRetryAfterHeader(
      err.response?.headers.value('retry-after'),
      now: _now(),
    );
    if (retryAfter != null) {
      return _clampDelay(retryAfter);
    }

    final shift = (attempt - 1).clamp(0, 20);
    final rawMs = baseDelay.inMilliseconds * (1 << shift);
    final cappedMs = min(rawMs, maxDelay.inMilliseconds);
    if (cappedMs <= 0) {
      return Duration.zero;
    }

    // Equal jitter: [0.5 * cappedMs, cappedMs], always bounded by maxDelay.
    final halfMs = cappedMs / 2.0;
    final jitteredMs = (halfMs + (_random.nextDouble() * halfMs)).round();
    return _clampDelay(Duration(milliseconds: jitteredMs));
  }

  Duration _clampDelay(Duration duration) {
    if (duration.isNegative) return Duration.zero;
    if (duration > maxDelay) return maxDelay;
    return duration;
  }

  DioException _wrapWithKitsuException(DioException err) {
    final mapped = mapDioException(err, now: _now());
    return DioException(
      requestOptions: err.requestOptions,
      response: err.response,
      type: err.type,
      error: mapped,
      message: mapped.toString(),
    );
  }

  DioException _wrapCancelled(RequestOptions requestOptions) {
    final cancelException = DioException.requestCancelled(
      requestOptions: requestOptions,
      reason: 'Cancelled before retry',
    );
    return _wrapWithKitsuException(cancelException);
  }
}
