import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/models.dart';
import '../../../core/network/network.dart';
import '../space_delimited_tag.dart';

/// Verified API adapter for **Moebooru** ([BooruApiType.moebooru], e.g.
/// `yande.re`, `konachan.com`, `konachan.net`, `sakugabooru.com`).
///
/// Features:
/// - 1-based page pagination on `GET /post.json`.
/// - Tag autocomplete via `GET /tag.json?name=<prefix>*&order=count&limit=<n>`.
/// - Domain-scoped `login` + `password_hash` authentication via
///   [buildAuthConfig] and [DomainScopedAuthInterceptor] (never attached
///   manually per request).
class MoebooruAdapter implements BooruAdapter, PoolCapableAdapter {
  MoebooruAdapter({
    required this.siteContext,
    required this.dio,
  }) : assert(
          siteContext.apiType == BooruApiType.moebooru,
          'MoebooruAdapter only supports BooruApiType.moebooru',
        );

  /// Registry-compatible factory constructor matching [BooruAdapterFactory].
  factory MoebooruAdapter.fromDependencies(BooruAdapterDependencies deps) {
    return MoebooruAdapter(
      siteContext: deps.siteContext,
      dio: deps.dio,
    );
  }

  static const int maxPostsPerPageLimit = 100;

  static const BooruCapabilities _moebooruCapabilities = BooruCapabilities(
    supportedAuthTypes: <AuthType>{
      AuthType.anonymous,
      AuthType.passHash,
      AuthType.cookie,
    },
    paginationMode: BooruPaginationMode.page,
    supportsIdCursorPagination: false,
    supportedSorts: <PostSortOrder>{
      PostSortOrder.newest,
      PostSortOrder.oldest,
      PostSortOrder.score,
      PostSortOrder.random,
    },
    supportsTagAutocomplete: true,
    supportsTagCategories: true,
    supportsTagAliases: false,
    supportsMetatags: true,
    supportsServerFavorites: true,
    supportsBatchPostLookup: false,
    hasExpiringMediaUrls: false,
    maxTagsPerQueryAnonymous: null,
    maxTagsPerQueryAuthenticated: null,
    maxPostsPerPage: maxPostsPerPageLimit,
    supportsAnonymousBrowsing: true,
  );

  final BooruSiteContext siteContext;
  final Dio dio;

  String get _normalizedBaseUrl => _stripTrailingSlash(siteContext.baseUrl);
  String get _apiBaseUrl =>
      _stripTrailingSlash(siteContext.effectiveApiBaseUrl);

  @override
  BooruApiType get apiType => BooruApiType.moebooru;

  @override
  BooruCapabilities get capabilities => _moebooruCapabilities;

