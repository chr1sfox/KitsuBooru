import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'network_exception.dart';
import 'safe_log_sanitizer.dart';

/// Immutable, domain-scoped authentication and transport security configuration
/// for [DomainScopedAuthInterceptor].
@immutable
class ScopedAuthConfig {
  const ScopedAuthConfig({
    this.allowedHosts = const <String>{},
    this.authHeaders = const <String, String>{},
    this.cookieHeader,
    this.authQueryParams = const <String, String>{},
    this.allowInsecureHttpHosts = const <String>{},
    this.maxRedirects = 5,
  }) : assert(maxRedirects >= 0, 'maxRedirects must be non-negative');

  /// Configuration with no credentials attached (HTTPS-only still enforced).
  const ScopedAuthConfig.anonymous({
    Set<String> allowInsecureHttpHosts = const <String>{},
    int maxRedirects = 5,
  }) : this(
          allowInsecureHttpHosts: allowInsecureHttpHosts,
          maxRedirects: maxRedirects,
        );

  /// Exact hostnames permitted to receive [authHeaders], [cookieHeader], and
  /// [authQueryParams]. Matched by exact canonical lowercase hostname only —
  /// NEVER by substring or suffix matching.
  final Set<String> allowedHosts;

  /// Authentication headers (e.g. `Authorization`) attached only on allowed
  /// hosts.
  final Map<String, String> authHeaders;

  /// Optional `Cookie` header value attached only on allowed hosts.
  final String? cookieHeader;

  /// Authentication query parameters (e.g. `api_key`, `user_id`, `login`,
  /// `password_hash`) attached only on allowed hosts.
  final Map<String, String> authQueryParams;

  /// Exact hostnames explicitly opted in to cleartext `http://`. Empty by
  /// default so all requests enforce HTTPS.
  final Set<String> allowInsecureHttpHosts;

  /// Maximum number of redirect hops followed manually before failing.
  final int maxRedirects;

  /// Canonicalizes a hostname for exact comparison.
  static String normalizeHost(String host) {
    final lower = host.trim().toLowerCase();
    if (lower.endsWith('.') && lower.length > 1) {
      return lower.substring(0, lower.length - 1);
    }
    return lower;
  }

  /// Whether any credentials are configured in this scope.
  bool get hasCredentials =>
      authHeaders.isNotEmpty ||
      (cookieHeader != null && cookieHeader!.isNotEmpty) ||
      authQueryParams.isNotEmpty;

  /// Returns `true` ONLY when [host] is an exact canonical match for an entry
  /// in [allowedHosts].
  bool isHostAllowed(String host) {
    final normalized = normalizeHost(host);
    if (normalized.isEmpty) return false;
    for (final allowed in allowedHosts) {
      if (normalizeHost(allowed) == normalized) {
        return true;
      }
    }
    return false;
  }

  /// Returns `true` ONLY when [host] is explicitly opted in to cleartext HTTP.
  bool isInsecureHttpAllowed(String host) {
    final normalized = normalizeHost(host);
    if (normalized.isEmpty) return false;
    for (final allowed in allowInsecureHttpHosts) {
      if (normalizeHost(allowed) == normalized) {
        return true;
      }
    }
    return false;
  }

  @override
  String toString() {
    final hostList = allowedHosts.map(normalizeHost).toList()..sort();
    return 'ScopedAuthConfig('
        'allowedHosts: $hostList, '
        'authHeaders: ${authHeaders.isEmpty ? '{}' : '<redacted>'}, '
        'cookieHeader: ${cookieHeader == null || cookieHeader!.isEmpty ? 'none' : '<redacted>'}, '
        'authQueryParams: ${authQueryParams.isEmpty ? '{}' : '<redacted>'}, '
        'maxRedirects: $maxRedirects)';
  }
}

/// Dio interceptor that enforces:
/// 1. HTTPS-only transport by default (rejecting `http://` unless explicitly
///    opted in for a specific legacy host).
/// 2. Strict exact-host matching before attaching auth headers, cookies, or
///    auth query parameters (preventing credential leaks to foreign hosts or
///    spoofed domains like `evil-gelbooru.com`).
/// 3. Manual, hop-by-hop redirect handling (`301`, `302`, `303`, `307`, `308`)
///    that blocks HTTPS-to-HTTP downgrades, enforces [ScopedAuthConfig.maxRedirects],
///    and strips `Authorization`, `Cookie`, and auth query parameters on any
///    cross-host redirect.
class DomainScopedAuthInterceptor extends Interceptor {
  DomainScopedAuthInterceptor({
    required Dio dio,
    required ScopedAuthConfig config,
  })  : _dio = dio,
        _config = config;

