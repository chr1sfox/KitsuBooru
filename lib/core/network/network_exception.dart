import 'dart:io';

import 'package:dio/dio.dart';

import 'safe_log_sanitizer.dart';

/// Typed error categories for network and Booru API failures.
enum NetworkErrorCode {
  offline,
  timeout,
  unauthorized,
  expiredToken,
  forbidden,
  rateLimited,
  serverUnavailable,
  notFound,
  postDeleted,
  mediaUnavailable,
  invalidResponse,
  cancelled,
  unknown,
}

/// Typed, secret-safe network exception used across Kitsu's network and Booru
/// adapter layers.
///
/// [host] contains ONLY a canonical hostname (never userInfo, query parameters,
/// or full auth URLs). [toString] never prints [cause] or any raw credentials.
class KitsuNetworkException implements Exception {
  const KitsuNetworkException({
    required this.code,
    this.statusCode,
    this.retryAfter,
    this.host,
    this.message,
    this.cause,
  });

  final NetworkErrorCode code;
  final int? statusCode;
  final Duration? retryAfter;
  final String? host;
  final String? message;
  final Object? cause;

  /// Whether this error represents a transient condition that may succeed
  /// when retried.
  bool get isRetryable =>
      code == NetworkErrorCode.timeout ||
      code == NetworkErrorCode.rateLimited ||
      code == NetworkErrorCode.serverUnavailable ||
      code == NetworkErrorCode.offline;

  /// Whether this error represents an authentication or authorization failure.
  bool get isAuthError =>
      code == NetworkErrorCode.unauthorized ||
      code == NetworkErrorCode.expiredToken ||
      code == NetworkErrorCode.forbidden;

  @override
  String toString() {
    final parts = <String>['code: ${code.name}'];
    if (statusCode != null) {
      parts.add('statusCode: $statusCode');
    }
    if (host != null && host!.isNotEmpty) {
      parts.add('host: $host');
    }
    if (retryAfter != null) {
      parts.add('retryAfter: ${retryAfter!.inMilliseconds}ms');
    }
    if (message != null && message!.isNotEmpty) {
      parts.add('message: $message');
    }
    return 'KitsuNetworkException(${parts.join(', ')})';
  }
}

/// Parses an HTTP `Retry-After` header value in either delta-seconds format
/// (e.g. `"120"`) or RFC 7231 HTTP-date format
/// (e.g. `"Wed, 21 Oct 2015 07:28:00 GMT"`).
///
/// Returns `null` when [headerValue] is null, empty, or invalid. Negative
/// deltas are clamped to [Duration.zero].
Duration? parseRetryAfterHeader(
  String? headerValue, {
  DateTime? now,
}) {
  if (headerValue == null) return null;
  final trimmed = headerValue.trim();
  if (trimmed.isEmpty) return null;

  final intSeconds = int.tryParse(trimmed);
  if (intSeconds != null) {
    return intSeconds <= 0 ? Duration.zero : Duration(seconds: intSeconds);
  }

  final doubleSeconds = double.tryParse(trimmed);
  if (doubleSeconds != null && doubleSeconds.isFinite) {
    if (doubleSeconds <= 0) return Duration.zero;
    return Duration(milliseconds: (doubleSeconds * 1000).round());
  }

  try {
    final targetDate = HttpDate.parse(trimmed);
    final reference = (now ?? DateTime.now()).toUtc();
    final delta = targetDate.toUtc().difference(reference);
    return delta.isNegative ? Duration.zero : delta;
  } catch (_) {
    return null;
  }
}

