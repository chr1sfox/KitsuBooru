import 'dart:collection';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/auth_type.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/models/profile_credentials.dart';
import '../../../core/network/network.dart';
import '../space_delimited_tag.dart';
import 'shimmie2_xml_parser.dart';

/// Verified Shimmie2 adapter (e.g. `https://rule34.paheal.net`) backed by
/// Shimmie2's Danbooru-compatible XML API (`/api/danbooru/find_posts`) and
/// optional internal tag autocomplete (`/api/internal/autocomplete`).
///
/// Key API behaviors:
/// - Posts feed: `GET /api/danbooru/find_posts?tags=<tags>&limit=<limit>&page=<page>`
///   returning XML `<posts count="..." offset="..."><tag .../> | <post .../></posts>`.
/// - Single post lookup: `GET /api/danbooru/find_posts?id=<id>`.
/// - Tag autocomplete: `GET /api/internal/autocomplete?s=<prefix>` (gracefully
///   returns `[]` when an instance returns 404 / does not enable the
///   autocomplete extension).
/// - Canonical web post page: `<baseUrl>/post/view/<id>`.
class Shimmie2Adapter implements BooruAdapter {
  Shimmie2Adapter(this._deps)
      : _baseUrl = _stripTrailingSlashes(_deps.siteContext.effectiveApiBaseUrl),
        _baseUri = Uri.tryParse(
          _stripTrailingSlashes(_deps.siteContext.effectiveApiBaseUrl),
        );

  final BooruAdapterDependencies _deps;
  final String _baseUrl;
  final Uri? _baseUri;

