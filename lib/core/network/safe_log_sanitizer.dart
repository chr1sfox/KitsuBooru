/// Utilities for redacting sensitive credentials from URLs, headers, and
/// query parameter maps before diagnostic logging or error reporting.
///
/// Security contract: NEVER log `Authorization` headers, cookies, API keys,
/// passwords, `passHash`, `api_key`, `password_hash`, or tokens.
abstract final class SafeLogSanitizer {
  /// Replacement sentinel written in place of redacted secret values.
  ///
  /// Uses URI-unreserved characters so it does not get percent-encoded when
  /// embedded in sanitized [Uri] query strings.
  static const String redactedValue = 'REDACTED';

  /// Lowercase header names whose values must always be redacted.
  static const Set<String> sensitiveHeaderNames = <String>{
    'authorization',
    'proxy-authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
    'api-key',
    'x-auth-token',
    'x-access-token',
    'x-csrf-token',
  };

  /// Lowercase query parameter names whose values must always be redacted.
  static const Set<String> sensitiveQueryParamNames = <String>{
    'api_key',
    'apikey',
    'password_hash',
    'pass_hash',
    'passhash',
    'password',
    'login',
    'user_id',
    'userid',
    'token',
    'access_token',
    'refresh_token',
    'auth_token',
    'auth',
    'cookie',
    'session',
    'session_id',
  };

  /// Returns `true` if [headerName] is a sensitive credential/session header.
  static bool isSensitiveHeader(String headerName) {
    return sensitiveHeaderNames.contains(headerName.trim().toLowerCase());
  }

  /// Returns `true` if [paramName] is a sensitive credential/session parameter.
  static bool isSensitiveQueryParam(String paramName) {
    return sensitiveQueryParamNames.contains(paramName.trim().toLowerCase());
  }

  /// Returns the canonical lowercase hostname of [uri], or an empty string
  /// if [uri] is null or has no host. Never includes userInfo, path, or query.
  static String safeHost(Uri? uri) {
    if (uri == null) return '';
    return uri.host.trim().toLowerCase();
  }

  /// Returns a copy of [uri] with any `userInfo` stripped and all sensitive
  /// query parameter values replaced with [redactedValue].
  static Uri sanitizeUri(Uri uri) {
    final hasUserInfo = uri.userInfo.isNotEmpty;
    final hasQuery = uri.hasQuery;

    if (!hasUserInfo && !hasQuery) {
      return uri;
    }

    if (!hasQuery) {
      return uri.replace(userInfo: '');
    }

    final originalAll = uri.queryParametersAll;
    final sanitizedAll = <String, List<String>>{};
    var modified = hasUserInfo;

    for (final entry in originalAll.entries) {
      if (isSensitiveQueryParam(entry.key)) {
        sanitizedAll[entry.key] = List<String>.filled(
          entry.value.isEmpty ? 1 : entry.value.length,
          redactedValue,
        );
        modified = true;
      } else {
        sanitizedAll[entry.key] = entry.value;
      }
    }

    if (!modified) {
      return uri;
    }

    return uri.replace(
      userInfo: '',
      queryParameters: sanitizedAll,
    );
  }

  /// Parses and sanitizes [rawUrl], returning a safe URL string.
  ///
  /// Returns `'<invalid-url>'` if [rawUrl] cannot be parsed so potentially
  /// secret raw input is never echoed back.
  static String sanitizeUrlString(String rawUrl) {
    final parsed = Uri.tryParse(rawUrl);
    if (parsed == null) {
      return '<invalid-url>';
    }
    return sanitizeUri(parsed).toString();
  }

  /// Returns a new map with sensitive header values replaced by [redactedValue].
  static Map<String, Object?> sanitizeHeaders(Map<String, dynamic> headers) {
    final sanitized = <String, Object?>{};
    for (final entry in headers.entries) {
      if (isSensitiveHeader(entry.key)) {
        sanitized[entry.key] = redactedValue;
      } else {
        sanitized[entry.key] = entry.value;
      }
    }
    return sanitized;
  }

  /// Returns a new map with sensitive query parameter values replaced by
  /// [redactedValue].
  static Map<String, Object?> sanitizeQueryParameters(
    Map<String, dynamic> params,
  ) {
    final sanitized = <String, Object?>{};
    for (final entry in params.entries) {
      if (isSensitiveQueryParam(entry.key)) {
        sanitized[entry.key] = redactedValue;
      } else {
        sanitized[entry.key] = entry.value;
      }
    }
    return sanitized;
  }
}
