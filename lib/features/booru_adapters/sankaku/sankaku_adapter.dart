import 'dart:async';
import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/auth_type.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/models/profile_credentials.dart';
import '../../../core/network/network.dart';
import 'sankaku_url_utils.dart';

/// Secret-safe result returned by Sankaku `/auth/token` authentication or
/// token refresh.
///
/// [toString] never exposes raw token values.
@immutable
class SankakuAuthTokenResult {
  const SankakuAuthTokenResult({
    required this.accessToken,
    this.refreshToken,
    this.tokenType = 'Bearer',
    this.expiresInSeconds,
  });

  final String accessToken;
  final String? refreshToken;
  final String tokenType;
  final int? expiresInSeconds;

  @override
  String toString() => 'SankakuAuthTokenResult('
      'tokenType: $tokenType, '
      'expiresInSeconds: $expiresInSeconds, '
      'hasRefreshToken: ${refreshToken != null && refreshToken!.isNotEmpty})';
}

/// Verified Sankaku Complex API v2 adapter (`capi-v2.sankakucomplex.com` /
/// `sankakuapi.com`) supporting `chan.sankakucomplex.com` (legacy numeric IDs)
/// and `sankaku.app` (alphanumeric hash IDs).
///
/// Key API behaviors:
/// - Keyset cursor pagination via `GET /posts/keyset` (`meta.next`, `data`).
/// - Single post lookup via `GET /posts/<id>` for both numeric and alphanumeric
///   IDs, including signed CDN URL expiry parsing (`e=<unix_seconds>`).
/// - Tag autocomplete via `GET /tags/autosuggestCreating?tag=<prefix>`.
/// - Bearer authentication scoped strictly to the Sankaku API host (never CDN
///   hosts such as `s.sankakucomplex.com` or `v.sankakucomplex.com`), plus
///   `POST /auth/token` token exchange persisting refreshed tokens to
///   `SecureCredentialStore` without logging secrets.
class SankakuAdapter implements BooruAdapter {
  SankakuAdapter(this._deps)
      : _apiBaseUrl = resolveSankakuApiBaseUrl(_deps.siteContext),
        _webBaseUrl = _stripTrailingSlashes(_deps.siteContext.baseUrl),
        _credentials = _deps.credentials;

  final BooruAdapterDependencies _deps;
  final String _apiBaseUrl;
  final String _webBaseUrl;
  ProfileCredentials? _credentials;
  Future<void>? _authFuture;
  Future<bool>? _reauthFuture;

  /// Resolved Sankaku API v2 base URL (e.g. `https://capi-v2.sankakucomplex.com`).
  String get apiBaseUrl => _apiBaseUrl;

  /// Builds a domain-scoped [ScopedAuthConfig] attaching Bearer auth ONLY to
  /// the Sankaku API host.
  static ScopedAuthConfig buildScopedAuthConfig({
    required BooruSiteContext siteContext,
    ProfileCredentials? credentials,
  }) =>
      buildSankakuScopedAuthConfig(
        siteContext: siteContext,
        credentials: credentials,
      );

  static const BooruCapabilities _capabilities = BooruCapabilities(
    supportedAuthTypes: <AuthType>{
      AuthType.anonymous,
      AuthType.oauth,
      AuthType.basic,
    },
    paginationMode: BooruPaginationMode.tokenCursor,
    supportsIdCursorPagination: false,
    supportedSorts: <PostSortOrder>{
      PostSortOrder.newest,
      PostSortOrder.oldest,
      PostSortOrder.score,
      PostSortOrder.favorites,
      PostSortOrder.random,
    },
    supportsTagAutocomplete: true,
    supportsTagCategories: true,
    supportsTagAliases: false,
    supportsMetatags: true,
    supportsServerFavorites: true,
    supportsBatchPostLookup: false,
    hasExpiringMediaUrls: true,
    maxTagsPerQueryAnonymous: 4,
    maxTagsPerQueryAuthenticated: 10,
    maxPostsPerPage: 100,
    supportsAnonymousBrowsing: true,
  );

  @override
  BooruApiType get apiType => BooruApiType.sankaku;

