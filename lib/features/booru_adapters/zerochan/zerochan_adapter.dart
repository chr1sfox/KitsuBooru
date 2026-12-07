import 'dart:collection';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/auth_type.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/models/profile_credentials.dart';
import '../../../core/network/network.dart';

/// Verified Zerochan JSON API adapter (`https://www.zerochan.net`).
///
/// API contract highlights:
/// - Read-only `GET` JSON interface enabled via `?json`:
///   - Feed/search: `GET /?json&p=<page>&l=<limit>&s=<id|fav>` or
///     `GET /<tag1>,<tag2>?json&p=<page>&l=<limit>&s=<id|fav>`
///   - Single post: `GET /<id>?json`
/// - Mandatory descriptive `User-Agent` header (Zerochan blocks anonymous or
///   generic scraping user agents).
/// - Zerochan's JSON API does NOT provide tag autocomplete, tag categories,
///   batch lookup, or API authentication — capabilities are declared honestly.
class ZerochanAdapter implements BooruAdapter {
  ZerochanAdapter(this._deps)
      : _baseUrl = _normalizeBaseUrl(_deps.siteContext.effectiveApiBaseUrl),
        _userAgent = buildUserAgent(
          username: _deps.credentials?.login,
          customUserAgent:
              _deps.siteContext.extraConfig['userAgent'] as String?,
        );

  final BooruAdapterDependencies _deps;
  final String _baseUrl;
  final String _userAgent;

  /// Descriptive `User-Agent` sent with Zerochan requests.
  String get userAgent => _userAgent;

  /// Builds a Zerochan-compliant descriptive `User-Agent` header value
  /// Omits `Android`: Zerochan treats it as a mobile HTML request.
  static String buildUserAgent({
    String? username,
    String? customUserAgent,
  }) {
    final trimmedCustom = customUserAgent?.trim();
    if (trimmedCustom != null && trimmedCustom.isNotEmpty) {
      return trimmedCustom;
    }
    final trimmedUser = username?.trim();
    if (trimmedUser != null && trimmedUser.isNotEmpty) {
      return 'Kitsu/1.0 - $trimmedUser';
    }
    return KitsuHttpClient.zerochanUserAgent;
  }

  /// Zerochan's public JSON API is read-only/anonymous (optional cookie auth
  /// is scoped strictly to the configured Zerochan host if ever supplied).
  static ScopedAuthConfig buildScopedAuthConfig({
    required BooruSiteContext siteContext,
    ProfileCredentials? credentials,
  }) {
    if (siteContext.authType == AuthType.anonymous ||
        credentials == null ||
        credentials.isEmpty) {
      return const ScopedAuthConfig.anonymous();
    }
    final host = siteContext.effectiveApiUri?.host.trim().toLowerCase() ?? '';
    final cookie = credentials.cookie?.trim();
    if (host.isEmpty || cookie == null || cookie.isEmpty) {
      return const ScopedAuthConfig.anonymous();
    }
    return ScopedAuthConfig(
      allowedHosts: <String>{host},
      cookieHeader: cookie,
    );
  }

  static const BooruCapabilities _capabilities = BooruCapabilities(
    supportedAuthTypes: <AuthType>{
      AuthType.anonymous,
    },
    paginationMode: BooruPaginationMode.page,
    supportsIdCursorPagination: false,
    supportedSorts: <PostSortOrder>{
      PostSortOrder.newest,
      PostSortOrder.favorites,
    },
    supportsTagAutocomplete: false,
    supportsTagCategories: false,
    supportsTagAliases: false,
    supportsMetatags: false,
    supportsServerFavorites: false,
    supportsBatchPostLookup: false,
    hasExpiringMediaUrls: false,
    maxTagsPerQueryAnonymous: null,
    maxTagsPerQueryAuthenticated: null,
    maxPostsPerPage: 250,
    supportsAnonymousBrowsing: true,
  );

  @override
  BooruApiType get apiType => BooruApiType.zerochan;