  final Dio _dio;
  ScopedAuthConfig _config;

  /// Public HTML URLs must not carry API keys or other auth query parameters.
  /// Exact-host profile headers/cookies retain their normal scope checks.
  static const omitAuthQueryExtraKey = 'kitsu_public_html';

  ScopedAuthConfig get config => _config;

  /// Replaces credentials for subsequent requests, including redirect/retry
  /// hops, without replacing the active Dio client.
  void updateConfig(ScopedAuthConfig config) {
    _config = config;
  }

  static const String _redirectCountExtraKey = '_kitsu_redirect_count';
  static const String _crossOriginRedirectExtraKey =
      '_kitsu_cross_origin_redirect';
  static const String _callerFollowRedirectsExtraKey =
      '_kitsu_caller_follow_redirects';
  static const String _callerValidateStatusExtraKey =
      '_kitsu_caller_validate_status';
  static const String _redirectHandledExtraKey = '_kitsu_redirect_hooked';

  static bool _isRedirectStatus(int? statusCode) {
    return statusCode == 301 ||
        statusCode == 302 ||
        statusCode == 303 ||
        statusCode == 307 ||
        statusCode == 308;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final uri = options.uri;
    final scheme = uri.scheme.toLowerCase();
    final safeHost = SafeLogSanitizer.safeHost(uri);

    // 1. Enforce HTTPS by default.
    if (scheme == 'http') {
      if (!config.isInsecureHttpAllowed(uri.host)) {
        handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            error: KitsuNetworkException(
              code: NetworkErrorCode.forbidden,
              host: safeHost.isEmpty ? null : safeHost,
              message: 'Cleartext HTTP requests are blocked by security policy',
            ),
          ),
        );
        return;
      }
    } else if (scheme != 'https') {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          error: KitsuNetworkException(
            code: NetworkErrorCode.forbidden,
            host: safeHost.isEmpty ? null : safeHost,
            message: 'Only HTTPS requests are permitted',
          ),
        ),
      );
      return;
    }

    // 2. Capture caller redirect/status preferences once, then disable
    // automatic redirect following so we inspect every redirect hop safely.
    if (options.extra[_redirectHandledExtraKey] != true) {
      options.extra[_redirectHandledExtraKey] = true;
      options.extra[_callerFollowRedirectsExtraKey] = options.followRedirects;
      final callerValidateStatus = options.validateStatus;
      options.extra[_callerValidateStatusExtraKey] = callerValidateStatus;
      options.followRedirects = false;
      options.validateStatus = (int? status) {
        if (_isRedirectStatus(status)) return true;
        return callerValidateStatus(status);
      };
    } else {
      options.followRedirects = false;
    }

    final isCrossOriginRedirect =
        options.extra[_crossOriginRedirectExtraKey] == true;
    final hostAllowed =
        !isCrossOriginRedirect && config.isHostAllowed(uri.host);

    // 3. Attach or strip credentials strictly by exact host match.
    final publicHtml = options.extra[omitAuthQueryExtraKey] == true;
    if (hostAllowed) {
      _attachScopedCredentials(options, includeAuthQuery: !publicHtml);
      if (publicHtml) {
        _stripAllAuthFromRequest(options,
            stripGenericSensitiveQueryParams: true, stripHeaders: false);
      }
    } else {
      _stripAllAuthFromRequest(
        options,
        stripGenericSensitiveQueryParams: isCrossOriginRedirect || publicHtml,
      );
    }

    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final statusCode = response.statusCode;
    final requestOptions = response.requestOptions;

    if (!_isRedirectStatus(statusCode)) {
      handler.next(response);
      return;
    }

    final shouldFollow =
        (requestOptions.extra[_callerFollowRedirectsExtraKey] as bool?) ?? true;
    if (!shouldFollow) {
      final callerValidate = requestOptions.extra[_callerValidateStatusExtraKey]
          as ValidateStatus?;
      if (callerValidate != null && !callerValidate(statusCode)) {
        handler.reject(
          DioException.badResponse(
            statusCode: statusCode!,
            requestOptions: requestOptions,
            response: response,
          ),
        );
        return;
      }
      handler.next(response);
      return;
    }

    final location = response.headers.value('location')?.trim();
    if (location == null || location.isEmpty) {
      handler.next(response);
      return;
    }

    final redirectCount =
        (requestOptions.extra[_redirectCountExtraKey] as int?) ?? 0;
    if (redirectCount >= config.maxRedirects) {
      handler.reject(
        DioException(
          requestOptions: requestOptions,
          response: response,
          type: DioExceptionType.badResponse,
          error: KitsuNetworkException(
            code: NetworkErrorCode.invalidResponse,
            statusCode: statusCode,
            host: SafeLogSanitizer.safeHost(requestOptions.uri),
            message: 'Exceeded maximum redirect limit (${config.maxRedirects})',
          ),
        ),
      );
      return;
    }

    final currentUri = requestOptions.uri;
    final Uri targetUri;
    try {
      targetUri = currentUri.resolve(location);
    } on FormatException {
      handler.reject(
        DioException(
          requestOptions: requestOptions,
          response: response,
          type: DioExceptionType.badResponse,
          error: KitsuNetworkException(
            code: NetworkErrorCode.invalidResponse,
            statusCode: statusCode,
            host: SafeLogSanitizer.safeHost(currentUri),
            message: 'Malformed redirect location',
          ),
        ),
      );
      return;
    }

    final currentScheme = currentUri.scheme.toLowerCase();
    final targetScheme = targetUri.scheme.toLowerCase();
    final targetHostSafe = SafeLogSanitizer.safeHost(targetUri);

    // Block HTTPS -> HTTP downgrade on redirect unconditionally.
    if (currentScheme == 'https' && targetScheme == 'http') {
      handler.reject(
        DioException(
          requestOptions: requestOptions,
          response: response,
          type: DioExceptionType.badResponse,
          error: KitsuNetworkException(
            code: NetworkErrorCode.forbidden,
            statusCode: statusCode,
            host: targetHostSafe.isEmpty ? null : targetHostSafe,
            message: 'Blocked HTTPS to HTTP redirect downgrade',
          ),
        ),
      );
      return;
    }

    if (targetScheme != 'https' &&
        !(targetScheme == 'http' &&
            config.isInsecureHttpAllowed(targetUri.host))) {
      handler.reject(
        DioException(
          requestOptions: requestOptions,
          response: response,
          type: DioExceptionType.badResponse,
          error: KitsuNetworkException(
            code: NetworkErrorCode.forbidden,
            statusCode: statusCode,
            host: targetHostSafe.isEmpty ? null : targetHostSafe,
            message: 'Blocked redirect to disallowed URI scheme',
          ),
        ),
      );
      return;
    }

    final isSameOrigin = ScopedAuthConfig.normalizeHost(currentUri.host) ==
            ScopedAuthConfig.normalizeHost(targetUri.host) &&
        currentUri.port == targetUri.port &&
        currentScheme == targetScheme;

    final crossedOrigin = !isSameOrigin ||
        (requestOptions.extra[_crossOriginRedirectExtraKey] == true);

    final sanitizedTargetUri = crossedOrigin
        ? _stripAuthQueryParamsFromUri(
            targetUri,
            stripGenericSensitiveQueryParams: true,
          )
        : targetUri;

    final nextHeaders = Map<String, dynamic>.from(requestOptions.headers);
    if (crossedOrigin) {
      _removeAuthHeaders(nextHeaders);
    }

    final methodUpper = requestOptions.method.toUpperCase();
    final switchToGet = (statusCode == 303 && methodUpper != 'HEAD') ||
        ((statusCode == 301 || statusCode == 302) && methodUpper == 'POST');
    final nextMethod = switchToGet ? 'GET' : requestOptions.method;
    final nextData = switchToGet ? null : requestOptions.data;
    if (switchToGet) {
      _removeHeaderCaseInsensitive(nextHeaders, 'content-type');
      _removeHeaderCaseInsensitive(nextHeaders, 'content-length');
    }

    final nextExtra = Map<String, dynamic>.from(requestOptions.extra)
      ..[_redirectCountExtraKey] = redirectCount + 1
      ..[_crossOriginRedirectExtraKey] = crossedOrigin;

    // Clear baseUrl and queryParameters because sanitizedTargetUri is already
    // a fully resolved absolute URI — prevents Dio from re-attaching original
    // request query params (such as api_key/user_id) onto redirect targets!
    final nextOptions = requestOptions.copyWith(
      baseUrl: '',
      path: sanitizedTargetUri.toString(),
      queryParameters: const <String, dynamic>{},
      headers: nextHeaders,
      method: nextMethod,
      data: nextData,
      followRedirects: false,
      extra: nextExtra,
    );

    try {
      final redirectedResponse = await _dio.fetch<dynamic>(nextOptions);
      handler.resolve(redirectedResponse);
    } on DioException catch (err) {
      handler.reject(err);
    }
  }

  void _attachScopedCredentials(RequestOptions options,
      {bool includeAuthQuery = true}) {
    for (final entry in config.authHeaders.entries) {
      _removeHeaderCaseInsensitive(options.headers, entry.key);
      options.headers[entry.key] = entry.value;
    }

    final cookie = config.cookieHeader;
    if (cookie != null && cookie.isNotEmpty) {
      _removeHeaderCaseInsensitive(options.headers, 'cookie');
      options.headers['Cookie'] = cookie;
    }

    if (includeAuthQuery && config.authQueryParams.isNotEmpty) {
      final updatedParams = Map<String, dynamic>.from(options.queryParameters);
      for (final entry in config.authQueryParams.entries) {
        updatedParams[entry.key] = entry.value;
      }
      options.queryParameters = updatedParams;
    }
  }

  void _stripAllAuthFromRequest(
    RequestOptions options, {
    required bool stripGenericSensitiveQueryParams,
    bool stripHeaders = true,
  }) {
    if (stripHeaders) _removeAuthHeaders(options.headers);

    if (options.queryParameters.isNotEmpty) {
      final authParamKeysLower =
          config.authQueryParams.keys.map((k) => k.toLowerCase()).toSet();
      final filteredParams = <String, dynamic>{};
      for (final entry in options.queryParameters.entries) {
        final keyLower = entry.key.toLowerCase();
        final isConfiguredAuth = authParamKeysLower.contains(keyLower);
        final isGenericSensitive = stripGenericSensitiveQueryParams &&
            SafeLogSanitizer.isSensitiveQueryParam(entry.key);
        if (!isConfiguredAuth && !isGenericSensitive) {
          filteredParams[entry.key] = entry.value;
        }
      }
      options.queryParameters = filteredParams;
    }

    if (options.path.contains('?')) {
      final parsedPath = Uri.tryParse(options.path);
      if (parsedPath != null && parsedPath.hasQuery) {
        final stripped = _stripAuthQueryParamsFromUri(
          parsedPath,
          stripGenericSensitiveQueryParams: stripGenericSensitiveQueryParams,
        );
        options.path = stripped.toString();
      }
    }
  }

  void _removeAuthHeaders(Map<String, dynamic> headers) {
    final configuredHeaderKeysLower =
        config.authHeaders.keys.map((k) => k.toLowerCase()).toSet();
    final keysToRemove = <String>[];
    for (final key in headers.keys) {
      final lower = key.toLowerCase();
      if (SafeLogSanitizer.isSensitiveHeader(lower) ||
          configuredHeaderKeysLower.contains(lower)) {
        keysToRemove.add(key);
      }
    }
    for (final key in keysToRemove) {
      headers.remove(key);
    }
  }

  void _removeHeaderCaseInsensitive(
    Map<String, dynamic> headers,
    String targetKey,
  ) {
    final targetLower = targetKey.toLowerCase();
    final keysToRemove =
        headers.keys.where((key) => key.toLowerCase() == targetLower).toList();
    for (final key in keysToRemove) {
      headers.remove(key);
    }
  }

  Uri _stripAuthQueryParamsFromUri(
    Uri uri, {
    required bool stripGenericSensitiveQueryParams,
  }) {
    if (!uri.hasQuery) return uri;

    final authParamKeysLower =
        config.authQueryParams.keys.map((k) => k.toLowerCase()).toSet();
    final remaining = <String, List<String>>{};
    var removedAny = false;

    for (final entry in uri.queryParametersAll.entries) {
      final keyLower = entry.key.toLowerCase();
      final isConfiguredAuth = authParamKeysLower.contains(keyLower);
      final isGenericSensitive = stripGenericSensitiveQueryParams &&
          SafeLogSanitizer.isSensitiveQueryParam(entry.key);
      if (isConfiguredAuth || isGenericSensitive) {
        removedAny = true;
      } else {
        remaining[entry.key] = entry.value;
      }
    }

    if (!removedAny) return uri;
    if (remaining.isEmpty) {
      return Uri(
        scheme: uri.scheme,
        userInfo: uri.userInfo,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: uri.path,
        fragment: uri.hasFragment ? uri.fragment : null,
      );
    }
    return uri.replace(queryParameters: remaining);
  }
}