  /// Builds a domain-scoped [ScopedAuthConfig] for Shimmie2 (anonymous by
  /// default; optional session cookie scoped strictly to the configured host).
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
      AuthType.cookie,
    },
    paginationMode: BooruPaginationMode.page,
    supportsIdCursorPagination: false,
    supportedSorts: <PostSortOrder>{
      PostSortOrder.newest,
    },
    supportsTagAutocomplete: true,
    supportsTagCategories: false,
    supportsTagAliases: false,
    supportsMetatags: false,
    supportsServerFavorites: false,
    supportsBatchPostLookup: false,
    hasExpiringMediaUrls: false,
    maxTagsPerQueryAnonymous: null,
    maxTagsPerQueryAuthenticated: null,
    maxPostsPerPage: 100,
    supportsAnonymousBrowsing: true,
  );

  @override
  BooruApiType get apiType => BooruApiType.shimmie2;

  @override
  BooruCapabilities get capabilities => _capabilities;

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) async {
    final effectiveLimit = request.limit.clamp(1, _capabilities.maxPostsPerPage);
    final tagsQuery = request.tags
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .join(' ');

    final response = await KitsuHttpClient.guard(
      () => _deps.dio.get<String>(
        '$_baseUrl/api/danbooru/find_posts',
        queryParameters: <String, dynamic>{
          if (tagsQuery.isNotEmpty) 'tags': tagsQuery,
          'limit': effectiveLimit,
          'page': request.page,
        },
        options: _xmlRequestOptions(),
        cancelToken: request.cancelToken,
      ),
      now: _deps.now(),
    );

    final doc = _parseXmlResponse(response.data);
    final posts = <BooruPost>[];
    int? rawMinPostId;

    for (final attrs in doc.entries) {
      final parsed = _parsePostAttributes(attrs);
      if (parsed == null) continue;
      final numericId = parsed.numericId;
      if (numericId != null &&
          (rawMinPostId == null || numericId < rawMinPostId)) {
        rawMinPostId = numericId;
      }
      posts.add(parsed);
    }

    final rawCount = doc.entries.length;
    final hasMore = _computeHasMore(
      rawCount: rawCount,
      requestedLimit: effectiveLimit,
      totalCount: doc.totalCount,
      offset: doc.offset,
    );

    return FeedPageResult(
      posts: posts,
      nextPage: hasMore ? request.page + 1 : null,
      hasMore: hasMore,
      rawMinPostId: rawMinPostId,
      rawPostCount: rawCount,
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
        () => _deps.dio.get<String>(
          '$_baseUrl/api/danbooru/find_posts',
          queryParameters: <String, dynamic>{
            'id': trimmedId,
          },
          options: _xmlRequestOptions(),
          cancelToken: cancelToken,
        ),
        now: _deps.now(),
      );

      final doc = _parseXmlResponse(response.data);
      for (final attrs in doc.entries) {
        final parsed = _parsePostAttributes(attrs);
        if (parsed != null) {
          return parsed;
        }
      }
      return null;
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
    final queue = Queue<int>.from(List<int>.generate(uniqueIds.length, (i) => i));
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

    await Future.wait(List<Future<void>>.generate(workerCount, (_) => worker()));
    return results.whereType<BooruPost>().toList(growable: false);
  }

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(
    String prefix, {
    int limit = 20,
    CancelToken? cancelToken,
  }) async {
    final trimmed = prefix.trim();
    if (trimmed.isEmpty || limit <= 0) {
      return const <BooruTagSuggestion>[];
    }

    try {
      final response = await KitsuHttpClient.guard(
        () => _deps.dio.get<dynamic>(
          '$_baseUrl/api/internal/autocomplete',
          queryParameters: <String, dynamic>{'s': trimmed},
          cancelToken: cancelToken,
        ),
        now: _deps.now(),
      );

      dynamic payload = response.data;
      if (payload is String) {
        final rawText = payload.trim();
        if (rawText.isEmpty) return const <BooruTagSuggestion>[];
        try {
          payload = jsonDecode(rawText);
        } on FormatException {
          return const <BooruTagSuggestion>[];
        }
      }

      return _parseAutocompletePayload(payload, limit: limit);
    } on KitsuNetworkException catch (e) {
      if (e.code == NetworkErrorCode.notFound) {
        return const <BooruTagSuggestion>[];
      }
      rethrow;
    }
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
      await KitsuHttpClient.guard(
        () => _deps.dio.get<String>(
          '$_baseUrl/api/danbooru/find_posts',
          queryParameters: <String, dynamic>{'limit': 1, 'page': 1},
          options: _xmlRequestOptions(),
          cancelToken: cancelToken,
        ),
        now: _deps.now(),
      );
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
    return '$_baseUrl/post/view/${Uri.encodeComponent(postId.trim())}';
  }

  // --- Internal Helpers ---

  Options _xmlRequestOptions() {
    return Options(
      responseType: ResponseType.plain,
      headers: const <String, dynamic>{
        'Accept': 'application/xml, text/xml;q=0.9, */*;q=0.8',
      },
    );
  }

  Shimmie2XmlPostsDocument _parseXmlResponse(String? body) {
    if (body == null || body.trim().isEmpty) {
      throw KitsuNetworkException(
        code: NetworkErrorCode.invalidResponse,
        host: _safeHost,
        message: 'Empty XML response from Shimmie2 server',
      );
    }
    try {
      return Shimmie2XmlParser.parsePostsXml(body);
    } on FormatException {
      throw KitsuNetworkException(
        code: NetworkErrorCode.invalidResponse,
        host: _safeHost,
        message: 'Malformed Shimmie2 XML posts response',
      );
    }
  }

  BooruPost? _parsePostAttributes(Map<String, String> attrs) {
    final rawId = attrs['id']?.trim();
    if (rawId == null || rawId.isEmpty || rawId == '0') {
      return null;
    }
    final numericId = int.tryParse(rawId);

    final originalUrl = _resolveMediaUrl(attrs['file_url']);
    final sampleUrl = _resolveMediaUrl(attrs['sample_url']);
    final thumbnailUrl = _resolveMediaUrl(attrs['preview_url']);

    final tagsRaw = attrs['tags']?.trim() ?? '';
    final tags = tagsRaw.isEmpty
        ? const <String>[]
        : tagsRaw
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .toList(growable: false);

    final rawExt = attrs['file_ext']?.trim().toLowerCase();
    final mediaFormat = _normalizeFormat(rawExt) ??
        _extractExtension(originalUrl) ??
        _extractExtension(sampleUrl) ??
        _extractExtension(thumbnailUrl);

    final isVideo = mediaFormat == 'mp4' ||
        mediaFormat == 'webm' ||
        mediaFormat == 'mov' ||
        mediaFormat == 'mkv';
    final isAnimated = isVideo ||
        mediaFormat == 'gif' ||
        mediaFormat == 'apng' ||
        tags.any((t) => t == 'animated' || t == 'animated_gif' || t == 'video');

    final author = _nonEmpty(attrs['author']);
    final status = _nonEmpty(attrs['status']);
    final rawMetadata = <String, dynamic>{
      if (author != null) 'author': author,
      if (status != null) 'status': status,
      if (_nonEmpty(attrs['file_name']) != null) 'file_name': attrs['file_name'],
    };

    return BooruPost(
      postId: rawId,
      numericId: numericId,
      md5: _nonEmpty(attrs['md5'])?.toLowerCase(),
      sourceUrl: buildPostPageUrl(rawId),
      realSourceUrl: _nonEmpty(attrs['source']),
      thumbnailUrl: thumbnailUrl,
      sampleUrl: sampleUrl,
      originalUrl: originalUrl,
      mediaFormat: mediaFormat,
      width: double.tryParse(attrs['width'] ?? ''),
      height: double.tryParse(attrs['height'] ?? ''),
      rating: _mapRating(attrs['rating']),
      score: int.tryParse(attrs['score'] ?? ''),
      tags: tags,
      createdAt: _parseDate(attrs['created_at'] ?? attrs['date']),
      isAnimated: isAnimated,
      isVideo: isVideo,
      parentId: _nonEmpty(attrs['parent_id']),
      hasChildren: attrs['has_children']?.toLowerCase() == 'true' ||
          attrs['has_children'] == '1',
      rawMetadata: rawMetadata.isEmpty ? null : rawMetadata,
    );
  }

  List<BooruTagSuggestion> _parseAutocompletePayload(
    dynamic payload, {
    required int limit,
  }) {
    final suggestions = <BooruTagSuggestion>[];
    if (payload is Map) {
      for (final entry in payload.entries) {
        if (suggestions.length >= limit) break;
        final name = entry.key.toString().trim();
        if (name.isEmpty) continue;
        final count = entry.value is num
            ? (entry.value as num).toInt()
            : int.tryParse(entry.value.toString());
        suggestions.add(
          BooruTagSuggestion(
            name: normalizeSpaceDelimitedTag(name),
            postCount: count,
            category: TagCategory.general,
          ),
        );
      }
      return suggestions;
    }

    if (payload is List) {
      for (final item in payload) {
        if (suggestions.length >= limit) break;
        if (item is String) {
          final name = item.trim();
          if (name.isEmpty) continue;
          suggestions.add(
            BooruTagSuggestion(
              name: normalizeSpaceDelimitedTag(name),
              category: TagCategory.general,
            ),
          );
        } else if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final name = _nonEmpty(map['name']?.toString()) ??
              _nonEmpty(map['value']?.toString());
          if (name == null) continue;
          final rawCount = map['count'];
          final count = rawCount is num
              ? rawCount.toInt()
              : int.tryParse(rawCount?.toString() ?? '');
          suggestions.add(
            BooruTagSuggestion(
              name: normalizeSpaceDelimitedTag(name),
              postCount: count,
              category: TagCategory.general,
              antecedentName: _nonEmpty(map['old']?.toString()),
            ),
          );
        }
      }
    }
    return suggestions;
  }

  bool _computeHasMore({
    required int rawCount,
    required int requestedLimit,
    required int? totalCount,
    required int? offset,
  }) {
    if (rawCount == 0) return false;
    if (totalCount != null && offset != null) {
      return offset + rawCount < totalCount;
    }
    return rawCount >= requestedLimit;
  }

  String? _resolveMediaUrl(String? rawUrl) {
    final trimmed = _nonEmpty(rawUrl);
    if (trimmed == null) return null;
    if (trimmed.startsWith('https://') || trimmed.startsWith('http://')) {
      return trimmed;
    }
    if (trimmed.startsWith('//')) {
      return 'https:$trimmed';
    }
    final base = _baseUri;
    if (base != null) {
      return base.resolve(trimmed).toString();
    }
    return trimmed;
  }

  String? get _safeHost {
    final host = SafeLogSanitizer.safeHost(_baseUri);
    return host.isEmpty ? null : host;
  }

  static PostRating _mapRating(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 's':
      case 'safe':
        return PostRating.general;
      case 'q':
      case 'questionable':
        return PostRating.questionable;
      case 'e':
      case 'explicit':
        return PostRating.explicit;
      default:
        return PostRating.unknown;
    }
  }

  static DateTime? _parseDate(String? raw) {
    final trimmed = _nonEmpty(raw);
    if (trimmed == null) return null;
    final asInt = int.tryParse(trimmed);
    if (asInt != null && asInt > 0) {
      final millis = asInt >= 100000000000 ? asInt : asInt * 1000;
      return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
    }
    // Handle `YYYY-MM-DD HH:MM:SS` as UTC.
    final normalized = trimmed.contains(' ') && !trimmed.contains('T')
        ? '${trimmed.replaceFirst(' ', 'T')}Z'
        : trimmed;
    return DateTime.tryParse(normalized)?.toUtc();
  }

  static String? _normalizeFormat(String? raw) {
    final trimmed = _nonEmpty(raw);
    if (trimmed == null) return null;
    var cleaned = trimmed.toLowerCase();
    while (cleaned.startsWith('.')) {
      cleaned = cleaned.substring(1);
    }
    if (cleaned == 'jpeg') return 'jpg';
    return cleaned.isEmpty ? null : cleaned;
  }

  static String? _extractExtension(String? rawUrl) {
    if (rawUrl == null) return null;
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.pathSegments.isEmpty) return null;
    final last = uri.pathSegments.last;
    final dotIdx = last.lastIndexOf('.');
    if (dotIdx <= 0 || dotIdx == last.length - 1) return null;
    return _normalizeFormat(last.substring(dotIdx + 1));
  }

  static String? _nonEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String _stripTrailingSlashes(String url) {
    var result = url.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}
