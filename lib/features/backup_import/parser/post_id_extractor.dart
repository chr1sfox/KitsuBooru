import '../models/import_diagnostics.dart';

/// Result of deterministic post identity extraction for a Boorusama bookmark.
class ExtractedPostId {
  const ExtractedPostId({
    required this.postId,
    required this.source,
  });

  final String postId;
  final PostIdSource source;
}

/// Deterministically extracts a stable post ID for a Boorusama bookmark.
///
/// Priority order:
/// 1. Non-empty `sitePostId` (excluding `"0"`).
/// 2. Non-null, non-zero `postId` (int or string).
/// 3. Extraction from `sourceUrl`:
///    - Query param `id` (`gelbooru.com`, `rule34.xxx`, `safebooru.org`, etc.)
///    - Path `/posts/<id>` (`danbooru`, `safebooru.donmai.us`, `e621`, `e926`)
///    - Path `/post/show/<id>` (`chan.sankakucomplex.com`, `yande.re`, `konachan`)
///    - Path `/post/view/<id>` (`rule34.paheal.net` / Shimmie2)
///    - Path `/post/<alphanumericId>` (`sankaku.app`)
///    - Path `/<numericId>` (`zerochan.net`)
/// 4. Fallback `md5:<normalizedMd5>` (never temporary CDN URLs).
/// 5. Returns `null` if neither post ID nor MD5 can be determined.
ExtractedPostId? extractBookmarkPostId({
  dynamic sitePostId,
  dynamic postId,
  String? sourceUrl,
  String? md5,
}) {
  final normalizedSitePostId = _normalizeExplicitPostId(sitePostId);
  if (normalizedSitePostId != null) {
    return ExtractedPostId(
      postId: normalizedSitePostId,
      source: PostIdSource.sitePostId,
    );
  }

  final normalizedPostId = _normalizeExplicitPostId(postId);
  if (normalizedPostId != null) {
    return ExtractedPostId(
      postId: normalizedPostId,
      source: PostIdSource.postIdField,
    );
  }

  final fromSourceUrl = extractPostIdFromSourceUrl(sourceUrl);
  if (fromSourceUrl != null) {
    return fromSourceUrl;
  }

  final normalizedMd5 = _normalizeMd5(md5);
  if (normalizedMd5 != null) {
    return ExtractedPostId(
      postId: 'md5:$normalizedMd5',
      source: PostIdSource.md5Fallback,
    );
  }

  return null;
}

/// Extracts a post ID from a Booru post page URL.
ExtractedPostId? extractPostIdFromSourceUrl(String? rawUrl) {
  if (rawUrl == null || rawUrl.trim().isEmpty) {
    return null;
  }

  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || uri.host.isEmpty) {
    return null;
  }

  // 1. Query param `id` (Gelbooru, Rule34.xxx, Safebooru.org, etc.)
  final queryId = _normalizeExplicitPostId(uri.queryParameters['id']);
  if (queryId != null && _isValidUrlPostIdToken(queryId)) {
    return ExtractedPostId(
      postId: queryId,
      source: PostIdSource.sourceUrlQuery,
    );
  }

  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty) {
    return null;
  }

  // 2. `/posts/<id>` (Danbooru, Safebooru.donmai.us, e621, e926, etc.)
  for (var i = 0; i < segments.length - 1; i++) {
    if (segments[i].toLowerCase() == 'posts') {
      final candidate = _cleanPathIdSegment(segments[i + 1]);
      if (candidate != null && _isValidUrlPostIdToken(candidate)) {
        return ExtractedPostId(
          postId: candidate,
          source: PostIdSource.sourceUrlPath,
        );
      }
    }
  }

  // 3. `/post/show/<id>` (Moebooru, SankakuComplex) & `/post/view/<id>` (Shimmie2)
  for (var i = 0; i < segments.length - 2; i++) {
    final seg0 = segments[i].toLowerCase();
    final seg1 = segments[i + 1].toLowerCase();
    if (seg0 == 'post' && (seg1 == 'show' || seg1 == 'view')) {
      final candidate = _cleanPathIdSegment(segments[i + 2]);
      if (candidate != null && _isValidUrlPostIdToken(candidate)) {
        return ExtractedPostId(
          postId: candidate,
          source: PostIdSource.sourceUrlPath,
        );
      }
    }
  }

  // 4. `/post/<alphanumericId>` (e.g., `sankaku.app/post/AbCdEf123`,
  //    or localized `/en/post/AbCdEf123`)
  for (var i = 0; i < segments.length - 1; i++) {
    if (segments[i].toLowerCase() == 'post') {
      final next = segments[i + 1];
      final nextLower = next.toLowerCase();
      if (_reservedPostPathKeywords.contains(nextLower)) {
        continue;
      }
      final candidate = _cleanPathIdSegment(next);
      if (candidate != null && _isValidAlphanumericPostId(candidate)) {
        return ExtractedPostId(
          postId: candidate,
          source: PostIdSource.sourceUrlPath,
        );
      }
    }
  }

  // 5. `/<numericId>` (e.g., `zerochan.net/123456`)
  if (segments.length == 1) {
    final candidate = _cleanPathIdSegment(segments[0]);
    if (candidate != null && _numericPostIdRegex.hasMatch(candidate)) {
      return ExtractedPostId(
        postId: candidate,
        source: PostIdSource.sourceUrlPath,
      );
    }
  }

  return null;
}

