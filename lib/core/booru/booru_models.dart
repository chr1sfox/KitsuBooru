import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/auth_type.dart';
import '../models/booru_api_type.dart';

/// Normalized content rating across Booru engines.
enum PostRating {
  general,
  sensitive,
  questionable,
  explicit,
  unknown;

  /// Parses unambiguous full-name rating strings (case-insensitive).
  ///
  /// Single-letter codes like `'s'` are intentionally NOT mapped here because
  /// `'s'` means `sensitive` on Danbooru and `safe`/`general` on Gelbooru,
  /// Moebooru, and e621; each adapter must map engine-specific codes explicitly.
  static PostRating fromName(String? raw) {
    if (raw == null) return PostRating.unknown;
    switch (raw.trim().toLowerCase()) {
      case 'general':
      case 'safe':
        return PostRating.general;
      case 'sensitive':
        return PostRating.sensitive;
      case 'questionable':
        return PostRating.questionable;
      case 'explicit':
        return PostRating.explicit;
      default:
        return PostRating.unknown;
    }
  }
}

/// Normalized tag categories supported across Booru engines.
enum TagCategory {
  general,
  artist,
  character,
  copyright,
  meta,
  species,
  lore,
  studio,
  unknown,
}

/// Supported feed sort orders.
enum PostSortOrder {
  newest,
  oldest,
  score,
  favorites,
  random,
}

/// Primary pagination strategy advertised by a Booru engine adapter.
enum BooruPaginationMode {
  /// Traditional 1-based or 0-based page offset pagination.
  page,

  /// Stable descending post-ID cursor pagination (e.g. Gelbooru `id:<last_id`).
  idCursor,

  /// Opaque server-issued continuation token (e.g. Sankaku `next` cursor).
  tokenCursor,
}

/// Normalized domain model representing a single post returned by any
/// [BooruAdapter].
@immutable
class BooruPost {
  const BooruPost({
    required this.postId,
    this.numericId,
    this.md5,
    this.sourceUrl,
    this.realSourceUrl,
    this.thumbnailUrl,
    this.sampleUrl,
    this.originalUrl,
    this.mediaFormat,
    this.width,
    this.height,
    this.rating = PostRating.unknown,
    this.score,
    this.tags = const <String>[],
    this.tagCategories = const <String, TagCategory>{},
    this.createdAt,
    this.isAnimated = false,
    this.isVideo = false,
    this.parentId,
    this.hasChildren = false,
    this.urlExpiresAt,
    this.rawMetadata,
  });

  /// Canonical post identifier on the server (numeric string, Sankaku
  /// alphanumeric ID, etc.).
  final String postId;

  /// Parsed integer post ID when the engine uses numeric IDs.
  final int? numericId;

  final String? md5;

  /// Canonical post page URL on the Booru server.
  final String? sourceUrl;

  /// Original upstream artist/external source URL (e.g. Pixiv/Twitter).
  final String? realSourceUrl;

  final String? thumbnailUrl;
  final String? sampleUrl;
  final String? originalUrl;

  /// Lowercase normalized file extension without leading dot (e.g. `jpg`,
  /// `png`, `webp`, `gif`, `mp4`, `webm`).
  final String? mediaFormat;

  final double? width;
  final double? height;
  final PostRating rating;
  final int? score;

  /// Raw Booru tag strings (never translated).
  final List<String> tags;

  /// Optional per-tag category mapping for engines that expose categorized tags.
  final Map<String, TagCategory> tagCategories;

  final DateTime? createdAt;
  final bool isAnimated;
  final bool isVideo;
  final String? parentId;
  final bool hasChildren;

  /// Expiry timestamp for signed CDN URLs (e.g. Sankaku), if known.
  final DateTime? urlExpiresAt;

  /// Optional engine-specific non-secret metadata payload.
  final Map<String, dynamic>? rawMetadata;

  /// Width-to-height ratio when valid dimensions are known.
  double? get aspectRatio {
    final w = width;
    final h = height;
    if (w == null || h == null || w <= 0 || h <= 0) {
      return null;
    }
    return w / h;
  }

  /// Preferred lightweight URL for Masonry/grid tiles.
  String? get bestPreviewUrl => thumbnailUrl ?? sampleUrl ?? originalUrl;

  /// Preferred display URL for the post viewer before loading the original.
  String? get bestDisplayUrl => sampleUrl ?? originalUrl ?? thumbnailUrl;