/// Maps a [DioException] to a secret-safe [KitsuNetworkException].
///
/// Never leaks credentials, auth headers, cookies, or sensitive query
/// parameters from request URLs or error payloads.
KitsuNetworkException mapDioException(
  DioException e, {
  DateTime? now,
}) {
  final innerError = e.error;
  if (innerError is KitsuNetworkException) {
    return innerError;
  }

  final rawHost = SafeLogSanitizer.safeHost(e.requestOptions.uri);
  final host = rawHost.isEmpty ? null : rawHost;
  final statusCode = e.response?.statusCode;
  final retryAfter = parseRetryAfterHeader(
    e.response?.headers.value('retry-after'),
    now: now,
  );

  switch (e.type) {
    case DioExceptionType.cancel:
      return KitsuNetworkException(
        code: NetworkErrorCode.cancelled,
        statusCode: statusCode,
        host: host,
        message: 'Request cancelled',
      );
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return KitsuNetworkException(
        code: NetworkErrorCode.timeout,
        statusCode: statusCode,
        host: host,
        message: 'Request timed out',
      );
    case DioExceptionType.connectionError:
      return KitsuNetworkException(
        code: NetworkErrorCode.offline,
        statusCode: statusCode,
        host: host,
        message: 'Network connection failed',
      );
    case DioExceptionType.badCertificate:
      return KitsuNetworkException(
        code: NetworkErrorCode.unknown,
        statusCode: statusCode,
        host: host,
        message: 'TLS certificate verification failed',
      );
    case DioExceptionType.badResponse:
      return _mapStatusCode(
        statusCode: statusCode,
        host: host,
        retryAfter: retryAfter,
        responseHeaders: e.response?.headers,
      );
    case DioExceptionType.unknown:
      if (innerError is SocketException) {
        return KitsuNetworkException(
          code: NetworkErrorCode.offline,
          statusCode: statusCode,
          host: host,
          message: 'Network connection failed',
        );
      }
      if (innerError is FormatException) {
        return KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          statusCode: statusCode,
          host: host,
          message: 'Invalid response format',
        );
      }
      if (statusCode != null) {
        return _mapStatusCode(
          statusCode: statusCode,
          host: host,
          retryAfter: retryAfter,
          responseHeaders: e.response?.headers,
        );
      }
      return KitsuNetworkException(
        code: NetworkErrorCode.unknown,
        host: host,
        message: 'Unexpected network error',
      );
  }
}

KitsuNetworkException _mapStatusCode({
  required int? statusCode,
  required String? host,
  required Duration? retryAfter,
  required Headers? responseHeaders,
}) {
  if (statusCode == null) {
    return KitsuNetworkException(
      code: NetworkErrorCode.invalidResponse,
      host: host,
      message: 'Server returned an invalid response',
    );
  }

  switch (statusCode) {
    case 401:
      final wwwAuth =
          responseHeaders?.value('www-authenticate')?.toLowerCase() ?? '';
      final isExpired =
          wwwAuth.contains('expired') || wwwAuth.contains('invalid_token');
      return KitsuNetworkException(
        code: isExpired
            ? NetworkErrorCode.expiredToken
            : NetworkErrorCode.unauthorized,
        statusCode: statusCode,
        host: host,
        message: isExpired
            ? 'Authentication token expired'
            : 'Authentication required',
      );
    case 403:
      return KitsuNetworkException(
        code: NetworkErrorCode.forbidden,
        statusCode: statusCode,
        host: host,
        message: 'Access forbidden',
      );
    case 404:
      return KitsuNetworkException(
        code: NetworkErrorCode.notFound,
        statusCode: statusCode,
        host: host,
        message: 'Resource not found',
      );
    case 410:
      return KitsuNetworkException(
        code: NetworkErrorCode.postDeleted,
        statusCode: statusCode,
        host: host,
        message: 'Resource has been deleted',
      );
    case 429:
      return KitsuNetworkException(
        code: NetworkErrorCode.rateLimited,
        statusCode: statusCode,
        retryAfter: retryAfter,
        host: host,
        message: 'Rate limit exceeded',
      );
    default:
      if (statusCode >= 500 && statusCode < 600) {
        return KitsuNetworkException(
          code: NetworkErrorCode.serverUnavailable,
          statusCode: statusCode,
          retryAfter: retryAfter,
          host: host,
          message: 'Server temporarily unavailable (HTTP $statusCode)',
        );
      }
      return KitsuNetworkException(
        code: NetworkErrorCode.invalidResponse,
        statusCode: statusCode,
        host: host,
        message: 'Unexpected HTTP status $statusCode',
      );
  }
}
