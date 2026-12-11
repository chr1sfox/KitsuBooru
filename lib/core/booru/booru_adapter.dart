import 'package:dio/dio.dart';

import '../models/booru_api_type.dart';
import 'booru_models.dart';

/// Optional read-only access to ordered pools (comics, series, collections).
abstract interface class PoolCapableAdapter {
  Future<PoolPageResult> fetchPools({
    String? query,
    int page = 1,
    int limit = 20,
    CancelToken? cancelToken,
  });

  Future<List<BooruPool>> fetchPoolsForPost(
    String postId, {
    CancelToken? cancelToken,
  });

  Future<BooruPool?> fetchPoolById(
    String poolId, {
    CancelToken? cancelToken,
  });

  /// Returns up to [limit] posts in the pool's page order.
  Future<List<BooruPost>> fetchPoolPosts(
    BooruPool pool, {
    int limit = 100,
    CancelToken? cancelToken,
  });
}

/// Optional read-only access to the signed-in site's account blacklist.
/// These rules are separate from Kitsu's local blacklist containers.
abstract interface class AccountBlacklistResolver {
  Future<List<String>> fetchAccountBlacklist({CancelToken? cancelToken});
}

/// Optional enrichment for engines whose post payload contains only flat tags.
abstract interface class TagCategoryResolver {
  Future<Map<String, TagCategory>> fetchTagCategories(
    List<String> tagNames, {
    CancelToken? cancelToken,
  });
}

/// Optional post-page lookup for flat-tag engines. Background lookups must use
/// at most one request and must never fall back to individual tag requests.
/// Kept separate so existing resolvers and callers remain source-compatible.
abstract interface class PostTagCategoryResolver
    implements TagCategoryResolver {
  Future<Map<String, TagCategory>> fetchPostTagCategories(
    String postId,
    List<String> tagNames, {
    bool background = false,
    CancelToken? cancelToken,
  });
}

/// User-completed, visible browser verification for optional HTML metadata.
abstract interface class SiteHtmlVerificationAware {
  bool get needsHtmlVerification;
  String? get htmlVerificationBaseUrl;
  bool get isMetadataRateLimited;
  void clearHtmlVerificationCooldown();
  PostRating? htmlRatingForPost(String postId);
}

/// Common contract implemented by every Booru engine API adapter (Danbooru,
/// Gelbooru, Gelbooru V2 / Rule34, Moebooru, e621, Zerochan, Sankaku, Shimmie2).
///
/// Every implementation must:
/// - Declare truthful [capabilities] grounded in verified API behavior.
/// - Preserve raw Booru tags and metatags without localization.
/// - Compute [FeedPageResult.rawMinPostId] and [FeedPageResult.rawPostCount]
///   from the raw API response before any client-side blacklist filtering.
/// - Throw secret-safe [KitsuNetworkException] on network/API failures.
abstract interface class BooruAdapter {
  /// The Booru engine API type handled by this adapter.
  BooruApiType get apiType;

  /// Explicit capability descriptor for this engine/site.
  BooruCapabilities get capabilities;

  /// Fetches a paginated feed of posts matching [request].
  Future<FeedPageResult> fetchPosts(FeedPageRequest request);

  /// Fetches a single post by its canonical [postId], or `null` if not found.
  Future<BooruPost?> fetchPostById(
    String postId, {
    CancelToken? cancelToken,
  });

  /// Fetches multiple posts by their canonical [postIds].
  ///
  /// Adapters whose engine supports batch lookup (e.g. `id:1,2,3`) should
  /// batch requests; others may fall back to bounded individual lookups.
  Future<List<BooruPost>> fetchPostsByIds(
    List<String> postIds, {
    CancelToken? cancelToken,
  });

  /// Returns tag autocomplete suggestions for [prefix].
  Future<List<BooruTagSuggestion>> autocompleteTags(
    String prefix, {
    int limit = 20,
    CancelToken? cancelToken,
  });

  /// Re-fetches fresh media URLs for [postId] on demand (critical for engines
  /// with expiring signed CDN URLs such as Sankaku).
  Future<RefreshedPostMedia> refreshPostMedia(
    String postId, {
    CancelToken? cancelToken,
  });

  /// Validates the active credentials against the server, returning `true`
  /// when credentials are accepted and `false` when rejected.
  Future<bool> validateCredentials({CancelToken? cancelToken});

  /// Builds the canonical web post page URL for [postId].
  String buildPostPageUrl(String postId);
}