/// Normalizes a Booru server base URL for deterministic deduplication.
///
/// - Lowercases scheme and host.
/// - Defaults missing scheme to `https`.
/// - Strips trailing slashes and default ports (`:443` for https, `:80` for http).
/// - Returns `null` if [rawUrl] cannot be parsed or lacks a host.
String? normalizeServerBaseUrl(String? rawUrl) {
  if (rawUrl == null) {
    return null;
  }
  var trimmed = rawUrl.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  if (!trimmed.contains('://')) {
    trimmed = 'https://$trimmed';
  }

  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty) {
    return null;
  }

  final scheme = uri.scheme.isEmpty ? 'https' : uri.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') {
    return null;
  }

  final host = uri.host.toLowerCase();
  final hasCustomPort = uri.hasPort &&
      !((scheme == 'https' && uri.port == 443) ||
          (scheme == 'http' && uri.port == 80));

  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }

  final portPart = hasCustomPort ? ':${uri.port}' : '';
  return '$scheme://$host$portPart$path';
}

/// Extracts a lowercased normalized host from a URL (without leading `www.`).
String? extractNormalizedHost(String? rawUrl) {
  if (rawUrl == null || rawUrl.trim().isEmpty) {
    return null;
  }
  var trimmed = rawUrl.trim();
  if (!trimmed.contains('://')) {
    trimmed = 'https://$trimmed';
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty) {
    return null;
  }
  return canonicalizeHost(uri.host);
}

/// Canonicalizes a host string for matching servers/profiles/bookmarks.
String canonicalizeHost(String host) {
  final lower = host.trim().toLowerCase();
  if (lower.startsWith('www.') && lower.length > 4) {
    return lower.substring(4);
  }
  return lower;
}

/// Normalizes a Boorusama media format value (e.g. `".PNG"` -> `"png"`,
/// `".avif"` -> `"avif"`, `"jpg"` -> `"jpg"`).
String? normalizeMediaFormat(String? rawFormat) {
  if (rawFormat == null) {
    return null;
  }
  var cleaned = rawFormat.trim().toLowerCase();
  while (cleaned.startsWith('.')) {
    cleaned = cleaned.substring(1);
  }
  cleaned = cleaned.trim();
  return cleaned.isEmpty ? null : cleaned;
}

const Set<String> _reservedPostPathKeywords = <String>{
  'show',
  'view',
  'index',
  'list',
  'popular',
  'random',
  'search',
};

final RegExp _numericPostIdRegex = RegExp(r'^[1-9][0-9]*$');
final RegExp _alphanumericPostIdRegex = RegExp(r'^[A-Za-z0-9_-]{3,}$');

String? _normalizeExplicitPostId(dynamic value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value > 0 ? value.toString() : null;
  }
  if (value is num) {
    final intVal = value.toInt();
    return intVal > 0 ? intVal.toString() : null;
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == '0' || trimmed.toLowerCase() == 'null') {
      return null;
    }
    return trimmed;
  }
  return null;
}

String? _normalizeMd5(String? md5) {
  if (md5 == null) {
    return null;
  }
  final trimmed = md5.trim().toLowerCase();
  return trimmed.isEmpty ? null : trimmed;
}

String? _cleanPathIdSegment(String segment) {
  var cleaned = segment.trim();
  if (cleaned.isEmpty) {
    return null;
  }
  // Strip optional `.json` / `.html` extension on post path segments.
  final dotIdx = cleaned.indexOf('.');
  if (dotIdx > 0) {
    final ext = cleaned.substring(dotIdx + 1).toLowerCase();
    if (ext == 'html' || ext == 'htm' || ext == 'json' || ext == 'xml') {
      cleaned = cleaned.substring(0, dotIdx);
    }
  }
  if (cleaned.isEmpty || cleaned == '0') {
    return null;
  }
  return cleaned;
}

bool _isValidUrlPostIdToken(String token) {
  return _numericPostIdRegex.hasMatch(token) ||
      _alphanumericPostIdRegex.hasMatch(token);
}

bool _isValidAlphanumericPostId(String token) {
  return _numericPostIdRegex.hasMatch(token) ||
      _alphanumericPostIdRegex.hasMatch(token);
}