  BooruPost copyWith({
    String? postId,
    int? numericId,
    String? md5,
    String? sourceUrl,
    String? realSourceUrl,
    String? thumbnailUrl,
    String? sampleUrl,
    String? originalUrl,
    String? mediaFormat,
    double? width,
    double? height,
    PostRating? rating,
    int? score,
    List<String>? tags,
    Map<String, TagCategory>? tagCategories,
    DateTime? createdAt,
    bool? isAnimated,
    bool? isVideo,
    String? parentId,
    bool? hasChildren,
    DateTime? urlExpiresAt,
    Map<String, dynamic>? rawMetadata,
  }) {
    return BooruPost(
      postId: postId ?? this.postId,
      numericId: numericId ?? this.numericId,
      md5: md5 ?? this.md5,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      realSourceUrl: realSourceUrl ?? this.realSourceUrl,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      sampleUrl: sampleUrl ?? this.sampleUrl,
      originalUrl: originalUrl ?? this.originalUrl,
      mediaFormat: mediaFormat ?? this.mediaFormat,
      width: width ?? this.width,
      height: height ?? this.height,
      rating: rating ?? this.rating,
      score: score ?? this.score,
      tags: tags ?? this.tags,
      tagCategories: tagCategories ?? this.tagCategories,
      createdAt: createdAt ?? this.createdAt,
      isAnimated: isAnimated ?? this.isAnimated,
      isVideo: isVideo ?? this.isVideo,
      parentId: parentId ?? this.parentId,
      hasChildren: hasChildren ?? this.hasChildren,
      urlExpiresAt: urlExpiresAt ?? this.urlExpiresAt,
      rawMetadata: rawMetadata ?? this.rawMetadata,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BooruPost &&
        other.postId == postId &&
        other.numericId == numericId &&
        other.md5 == md5 &&
        other.sourceUrl == sourceUrl &&
        other.realSourceUrl == realSourceUrl &&
        other.thumbnailUrl == thumbnailUrl &&
        other.sampleUrl == sampleUrl &&
        other.originalUrl == originalUrl &&
        other.mediaFormat == mediaFormat &&
        other.width == width &&
        other.height == height &&
        other.rating == rating &&
        other.score == score &&
        listEquals(other.tags, tags) &&
        mapEquals(other.tagCategories, tagCategories) &&
        other.createdAt == createdAt &&
        other.isAnimated == isAnimated &&
        other.isVideo == isVideo &&
        other.parentId == parentId &&
        other.hasChildren == hasChildren &&
        other.urlExpiresAt == urlExpiresAt &&
        mapEquals(other.rawMetadata, rawMetadata);
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
        postId,
        numericId,
        md5,
        sourceUrl,
        realSourceUrl,
        thumbnailUrl,
        sampleUrl,
        originalUrl,
        mediaFormat,
        width,
        height,
        rating,
        score,
        Object.hashAll(tags),
        Object.hashAllUnordered(
          tagCategories.entries.map((e) => Object.hash(e.key, e.value)),
        ),
        createdAt,
        isAnimated,
        isVideo,
        parentId,
        hasChildren,
        urlExpiresAt,
        rawMetadata == null
            ? null
            : Object.hashAllUnordered(
                rawMetadata!.entries.map((e) => Object.hash(e.key, e.value)),
              ),
      ]);

  @override
  String toString() =>
      'BooruPost(postId: $postId, rating: ${rating.name}, format: $mediaFormat, tags: ${tags.length})';
}

/// An ordered comic, series, or collection returned by a Booru engine.
@immutable
class BooruPool {
  BooruPool({
    required this.id,
    required this.name,
    this.description,
    List<String> postIds = const <String>[],
    this.postCount = 0,
    this.category,
    this.updatedAt,
    this.isActive = true,
    List<BooruPost> preloadedPosts = const <BooruPost>[],
  })  : postIds = List<String>.unmodifiable(postIds),
        preloadedPosts = List<BooruPost>.unmodifiable(preloadedPosts);

  final String id;
  final String name;
  String get displayName => name.replaceAll('_', ' ').trim();
  final String? description;

  /// Canonical post IDs in the pool's page order.
  final List<String> postIds;
  final int postCount;
  final String? category;
  final DateTime? updatedAt;
  final bool isActive;

  /// Posts returned alongside pool metadata, already in page order.
  final List<BooruPost> preloadedPosts;
}

/// One page of pool search results.
@immutable
class PoolPageResult {
  PoolPageResult({
    required List<BooruPool> pools,
    required this.hasMore,
    required this.page,
  }) : pools = List<BooruPool>.unmodifiable(pools);

  final List<BooruPool> pools;
  final bool hasMore;
  final int page;
}

