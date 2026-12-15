import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/models.dart';
import '../../../core/network/network.dart';
import '../space_delimited_tag.dart';

/// Verified API adapter for **Danbooru v2** ([BooruApiType.danbooru], e.g.
/// `danbooru.donmai.us`, `safebooru.donmai.us`).
///
/// Features:
/// - Native descending keyset pagination (`page=b<minId>`) for newest-first
///   feeds beyond Danbooru's 1,000-page offset limit, with automatic fallback
///   to 1-based integer `page` for non-newest sort orders.
/// - Batch post lookup via `GET /posts.json?tags=id:<comma_ids>&limit=<n>`.
/// - Full tag category parsing (`artist`, `character`, `copyright`, `general`,
///   `meta`) and `media_asset.variants` URL fallback.
/// - Strict domain-scoped HTTP Basic Auth via [buildAuthConfig] and
///   [DomainScopedAuthInterceptor] (never attached manually per request).
class DanbooruAdapter
    implements BooruAdapter, AccountBlacklistResolver, PoolCapableAdapter {
  DanbooruAdapter({
    required this.siteContext,
    required this.dio,
  }) : assert(
          siteContext.apiType == BooruApiType.danbooru,
          'DanbooruAdapter only supports BooruApiType.danbooru',
        );

  /// Registry-compatible factory constructor matching [BooruAdapterFactory].
  factory DanbooruAdapter.fromDependencies(BooruAdapterDependencies deps) {
    return DanbooruAdapter(
      siteContext: deps.siteContext,
      dio: deps.dio,
    );
  }

  static const int maxPostsPerPageLimit = 200;
  static const int batchLookupChunkSize = 100;

  static const BooruCapabilities _danbooruCapabilities = BooruCapabilities(
    supportedAuthTypes: <AuthType>{
      AuthType.anonymous,
      AuthType.apiKey,
      AuthType.basic,
      AuthType.cookie,
    },
    paginationMode: BooruPaginationMode.idCursor,
    supportsIdCursorPagination: true,
    supportedSorts: <PostSortOrder>{
      PostSortOrder.newest,
      PostSortOrder.oldest,
      PostSortOrder.score,
      PostSortOrder.favorites,
      PostSortOrder.random,
    },
    supportsTagAutocomplete: true,
    supportsTagCategories: true,
    supportsTagAliases: true,
    supportsMetatags: true,
    supportsServerFavorites: true,
    supportsBatchPostLookup: true,
    hasExpiringMediaUrls: false,
    maxTagsPerQueryAnonymous: 2,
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
  BooruApiType get apiType => BooruApiType.danbooru;

  @override
  BooruCapabilities get capabilities => _danbooruCapabilities;

  /// Builds a domain-scoped [ScopedAuthConfig] for Danbooru v2.
  ///
  /// Uses HTTP Basic Auth `base64(login:apiKey)` attached strictly to
  /// [BooruSiteContext.allowedAuthHosts].
  static ScopedAuthConfig buildAuthConfig(
    BooruSiteContext siteContext,
    ProfileCredentials? credentials,
  ) {
    if (siteContext.authType == AuthType.anonymous ||
        credentials == null ||
        credentials.isEmpty) {
      return const ScopedAuthConfig.anonymous();
    }

    final authHeaders = <String, String>{};
    final login = credentials.login?.trim();
    final secret = siteContext.authType == AuthType.basic
        ? credentials.password?.trim()
        : credentials.apiKey?.trim();
    if ((siteContext.authType == AuthType.apiKey ||
            siteContext.authType == AuthType.basic) &&
        login != null &&
        login.isNotEmpty &&
        secret != null &&
        secret.isNotEmpty) {
      final encoded = base64Encode(utf8.encode('$login:$secret'));
      authHeaders['Authorization'] = 'Basic $encoded';
    }

    final cookieHeader = siteContext.authType == AuthType.cookie &&
            credentials.cookie != null &&
            credentials.cookie!.isNotEmpty
        ? credentials.cookie
        : null;

    if (authHeaders.isEmpty && cookieHeader == null) {
      return const ScopedAuthConfig.anonymous();
    }

    return ScopedAuthConfig(
      allowedHosts: siteContext.allowedAuthHosts,
      authHeaders: authHeaders,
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

      final cursorCompatible = _isCursorCompatible(
        tags: tags,
        sortOrder: request.sortOrder,
      );
      final parsedCursor = cursorCompatible && request.cursor != null
          ? int.tryParse(request.cursor!.trim())
          : null;

      final queryParams = <String, dynamic>{
        'limit': effectiveLimit,
        'page': parsedCursor != null && parsedCursor > 0
            ? 'b$parsedCursor'
            : request.page,
      };
      if (tags.isNotEmpty) {
        queryParams['tags'] = tags.join(' ');
      }

      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/posts.json',
        queryParameters: queryParams,
        cancelToken: request.cancelToken,
      );

      final rawItems = _extractList(response.data);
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
        final post = _parsePost(map);
        if (post != null) {
          parsedPosts.add(post);
        }
      }

      final nonAdvancing = parsedCursor != null &&
          rawMinPostId != null &&
          rawMinPostId >= parsedCursor;
      final hasMore = !nonAdvancing && rawPostCount >= effectiveLimit;

      final nextCursor = cursorCompatible && hasMore && rawMinPostId != null
          ? rawMinPostId.toString()
          : null;
      final nextPage = hasMore ? request.page + 1 : null;

      return FeedPageResult(
        posts: parsedPosts,
        nextCursor: nextCursor,
        nextPage: nextPage,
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
  }) async {
    final trimmed = postId.trim();
    final numericId = int.tryParse(trimmed);
    if (numericId == null || numericId <= 0) {
      return null;
    }

    try {
      final response = await KitsuHttpClient.guard(
        () => dio.get<dynamic>(
          '$_apiBaseUrl/posts/$numericId.json',
          cancelToken: cancelToken,
        ),
      );

      final decoded = _decodeJsonIfString(response.data);
      if (decoded is! Map) {
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl)),
          message: 'Unexpected Danbooru post payload',
        );
      }
      return _parsePost(Map<String, dynamic>.from(decoded));
    } on KitsuNetworkException catch (e) {
      if (e.code == NetworkErrorCode.notFound ||
          e.code == NetworkErrorCode.postDeleted) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<List<BooruPost>> fetchPostsByIds(
    List<String> postIds, {
    CancelToken? cancelToken,
  }) {
    return KitsuHttpClient.guard(() async {
      if (postIds.isEmpty) {
        return const <BooruPost>[];
      }

      final orderedUniqueIds = <String>[];
      final seen = <String>{};
      for (final raw in postIds) {
        final trimmed = raw.trim();
        final parsed = int.tryParse(trimmed);
        if (parsed == null || parsed <= 0) continue;
        final canonical = parsed.toString();
        if (seen.add(canonical)) {
          orderedUniqueIds.add(canonical);
        }
      }

      if (orderedUniqueIds.isEmpty) {
        return const <BooruPost>[];
      }

      final postsById = <String, BooruPost>{};
      for (var i = 0; i < orderedUniqueIds.length; i += batchLookupChunkSize) {
        final end = (i + batchLookupChunkSize < orderedUniqueIds.length)
            ? i + batchLookupChunkSize
            : orderedUniqueIds.length;
        final chunk = orderedUniqueIds.sublist(i, end);

        final response = await dio.get<dynamic>(
          '$_apiBaseUrl/posts.json',
          queryParameters: <String, dynamic>{
            'tags': 'id:${chunk.join(',')}',
            'limit': chunk.length,
          },
          cancelToken: cancelToken,
        );

        final rawItems = _extractList(response.data);
        for (final item in rawItems) {
          if (item is! Map) continue;
          final post = _parsePost(Map<String, dynamic>.from(item));
          if (post != null) {
            postsById[post.postId] = post;
          }
        }
      }

      return orderedUniqueIds
          .map((id) => postsById[id])
          .whereType<BooruPost>()
          .toList();
    });
  }

  @override
  Future<PoolPageResult> fetchPools({
    String? query,
    int page = 1,
    int limit = 20,
    CancelToken? cancelToken,
  }) {
    return KitsuHttpClient.guard(() async {
      final clampedLimit = limit.clamp(1, 100);
      final trimmed = query?.trim() ?? '';
      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/pools.json',
        queryParameters: <String, dynamic>{
          'page': page,
          'limit': clampedLimit,
          'search[is_deleted]': false,
          'search[order]': 'updated_at',
          if (trimmed.isNotEmpty) 'search[name_matches]': trimmed,
        },
        cancelToken: cancelToken,
      );
      final rawItems = _extractList(response.data);
      return PoolPageResult(
        pools: _parsePools(rawItems),
        hasMore: rawItems.length >= clampedLimit,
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
      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/pools.json',
        queryParameters: <String, dynamic>{
          'search[post_ids_include_all]': postId,
          'search[is_deleted]': false,
          'limit': 20,
        },
        cancelToken: cancelToken,
      );
      return _parsePools(_extractList(response.data));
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
          '$_apiBaseUrl/pools/$id.json',
          cancelToken: cancelToken,
        );
        final decoded = _decodeJsonIfString(response.data);
        if (decoded is! Map) {
          throw const KitsuNetworkException(
            code: NetworkErrorCode.invalidResponse,
            message: 'Unexpected Danbooru pool payload',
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
    final ids = pool.postIds.isNotEmpty
        ? pool.postIds
        : (await fetchPoolById(pool.id, cancelToken: cancelToken))?.postIds ??
            const <String>[];
    final slice = ids.take(limit).toList();
    final posts = await fetchPostsByIds(slice, cancelToken: cancelToken);
    final byId = <String, BooruPost>{for (final p in posts) p.postId: p};
    return slice.map((id) => byId[id]).whereType<BooruPost>().toList();
  }

  List<BooruPool> _parsePools(List<dynamic> rawItems) => rawItems
      .whereType<Map>()
      .map((item) => _parsePool(Map<String, dynamic>.from(item)))
      .whereType<BooruPool>()
      .toList();

  BooruPool? _parsePool(Map<String, dynamic> map) {
    final id = _parseInt(map['id']);
    if (id == null || id <= 0 || map['is_deleted'] == true) return null;
    final postIds = map['post_ids'] is List
        ? (map['post_ids'] as List)
            .map(_parseInt)
            .whereType<int>()
            .where((id) => id > 0)
            .map((id) => id.toString())
            .toList()
        : const <String>[];
    return BooruPool(
      id: id.toString(),
      name: map['name']?.toString() ?? '',
      description: map['description']?.toString(),
      postIds: postIds,
      postCount: _parseInt(map['post_count']) ?? postIds.length,
      category: _nonEmptyString(map['category']),
      updatedAt:
          DateTime.tryParse(map['updated_at']?.toString() ?? '')?.toUtc(),
      isActive: map['is_active'] != false,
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
        '$_apiBaseUrl/autocomplete.json',
        queryParameters: <String, dynamic>{
          'search[query]': trimmed,
          'search[type]': 'tag_query',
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
        final name = _nonEmptyString(map['value']) ??
            _nonEmptyString(map['name']) ??
            _nonEmptyString(map['label']);
        if (name == null) continue;

        suggestions.add(
          BooruTagSuggestion(
            name: normalizeSpaceDelimitedTag(name),
            postCount: _parseInt(map['post_count']),
            category: _parseTagCategory(map['category']),
            antecedentName: _nonEmptyString(map['antecedent']) ??
                _nonEmptyString(map['antecedent_name']),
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
  Future<List<String>> fetchAccountBlacklist({CancelToken? cancelToken}) async {
    if (siteContext.authType == AuthType.anonymous) return const <String>[];
    return KitsuHttpClient.guard(() async {
      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/profile.json',
        cancelToken: cancelToken,
      );
      final map = _decodeJsonIfString(response.data);
      if (map is! Map || map['success'] == false) {
        throw const KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          message: 'Unexpected Danbooru account payload',
        );
      }
      return _parseAccountBlacklist(map['blacklisted_tags']);
    });
  }

  static List<String> _parseAccountBlacklist(dynamic raw) {
    if (raw != null && raw is! String && raw is! List) {
      throw const KitsuNetworkException(
        code: NetworkErrorCode.invalidResponse,
        message: 'Unexpected account blacklist format',
      );
    }
    final entries = raw is String ? [raw] : (raw as List? ?? const []);
    return <String>{
      for (final entry in entries.whereType<String>())
        for (final line in const LineSplitter().convert(entry))
          if (line.trim().isNotEmpty && !line.trim().startsWith('#'))
            line.trim(),
    }.toList();
  }

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) async {
    try {
      final response = await KitsuHttpClient.guard(
        () => dio.get<dynamic>(
          '$_apiBaseUrl/profile.json',
          cancelToken: cancelToken,
        ),
      );
      final decoded = _decodeJsonIfString(response.data);
      if (decoded is! Map) {
        return false;
      }
      final map = Map<String, dynamic>.from(decoded);
      if (map['success'] == false) {
        return false;
      }
      if (siteContext.authType == AuthType.anonymous) {
        return true;
      }
      final id = _parseInt(map['id']);
      final isBanned = map['is_banned'] == true;
      return id != null && id > 0 && !isBanned;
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
    return '$_normalizedBaseUrl/posts/$encoded';
  }

  bool _isCursorCompatible({
    required List<String> tags,
    required PostSortOrder sortOrder,
  }) {
    if (sortOrder != PostSortOrder.newest) {
      return false;
    }
    return !tags.any((t) {
      final lower = t.toLowerCase();
      return lower.startsWith('order:') || lower.startsWith('-order:');
    });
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
          tags.add('order:id_asc');
          break;
        case PostSortOrder.score:
          tags.add('order:score');
          break;
        case PostSortOrder.favorites:
          tags.add('order:favcount');
          break;
        case PostSortOrder.random:
          tags.add('order:random');
          break;
        case PostSortOrder.newest:
          break;
      }
    }

    return tags;
  }

  static String? _ratingToMetatag(PostRating rating) {
    switch (rating) {
      case PostRating.general:
        return 'rating:g';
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
      throw KitsuNetworkException(
        code: NetworkErrorCode.invalidResponse,
        host: host.isEmpty ? null : host,
        message: 'Danbooru API returned an error payload',
      );
    }
    throw KitsuNetworkException(
      code: NetworkErrorCode.invalidResponse,
      host: host.isEmpty ? null : host,
      message: 'Unexpected Danbooru response format',
    );
  }

  BooruPost? _parsePost(Map<String, dynamic> map) {
    final numericId = _parseInt(map['id']);
    if (numericId == null || numericId <= 0) {
      return null;
    }
    if (map['is_deleted'] == true) {
      return null;
    }

    final postId = numericId.toString();

    // Use bounded, crisp variants for grids; keep the larger sample for viewers.
    final variantUrls = _extractMediaAssetVariants(map['media_asset']);
    final previewUrl = _normalizeUrl(
      variantUrls['720x720'] ??
          variantUrls['360x360'] ??
          _nonEmptyString(map['preview_file_url']) ??
          variantUrls['180x180'],
    );
    final sampleUrl = _normalizeUrl(
      _nonEmptyString(map['large_file_url']) ??
          variantUrls['sample'] ??
          variantUrls['720x720'],
    );
    final originalUrl = _normalizeUrl(
      _nonEmptyString(map['file_url']) ?? variantUrls['original'],
    );

    // Skip completely empty/banned stubs with zero accessible media URLs.
    if (previewUrl == null && sampleUrl == null && originalUrl == null) {
      return null;
    }

    final tagCategories = <String, TagCategory>{};
    void addCategorized(String field, TagCategory category) {
      final raw = map[field]?.toString();
      if (raw == null || raw.trim().isEmpty) return;
      for (final token in raw.trim().split(RegExp(r'\s+'))) {
        if (token.isNotEmpty) {
          tagCategories[token] = category;
        }
      }
    }

    addCategorized('tag_string_artist', TagCategory.artist);
    addCategorized('tag_string_copyright', TagCategory.copyright);
    addCategorized('tag_string_character', TagCategory.character);
    addCategorized('tag_string_general', TagCategory.general);
    addCategorized('tag_string_meta', TagCategory.meta);

    final rawTagString = _nonEmptyString(map['tag_string']);
    final List<String> tags;
    if (rawTagString != null) {
      tags = rawTagString
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty)
          .toList();
    } else {
      tags = tagCategories.keys.toList();
    }

    final mediaFormat = _normalizeExtension(
      _nonEmptyString(map['file_ext']) ?? _extractExtension(originalUrl),
    );
    final isVideo = _isVideoFormat(mediaFormat);
    final isAnimated = isVideo ||
        mediaFormat == 'gif' ||
        mediaFormat == 'zip' ||
        mediaFormat == 'apng' ||
        tags.contains('animated') ||
        tags.contains('ugoira');

    final parentIdNum = _parseInt(map['parent_id']);
    final parentId =
        parentIdNum != null && parentIdNum > 0 ? parentIdNum.toString() : null;

    final createdAtStr = _nonEmptyString(map['created_at']);
    final createdAt =
        createdAtStr != null ? DateTime.tryParse(createdAtStr)?.toUtc() : null;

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
      width: _parseDouble(map['image_width']),
      height: _parseDouble(map['image_height']),
      rating: _parseRating(map['rating']?.toString()),
      score: _parseInt(map['score']),
      tags: tags,
      tagCategories: tagCategories,
      createdAt: createdAt,
      isAnimated: isAnimated,
      isVideo: isVideo,
      parentId: parentId,
      hasChildren:
          map['has_children'] == true || map['has_active_children'] == true,
    );
  }

  static Map<String, String> _extractMediaAssetVariants(dynamic mediaAsset) {
    final result = <String, String>{};
    if (mediaAsset is! Map) return result;
    final variants = mediaAsset['variants'];
    if (variants is! List) return result;
    for (final entry in variants) {
      if (entry is! Map) continue;
      final type = _nonEmptyString(entry['type']);
      final url = _nonEmptyString(entry['url']);
      if (type != null && url != null) {
        result[type] = url;
      }
    }
    return result;
  }

  static PostRating _parseRating(String? raw) {
    if (raw == null) return PostRating.unknown;
    switch (raw.trim().toLowerCase()) {
      case 'g':
      case 'general':
        return PostRating.general;
      case 's':
      case 'sensitive':
        return PostRating.sensitive;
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
