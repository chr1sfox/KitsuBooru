import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/models.dart';
import '../../../core/network/network.dart';
import '../space_delimited_tag.dart';

/// Verified API adapter for **e621 / e926** ([BooruApiType.e621], e.g.
/// `e621.net`, `e926.net`).
///
/// Features:
/// - Native descending keyset pagination (`page=b<minId>`) for newest-first
///   feeds beyond e621's 750-page offset limit, falling back to 1-based integer
///   `page` for non-newest sort orders.
/// - Nested JSON parsing (`file`, `preview`, `sample`, `score.total`, `tags`
///   map with `species`/`lore`/`meta`, `relationships`, `flags.deleted`).
/// - Graceful handling of e621's 3-character minimum on
///   `/tags/autocomplete.json`.
/// - Mandatory descriptive `User-Agent` with account contact when available and strict
///   domain-scoped HTTP Basic Auth via [buildAuthConfig] and
///   [DomainScopedAuthInterceptor].
class E621Adapter
    implements
        BooruAdapter,
        AccountBlacklistResolver,
        PoolCapableAdapter,
        PostTagCategoryResolver {
  E621Adapter({
    required this.siteContext,
    required this.dio,
    ProfileCredentials? credentials,
  })  : _userAgent = buildUserAgent(
          username: siteContext.authType == AuthType.anonymous
              ? null
              : credentials?.login,
        ),
        assert(
          siteContext.apiType == BooruApiType.e621,
          'E621Adapter only supports BooruApiType.e621',
        );

  /// Registry-compatible factory constructor matching [BooruAdapterFactory].
  factory E621Adapter.fromDependencies(BooruAdapterDependencies deps) {
    return E621Adapter(
      siteContext: deps.siteContext,
      dio: deps.dio,
      credentials: deps.credentials,
    );
  }

  static const int maxPostsPerPageLimit = 320;
  static const int batchLookupChunkSize = 100;
  static const int minAutocompletePrefixLength = 3;
  static const int tagCategoryCacheLimit = 4096;

  final _tagCategoryCache = <String, TagCategory?>{};

  static const BooruCapabilities _e621Capabilities = BooruCapabilities(
    supportedAuthTypes: <AuthType>{
      AuthType.anonymous,
      AuthType.apiKey,
      AuthType.basic,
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
    maxTagsPerQueryAnonymous: 40,
    maxTagsPerQueryAuthenticated: 40,
    maxPostsPerPage: maxPostsPerPageLimit,
    supportsAnonymousBrowsing: true,
  );

  final BooruSiteContext siteContext;
  final Dio dio;
  final String _userAgent;

  static String buildUserAgent({String? username}) {
    final login = username?.trim();
    return login == null || login.isEmpty
        ? KitsuHttpClient.e621UserAgent
        : 'Kitsu/1.0 (by $login on e621)';
  }

  String get _normalizedBaseUrl => _stripTrailingSlash(siteContext.baseUrl);
  String get _apiBaseUrl =>
      _stripTrailingSlash(siteContext.effectiveApiBaseUrl);

  @override
  BooruApiType get apiType => BooruApiType.e621;

  @override
  BooruCapabilities get capabilities => _e621Capabilities;

  /// Builds a domain-scoped [ScopedAuthConfig] for e621 / e926.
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

    final login = credentials.login?.trim();
    final secret = switch (siteContext.authType) {
      AuthType.basic => credentials.password?.trim(),
      AuthType.apiKey => credentials.apiKey?.trim(),
      _ => null,
    };
    if (login == null || login.isEmpty || secret == null || secret.isEmpty) {
      return const ScopedAuthConfig.anonymous();
    }

    final encoded = base64Encode(utf8.encode('$login:$secret'));
    return ScopedAuthConfig(
      allowedHosts: siteContext.allowedAuthHosts,
      authHeaders: <String, String>{
        'Authorization': 'Basic $encoded',
      },
    );
  }

  /// Ensures every e621 request carries a descriptive `User-Agent` even if a
  /// caller supplied a bare [Dio] without default headers.
  Options? _requestOptions() {
    final existing = dio.options.headers.entries
        .where((e) => e.key.toLowerCase() == 'user-agent')
        .map((e) => e.value?.toString().trim() ?? '')
        .firstWhere((v) => v.isNotEmpty, orElse: () => '');
    if (existing.isNotEmpty && existing != KitsuHttpClient.defaultUserAgent) {
      return null;
    }
    return Options(
      headers: <String, dynamic>{
        'User-Agent': _userAgent,
      },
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
        options: _requestOptions(),
        cancelToken: request.cancelToken,
      );

      final rawItems = _extractPostList(response.data);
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
          options: _requestOptions(),
          cancelToken: cancelToken,
        ),
      );

      final decoded = _decodeJsonIfString(response.data);
      if (decoded is! Map) {
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl)),
          message: 'Unexpected e621 post payload',
        );
      }

      final rawPost = _extractSinglePostMap(decoded);
      if (rawPost == null) {
        return null;
      }
      return _parsePost(rawPost);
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
          options: _requestOptions(),
          cancelToken: cancelToken,
        );

        final rawItems = _extractPostList(response.data);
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
      final clampedLimit = limit.clamp(1, 75);
      final trimmed = query?.trim() ?? '';
      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/pools.json',
        queryParameters: <String, dynamic>{
          'page': page,
          'limit': clampedLimit,
          'search[order]': 'updated_at',
          if (trimmed.isNotEmpty) 'search[name_matches]': trimmed,
        },
        options: _requestOptions(),
        cancelToken: cancelToken,
      );
      final rawItems = _extractPoolList(response.data);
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
      final id = int.tryParse(postId.trim());
      if (id == null || id <= 0) return const <BooruPool>[];
      final postResponse = await dio.get<dynamic>(
        '$_apiBaseUrl/posts/$id.json',
        options: _requestOptions(),
        cancelToken: cancelToken,
      );
      final decoded = _decodeJsonIfString(postResponse.data);
      final rawPost = decoded is Map ? _extractSinglePostMap(decoded) : null;
      if (rawPost == null) {
        throw const KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          message: 'Unexpected e621 post payload',
        );
      }
      final rawIds = rawPost['pools'];
      final poolIds = rawIds is List
          ? rawIds.whereType<int>().where((id) => id > 0).toList()
          : const <int>[];
      if (poolIds.isEmpty) return const <BooruPool>[];
      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/pools.json',
        queryParameters: <String, dynamic>{
          'search[id]': poolIds.join(','),
          'limit': poolIds.length.clamp(1, 75),
        },
        options: _requestOptions(),
        cancelToken: cancelToken,
      );
      return _parsePools(_extractPoolList(response.data));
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
          options: _requestOptions(),
          cancelToken: cancelToken,
        );
        final decoded = _decodeJsonIfString(response.data);
        if (decoded is! Map) {
          throw const KitsuNetworkException(
            code: NetworkErrorCode.invalidResponse,
            message: 'Unexpected e621 pool payload',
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

  List<dynamic> _extractPoolList(dynamic data) {
    final decoded = _decodeJsonIfString(data);
    if (decoded is List) return decoded;
    throw const KitsuNetworkException(
      code: NetworkErrorCode.invalidResponse,
      message: 'Unexpected e621 pools response format',
    );
  }

  List<BooruPool> _parsePools(List<dynamic> rawItems) => rawItems
      .whereType<Map>()
      .map((item) => _parsePool(Map<String, dynamic>.from(item)))
      .whereType<BooruPool>()
      .toList();

  BooruPool? _parsePool(Map<String, dynamic> map) {
    final id = _parseInt(map['id']);
    if (id == null || id <= 0) return null;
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
      // e621's /tags/autocomplete.json requires at least 3 characters.
      if (trimmed.length < minAutocompletePrefixLength) {
        return const <BooruTagSuggestion>[];
      }
      final clampedLimit = limit.clamp(1, 50);

      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/tags/autocomplete.json',
        queryParameters: <String, dynamic>{
          'search[name_matches]': trimmed,
          'expiry': 7,
        },
        options: _requestOptions(),
        cancelToken: cancelToken,
      );

      final decoded = _decodeJsonIfString(response.data);
      if (decoded == null) {
        return const <BooruTagSuggestion>[];
      }
      if (decoded is! List) {
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl)),
          message: 'Unexpected e621 autocomplete payload',
        );
      }

      final suggestions = <BooruTagSuggestion>[];
      for (final item in decoded) {
        if (suggestions.length >= clampedLimit) break;
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final name = _nonEmptyString(map['name']);
        if (name == null) continue;

        suggestions.add(
          BooruTagSuggestion(
            name: normalizeSpaceDelimitedTag(name),
            postCount: _parseInt(map['post_count']),
            category: _parseTagCategory(map['category']),
            antecedentName: _nonEmptyString(map['antecedent_name']),
          ),
        );
      }
      return suggestions;
    });
  }

  /// Resolves e621/e926 tag categories via `GET /tags.json?search[name]=...`
  /// for posts whose payload carries a flat `tags` list. Results are cached per
  /// adapter instance in a bounded LRU cache so categories and credentials
  /// never cross sites or profiles.
  @override
  Future<Map<String, TagCategory>> fetchPostTagCategories(
    String postId,
    List<String> tagNames, {
    bool background = false,
    CancelToken? cancelToken,
  }) =>
      fetchTagCategories(tagNames,
          background: background, cancelToken: cancelToken);

  @override
  Future<Map<String, TagCategory>> fetchTagCategories(
    List<String> tagNames, {
    CancelToken? cancelToken,
    bool background = false,
  }) async {
    final result = <String, TagCategory>{};
    final lookupToOriginals = <String, List<String>>{};
    final missing = <String>[];
    for (final raw in tagNames) {
      final original = raw.trim();
      if (original.isEmpty) continue;
      final lookup = original.replaceAll(' ', '_').toLowerCase();
      lookupToOriginals.putIfAbsent(lookup, () => <String>[]).add(original);
      if (_tagCategoryCache.containsKey(lookup)) {
        final cached = _tagCategoryCache.remove(lookup);
        _tagCategoryCache[lookup] = cached; // Touch LRU entry.
        if (cached != null) {
          result[original] = cached;
        }
      } else if (!missing.contains(lookup)) {
        missing.add(lookup);
      }
    }

    // e621 splits `search[name]` on commas, so only batch comma-free tag names.
    final batchable = missing.where((t) => !t.contains(',')).toList();
    for (var start = 0;
        start < batchable.length && (!background || start == 0);
        start += batchLookupChunkSize) {
      if (cancelToken?.isCancelled ?? false) break;
      final end = (start + batchLookupChunkSize < batchable.length)
          ? start + batchLookupChunkSize
          : batchable.length;
      final chunk = batchable.sublist(start, end);
      final chunkSet = chunk.toSet();
      try {
        final response = await KitsuHttpClient.guard(
          () => dio.get<dynamic>(
            '$_apiBaseUrl/tags.json',
            queryParameters: <String, dynamic>{
              'search[name]': chunk.join(','),
              'limit': chunk.length.clamp(1, batchLookupChunkSize),
            },
            options: _requestOptions(),
            cancelToken: cancelToken,
          ),
        );
        final decoded = _decodeJsonIfString(response.data);
        if (decoded is! List) continue;

        final categories = <String, TagCategory>{};
        for (final item in decoded) {
          if (item is! Map) continue;
          final rawName = _nonEmptyString(item['name']);
          if (rawName == null) continue;
          final lookup = rawName.toLowerCase();
          if (!chunkSet.contains(lookup)) continue;
          final category = _parseTagCategory(item['category']);
          if (category != TagCategory.unknown) {
            categories[lookup] = category;
          }
        }
        for (final entry in categories.entries) {
          for (final original in lookupToOriginals[entry.key] ?? const []) {
            result[original] = entry.value;
          }
        }
        for (final lookup in chunk) {
          _tagCategoryCache.remove(lookup);
          _tagCategoryCache[lookup] = categories[lookup];
          while (_tagCategoryCache.length > tagCategoryCacheLimit) {
            _tagCategoryCache.remove(_tagCategoryCache.keys.first);
          }
        }
      } catch (error) {
        if (error is KitsuNetworkException &&
            error.code == NetworkErrorCode.rateLimited) rethrow;
        // Optional enrichment must never block viewing tags or leak secrets.
      }
    }
    return result;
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
        '$_apiBaseUrl/users/me.json',
        options: _requestOptions(),
        cancelToken: cancelToken,
      );
      final map = _decodeJsonIfString(response.data);
      if (map is! Map || map['success'] == false) {
        throw const KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          message: 'Unexpected e621 account payload',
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
      final path = siteContext.authType == AuthType.anonymous
          ? '$_apiBaseUrl/posts.json'
          : '$_apiBaseUrl/favorites.json';
      final response = await KitsuHttpClient.guard(
        () => dio.get<dynamic>(
          path,
          queryParameters: const <String, dynamic>{'limit': 1},
          options: _requestOptions(),
          cancelToken: cancelToken,
        ),
      );
      final decoded = _decodeJsonIfString(response.data);
      if (decoded is Map && decoded['success'] == false) {
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl)),
          message: 'e621 API returned an error response',
        );
      }
      if (decoded != null && decoded is! List && decoded is! Map) {
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl)),
          message: 'Unexpected e621 validation payload',
        );
      }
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

  Map<String, dynamic>? _extractSinglePostMap(Map<dynamic, dynamic> decoded) {
    final host = SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl));
    final wrapped = decoded['post'];
    if (wrapped is Map) {
      return Map<String, dynamic>.from(wrapped);
    }
    if (decoded['success'] == false) {
      throw KitsuNetworkException(
        code: NetworkErrorCode.invalidResponse,
        host: host.isEmpty ? null : host,
        message: 'e621 API returned an error response',
      );
    }
    if (_parseInt(decoded['id']) != null) {
      return Map<String, dynamic>.from(decoded);
    }
    return null;
  }

  List<dynamic> _extractPostList(dynamic data) {
    final host = SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl));
    final decoded = _decodeJsonIfString(data);
    if (decoded == null) {
      return const <dynamic>[];
    }
    if (decoded is List) {
      return decoded;
    }
    if (decoded is Map) {
      final posts = decoded['posts'];
      if (posts is List) {
        return posts;
      }
      if (decoded['success'] == false) {
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: host.isEmpty ? null : host,
          message: 'e621 API returned an error response',
        );
      }
    }
    throw KitsuNetworkException(
      code: NetworkErrorCode.invalidResponse,
      host: host.isEmpty ? null : host,
      message: 'Unexpected e621 posts response format',
    );
  }

  BooruPost? _parsePost(Map<String, dynamic> map) {
    final numericId = _parseInt(map['id']);
    if (numericId == null || numericId <= 0) {
      return null;
    }

    final flags = _asMap(map['flags']);
    if (flags['deleted'] == true) {
      return null;
    }

    // Legacy e621 schema (`file`/`preview`/`sample`).
    final file = _asMap(map['file']);
    final preview = _asMap(map['preview']);
    final sample = _asMap(map['sample']);

    // Current e621/e926 schema (`files.{meta,original,preview,sample,video}`).
    final files = _asMap(map['files']);
    final filesMeta = _asMap(files['meta']);
    final filesOriginal = _asMap(files['original']);
    final filesPreview = _asMap(files['preview']);
    final filesSample = _asMap(files['sample']);
    final filesVideo = _asMap(files['video']);
    final filesVideoOriginal = _asMap(filesVideo['original']);
    final filesVideoVariants = _asMap(filesVideo['variants']);
    final filesVideoMp4 = _asMap(filesVideoVariants['mp4']);

    final originalUrl = _normalizeUrl(
      _nonEmptyString(file['url']) ??
          _nonEmptyString(filesOriginal['url']) ??
          _nonEmptyString(filesVideoOriginal['url']) ??
          _nonEmptyString(filesVideoMp4['url']),
    );
    final previewUrl = _normalizeUrl(
      _nonEmptyString(preview['url']) ??
          _nonEmptyString(filesPreview['url']) ??
          _nonEmptyString(filesPreview['jpg']) ??
          _nonEmptyString(filesPreview['webp']),
    );
    final sampleUrl = _normalizeUrl(
      _nonEmptyString(sample['url']) ??
          _nonEmptyString(filesSample['url']) ??
          _nonEmptyString(filesSample['jpg']) ??
          _nonEmptyString(filesSample['webp']),
    );

    if (originalUrl == null && previewUrl == null && sampleUrl == null) {
      return null;
    }

    final postId = numericId.toString();

    final tags = <String>[];
    final tagCategories = <String, TagCategory>{};
    if (map['tags'] is Map) {
      final tagsMap = Map<String, dynamic>.from(map['tags'] as Map);
      void readTagGroup(String key, TagCategory category) {
        final rawGroup = tagsMap[key];
        if (rawGroup is! List) return;
        for (final entry in rawGroup) {
          final name = _nonEmptyString(entry);
          if (name == null) continue;
          final tag = normalizeSpaceDelimitedTag(name);
          if (!tagCategories.containsKey(tag)) {
            tags.add(tag);
          }
          tagCategories[tag] = category;
        }
      }

      readTagGroup('artist', TagCategory.artist);
      readTagGroup('copyright', TagCategory.copyright);
      readTagGroup('character', TagCategory.character);
      readTagGroup('species', TagCategory.species);
      readTagGroup('general', TagCategory.general);
      readTagGroup('meta', TagCategory.meta);
      readTagGroup('lore', TagCategory.lore);
      readTagGroup('invalid', TagCategory.unknown);
    } else if (map['tags'] is List) {
      final seenTags = <String>{};
      for (final entry in map['tags'] as List) {
        final name = _nonEmptyString(entry);
        if (name == null) continue;
        final tag = normalizeSpaceDelimitedTag(name);
        if (seenTags.add(tag)) {
          tags.add(tag);
        }
      }
    }

    final stats = _asMap(map['stats']);
    final statsScore = _asMap(stats['score']);
    final scoreMap = map['score'] is Map
        ? Map<String, dynamic>.from(map['score'] as Map)
        : null;
    final score = _parseInt(statsScore['total']) ??
        _parseInt(stats['score']) ??
        (scoreMap != null
            ? _parseInt(scoreMap['total'])
            : _parseInt(map['score']));

    final relationships = _asMap(map['relationships']);
    final hasMap = _asMap(map['has']);
    final parentIdNum = _parseInt(relationships['parent_id']);
    final parentId =
        parentIdNum != null && parentIdNum > 0 ? parentIdNum.toString() : null;
    final hasChildren = relationships['has_children'] == true ||
        relationships['has_active_children'] == true ||
        hasMap['children'] == true ||
        hasMap['active_children'] == true ||
        (relationships['children'] is List &&
            (relationships['children'] as List).isNotEmpty);

    String? realSourceUrl;
    if (map['sources'] is List) {
      for (final src in map['sources'] as List) {
        final s = _nonEmptyString(src);
        if (s != null) {
          realSourceUrl = s;
          break;
        }
      }
    }

    final mediaFormat = _normalizeExtension(
      _nonEmptyString(file['ext']) ??
          _nonEmptyString(filesMeta['ext']) ??
          _extractExtension(originalUrl),
    );
    final isVideo = _isVideoFormat(mediaFormat);
    final isAnimated = isVideo ||
        mediaFormat == 'gif' ||
        mediaFormat == 'apng' ||
        tags.contains('animated');

    final createdAtStr = _nonEmptyString(map['created_at']);
    final createdAt =
        createdAtStr != null ? DateTime.tryParse(createdAtStr)?.toUtc() : null;

    return BooruPost(
      postId: postId,
      numericId: numericId,
      md5: _nonEmptyString(file['md5']) ?? _nonEmptyString(filesMeta['md5']),
      sourceUrl: buildPostPageUrl(postId),
      realSourceUrl: realSourceUrl,
      thumbnailUrl: previewUrl,
      sampleUrl: sampleUrl,
      originalUrl: originalUrl,
      mediaFormat: mediaFormat,
      width: _parseDouble(file['width']) ??
          _parseDouble(filesOriginal['width']) ??
          _parseDouble(filesSample['width']) ??
          _parseDouble(filesPreview['width']),
      height: _parseDouble(file['height']) ??
          _parseDouble(filesOriginal['height']) ??
          _parseDouble(filesSample['height']) ??
          _parseDouble(filesPreview['height']),
      rating: _parseRating(map['rating']?.toString()),
      score: score,
      tags: tags,
      tagCategories: tagCategories,
      createdAt: createdAt,
      isAnimated: isAnimated,
      isVideo: isVideo,
      parentId: parentId,
      hasChildren: hasChildren,
      rawMetadata: map['pools'] is List
          ? <String, dynamic>{
              'pool_ids': List<int>.unmodifiable(
                (map['pools'] as List).whereType<int>(),
              ),
            }
          : null,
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
        return TagCategory.species;
      case 6:
        return TagCategory.unknown; // invalid
      case 7:
        return TagCategory.meta;
      case 8:
        return TagCategory.lore;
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

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return const <String, dynamic>{};
  }

  static dynamic _decodeJsonIfString(dynamic data) {
    if (data == null) return null;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      try {
        return jsonDecode(trimmed);
      } on FormatException {
        throw const KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          message: 'Invalid JSON response from e621',
        );
      }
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