/// Autocomplete suggestion for a Booru tag.
@immutable
class BooruTagSuggestion {
  const BooruTagSuggestion({
    required this.name,
    this.postCount,
    this.category = TagCategory.unknown,
    this.antecedentName,
  });

  /// Canonical raw Booru tag name (never translated).
  final String name;

  /// Number of posts tagged with [name], if reported by the server.
  final int? postCount;

  final TagCategory category;

  /// Matched alias name that resolved to [name], if applicable.
  final String? antecedentName;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BooruTagSuggestion &&
        other.name == name &&
        other.postCount == postCount &&
        other.category == category &&
        other.antecedentName == antecedentName;
  }

  @override
  int get hashCode => Object.hash(name, postCount, category, antecedentName);

  @override
  String toString() =>
      'BooruTagSuggestion(name: $name, postCount: $postCount, category: ${category.name})';
}

/// Explicit capability descriptor declared by every [BooruAdapter].
///
/// Drives feed pagination strategy, search UI constraints, authentication
/// options, and on-demand media URL refresh behavior without site-specific
/// branching in core controllers.
@immutable
class BooruCapabilities {
  const BooruCapabilities({
    required this.supportedAuthTypes,
    required this.paginationMode,
    required this.supportsIdCursorPagination,
    required this.supportedSorts,
    required this.supportsTagAutocomplete,
    required this.supportsTagCategories,
    required this.supportsTagAliases,
    required this.supportsMetatags,
    required this.supportsServerFavorites,
    required this.supportsBatchPostLookup,
    required this.hasExpiringMediaUrls,
    this.maxTagsPerQueryAnonymous,
    this.maxTagsPerQueryAuthenticated,
    required this.maxPostsPerPage,
    required this.supportsAnonymousBrowsing,
  }) : assert(maxPostsPerPage > 0, 'maxPostsPerPage must be positive');

  final Set<AuthType> supportedAuthTypes;
  final BooruPaginationMode paginationMode;
  final bool supportsIdCursorPagination;
  final Set<PostSortOrder> supportedSorts;
  final bool supportsTagAutocomplete;
  final bool supportsTagCategories;
  final bool supportsTagAliases;
  final bool supportsMetatags;
  final bool supportsServerFavorites;
  final bool supportsBatchPostLookup;
  final bool hasExpiringMediaUrls;

  /// Maximum tag count allowed in an anonymous query (`null` = unlimited/unknown).
  final int? maxTagsPerQueryAnonymous;

  /// Maximum tag count allowed in an authenticated query (`null` = unlimited/unknown).
  final int? maxTagsPerQueryAuthenticated;

  final int maxPostsPerPage;
  final bool supportsAnonymousBrowsing;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BooruCapabilities &&
        setEquals(other.supportedAuthTypes, supportedAuthTypes) &&
        other.paginationMode == paginationMode &&
        other.supportsIdCursorPagination == supportsIdCursorPagination &&
        setEquals(other.supportedSorts, supportedSorts) &&
        other.supportsTagAutocomplete == supportsTagAutocomplete &&
        other.supportsTagCategories == supportsTagCategories &&
        other.supportsTagAliases == supportsTagAliases &&
        other.supportsMetatags == supportsMetatags &&
        other.supportsServerFavorites == supportsServerFavorites &&
        other.supportsBatchPostLookup == supportsBatchPostLookup &&
        other.hasExpiringMediaUrls == hasExpiringMediaUrls &&
        other.maxTagsPerQueryAnonymous == maxTagsPerQueryAnonymous &&
        other.maxTagsPerQueryAuthenticated == maxTagsPerQueryAuthenticated &&
        other.maxPostsPerPage == maxPostsPerPage &&
        other.supportsAnonymousBrowsing == supportsAnonymousBrowsing;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
        Object.hashAllUnordered(supportedAuthTypes),
        paginationMode,
        supportsIdCursorPagination,
        Object.hashAllUnordered(supportedSorts),
        supportsTagAutocomplete,
        supportsTagCategories,
        supportsTagAliases,
        supportsMetatags,
        supportsServerFavorites,
        supportsBatchPostLookup,
        hasExpiringMediaUrls,
        maxTagsPerQueryAnonymous,
        maxTagsPerQueryAuthenticated,
        maxPostsPerPage,
        supportsAnonymousBrowsing,
      ]);

  @override
  String toString() => 'BooruCapabilities(pagination: ${paginationMode.name}, '
      'idCursor: $supportsIdCursorPagination, '
      'expiringUrls: $hasExpiringMediaUrls, '
      'maxPostsPerPage: $maxPostsPerPage)';
}