  /// Builds a domain-scoped [ScopedAuthConfig] for Moebooru (`yande.re`,
  /// `konachan.com`, etc.).
  ///
  /// Attaches `login` and `password_hash` (`passHash`) strictly via
  /// [ScopedAuthConfig.authQueryParams] on [BooruSiteContext.allowedAuthHosts].
  static ScopedAuthConfig buildAuthConfig(
    BooruSiteContext siteContext,
    ProfileCredentials? credentials,
  ) {
    if (siteContext.authType == AuthType.anonymous ||
        credentials == null ||
        credentials.isEmpty) {
      return const ScopedAuthConfig.anonymous();
    }

    final authQueryParams = <String, String>{};
    final login = credentials.login?.trim();
    final passHash = credentials.passHash?.trim();
    if (siteContext.authType == AuthType.passHash &&
        login != null &&
        login.isNotEmpty &&
        passHash != null &&
        passHash.isNotEmpty) {
      authQueryParams['login'] = login;
      authQueryParams['password_hash'] = passHash;
    }

    final cookieHeader = siteContext.authType == AuthType.cookie &&
            credentials.cookie != null &&
            credentials.cookie!.isNotEmpty
        ? credentials.cookie
        : null;

    if (authQueryParams.isEmpty && cookieHeader == null) {
      return const ScopedAuthConfig.anonymous();
    }

    return ScopedAuthConfig(
      allowedHosts: siteContext.allowedAuthHosts,
      authQueryParams: authQueryParams,
      cookieHeader: cookieHeader,
    );
  }

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) {
    return KitsuHttpClient.guard(() async {
      final effectiveLimit = request.limit.clamp(1, maxPostsPerPageLimit);
      final tags = _augmentTags(
        request.tags,
        sortOrder: request.sortOrder,
        ratingFilter: request.ratingFilter,
      );

      final queryParams = <String, dynamic>{
        'limit': effectiveLimit,
        'page': request.page,
        'api_version': 2,
        'include_tags': 1,
      };
      if (tags.isNotEmpty) {
        queryParams['tags'] = tags.join(' ');
      }

      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/post.json',
        queryParameters: queryParams,
        cancelToken: request.cancelToken,
      );

      final extracted = _extractPostsAndTagCategories(response.data);
      final rawItems = extracted.posts;
      final responseTagCategories = extracted.tagCategories;
      final rawPostCount = rawItems.length;

      int? rawMinPostId;
      final parsedPosts = <BooruPost>[];

      for (final item in rawItems) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final id = _parseInt(map['id']);
        if (id != null && id > 0) {
          if (rawMinPostId == null || id < rawMinPostId) {
            rawMinPostId = id;
          }
        }
        final post = _parsePost(
          map,
          responseTagCategories: responseTagCategories,
        );
        if (post != null) {
          parsedPosts.add(post);
        }
      }

      final hasMore = rawPostCount >= effectiveLimit;
      return FeedPageResult(
        posts: parsedPosts,
        nextCursor: null,
        nextPage: hasMore ? request.page + 1 : null,
        hasMore: hasMore,
        rawMinPostId: rawMinPostId,
        rawPostCount: rawPostCount,
      );
    });
  }

  @override
  Future<BooruPost?> fetchPostById(
    String postId, {
    CancelToken? cancelToken,
  }) {
    return KitsuHttpClient.guard(() async {
      final trimmed = postId.trim();
      final numericId = int.tryParse(trimmed);
      if (numericId == null || numericId <= 0) {
        return null;
      }

      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/post.json',
        queryParameters: <String, dynamic>{
          'tags': 'id:$numericId',
          'limit': 1,
          'api_version': 2,
          'include_tags': 1,
        },
        cancelToken: cancelToken,
      );

      final extracted = _extractPostsAndTagCategories(response.data);
      for (final item in extracted.posts) {
        if (item is! Map) continue;
        final post = _parsePost(
          Map<String, dynamic>.from(item),
          responseTagCategories: extracted.tagCategories,
        );
        if (post != null) {
          return post;
        }
      }
      return null;
    });
  }

  @override
  Future<List<BooruPost>> fetchPostsByIds(
    List<String> postIds, {
    CancelToken? cancelToken,
  }) async {
    if (postIds.isEmpty) {
      return const <BooruPost>[];
    }

    final seen = <String>{};
    final results = <BooruPost>[];
    for (final rawId in postIds) {
      final trimmed = rawId.trim();
      if (trimmed.isEmpty || !seen.add(trimmed)) continue;
      final post = await fetchPostById(trimmed, cancelToken: cancelToken);
      if (post != null) {
        results.add(post);
      }
    }
    return results;
  }

  @override
  Future<PoolPageResult> fetchPools({
    String? query,
    int page = 1,
    int limit = 20,
    CancelToken? cancelToken,
  }) {
    return KitsuHttpClient.guard(() async {
      final trimmed = query?.trim() ?? '';
      // This endpoint always uses the engine's default page size of 20.
      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/pool.json',
        queryParameters: <String, dynamic>{
          'page': page,
          if (trimmed.isNotEmpty) 'query': trimmed,
        },
        cancelToken: cancelToken,
      );
      final rawItems = _extractList(response.data);
      return PoolPageResult(
        pools: _parsePools(rawItems),
        hasMore: rawItems.length >= 20,
        page: page,
      );
    });
  }

  @override
  Future<List<BooruPool>> fetchPoolsForPost(
    String postId, {
    CancelToken? cancelToken,
  }) {
    return KitsuHttpClient.guard(() async {
      final id = int.tryParse(postId.trim());
      if (id == null || id <= 0) return const <BooruPool>[];
      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/post.json',
        queryParameters: <String, dynamic>{
          'tags': 'id:$id',
          'api_version': 2,
          'include_pools': 1,
        },
        cancelToken: cancelToken,
      );
      final decoded = _decodeJsonIfString(response.data);
      if (decoded is! Map || decoded['pools'] is! List) {
        throw const KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          message: 'Unexpected Moebooru pool membership payload',
        );
      }
      return _parsePools(decoded['pools'] as List);
    });
  }

  @override
  Future<BooruPool?> fetchPoolById(
    String poolId, {
    CancelToken? cancelToken,
  }) async {
    final id = int.tryParse(poolId.trim());
    if (id == null || id <= 0) return null;
    try {
      return await KitsuHttpClient.guard(() async {
        final response = await dio.get<dynamic>(
          '$_apiBaseUrl/pool/show.json',
          queryParameters: <String, dynamic>{'id': id},
          cancelToken: cancelToken,
        );
        final decoded = _decodeJsonIfString(response.data);
        if (decoded is! Map) {
          throw const KitsuNetworkException(
            code: NetworkErrorCode.invalidResponse,
            message: 'Unexpected Moebooru pool payload',
          );
        }
        return _parsePool(Map<String, dynamic>.from(decoded));
      });
    } on KitsuNetworkException catch (e) {
      if (e.code == NetworkErrorCode.notFound) return null;
      rethrow;
    }
  }

  @override
  Future<List<BooruPost>> fetchPoolPosts(
    BooruPool pool, {
    int limit = 100,
    CancelToken? cancelToken,
  }) async {
    if (limit <= 0) return const <BooruPost>[];
    if (pool.preloadedPosts.isNotEmpty) {
      return pool.preloadedPosts.take(limit).toList();
    }
    final fullPool = await fetchPoolById(pool.id, cancelToken: cancelToken);
    return fullPool?.preloadedPosts.take(limit).toList() ?? const <BooruPost>[];
  }

  List<BooruPool> _parsePools(List<dynamic> rawItems) => rawItems
      .whereType<Map>()
      .map((item) => _parsePool(Map<String, dynamic>.from(item)))
      .whereType<BooruPool>()
      .toList();

  BooruPool? _parsePool(Map<String, dynamic> map) {
    final id = _parseInt(map['id']);
    if (id == null || id <= 0) return null;
    final rawPosts = map['posts'];
    final posts = rawPosts is List
        ? rawPosts
            .whereType<Map>()
            .map((item) => _parsePost(Map<String, dynamic>.from(item)))
            .whereType<BooruPost>()
            .toList()
        : const <BooruPost>[];
    final rawUpdatedAt = map['updated_at'];
    final updatedAt = rawUpdatedAt is num
        ? _parseEpochSeconds(rawUpdatedAt)
        : DateTime.tryParse(rawUpdatedAt?.toString() ?? '')?.toUtc();
    return BooruPool(
      id: id.toString(),
      name: map['name']?.toString() ?? '',
      description: map['description']?.toString(),
      postIds: posts.map((post) => post.postId).toList(),
      postCount: _parseInt(map['post_count']) ?? posts.length,
      updatedAt: updatedAt,
      isActive: map['is_active'] != false,
      preloadedPosts: posts,
    );
  }

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(
    String prefix, {
    int limit = 20,
    CancelToken? cancelToken,
  }) {
    return KitsuHttpClient.guard(() async {
      final trimmed = prefix.trim();
      if (trimmed.isEmpty) {
        return const <BooruTagSuggestion>[];
      }
      final clampedLimit = limit.clamp(1, 50);

      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/tag.json',
        queryParameters: <String, dynamic>{
          'name': '$trimmed*',
          'order': 'count',
          'limit': clampedLimit,
        },
        cancelToken: cancelToken,
      );

      final rawItems = _extractList(response.data);
      final suggestions = <BooruTagSuggestion>[];

      for (final item in rawItems) {
        if (suggestions.length >= clampedLimit) break;
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final name = _nonEmptyString(map['name']);
        if (name == null) continue;

        suggestions.add(
          BooruTagSuggestion(
            name: normalizeSpaceDelimitedTag(name),
            postCount: _parseInt(map['count']),
            category: _parseTagCategory(map['type']),
          ),
        );
      }
      return suggestions;
    });
  }

  @override
  Future<RefreshedPostMedia> refreshPostMedia(
    String postId, {
    CancelToken? cancelToken,
  }) async {
    final post = await fetchPostById(postId, cancelToken: cancelToken);
    if (post == null) {
      return RefreshedPostMedia(
        postId: postId,
        isDeleted: true,
      );
    }
    return RefreshedPostMedia(
      postId: post.postId,
      thumbnailUrl: post.thumbnailUrl,
      sampleUrl: post.sampleUrl,
      originalUrl: post.originalUrl,
    );
  }

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) async {
    try {
      final anonymous = siteContext.authType == AuthType.anonymous;
      final response = await KitsuHttpClient.guard(
        () => dio.get<dynamic>(
          anonymous ? '$_apiBaseUrl/post.json' : '$_apiBaseUrl/dmail.json',
          queryParameters:
              anonymous ? const <String, dynamic>{'limit': 1} : null,
          cancelToken: cancelToken,
        ),
      );
      final decoded = _decodeJsonIfString(response.data);
      if (decoded is Map && decoded['success'] == false) {
        return false;
      }
      return decoded is List || decoded is Map;
    } on KitsuNetworkException catch (e) {
      if (e.isAuthError) {
        return false;
      }
      rethrow;
    }
  }

  @override
  String buildPostPageUrl(String postId) {
    final encoded = Uri.encodeComponent(postId.trim());
    return '$_normalizedBaseUrl/post/show/$encoded';
  }

  List<String> _augmentTags(
    List<String> rawTags, {
    required PostSortOrder sortOrder,
    required PostRating? ratingFilter,
  }) {
    final tags =
        rawTags.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();

    final hasRatingTag = tags.any((t) {
      final lower = t.toLowerCase();
      return lower.startsWith('rating:') || lower.startsWith('-rating:');
    });
    if (ratingFilter != null && !hasRatingTag) {
      final token = _ratingToMetatag(ratingFilter);
      if (token != null) {
        tags.add(token);
      }
    }

    final hasOrderTag = tags.any((t) {
      final lower = t.toLowerCase();
      return lower.startsWith('order:') || lower.startsWith('-order:');
    });
    if (!hasOrderTag && sortOrder != PostSortOrder.newest) {
      switch (sortOrder) {
        case PostSortOrder.oldest:
          tags.add('order:id');
          break;
        case PostSortOrder.score:
          tags.add('order:score');
          break;
        case PostSortOrder.random:
          tags.add('order:random');
          break;
        case PostSortOrder.newest:
        case PostSortOrder.favorites:
          break;
      }
    }

    return tags;
  }

  static String? _ratingToMetatag(PostRating rating) {
    switch (rating) {
      case PostRating.general:
      case PostRating.sensitive:
        return 'rating:s';
      case PostRating.questionable:
        return 'rating:q';
      case PostRating.explicit:
        return 'rating:e';
      case PostRating.unknown:
        return null;
    }
  }

  ({List<dynamic> posts, Map<String, TagCategory> tagCategories})
      _extractPostsAndTagCategories(dynamic data) {
    final host = SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl));
    final decoded = _decodeJsonIfString(data);
    if (decoded == null) {
      return (
        posts: const <dynamic>[],
        tagCategories: const <String, TagCategory>{},
      );
    }
    if (decoded is List) {
      return (
        posts: decoded,
        tagCategories: const <String, TagCategory>{},
      );
    }
    if (decoded is Map) {
      if (decoded['success'] == false) {
        final reason = decoded['reason']?.toString().toLowerCase() ?? '';
        final isAuth =
            reason.contains('access denied') || reason.contains('unauthorized');
        throw KitsuNetworkException(
          code: isAuth
              ? NetworkErrorCode.forbidden
              : NetworkErrorCode.invalidResponse,
          host: host.isEmpty ? null : host,
          message: isAuth
              ? 'Moebooru API access denied'
              : 'Moebooru API returned an error response',
        );
      }
      final rawPosts = decoded['posts'];
      if (rawPosts is List) {
        final tagCategories = <String, TagCategory>{};
        final rawTags = decoded['tags'];
        if (rawTags is Map) {
          for (final entry in rawTags.entries) {
            final name = _nonEmptyString(entry.key);
            if (name == null) continue;
            final category = _parseTagCategory(entry.value);
            if (category != TagCategory.unknown) {
              tagCategories[name] = category;
            }
          }
        }
        return (posts: rawPosts, tagCategories: tagCategories);
      }
    }
    throw KitsuNetworkException(
      code: NetworkErrorCode.invalidResponse,
      host: host.isEmpty ? null : host,
      message: 'Unexpected Moebooru response format',
    );
  }

  List<dynamic> _extractList(dynamic data) {
    final host = SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl));
    final decoded = _decodeJsonIfString(data);
    if (decoded == null) {
      return const <dynamic>[];
    }
    if (decoded is List) {
      return decoded;
    }
    if (decoded is Map && decoded['success'] == false) {
      final reason = decoded['reason']?.toString().toLowerCase() ?? '';
      final isAuth =
          reason.contains('access denied') || reason.contains('unauthorized');
      throw KitsuNetworkException(
        code: isAuth
            ? NetworkErrorCode.forbidden
            : NetworkErrorCode.invalidResponse,
        host: host.isEmpty ? null : host,
        message: isAuth
            ? 'Moebooru API access denied'
            : 'Moebooru API returned an error response',
      );
    }
    throw KitsuNetworkException(
      code: NetworkErrorCode.invalidResponse,
      host: host.isEmpty ? null : host,
      message: 'Unexpected Moebooru response format',
    );
  }

  BooruPost? _parsePost(
    Map<String, dynamic> map, {
    Map<String, TagCategory> responseTagCategories =
        const <String, TagCategory>{},
  }) {
    final numericId = _parseInt(map['id']);
    if (numericId == null || numericId <= 0) {
      return null;
    }

    final status = map['status']?.toString().trim().toLowerCase();
    if (status == 'deleted') {
      return null;
    }

    final originalUrl = _normalizeUrl(_nonEmptyString(map['file_url']));
    final sampleUrl = _normalizeUrl(_nonEmptyString(map['sample_url']));
    final previewUrl = _normalizeUrl(_nonEmptyString(map['preview_url']));

    if (originalUrl == null && sampleUrl == null && previewUrl == null) {
      return null;
    }

    final postId = numericId.toString();

    final rawTagsString = map['tags']?.toString() ?? '';
    final tags = rawTagsString
        .split(RegExp(r'\s+'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    final tagCategories = <String, TagCategory>{};
    if (responseTagCategories.isNotEmpty) {
      for (final tag in tags) {
        final category = responseTagCategories[tag];
        if (category != null && category != TagCategory.unknown) {
          tagCategories[tag] = category;
        }
      }
    }

    final mediaFormat = _normalizeExtension(
      _nonEmptyString(map['file_ext']) ?? _extractExtension(originalUrl),
    );
    final isVideo = _isVideoFormat(mediaFormat);
    final isAnimated = isVideo ||
        mediaFormat == 'gif' ||
        mediaFormat == 'apng' ||
        tags.contains('animated');

    final parentIdNum = _parseInt(map['parent_id']);
    final parentId =
        parentIdNum != null && parentIdNum > 0 ? parentIdNum.toString() : null;

    final createdAt = _parseEpochSeconds(map['created_at']);

    return BooruPost(
      postId: postId,
      numericId: numericId,
      md5: _nonEmptyString(map['md5']),
      sourceUrl: buildPostPageUrl(postId),
      realSourceUrl: _nonEmptyString(map['source']),
      thumbnailUrl: previewUrl,
      sampleUrl: sampleUrl,
      originalUrl: originalUrl,
      mediaFormat: mediaFormat,
      width: _parseDouble(map['width']),
      height: _parseDouble(map['height']),
      rating: _parseRating(map['rating']?.toString()),
      score: _parseInt(map['score']),
      tags: tags,
      tagCategories: tagCategories,
      createdAt: createdAt,
      isAnimated: isAnimated,
      isVideo: isVideo,
      parentId: parentId,
      hasChildren: map['has_children'] == true,
    );
  }

  static PostRating _parseRating(String? raw) {
    if (raw == null) return PostRating.unknown;
    switch (raw.trim().toLowerCase()) {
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

  static TagCategory _parseTagCategory(dynamic raw) {
    final code = _parseInt(raw);
    if (code != null) {
      switch (code) {
        case 0:
          return TagCategory.general;
        case 1:
          return TagCategory.artist;
        case 3:
          return TagCategory.copyright;
        case 4:
          return TagCategory.character;
        case 5:
          return TagCategory.studio; // Moebooru circle
        case 6:
          return TagCategory.meta; // Moebooru faults
        default:
          return TagCategory.unknown;
      }
    }
    switch (raw?.toString().trim().toLowerCase()) {
      case 'general':
        return TagCategory.general;
      case 'artist':
        return TagCategory.artist;
      case 'copyright':
        return TagCategory.copyright;
      case 'character':
        return TagCategory.character;
      case 'circle':
      case 'studio':
        return TagCategory.studio;
      case 'faults':
      case 'style':
      case 'meta':
        return TagCategory.meta;
      default:
        return TagCategory.unknown;
    }
  }

  String? _normalizeUrl(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('//')) {
      return 'https:$trimmed';
    }
    if (trimmed.startsWith('/')) {
      final base = siteContext.baseUri;
      if (base != null) {
        return base.resolve(trimmed).toString();
      }
    }
    return trimmed;
  }

  static dynamic _decodeJsonIfString(dynamic data) {
    if (data == null) return null;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      return jsonDecode(trimmed);
    }
    return data;
  }

  static DateTime? _parseEpochSeconds(dynamic raw) {
    final seconds = _parseInt(raw);
    if (seconds == null || seconds <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }

  static String? _nonEmptyString(dynamic raw) {
    if (raw == null) return null;
    final str = raw.toString().trim();
    return str.isEmpty ? null : str;
  }

  static int? _parseInt(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString().trim());
  }

  static double? _parseDouble(dynamic raw) {
    if (raw == null) return null;
    if (raw is double) return raw;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim());
  }

  static String? _normalizeExtension(String? ext) {
    if (ext == null) return null;
    final cleaned = ext.trim().toLowerCase().replaceFirst(RegExp(r'^\.+'), '');
    return cleaned.isEmpty ? null : cleaned;
  }

  static String? _extractExtension(String? url) {
    if (url == null || url.isEmpty) return null;
    final path = Uri.tryParse(url)?.path ?? url;
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return null;
    final ext = path.substring(dot + 1).trim().toLowerCase();
    if (ext.isEmpty || ext.contains('/') || ext.length > 8) return null;
    return ext;
  }

  static bool _isVideoFormat(String? ext) {
    return ext == 'mp4' || ext == 'webm' || ext == 'mov' || ext == 'mkv';
  }

  static String _stripTrailingSlash(String url) {
    var trimmed = url.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }
}