  @override
  BooruCapabilities get capabilities => _capabilities;

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) async {
    final effectiveLimit =
        request.limit.clamp(1, _capabilities.maxPostsPerPage);
    final pathSegment = _buildTagPath(request.tags);
    final sortParam =
        request.sortOrder == PostSortOrder.favorites ? 'fav' : 'id';

    final response = await KitsuHttpClient.guard(
      () => _deps.dio.get<dynamic>(
        '$_baseUrl/$pathSegment',
        queryParameters: <String, dynamic>{
          'json': '',
          'p': request.page,
          'l': effectiveLimit,
          's': sortParam,
        },
        options: _listRequestOptions(),
        cancelToken: request.cancelToken,
      ),
      now: _deps.now(),
    );

    final rawItems = _extractItemsList(
      response.data,
      statusCode: response.statusCode,
    );
    final posts = <BooruPost>[];
    int? rawMinPostId;

    for (final entry in rawItems) {
      if (entry is! Map) continue;
      final parsed = _parsePost(Map<String, dynamic>.from(entry));
      if (parsed == null) continue;
      final numericId = parsed.numericId;
      if (numericId != null &&
          (rawMinPostId == null || numericId < rawMinPostId)) {
        rawMinPostId = numericId;
      }
      posts.add(parsed);
    }

    final hasMore = rawItems.length >= effectiveLimit;
    return FeedPageResult(
      posts: posts,
      nextPage: hasMore ? request.page + 1 : null,
      hasMore: hasMore,
      rawMinPostId: rawMinPostId,
      rawPostCount: rawItems.length,
    );
  }

  @override
  Future<BooruPost?> fetchPostById(
    String postId, {
    CancelToken? cancelToken,
  }) async {
    final trimmedId = postId.trim();
    if (trimmedId.isEmpty) {
      return null;
    }

    try {
      final response = await KitsuHttpClient.guard(
        () => _deps.dio.get<dynamic>(
          '$_baseUrl/${Uri.encodeComponent(trimmedId)}',
          queryParameters: <String, dynamic>{'json': ''},
          options: _requestOptions(),
          cancelToken: cancelToken,
        ),
        now: _deps.now(),
      );

      final rawMap = _extractSinglePostMap(response.data);
      if (rawMap == null) {
        return null;
      }
      return _parsePost(rawMap);
    } on KitsuNetworkException catch (e) {
      if (e.code == NetworkErrorCode.notFound) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<List<BooruPost>> fetchPostsByIds(
    List<String> postIds, {
    CancelToken? cancelToken,
  }) async {
    final uniqueIds = <String>[];
    final seen = <String>{};
    for (final rawId in postIds) {
      final trimmed = rawId.trim();
      if (trimmed.isEmpty || !seen.add(trimmed)) continue;
      uniqueIds.add(trimmed);
    }
    if (uniqueIds.isEmpty) {
      return const <BooruPost>[];
    }

    final results = List<BooruPost?>.filled(uniqueIds.length, null);
    final queue =
        Queue<int>.from(List<int>.generate(uniqueIds.length, (i) => i));
    final workerCount = uniqueIds.length < 2 ? uniqueIds.length : 2;

    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final index = queue.removeFirst();
        results[index] = await fetchPostById(
          uniqueIds[index],
          cancelToken: cancelToken,
        );
      }
    }

    await Future.wait(
        List<Future<void>>.generate(workerCount, (_) => worker()));
    return results.whereType<BooruPost>().toList(growable: false);
  }

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(
    String prefix, {
    int limit = 20,
    CancelToken? cancelToken,
  }) async {
    // Zerochan's public JSON API does not expose a tag autocomplete endpoint.
    return const <BooruTagSuggestion>[];
  }

  @override
  Future<RefreshedPostMedia> refreshPostMedia(
    String postId, {
    CancelToken? cancelToken,
  }) async {
    final trimmedId = postId.trim();
    if (trimmedId.isEmpty) {
      return RefreshedPostMedia(postId: postId, isDeleted: true);
    }

    final post = await fetchPostById(trimmedId, cancelToken: cancelToken);
    if (post == null) {
      return RefreshedPostMedia(postId: trimmedId, isDeleted: true);
    }

    return RefreshedPostMedia(
      postId: post.postId,
      thumbnailUrl: post.thumbnailUrl,
      sampleUrl: post.sampleUrl,
      originalUrl: post.originalUrl,
      isDeleted: false,
    );
  }

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) async {
    try {
      final response = await KitsuHttpClient.guard(
        () => _deps.dio.get<dynamic>(
          '$_baseUrl/',
          queryParameters: <String, dynamic>{
            'json': '',
            'p': 1,
            'l': 1,
          },
          options: _listRequestOptions(),
          cancelToken: cancelToken,
        ),
        now: _deps.now(),
      );
      _extractItemsList(response.data, statusCode: response.statusCode);
      return true;
    } on KitsuNetworkException catch (e) {
      if (e.isAuthError) {
        return false;
      }
      rethrow;
    }
  }

  @override
  String buildPostPageUrl(String postId) {
    return '$_baseUrl/${Uri.encodeComponent(postId.trim())}';
  }

  // --- Internal Helpers ---

  Options _requestOptions() {
    return Options(
      headers: <String, dynamic>{
        'User-Agent': _userAgent,
      },
    );
  }

  /// Zerochan's live list endpoints (`/?json` and `/<tag>?json`) currently
  /// return HTTP 500 with a malformed leading `{` and trailing HTML around an
  /// otherwise valid `{"items":[...]}` JSON object. Receiving raw text lets us
  /// recover the `items` payload safely while still surfacing real 500 errors
  /// that contain no valid `items` payload.
  Options _listRequestOptions() {
    return Options(
      headers: <String, dynamic>{
        'User-Agent': _userAgent,
      },
      responseType: ResponseType.plain,
      validateStatus: (status) =>
          status != null && ((status >= 200 && status < 300) || status == 500),
    );
  }

  String _buildTagPath(List<String> rawTags) {
    final cleaned = <String>[];
    for (final raw in rawTags) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      cleaned.add(Uri.encodeComponent(trimmed));
    }
    return cleaned.join(',');
  }

  List<dynamic> _extractItemsList(dynamic body, {int? statusCode}) {
    dynamic decoded = body;
    if (body is String) {
      final trimmed = body.trim();
      if (trimmed.isEmpty) {
        if (statusCode == 500) {
          throw KitsuNetworkException(
            code: NetworkErrorCode.serverUnavailable,
            statusCode: 500,
            host: _safeHost,
            message: 'Zerochan returned HTTP 500 with empty body',
          );
        }
        return const <dynamic>[];
      }
      try {
        decoded = jsonDecode(trimmed);
      } on FormatException {
        decoded = _recoverEmbeddedItemsJson(trimmed);
      }
    }

    if (decoded is Map) {
      final items = decoded['items'];
      if (items is List) {
        return items;
      }
      if (items == null && statusCode != 500) {
        return const <dynamic>[];
      }
      throw KitsuNetworkException(
        code: statusCode == 500
            ? NetworkErrorCode.serverUnavailable
            : NetworkErrorCode.invalidResponse,
        statusCode: statusCode,
        host: _safeHost,
        message: 'Unexpected Zerochan items payload',
      );
    }
    if (decoded is List) {
      return decoded;
    }
    throw KitsuNetworkException(
      code: statusCode == 500
          ? NetworkErrorCode.serverUnavailable
          : NetworkErrorCode.invalidResponse,
      statusCode: statusCode,
      host: _safeHost,
      message: 'Unexpected Zerochan response format',
    );
  }

  /// Recovers a balanced `{"items":[...]}` JSON object embedded inside
  /// Zerochan's broken PHP response (`{\n{\n "items": [...] }\n<html>...`).
  static Map<String, dynamic>? _recoverEmbeddedItemsJson(String raw) {
    final itemsKeyIndex = raw.indexOf('"items"');
    if (itemsKeyIndex < 0) return null;
    final start = raw.lastIndexOf('{', itemsKeyIndex);
    if (start < 0) return null;

    var depth = 0;
    var inString = false;
    var escaped = false;
    for (var i = start; i < raw.length; i++) {
      final ch = raw.codeUnitAt(i);
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (ch == 0x5C) {
          // '\'
          escaped = true;
        } else if (ch == 0x22) {
          // '"'
          inString = false;
        }
        continue;
      }
      if (ch == 0x22) {
        inString = true;
      } else if (ch == 0x7B) {
        // '{'
        depth++;
      } else if (ch == 0x7D) {
        // '}'
        depth--;
        if (depth == 0) {
          final slice = raw.substring(start, i + 1);
          try {
            final parsed = jsonDecode(slice);
            if (parsed is Map) {
              return Map<String, dynamic>.from(parsed);
            }
          } on FormatException {
            return null;
          }
          return null;
        }
      }
    }
    return null;
  }

  Map<String, dynamic>? _extractSinglePostMap(dynamic body) {
    if (body is Map) {
      final map = Map<String, dynamic>.from(body);
      if (map.containsKey('id')) {
        return map;
      }
      final items = map['items'];
      if (items is List && items.isNotEmpty && items.first is Map) {
        return Map<String, dynamic>.from(items.first as Map);
      }
      return null;
    }
    return null;
  }

  BooruPost? _parsePost(Map<String, dynamic> map) {
    final rawId = map['id'];
    final numericId = _readInt(rawId);
    final postId = numericId != null && numericId > 0
        ? numericId.toString()
        : _readNonEmptyString(rawId);
    if (postId == null) {
      return null;
    }

    final thumbnailUrl =
        _normalizeUrl(map['thumbnail']) ?? _normalizeUrl(map['small']);
    final sampleUrl =
        _normalizeUrl(map['large']) ?? _normalizeUrl(map['medium']);
    final originalUrl = _normalizeUrl(map['full']);

    final primaryTag =
        _readNonEmptyString(map['primary']) ?? _readNonEmptyString(map['tag']);
    final tags = <String>[];
    final seenTags = <String>{};

    void addTag(String? value) {
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) return;
      if (seenTags.add(trimmed)) {
        tags.add(trimmed);
      }
    }

    addTag(primaryTag);
    final rawTags = map['tags'];
    if (rawTags is List) {
      for (final tag in rawTags) {
        if (tag is String) {
          addTag(tag);
        }
      }
    }

    final mediaFormat = _extractExtension(originalUrl) ??
        _extractExtension(sampleUrl) ??
        _extractExtension(thumbnailUrl);
    final isAnimated = mediaFormat == 'gif' || mediaFormat == 'apng';

    final rawMetadata = <String, dynamic>{
      if (primaryTag != null) 'primary': primaryTag,
      if (_readNonEmptyString(map['size']) != null) 'size': map['size'],
      if (_readNonEmptyString(map['color']) != null) 'color': map['color'],
    };

    return BooruPost(
      postId: postId,
      numericId: numericId,
      md5: (_readNonEmptyString(map['md5']) ?? _readNonEmptyString(map['hash']))
          ?.toLowerCase(),
      sourceUrl: buildPostPageUrl(postId),
      realSourceUrl: _readNonEmptyString(map['source']),
      thumbnailUrl: thumbnailUrl,
      sampleUrl: sampleUrl,
      originalUrl: originalUrl,
      mediaFormat: mediaFormat,
      width: _readDouble(map['width']),
      height: _readDouble(map['height']),
      rating: PostRating.unknown,
      score: _readInt(map['fav']) ?? _readInt(map['favs']),
      tags: tags,
      isAnimated: isAnimated,
      isVideo: false,
      rawMetadata: rawMetadata.isEmpty ? null : rawMetadata,
    );
  }

  String? get _safeHost {
    final host = SafeLogSanitizer.safeHost(Uri.tryParse(_baseUrl));
    return host.isEmpty ? null : host;
  }

  static String? _normalizeUrl(dynamic value) {
    final str = _readNonEmptyString(value);
    if (str == null) return null;
    if (str.startsWith('//')) return 'https:$str';
    return str;
  }

  static String? _extractExtension(String? rawUrl) {
    if (rawUrl == null) return null;
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.pathSegments.isEmpty) return null;
    final last = uri.pathSegments.last;
    final dotIdx = last.lastIndexOf('.');
    if (dotIdx <= 0 || dotIdx == last.length - 1) return null;
    final ext = last.substring(dotIdx + 1).trim().toLowerCase();
    return ext == 'jpeg' ? 'jpg' : (ext.isEmpty ? null : ext);
  }

  static String? _readNonEmptyString(dynamic value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int? _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static double? _readDouble(dynamic value) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static String _normalizeBaseUrl(String url) {
    final stripped = _stripTrailingSlashes(url);
    final uri = Uri.tryParse(stripped);
    if (uri != null && uri.host.toLowerCase() == 'zerochan.net') {
      return _stripTrailingSlashes(uri.replace(host: 'www.zerochan.net').toString());
    }
    return stripped;
  }

  static String _stripTrailingSlashes(String url) {
    var result = url.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}