/// Request parameters for fetching a page of posts from a [BooruAdapter].
@immutable
class FeedPageRequest {
  const FeedPageRequest({
    this.tags = const <String>[],
    this.page = 1,
    this.cursor,
    this.limit = 40,
    this.sortOrder = PostSortOrder.newest,
    this.ratingFilter,
    this.cancelToken,
  })  : assert(page >= 1, 'page must be 1-based (>= 1)'),
        assert(limit > 0, 'limit must be positive');

  /// Raw search tags and metatags (never translated).
  final List<String> tags;

  /// 1-based page number for page-based engines.
  final int page;

  /// Optional continuation cursor (descending numeric post ID for
  /// `idCursor` engines or opaque server token for `tokenCursor` engines).
  final String? cursor;

  /// Maximum number of posts requested for this page.
  final int limit;

  final PostSortOrder sortOrder;
  final PostRating? ratingFilter;
  final CancelToken? cancelToken;

  FeedPageRequest copyWith({
    List<String>? tags,
    int? page,
    String? cursor,
    int? limit,
    PostSortOrder? sortOrder,
    PostRating? ratingFilter,
    CancelToken? cancelToken,
  }) {
    return FeedPageRequest(
      tags: tags ?? this.tags,
      page: page ?? this.page,
      cursor: cursor ?? this.cursor,
      limit: limit ?? this.limit,
      sortOrder: sortOrder ?? this.sortOrder,
      ratingFilter: ratingFilter ?? this.ratingFilter,
      cancelToken: cancelToken ?? this.cancelToken,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FeedPageRequest &&
        listEquals(other.tags, tags) &&
        other.page == page &&
        other.cursor == cursor &&
        other.limit == limit &&
        other.sortOrder == sortOrder &&
        other.ratingFilter == ratingFilter &&
        other.cancelToken == cancelToken;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(tags),
        page,
        cursor,
        limit,
        sortOrder,
        ratingFilter,
        cancelToken,
      );

  @override
  String toString() =>
      'FeedPageRequest(tags: ${tags.length}, page: $page, cursor: $cursor, '
      'limit: $limit, sort: ${sortOrder.name})';
}

/// Result of a single feed page fetch from a [BooruAdapter].
@immutable
class FeedPageResult {
  const FeedPageResult({
    required this.posts,
    this.nextCursor,
    this.nextPage,
    required this.hasMore,
    this.rawMinPostId,
    required this.rawPostCount,
  }) : assert(rawPostCount >= 0, 'rawPostCount must be non-negative');

  final List<BooruPost> posts;

  /// Cursor to pass to the next [FeedPageRequest] when using cursor pagination.
  final String? nextCursor;

  /// Next 1-based page number when using page pagination.
  final int? nextPage;

  final bool hasMore;

  /// Minimum numeric post ID observed in the RAW API response BEFORE any
  /// local blacklist filtering (used for stable Gelbooru `id:<last_id` cursors).
  final int? rawMinPostId;

  /// Number of raw posts returned by the server BEFORE any local filtering.
  final int rawPostCount;

  FeedPageResult copyWith({
    List<BooruPost>? posts,
    String? nextCursor,
    int? nextPage,
    bool? hasMore,
    int? rawMinPostId,
    int? rawPostCount,
  }) {
    return FeedPageResult(
      posts: posts ?? this.posts,
      nextCursor: nextCursor ?? this.nextCursor,
      nextPage: nextPage ?? this.nextPage,
      hasMore: hasMore ?? this.hasMore,
      rawMinPostId: rawMinPostId ?? this.rawMinPostId,
      rawPostCount: rawPostCount ?? this.rawPostCount,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FeedPageResult &&
        listEquals(other.posts, posts) &&
        other.nextCursor == nextCursor &&
        other.nextPage == nextPage &&
        other.hasMore == hasMore &&
        other.rawMinPostId == rawMinPostId &&
        other.rawPostCount == rawPostCount;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(posts),
        nextCursor,
        nextPage,
        hasMore,
        rawMinPostId,
        rawPostCount,
      );

  @override
  String toString() =>
      'FeedPageResult(posts: ${posts.length}, rawPostCount: $rawPostCount, '
      'hasMore: $hasMore, nextPage: $nextPage, nextCursor: $nextCursor, '
      'rawMinPostId: $rawMinPostId)';
}

/// Fresh media URLs obtained from an on-demand post refresh (e.g. when a
/// Sankaku signed CDN URL expires with HTTP 403/404/410).
@immutable
class RefreshedPostMedia {
  const RefreshedPostMedia({
    required this.postId,
    this.sourceUrl,
    this.thumbnailUrl,
    this.sampleUrl,
    this.originalUrl,
    this.expiresAt,
    this.isDeleted = false,
    this.requiresAuth = false,
  });