  @override
  BooruCapabilities get capabilities => _capabilities;

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) async {
    final effectiveLimit =
        request.limit.clamp(1, _capabilities.maxPostsPerPage);
    final queryTags = _buildSearchTagsString(request);
    final cursor = request.cursor?.trim();

    final queryParams = <String, dynamic>{
      'limit': effectiveLimit,
      'lang': 'en',
      if (queryTags.isNotEmpty) 'tags': queryTags,
      if (cursor != null && cursor.isNotEmpty) 'next': cursor,
    };

    final response = await _withAuthRecovery(
      () => KitsuHttpClient.guard(
        () => _deps.dio.get<dynamic>(
          '$_apiBaseUrl/posts/keyset',
          queryParameters: queryParams,
          options:
              Options(headers: const <String, dynamic>{'Api-Version': '2'}),
          cancelToken: request.cancelToken,
        ),
        now: _deps.now(),
      ),
      cancelToken: request.cancelToken,
    );

    return _parseFeedResponse(
      response.data,
      requestedLimit: effectiveLimit,
      host: _safeApiHost,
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
      final response = await _withAuthRecovery(
        () => KitsuHttpClient.guard(
          () => _deps.dio.get<dynamic>(
            '$_apiBaseUrl/posts/${Uri.encodeComponent(trimmedId)}',
            options:
                Options(headers: const <String, dynamic>{'Api-Version': '2'}),
            cancelToken: cancelToken,
          ),
          now: _deps.now(),
        ),
        cancelToken: cancelToken,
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

    // Sankaku has no reliable batch hash-ID lookup endpoint; bound individual
    // fetches to 2 concurrent requests to avoid rate limits.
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
    final trimmed = prefix.trim();
    if (trimmed.isEmpty || limit <= 0) {
      return const <BooruTagSuggestion>[];
    }

    final response = await _withAuthRecovery(
      () => KitsuHttpClient.guard(
        () => _deps.dio.get<dynamic>(
          '$_apiBaseUrl/tags/autosuggestCreating',
          queryParameters: <String, dynamic>{
            'tag': trimmed,
            'show_empty_tags': 'false',
            'target': 'post',
            'lang': 'en',
          },
          cancelToken: cancelToken,
        ),
        now: _deps.now(),
      ),
      cancelToken: cancelToken,
    );

    final rawList = _extractTagList(response.data);
    final suggestions = <BooruTagSuggestion>[];
    for (final entry in rawList) {
      if (suggestions.length >= limit) break;
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final name = _readNonEmptyString(map['name']) ??
          _readNonEmptyString(map['tagName']) ??
          _readNonEmptyString(map['tag']);
      if (name == null) continue;

      final postCount = _readInt(map['post_count']) ??
          _readInt(map['posts_count']) ??
          _readInt(map['count']);

      suggestions.add(
        BooruTagSuggestion(
          name: name,
          postCount: postCount,
          category: _mapTagCategory(map['type']),
        ),
      );
    }

    return suggestions;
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

    try {
      final post = await fetchPostById(trimmedId, cancelToken: cancelToken);
      if (post == null) {
        return RefreshedPostMedia(postId: trimmedId, isDeleted: true);
      }

      final isDeleted = post.rawMetadata?['is_deleted'] == true;
      if (!isDeleted &&
          post.thumbnailUrl == null &&
          post.sampleUrl == null &&
          post.originalUrl == null &&
          post.rawMetadata?['redirect_to_signup'] == true) {
        return RefreshedPostMedia(
            postId: post.postId, sourceUrl: post.sourceUrl, requiresAuth: true);
      }
      return RefreshedPostMedia(
        postId: post.postId,
        sourceUrl: post.sourceUrl,
        thumbnailUrl: post.thumbnailUrl,
        sampleUrl: post.sampleUrl,
        originalUrl: post.originalUrl,
        expiresAt: post.urlExpiresAt,
        isDeleted: isDeleted,
      );
    } on KitsuNetworkException catch (e) {
      if (e.code == NetworkErrorCode.postDeleted ||
          e.code == NetworkErrorCode.notFound) {
        return RefreshedPostMedia(postId: trimmedId, isDeleted: true);
      }
      rethrow;
    }
  }

  /// Exchanges [login] and [password] for a Sankaku API v2 Bearer token via
  /// `POST /auth/token` and persists the resulting token bundle into
  /// `SecureCredentialStore` (when configured) without logging secrets.
  Future<SankakuAuthTokenResult> authenticateWithCredentials({
    required String login,
    required String password,
    CancelToken? cancelToken,
  }) async {
    final response = await KitsuHttpClient.guard(
      () => _deps.dio.post<dynamic>(
        '$_apiBaseUrl/auth/token',
        data: <String, dynamic>{
          'login': login,
          'password': password,
        },
        options: Options(contentType: Headers.jsonContentType),
        cancelToken: cancelToken,
      ),
      now: _deps.now(),
    );

    final result = _parseAuthTokenResponse(response.data);
    await _persistAuthTokens(result, login: login);
    return result;
  }

  /// Refreshes an expired Sankaku Bearer token using [refreshToken] (or the
  /// stored `oauthRefreshToken` on [BooruAdapterDependencies.credentials]) via
  /// `POST /auth/token` and persists updated tokens into
  /// `SecureCredentialStore`.
  Future<SankakuAuthTokenResult> refreshAccessToken({
    String? refreshToken,
    CancelToken? cancelToken,
  }) async {
    final tokenToUse =
        refreshToken?.trim() ?? _credentials?.oauthRefreshToken?.trim();
    if (tokenToUse == null || tokenToUse.isEmpty) {
      throw KitsuNetworkException(
        code: NetworkErrorCode.unauthorized,
        host: _safeApiHost,
        message: 'No refresh token available for Sankaku session',
      );
    }

    final response = await KitsuHttpClient.guard(
      () => _deps.dio.post<dynamic>(
        '$_apiBaseUrl/auth/token',
        data: <String, dynamic>{
          'refresh_token': tokenToUse,
        },
        options: Options(contentType: Headers.jsonContentType),
        cancelToken: cancelToken,
      ),
      now: _deps.now(),
    );

    final result = _parseAuthTokenResponse(response.data);
    await _persistAuthTokens(result);
    return result;
  }

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) async {
    try {
      final anonymous = _deps.siteContext.authType == AuthType.anonymous;
      if (!anonymous) {
        await _ensureAuthenticated(cancelToken: cancelToken);
        if (_credentials?.oauthAccessToken?.trim().isNotEmpty != true) {
          return false;
        }
      }
      await _withAuthRecovery(
        () => KitsuHttpClient.guard(
          () => _deps.dio.get<dynamic>(
            anonymous ? '$_apiBaseUrl/posts/keyset' : '$_apiBaseUrl/users/me',
            queryParameters: anonymous ? <String, dynamic>{'limit': 1} : null,
            cancelToken: cancelToken,
          ),
          now: _deps.now(),
        ),
        cancelToken: cancelToken,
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
    final trimmedId = postId.trim();
    final encodedId = Uri.encodeComponent(trimmedId);
    return '$_webBaseUrl/posts/$encodedId';
  }

  // --- Internal Helpers ---

  String? get _password =>
      _credentials?.password ??
      ((_credentials?.apiKey?.length ?? 0) > 1 ? _credentials?.apiKey : null);

  void _throwIfCancelled(CancelToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw KitsuNetworkException(
        code: NetworkErrorCode.cancelled,
        host: _safeApiHost,
        message: 'Request cancelled',
      );
    }
  }

  /// A caller can stop waiting without cancelling the shared token exchange.
  Future<T> _awaitAuthentication<T>(
    Future<T> future,
    CancelToken? cancelToken,
  ) async {
    _throwIfCancelled(cancelToken);
    final result = cancelToken == null
        ? await future
        : await Future.any<T>(<Future<T>>[
            future,
            cancelToken.whenCancel.then<T>((_) => throw KitsuNetworkException(
                  code: NetworkErrorCode.cancelled,
                  host: _safeApiHost,
                  message: 'Request cancelled',
                )),
          ]);
    _throwIfCancelled(cancelToken);
    return result;
  }

  Future<void> _ensureAuthenticated({CancelToken? cancelToken}) async {
    _throwIfCancelled(cancelToken);
    final login = _credentials?.login;
    final password = _password;
    if (_deps.siteContext.authType == AuthType.anonymous ||
        _credentials?.oauthAccessToken?.trim().isNotEmpty == true ||
        login == null ||
        login.trim().isEmpty ||
        password == null ||
        password.isEmpty) {
      return;
    }
    final future = _authFuture ??= () async {
      try {
        await authenticateWithCredentials(login: login, password: password);
      } finally {
        _authFuture = null;
      }
    }();
    await _awaitAuthentication(future, cancelToken);
  }

  Future<T> _withAuthRecovery<T>(
    Future<T> Function() action, {
    CancelToken? cancelToken,
  }) async {
    await _ensureAuthenticated(cancelToken: cancelToken);
    _throwIfCancelled(cancelToken);
    // Capture before the request: another request may rotate it while this
    // request's unauthorized response is still in flight.
    final failingToken = _credentials?.oauthAccessToken;
    try {
      return await action();
    } on KitsuNetworkException catch (e) {
      if (_deps.siteContext.authType == AuthType.anonymous ||
          (e.code != NetworkErrorCode.unauthorized &&
              e.code != NetworkErrorCode.expiredToken)) {
        rethrow;
      }
      _throwIfCancelled(cancelToken);
      final recovered = await _awaitAuthentication(
        _recoverSession(failingToken),
        cancelToken,
      );
      if (!recovered) rethrow;
    }
    _throwIfCancelled(cancelToken);
    // Retry once; a second authentication failure propagates to the caller.
    return action();
  }

  Future<bool> _recoverSession(String? failingToken) async {
    final currentToken = _credentials?.oauthAccessToken;
    if (currentToken != null &&
        currentToken.trim().isNotEmpty &&
        currentToken != failingToken) {
      return true;
    }
    return _reauthFuture ??= () async {
      if (_credentials?.oauthRefreshToken?.trim().isNotEmpty == true) {
        try {
          await refreshAccessToken();
          return true;
        } on KitsuNetworkException {
          // A rejected or unavailable refresh can fall back to credentials.
        }
      }
      final login = _credentials?.login;
      final password = _password;
      if (login != null &&
          login.trim().isNotEmpty &&
          password != null &&
          password.isNotEmpty) {
        try {
          await authenticateWithCredentials(login: login, password: password);
          return true;
        } on KitsuNetworkException {
          // Preserve the original request's secret-safe authentication error.
        }
      }
      return false;
    }()
        .whenComplete(() => _reauthFuture = null);
  }

  String? get _safeApiHost {
    final host = SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl));
    return host.isEmpty ? null : host;
  }

  String _buildSearchTagsString(FeedPageRequest request) {
    final tokens = <String>[];
    var hasRatingTag = false;
    var hasOrderTag = false;

    for (final raw in request.tags) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final lower = trimmed.toLowerCase();
      if (lower.startsWith('rating:') || lower.startsWith('-rating:')) {
        hasRatingTag = true;
      }
      if (lower.startsWith('order:')) {
        hasOrderTag = true;
      }
      tokens.add(trimmed);
    }

    final ratingFilter = request.ratingFilter;
    if (ratingFilter != null && !hasRatingTag) {
      final ratingCode = _ratingToQueryCode(ratingFilter);
      if (ratingCode != null) {
        tokens.add('rating:$ratingCode');
      }
    }

    if (!hasOrderTag) {
      final orderTag = _sortOrderToMetatag(request.sortOrder);
      if (orderTag != null) {
        tokens.add(orderTag);
      }
    }

    return tokens.join(' ');
  }

  String? _ratingToQueryCode(PostRating rating) {
    switch (rating) {
      case PostRating.general:
      case PostRating.sensitive:
        return 's';
      case PostRating.questionable:
        return 'q';
      case PostRating.explicit:
        return 'e';
      case PostRating.unknown:
        return null;
    }
  }

  String? _sortOrderToMetatag(PostSortOrder sortOrder) {
    switch (sortOrder) {
      case PostSortOrder.newest:
        return null;
      case PostSortOrder.oldest:
        return 'order:id';
      case PostSortOrder.score:
        return 'order:quality';
      case PostSortOrder.favorites:
        return 'order:popular';
      case PostSortOrder.random:
        return 'order:random';
    }
  }

  FeedPageResult _parseFeedResponse(
    dynamic body, {
    required int requestedLimit,
    required String? host,
  }) {
    List<dynamic> rawItems;
    String? nextCursor;
    var hasMetaEnvelope = false;

    if (body is Map) {
      final map = Map<String, dynamic>.from(body);
      final meta = map['meta'];
      if (meta is Map) {
        hasMetaEnvelope = true;
        nextCursor = _readNonEmptyString(meta['next']);
      }
      final data = map['data'];
      if (data is List) {
        rawItems = data;
      } else if (data == null && hasMetaEnvelope) {
        rawItems = const <dynamic>[];
      } else {
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: host,
          message: 'Unexpected Sankaku posts response envelope',
        );
      }
    } else if (body is List) {
      rawItems = body;
    } else {
      throw KitsuNetworkException(
        code: NetworkErrorCode.invalidResponse,
        host: host,
        message: 'Unexpected Sankaku posts response type',
      );
    }

    final posts = <BooruPost>[];
    int? rawMinPostId;

    for (final entry in rawItems) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final parsed = _parsePost(map);
      if (parsed == null) continue;
      final numericId = parsed.numericId;
      if (numericId != null &&
          (rawMinPostId == null || numericId < rawMinPostId)) {
        rawMinPostId = numericId;
      }
      posts.add(parsed);
    }

    final hasMore = hasMetaEnvelope
        ? (nextCursor != null && nextCursor.isNotEmpty)
        : rawItems.length >= requestedLimit;

    return FeedPageResult(
      posts: posts,
      nextCursor: nextCursor,
      hasMore: hasMore,
      rawMinPostId: rawMinPostId,
      rawPostCount: rawItems.length,
    );
  }

  Map<String, dynamic>? _extractSinglePostMap(dynamic body) {
    if (body is Map) {
      final map = Map<String, dynamic>.from(body);
      if (map.containsKey('id')) {
        return map;
      }
      final data = map['data'];
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      if (data is List && data.isNotEmpty && data.first is Map) {
        return Map<String, dynamic>.from(data.first as Map);
      }
      return null;
    }
    if (body is List && body.isNotEmpty && body.first is Map) {
      return Map<String, dynamic>.from(body.first as Map);
    }
    return null;
  }

  List<dynamic> _extractTagList(dynamic body) {
    if (body is List) {
      return body;
    }
    if (body is Map && body['data'] is List) {
      return body['data'] as List<dynamic>;
    }
    return const <dynamic>[];
  }

  BooruPost? _parsePost(Map<String, dynamic> map) {
    final postId = _readPostId(map['id']);
    if (postId == null) {
      return null;
    }

    final numericId = int.tryParse(postId);
    final originalUrl = _normalizeMediaUrl(map['file_url']);
    final sampleUrl = _normalizeMediaUrl(map['sample_url']);
    final thumbnailUrl = _normalizeMediaUrl(map['preview_url']);

    final width = _readDouble(map['width']) ??
        _readDouble(map['file_width']) ??
        _readDouble(map['sample_width']) ??
        _readDouble(map['preview_width']);
    final height = _readDouble(map['height']) ??
        _readDouble(map['file_height']) ??
        _readDouble(map['sample_height']) ??
        _readDouble(map['preview_height']);

    final fileType = _readNonEmptyString(map['file_type']);
    final mediaFormat = _resolveMediaFormat(
      fileType: fileType,
      urls: <String?>[originalUrl, sampleUrl, thumbnailUrl],
    );

    final tags = <String>[];
    final tagCategories = <String, TagCategory>{};
    final rawTags = map['tags'];
    if (rawTags is List) {
      for (final tagEntry in rawTags) {
        if (tagEntry is String) {
          final trimmed = tagEntry.trim();
          if (trimmed.isNotEmpty) {
            tags.add(trimmed);
          }
        } else if (tagEntry is Map) {
          final tagMap = Map<String, dynamic>.from(tagEntry);
          final displayName = _readNonEmptyString(tagMap['name']);
          final canonicalName = _readNonEmptyString(tagMap['tagName']);
          final tagName = displayName ?? canonicalName;
          if (tagName == null) continue;
          tags.add(tagName);
          final category = _mapTagCategory(tagMap['type']);
          tagCategories[tagName] = category;
          if (canonicalName != null && canonicalName != tagName) {
            tagCategories[canonicalName] = category;
          }
        }
      }
    }

    final isVideo = _isVideoMedia(fileType: fileType, format: mediaFormat);
    final isAnimated = isVideo ||
        mediaFormat == 'gif' ||
        mediaFormat == 'apng' ||
        tags.any(
          (t) =>
              t == 'animated' ||
              t == 'animated_gif' ||
              t == 'animated_png' ||
              t == 'video',
        );

    final status = _readNonEmptyString(map['status']);
    final isDeleted = status?.toLowerCase() == 'deleted';
    final isPremium = map['is_premium'] == true;
    final urlExpiresAt = earliestSignedUrlExpiry(<String?>[
      originalUrl,
      sampleUrl,
      thumbnailUrl,
    ]);

    final rawMetadata = <String, dynamic>{
      if (status != null) 'status': status,
      if (isDeleted) 'is_deleted': true,
      if (isPremium) 'is_premium': true,
      if (map['redirect_to_signup'] == true) 'redirect_to_signup': true,
      if (fileType != null) 'file_type': fileType,
      if (map['file_size'] is num)
        'file_size': (map['file_size'] as num).toInt(),
      if (map['fav_count'] is num)
        'fav_count': (map['fav_count'] as num).toInt(),
    };

    return BooruPost(
      postId: postId,
      numericId: numericId,
      md5: _readNonEmptyString(map['md5'])?.toLowerCase(),
      sourceUrl: buildPostPageUrl(postId),
      realSourceUrl: _readNonEmptyString(map['source']),
      thumbnailUrl: thumbnailUrl,
      sampleUrl: sampleUrl,
      originalUrl: originalUrl,
      mediaFormat: mediaFormat,
      width: width,
      height: height,
      rating: _mapRating(map['rating']),
      score: _readInt(map['total_score']) ?? _readInt(map['score']),
      tags: tags,
      tagCategories: tagCategories,
      createdAt: _parseCreatedAt(map['created_at']),
      isAnimated: isAnimated,
      isVideo: isVideo,
      parentId: _readPostId(map['parent_id']),
      hasChildren: map['has_children'] == true,
      urlExpiresAt: urlExpiresAt,
      rawMetadata: rawMetadata.isEmpty ? null : rawMetadata,
    );
  }

  SankakuAuthTokenResult _parseAuthTokenResponse(dynamic body) {
    if (body is! Map) {
      throw KitsuNetworkException(
        code: NetworkErrorCode.invalidResponse,
        host: _safeApiHost,
        message: 'Unexpected Sankaku auth token response format',
      );
    }

    final map = Map<String, dynamic>.from(body);
    final successFlag = map['success'];
    if (successFlag is bool && !successFlag) {
      throw KitsuNetworkException(
        code: NetworkErrorCode.unauthorized,
        host: _safeApiHost,
        message: 'Sankaku authentication rejected',
      );
    }

    final accessToken = _readNonEmptyString(map['access_token']);
    if (accessToken == null) {
      throw KitsuNetworkException(
        code: NetworkErrorCode.unauthorized,
        host: _safeApiHost,
        message: 'Sankaku auth response did not include an access token',
      );
    }

    return SankakuAuthTokenResult(
      accessToken: accessToken,
      refreshToken: _readNonEmptyString(map['refresh_token']),
      tokenType: _readNonEmptyString(map['token_type']) ?? 'Bearer',
      expiresInSeconds: _readInt(map['expires_in']),
    );
  }

  Future<void> _persistAuthTokens(
    SankakuAuthTokenResult result, {
    String? login,
  }) async {
    final store = _deps.credentialStore;
    final key = _deps.siteContext.secureStorageKey?.trim();
    final canPersist = store != null && key != null && key.isNotEmpty;
    final existing = (canPersist ? await store.readCredentials(key) : null) ??
        _credentials ??
        const ProfileCredentials();

    final updated = existing.copyWith(
      login: login ?? existing.login,
      oauthAccessToken: result.accessToken,
      oauthRefreshToken: result.refreshToken ?? existing.oauthRefreshToken,
    );

    if (canPersist) {
      await store.writeCredentials(key, updated);
    }
    _credentials = updated;
    KitsuHttpClient.updateAuthConfig(
      _deps.dio,
      buildScopedAuthConfig(
        siteContext: _deps.siteContext,
        credentials: updated,
      ),
    );
  }

  static PostRating _mapRating(dynamic raw) {
    final value = _readNonEmptyString(raw)?.toLowerCase();
    switch (value) {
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

  static TagCategory _mapTagCategory(dynamic raw) {
    final typeId = _readInt(raw);
    switch (typeId) {
      case 0:
        return TagCategory.general;
      case 1:
        return TagCategory.artist;
      case 2:
        return TagCategory.studio;
      case 3:
        return TagCategory.copyright;
      case 4:
        return TagCategory.character;
      case 5:
        return TagCategory.species;
      case 8:
      case 9:
        return TagCategory.meta;
      default:
        return TagCategory.unknown;
    }
  }

  static String? _normalizeMediaUrl(dynamic raw) {
    final value = _readNonEmptyString(raw);
    if (value == null) return null;
    if (value.startsWith('//')) {
      return 'https:$value';
    }
    if (value.toLowerCase().startsWith('http://')) {
      return 'https://${value.substring(7)}';
    }
    return value;
  }

  static String? _resolveMediaFormat({
    required String? fileType,
    required List<String?> urls,
  }) {
    if (fileType != null) {
      final lower = fileType.toLowerCase();
      switch (lower) {
        case 'image/jpeg':
        case 'image/jpg':
          return 'jpg';
        case 'image/png':
          return 'png';
        case 'image/gif':
          return 'gif';
        case 'image/webp':
          return 'webp';
        case 'image/avif':
          return 'avif';
        case 'video/mp4':
          return 'mp4';
        case 'video/webm':
          return 'webm';
        case 'video/quicktime':
          return 'mov';
        default:
          final slashIdx = lower.indexOf('/');
          if (slashIdx > 0 && slashIdx < lower.length - 1) {
            final subtype = lower.substring(slashIdx + 1).trim();
            if (subtype.isNotEmpty) {
              return subtype == 'jpeg' ? 'jpg' : subtype;
            }
          }
      }
    }

    for (final url in urls) {
      if (url == null) continue;
      final ext = _extractExtensionFromUrl(url);
      if (ext != null) return ext;
    }
    return null;
  }

  static bool _isVideoMedia({
    required String? fileType,
    required String? format,
  }) {
    if (fileType != null && fileType.toLowerCase().startsWith('video/')) {
      return true;
    }
    return format == 'mp4' ||
        format == 'webm' ||
        format == 'mov' ||
        format == 'mkv' ||
        format == 'm4v';
  }

  static String? _extractExtensionFromUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.pathSegments.isEmpty) return null;
    final last = uri.pathSegments.last;
    final dotIdx = last.lastIndexOf('.');
    if (dotIdx <= 0 || dotIdx == last.length - 1) return null;
    final ext = last.substring(dotIdx + 1).trim().toLowerCase();
    if (ext == 'jpeg') return 'jpg';
    return ext.isEmpty ? null : ext;
  }

  static DateTime? _parseCreatedAt(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map) {
      final seconds = _readInt(raw['s']);
      if (seconds != null && seconds > 0) {
        return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
      }
      return null;
    }
    if (raw is num) {
      final value = raw.toInt();
      if (value <= 0) return null;
      final millis = value >= 100000000000 ? value : value * 1000;
      return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      final asInt = int.tryParse(trimmed);
      if (asInt != null && asInt > 0) {
        final millis = asInt >= 100000000000 ? asInt : asInt * 1000;
        return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
      }
      return DateTime.tryParse(trimmed)?.toUtc();
    }
    return null;
  }

  static String? _readPostId(dynamic value) {
    if (value == null) return null;
    if (value is int) return value > 0 ? value.toString() : null;
    if (value is num) {
      final i = value.toInt();
      return i > 0 ? i.toString() : null;
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty || trimmed == '0') return null;
      return trimmed;
    }
    return null;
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

  static String _stripTrailingSlashes(String url) {
    var result = url.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}
