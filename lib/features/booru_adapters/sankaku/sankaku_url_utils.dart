import '../../../core/booru/booru.dart';
import '../../../core/models/auth_type.dart';
import '../../../core/models/profile_credentials.dart';
import '../../../core/network/network.dart';

/// Media resolution variants used for stable cache keys and on-demand CDN
/// refresh.
enum MediaVariant {
  thumbnail,
  sample,
  original,
}

/// Default Sankaku Complex API v2 base URL used when a profile's web `baseUrl`
/// points to `chan.sankakucomplex.com`, `beta.sankakucomplex.com`, or
/// `sankaku.app` without an explicit `apiUrl` override.
const String defaultSankakuApiBaseUrl = 'https://sankakuapi.com';

const Set<String> _sankakuWebHosts = <String>{
  'chan.sankakucomplex.com',
  'beta.sankakucomplex.com',
  'sankakucomplex.com',
  'www.sankakucomplex.com',
  'sankaku.app',
  'www.sankaku.app',
};

/// Whether a Sankaku web link still uses an unsupported numeric post ID.
bool isLegacyNumericSankakuPostUrl(String? rawUrl) {
  final uri = Uri.tryParse(rawUrl?.trim() ?? '');
  if (uri == null || !_sankakuWebHosts.contains(uri.host.toLowerCase())) {
    return false;
  }
  return RegExp(r'^/(?:[a-zA-Z]{2,3}(?:-[a-zA-Z]{2,4})?/)?'
          r'(?:posts|post/show|post)/[0-9]+/?$')
      .hasMatch(uri.path);
}

/// Generates a deterministic, profile-isolated media cache key grounded in
/// permanent post identity `(profileId, postId, variant)` rather than
/// ephemeral signed CDN URLs (e.g. `?e=...&m=...`).
String buildStableMediaCacheKey({
  required int profileId,
  required String postId,
  required MediaVariant variant,
}) {
  final normalizedPostId = postId.trim();
  if (normalizedPostId.isEmpty) {
    throw ArgumentError.value(postId, 'postId', 'Must not be empty');
  }
  return 'kitsu_media:p$profileId:post:'
      '${Uri.encodeComponent(normalizedPostId)}:${variant.name}';
}

/// Parses the expiry timestamp from a signed CDN URL's query parameters.
///
/// Supports Sankaku's standard `e=<unix_seconds>` parameter as well as
/// generic `Expires=<unix_seconds>` (case-insensitive). Returns a UTC
/// [DateTime], or `null` if the URL has no valid expiry parameter.
DateTime? parseSignedUrlExpiry(String? rawUrl) {
  if (rawUrl == null || rawUrl.trim().isEmpty) {
    return null;
  }

  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || !uri.hasQuery) {
    return null;
  }

  String? rawEpoch;
  for (final entry in uri.queryParameters.entries) {
    final key = entry.key.trim().toLowerCase();
    if (key == 'e') {
      rawEpoch = entry.value.trim();
      break;
    }
    if (key == 'expires' && rawEpoch == null) {
      rawEpoch = entry.value.trim();
    }
  }

  if (rawEpoch == null || rawEpoch.isEmpty) {
    return null;
  }

  final epoch = int.tryParse(rawEpoch);
  if (epoch == null || epoch <= 0) {
    return null;
  }

  // Treat 12+ digit values as milliseconds, otherwise Unix seconds.
  final millis = epoch >= 100000000000 ? epoch : epoch * 1000;
  return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
}

/// Returns the earliest valid signed URL expiry across [urls], or `null` if
/// none of the URLs contain a signed expiry parameter.
DateTime? earliestSignedUrlExpiry(Iterable<String?> urls) {
  DateTime? earliest;
  for (final url in urls) {
    final parsed = parseSignedUrlExpiry(url);
    if (parsed == null) continue;
    if (earliest == null || parsed.isBefore(earliest)) {
      earliest = parsed;
    }
  }
  return earliest;
}

/// Returns `true` if [url] is missing/empty or has a signed expiry timestamp
/// at or before `(now ?? DateTime.now()) + safetyMargin`.
///
/// URLs without a recognized expiry query parameter return `false` (assumed
/// valid until a CDN load error triggers on-demand refresh).
bool isUrlExpiredOrExpiring(
  String? url, {
  Duration safetyMargin = const Duration(minutes: 5),
  DateTime? now,
}) {
  if (url == null || url.trim().isEmpty) {
    return true;
  }

  final expiresAt = parseSignedUrlExpiry(url);
  if (expiresAt == null) {
    return false;
  }

  final referenceUtc = (now ?? DateTime.now()).toUtc();
  final threshold = referenceUtc.add(safetyMargin);
  return !expiresAt.isAfter(threshold);
}

/// Resolves the Sankaku API v2 base URL for [siteContext], stripping trailing
/// slashes.
String resolveSankakuApiBaseUrl(BooruSiteContext siteContext) {
  final explicitApi = siteContext.apiUrl?.trim();
  if (explicitApi != null && explicitApi.isNotEmpty) {
    return _stripTrailingSlashes(explicitApi);
  }

  final baseHost = siteContext.baseUri?.host.trim().toLowerCase() ?? '';
  if (_sankakuWebHosts.contains(baseHost)) {
    return defaultSankakuApiBaseUrl;
  }

  return _stripTrailingSlashes(siteContext.effectiveApiBaseUrl);
}

/// Builds a [ScopedAuthConfig] that attaches Sankaku Bearer authentication
/// **strictly** to the resolved Sankaku API host — NEVER to CDN hosts such as
/// `s.sankakucomplex.com` or `v.sankakucomplex.com`.
ScopedAuthConfig buildSankakuScopedAuthConfig({
  required BooruSiteContext siteContext,
  ProfileCredentials? credentials,
}) {
  if (siteContext.authType == AuthType.anonymous ||
      credentials == null ||
      credentials.isEmpty) {
    return const ScopedAuthConfig.anonymous();
  }

  final apiBaseUrl = resolveSankakuApiBaseUrl(siteContext);
  final apiHost = Uri.tryParse(apiBaseUrl)?.host.trim().toLowerCase() ?? '';
  final token = credentials.oauthAccessToken?.trim();

  if (apiHost.isEmpty || token == null || token.isEmpty) {
    return const ScopedAuthConfig.anonymous();
  }

  return ScopedAuthConfig(
    allowedHosts: <String>{apiHost},
    authHeaders: <String, String>{
      'Authorization': 'Bearer $token',
    },
  );
}

String _stripTrailingSlashes(String url) {
  var result = url.trim();
  while (result.endsWith('/')) {
    result = result.substring(0, result.length - 1);
  }
  return result;
}