  final String postId;
  final String? sourceUrl;
  final String? thumbnailUrl;
  final String? sampleUrl;
  final String? originalUrl;
  final DateTime? expiresAt;
  final bool isDeleted;
  final bool requiresAuth;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RefreshedPostMedia &&
        other.postId == postId &&
        other.sourceUrl == sourceUrl &&
        other.thumbnailUrl == thumbnailUrl &&
        other.sampleUrl == sampleUrl &&
        other.originalUrl == originalUrl &&
        other.expiresAt == expiresAt &&
        other.isDeleted == isDeleted &&
        other.requiresAuth == requiresAuth;
  }

  @override
  int get hashCode => Object.hash(
        postId,
        sourceUrl,
        thumbnailUrl,
        sampleUrl,
        originalUrl,
        expiresAt,
        isDeleted,
        requiresAuth,
      );

  @override
  String toString() =>
      'RefreshedPostMedia(postId: $postId, isDeleted: $isDeleted, '
      'requiresAuth: $requiresAuth, sourceUrl: $sourceUrl, expiresAt: $expiresAt)';
}

/// Immutable non-secret server/profile context passed when instantiating a
/// [BooruAdapter].
///
/// Never holds raw secrets — only [secureStorageKey] referencing
/// `SecureCredentialStore`.
@immutable
class BooruSiteContext {
  const BooruSiteContext({
    required this.serverId,
    required this.profileId,
    required this.apiType,
    required this.baseUrl,
    this.apiUrl,
    this.authType = AuthType.anonymous,
    this.secureStorageKey,
    this.extraConfig = const <String, dynamic>{},
  });

  final int serverId;
  final int profileId;
  final BooruApiType apiType;

  /// Normalized base web URL (e.g. `https://danbooru.donmai.us`).
  final String baseUrl;

  /// Optional separate API base URL (e.g. `https://capi-v2.sankakucomplex.com`).
  final String? apiUrl;

  final AuthType authType;

  /// Reference key into `SecureCredentialStore` (never raw secrets).
  final String? secureStorageKey;

  /// Non-secret engine-specific configuration options.
  final Map<String, dynamic> extraConfig;

  /// Effective base URL for API requests ([apiUrl] if non-empty, else [baseUrl]).
  String get effectiveApiBaseUrl {
    final trimmedApi = apiUrl?.trim();
    if (trimmedApi != null && trimmedApi.isNotEmpty) {
      return trimmedApi;
    }
    return baseUrl.trim();
  }

  /// Parsed [Uri] for [baseUrl], or `null` if invalid.
  Uri? get baseUri => Uri.tryParse(baseUrl.trim());

  /// Parsed [Uri] for [effectiveApiBaseUrl], or `null` if invalid.
  Uri? get effectiveApiUri => Uri.tryParse(effectiveApiBaseUrl);

  /// Canonical lowercase hostnames allowed to receive credentials for this
  /// site context (derived strictly from [baseUrl] and [apiUrl]).
  Set<String> get allowedAuthHosts {
    final hosts = <String>{};
    final baseHost = baseUri?.host.trim().toLowerCase();
    if (baseHost != null && baseHost.isNotEmpty) {
      hosts.add(baseHost);
    }
    final apiHost = effectiveApiUri?.host.trim().toLowerCase();
    if (apiHost != null && apiHost.isNotEmpty) {
      hosts.add(apiHost);
    }
    return hosts;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BooruSiteContext &&
        other.serverId == serverId &&
        other.profileId == profileId &&
        other.apiType == apiType &&
        other.baseUrl == baseUrl &&
        other.apiUrl == apiUrl &&
        other.authType == authType &&
        other.secureStorageKey == secureStorageKey &&
        mapEquals(other.extraConfig, extraConfig);
  }

  @override
  int get hashCode => Object.hash(
        serverId,
        profileId,
        apiType,
        baseUrl,
        apiUrl,
        authType,
        secureStorageKey,
        Object.hashAllUnordered(
          extraConfig.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  @override
  String toString() =>
      'BooruSiteContext(serverId: $serverId, profileId: $profileId, '
      'apiType: ${apiType.name}, baseHost: ${baseUri?.host ?? ''}, '
      'authType: ${authType.name})';
}
