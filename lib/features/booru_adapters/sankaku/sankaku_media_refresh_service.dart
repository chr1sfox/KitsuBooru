import 'dart:async';
import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/booru/booru.dart';
import '../../../core/database/daos/bookmarks_dao.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/network/network.dart';
import 'sankaku_url_utils.dart';

/// Outcome of resolving media URLs for a bookmarked Sankaku post.
enum SankakuMediaResolutionStatus {
  /// Valid, non-expired cached URLs returned with zero API calls.
  cacheHit,

  /// Fresh signed CDN URLs fetched via the profile's adapter and persisted
  /// in-place to SQLite.
  refreshed,

  /// API rejected the request with 401/403 (re-authentication required).
  /// Local bookmark is preserved.
  authRequired,

  /// API returned 429 or profile is inside an active rate-limit cooldown.
  /// Local bookmark is preserved.
  rateLimited,

  /// Post was deleted (404/410/`isDeleted`) or returned no usable media URLs.
  /// Local bookmark is preserved.
  deletedOrUnavailable,

  /// Bounded retry limit reached within the failure window after a CDN error,
  /// preventing infinite refresh loops.
  retryLimitReached,

  /// Transient network, timeout, or server failure. Local bookmark is
  /// preserved.
  networkError,
}

/// Immutable, secret-safe resolution result returned by
/// [SankakuMediaRefreshService].
@immutable
class SankakuMediaResolution {
  const SankakuMediaResolution({
    required this.profileId,
    required this.postId,
    required this.status,
    this.sourceUrl,
    this.thumbnailUrl,
    this.sampleUrl,
    this.originalUrl,
    this.expiresAt,
    this.retryAfter,
    this.errorMessage,
    this.fromCache = false,
  });

  final int profileId;
  final String postId;
  final SankakuMediaResolutionStatus status;
  final String? sourceUrl;
  final String? thumbnailUrl;
  final String? sampleUrl;
  final String? originalUrl;
  final DateTime? expiresAt;
  final Duration? retryAfter;
  final String? errorMessage;
  final bool fromCache;

  /// Whether valid media URLs were resolved (from cache or fresh refresh).
  bool get isSuccess =>
      status == SankakuMediaResolutionStatus.cacheHit ||
      status == SankakuMediaResolutionStatus.refreshed;

  /// Returns the preferred URL for [variant] with graceful fallback.
  String? urlFor(MediaVariant variant) {
    switch (variant) {
      case MediaVariant.thumbnail:
        return _firstNonEmpty(thumbnailUrl, sampleUrl, originalUrl);
      case MediaVariant.sample:
        return _firstNonEmpty(sampleUrl, originalUrl, thumbnailUrl);
      case MediaVariant.original:
        return _firstNonEmpty(originalUrl, sampleUrl, thumbnailUrl);
    }
  }

  /// Stable, signed-token-independent cache key for [variant].
  String stableCacheKey(MediaVariant variant) => buildStableMediaCacheKey(
        profileId: profileId,
        postId: postId,
        variant: variant,
      );

  @override
  String toString() => 'SankakuMediaResolution('
      'profileId: $profileId, '
      'postId: $postId, '
      'status: ${status.name}, '
      'fromCache: $fromCache, '
      'expiresAt: $expiresAt)';
}

/// Resolves an authenticated [BooruAdapter] for [profileId].
typedef SankakuAdapterResolver = Future<BooruAdapter> Function(int profileId);

/// On-demand signed CDN URL refresh service for Sankaku (Section 9 of
/// `PROJECT_SPEC.md`).
///
/// Guarantees:
/// - Permanent bookmark identity is `(profileId, postId)` — NEVER temporary
///   CDN URLs.
/// - Valid cached URLs return immediately with ZERO API calls.
/// - Concurrent calls for the same `(profileId, postId)` coalesce into a single
///   shared API request (widget rebuilds never flood the API).
/// - Distinct expired posts are refreshed through a bounded FIFO concurrency
///   queue (`maxConcurrent`, default `2`).
/// - Refreshed URLs update the existing SQLite `Bookmarks` row in-place via
///   [BookmarksDao.updateCachedUrls] (never duplicating bookmarks).
/// - Bounded retry window on CDN 403/404/410 load failures prevents infinite
///   refresh loops.
/// - Local bookmarks are NEVER deleted on auth, rate-limit, deleted-post, or
///   network failures.
class SankakuMediaRefreshService {
  SankakuMediaRefreshService({
    required BookmarksDao bookmarksDao,
    required SankakuAdapterResolver adapterResolver,
    int maxConcurrent = 2,
    int maxMemoryCacheEntries = 500,
    Duration expirySafetyMargin = const Duration(minutes: 5),
    Duration memoryCacheFallbackTtl = const Duration(minutes: 30),
    Duration mediaErrorRetryWindow = const Duration(minutes: 2),
    int maxRefreshesPerErrorWindow = 1,
    Duration defaultRateLimitCooldown = const Duration(seconds: 30),
    DateTime Function()? now,
  })  : assert(maxConcurrent > 0, 'maxConcurrent must be positive'),
        assert(maxMemoryCacheEntries > 0,
            'maxMemoryCacheEntries must be positive'),
        assert(
          maxRefreshesPerErrorWindow > 0,
          'maxRefreshesPerErrorWindow must be positive',
        ),
        _bookmarksDao = bookmarksDao,
        _adapterResolver = adapterResolver,
        _limiter = _BoundedConcurrencyQueue(maxConcurrent),
        _maxMemoryCacheEntries = maxMemoryCacheEntries,
        _expirySafetyMargin = expirySafetyMargin,
        _memoryCacheFallbackTtl = memoryCacheFallbackTtl,
        _mediaErrorRetryWindow = mediaErrorRetryWindow,
        _maxRefreshesPerErrorWindow = maxRefreshesPerErrorWindow,
        _defaultRateLimitCooldown = defaultRateLimitCooldown,
        _now = now ?? DateTime.now;

  final BookmarksDao _bookmarksDao;
  final SankakuAdapterResolver _adapterResolver;
  final _BoundedConcurrencyQueue _limiter;
  final int _maxMemoryCacheEntries;
  final Duration _expirySafetyMargin;
  final Duration _memoryCacheFallbackTtl;
  final Duration _mediaErrorRetryWindow;
  final int _maxRefreshesPerErrorWindow;
  final Duration _defaultRateLimitCooldown;
  final DateTime Function() _now;

  final LinkedHashMap<_ProfilePostKey, _CachedMediaEntry> _memoryCache =
      LinkedHashMap<_ProfilePostKey, _CachedMediaEntry>();
  final Map<_ProfilePostKey, Future<SankakuMediaResolution>> _inFlight =
      <_ProfilePostKey, Future<SankakuMediaResolution>>{};
  final Map<_ProfilePostKey, CancelToken> _sharedCancelTokens =
      <_ProfilePostKey, CancelToken>{};
  final Map<int, DateTime> _rateLimitUntilByProfile = <int, DateTime>{};
  final Map<_ProfilePostKey, _ErrorRetryWindow> _errorRetryWindows =
      <_ProfilePostKey, _ErrorRetryWindow>{};

  @visibleForTesting
  int get memoryCacheEntryCount => _memoryCache.length;

  @visibleForTesting
  int get errorRetryWindowCount => _errorRetryWindows.length;

  @visibleForTesting
  int get rateLimitCooldownCount => _rateLimitUntilByProfile.length;

  /// Generates a stable cache key independent of signed CDN query parameters
  /// and isolated per [profileId].
  static String buildStableMediaCacheKey({
    required int profileId,
    required String postId,
    required MediaVariant variant,
  }) =>
      sankakuStableCacheKey(
        profileId: profileId,
        postId: postId,
        variant: variant,
      );

  /// Delegates to [buildStableMediaCacheKey] in `sankaku_url_utils.dart`.
  static String sankakuStableCacheKey({
    required int profileId,
    required String postId,
    required MediaVariant variant,
  }) {
    final trimmed = postId.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(postId, 'postId', 'Must not be empty');
    }
    return 'kitsu_media:p$profileId:post:'
        '${Uri.encodeComponent(trimmed)}:${variant.name}';
  }

  /// Checks whether [url] is missing or expiring within [safetyMargin].
  static bool isUrlExpiredOrExpiring(
    String? url, {
    Duration safetyMargin = const Duration(minutes: 5),
    DateTime? now,
  }) =>
      _isUrlExpiredOrExpiringHelper(
        url,
        safetyMargin: safetyMargin,
        now: now,
      );

  /// Resolves usable media URLs for `(profileId, postId)`.
  ///
  /// 1. Returns immediately from in-memory cache or [Bookmark] cached URLs
  ///    when valid & unexpired and [forceRefresh] is `false` (0 API calls).
  /// 2. Coalesces concurrent refreshes for the same `(profileId, postId)`.
  /// 3. Respects per-profile rate-limit cooldowns and bounded concurrency.
  /// 4. Persists fresh URLs in-place via [BookmarksDao.updateCachedUrls].
  Future<SankakuMediaResolution> resolveBookmarkMedia({
    required int profileId,
    required String postId,
    MediaVariant preferredVariant = MediaVariant.thumbnail,
    Bookmark? bookmark,
    bool forceRefresh = false,
    CancelToken? cancelToken,
  }) async {
    final normalizedPostId = postId.trim();
    final key = _ProfilePostKey(profileId, normalizedPostId);
    final nowUtc = _now().toUtc();
    _pruneExpiredWindows(nowUtc);
    if (cancelToken?.isCancelled ?? false) return _cancelled(key);

    if (!forceRefresh) {
      final memoryEntry = _memoryCache[key];
      if (memoryEntry != null &&
          !_isEntryExpiredForVariant(memoryEntry, preferredVariant, nowUtc)) {
        // Touch on hit: insertion order tracks least to most recently used.
        _memoryCache.remove(key);
        _memoryCache[key] = memoryEntry;
        return SankakuMediaResolution(
          profileId: profileId,
          postId: normalizedPostId,
          status: SankakuMediaResolutionStatus.cacheHit,
          sourceUrl: memoryEntry.sourceUrl,
          thumbnailUrl: memoryEntry.thumbnailUrl,
          sampleUrl: memoryEntry.sampleUrl,
          originalUrl: memoryEntry.originalUrl,
          expiresAt: memoryEntry.expiresAt,
          fromCache: true,
        );
      }

      final dbBookmark = (bookmark != null &&
              bookmark.profileId == profileId &&
              bookmark.postId == normalizedPostId)
          ? bookmark
          : await _bookmarksDao.getBookmarkByProfileAndPostId(
              profileId,
              normalizedPostId,
            );

      if (dbBookmark != null) {
        final candidateUrl = _selectVariantUrl(
          variant: preferredVariant,
          thumbnailUrl: dbBookmark.cachedThumbnailUrl,
          sampleUrl: dbBookmark.cachedSampleUrl,
          originalUrl: dbBookmark.cachedOriginalUrl,
        );
        if (candidateUrl != null &&
            !_isUrlExpiredOrExpiringHelper(
              candidateUrl,
              safetyMargin: _expirySafetyMargin,
              now: nowUtc,
            )) {
          final expiresAt = earliestSignedUrlExpiry(<String?>[
            dbBookmark.cachedThumbnailUrl,
            dbBookmark.cachedSampleUrl,
            dbBookmark.cachedOriginalUrl,
          ]);
          _cacheMedia(
              key,
              _CachedMediaEntry(
                sourceUrl: dbBookmark.sourceUrl,
                thumbnailUrl: dbBookmark.cachedThumbnailUrl,
                sampleUrl: dbBookmark.cachedSampleUrl,
                originalUrl: dbBookmark.cachedOriginalUrl,
                expiresAt: expiresAt,
                cachedAt: nowUtc,
              ));
          return SankakuMediaResolution(
            profileId: profileId,
            postId: normalizedPostId,
            status: SankakuMediaResolutionStatus.cacheHit,
            sourceUrl: dbBookmark.sourceUrl,
            thumbnailUrl: dbBookmark.cachedThumbnailUrl,
            sampleUrl: dbBookmark.cachedSampleUrl,
            originalUrl: dbBookmark.cachedOriginalUrl,
            expiresAt: expiresAt,
            fromCache: true,
          );
        }
      }
    }

    if (cancelToken?.isCancelled ?? false) return _cancelled(key);

    // Coalesce concurrent requests for the same `(profileId, postId)`.
    final existingInFlight = _inFlight[key];
    if (existingInFlight != null) {
      return _awaitForCaller(key, existingInFlight, cancelToken);
    }

    // Respect active per-profile 429 rate-limit cooldown before queuing.
    final activeCooldown = _remainingRateLimitCooldown(profileId, nowUtc);
    if (activeCooldown != null) {
      return SankakuMediaResolution(
        profileId: profileId,
        postId: normalizedPostId,
        status: SankakuMediaResolutionStatus.rateLimited,
        retryAfter: activeCooldown,
        errorMessage: 'Rate limit cooldown active',
      );
    }

    // Shared work belongs to the service, never to the first widget's token.
    final sharedCancelToken = CancelToken();
    _sharedCancelTokens[key] = sharedCancelToken;
    late final Future<SankakuMediaResolution> future;
    future = _executeQueuedRefresh(
      key: key,
      cancelToken: sharedCancelToken,
    ).whenComplete(() {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
        _sharedCancelTokens.remove(key);
      }
    });
    _inFlight[key] = future;
    return _awaitForCaller(key, future, cancelToken);
  }

  /// Handles a CDN image/video load failure (e.g. HTTP 403 Forbidden or 410
  /// Gone for an expired signed Sankaku URL) by performing a bounded on-demand
  /// refresh.
  ///
  /// Allows at most `maxRefreshesPerErrorWindow` (default `1`) refresh per
  /// `(profileId, postId)` within `mediaErrorRetryWindow` so persistent CDN
  /// failures cannot cause an infinite refresh loop.
  Future<SankakuMediaResolution> resolveAfterMediaLoadError({
    required int profileId,
    required String postId,
    int? httpStatusCode,
    MediaVariant preferredVariant = MediaVariant.thumbnail,
    Bookmark? bookmark,
    CancelToken? cancelToken,
  }) async {
    final normalizedPostId = postId.trim();
    final key = _ProfilePostKey(profileId, normalizedPostId);
    _pruneExpiredWindows(_now().toUtc());
    if (cancelToken?.isCancelled ?? false) return _cancelled(key);

    // If a refresh is already in flight for this post, share it instead of
    // consuming another retry budget slot.
    final existingInFlight = _inFlight[key];
    if (existingInFlight != null) {
      return _awaitForCaller(key, existingInFlight, cancelToken);
    }

    final isExpiryRelatedError = httpStatusCode == null ||
        httpStatusCode == 403 ||
        httpStatusCode == 404 ||
        httpStatusCode == 410;

    if (!isExpiryRelatedError) {
      return SankakuMediaResolution(
        profileId: profileId,
        postId: normalizedPostId,
        status: SankakuMediaResolutionStatus.networkError,
        errorMessage: 'Media load failed with HTTP $httpStatusCode',
      );
    }

    final nowUtc = _now().toUtc();
    final window = _errorRetryWindows[key];
    if (window == null ||
        nowUtc.difference(window.windowStart) >= _mediaErrorRetryWindow) {
      _errorRetryWindows[key] = _ErrorRetryWindow(
        windowStart: nowUtc,
        attempts: 1,
      );
    } else if (window.attempts >= _maxRefreshesPerErrorWindow) {
      return SankakuMediaResolution(
        profileId: profileId,
        postId: normalizedPostId,
        status: SankakuMediaResolutionStatus.retryLimitReached,
        errorMessage: 'Media refresh retry limit reached for current window',
      );
    } else {
      window.attempts += 1;
    }

    _memoryCache.remove(key);
    return resolveBookmarkMedia(
      profileId: profileId,
      postId: normalizedPostId,
      preferredVariant: preferredVariant,
      bookmark: bookmark,
      forceRefresh: true,
      cancelToken: cancelToken,
    );
  }

  /// Resets the CDN error retry budget for `(profileId, postId)` (e.g. when
  /// the user explicitly taps "Retry").
  void resetErrorRetryWindow({
    required int profileId,
    required String postId,
  }) {
    _errorRetryWindows.remove(_ProfilePostKey(profileId, postId.trim()));
  }

  /// Clears all in-memory cached URL entries (SQLite bookmarks are untouched).
  void clearMemoryCache() {
    _memoryCache.clear();
  }

  /// Clears any active rate-limit cooldown for [profileId].
  void clearRateLimitCooldown(int profileId) {
    _rateLimitUntilByProfile.remove(profileId);
  }

  /// Drops transient state for a deleted/switched profile. Outstanding shared
  /// refreshes are cancelled so they cannot repopulate its in-memory state.
  void clearProfileState(int profileId) {
    _memoryCache.removeWhere((key, _) => key.profileId == profileId);
    _errorRetryWindows.removeWhere((key, _) => key.profileId == profileId);
    _rateLimitUntilByProfile.remove(profileId);
    final keys = _sharedCancelTokens.keys
        .where((key) => key.profileId == profileId)
        .toList();
    for (final key in keys) {
      _sharedCancelTokens.remove(key)!.cancel();
      _inFlight.remove(key);
    }
  }

  void _cacheMedia(_ProfilePostKey key, _CachedMediaEntry entry) {
    _memoryCache.remove(key);
    _memoryCache[key] = entry;
    while (_memoryCache.length > _maxMemoryCacheEntries) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
  }

  void _pruneExpiredWindows(DateTime nowUtc) {
    _errorRetryWindows.removeWhere((_, window) =>
        nowUtc.difference(window.windowStart) >= _mediaErrorRetryWindow);
    _rateLimitUntilByProfile.removeWhere((_, until) => !until.isAfter(nowUtc));
  }

  SankakuMediaResolution _cancelled(_ProfilePostKey key) =>
      SankakuMediaResolution(
        profileId: key.profileId,
        postId: key.postId,
        status: SankakuMediaResolutionStatus.networkError,
        errorMessage: 'Media refresh cancelled',
      );

  Future<SankakuMediaResolution> _awaitForCaller(
    _ProfilePostKey key,
    Future<SankakuMediaResolution> shared,
    CancelToken? cancelToken,
  ) {
    if (cancelToken == null) return shared;
    if (cancelToken.isCancelled) return Future.value(_cancelled(key));
    return Future.any(<Future<SankakuMediaResolution>>[
      shared,
      cancelToken.whenCancel.then((_) => _cancelled(key)),
    ]);
  }

  // --- Internal Queue & Refresh Execution ---

  Future<SankakuMediaResolution> _executeQueuedRefresh({
    required _ProfilePostKey key,
    required CancelToken cancelToken,
  }) async {
    await _limiter.acquire();
    try {
      if (cancelToken.isCancelled) return _cancelled(key);
      final nowUtc = _now().toUtc();
      _pruneExpiredWindows(nowUtc);
      final activeCooldown = _remainingRateLimitCooldown(key.profileId, nowUtc);
      if (activeCooldown != null) {
        return SankakuMediaResolution(
          profileId: key.profileId,
          postId: key.postId,
          status: SankakuMediaResolutionStatus.rateLimited,
          retryAfter: activeCooldown,
          errorMessage: 'Rate limit cooldown active',
        );
      }

      final adapter = await _adapterResolver(key.profileId);
      if (cancelToken.isCancelled) return _cancelled(key);
      final refreshed = await adapter.refreshPostMedia(
        key.postId,
        cancelToken: cancelToken,
      );
      if (cancelToken.isCancelled) return _cancelled(key);

      final hasAnyUrl = _firstNonEmpty(
            refreshed.thumbnailUrl,
            refreshed.sampleUrl,
            refreshed.originalUrl,
          ) !=
          null;

      if (refreshed.requiresAuth && !hasAnyUrl) {
        _memoryCache.remove(key);
        return SankakuMediaResolution(
          profileId: key.profileId,
          postId: key.postId,
          status: SankakuMediaResolutionStatus.authRequired,
          errorMessage: 'Authentication required to view post',
        );
      }

      if (refreshed.isDeleted || !hasAnyUrl) {
        _memoryCache.remove(key);
        return SankakuMediaResolution(
          profileId: key.profileId,
          postId: key.postId,
          status: SankakuMediaResolutionStatus.deletedOrUnavailable,
          errorMessage: refreshed.isDeleted
              ? 'Post deleted on remote server'
              : 'No media URLs available for post',
        );
      }

      // Persist fresh URLs in-place on the existing `(profileId, postId)` row
      // without ever duplicating or deleting the bookmark.
      await _bookmarksDao.updateCachedUrls(
        profileId: key.profileId,
        postId: key.postId,
        sourceUrl: refreshed.sourceUrl,
        thumbnailUrl: refreshed.thumbnailUrl,
        sampleUrl: refreshed.sampleUrl,
        originalUrl: refreshed.originalUrl,
      );
      if (cancelToken.isCancelled) return _cancelled(key);

      final expiresAt = refreshed.expiresAt ??
          earliestSignedUrlExpiry(<String?>[
            refreshed.thumbnailUrl,
            refreshed.sampleUrl,
            refreshed.originalUrl,
          ]);

      _cacheMedia(
          key,
          _CachedMediaEntry(
            sourceUrl: refreshed.sourceUrl,
            thumbnailUrl: refreshed.thumbnailUrl,
            sampleUrl: refreshed.sampleUrl,
            originalUrl: refreshed.originalUrl,
            expiresAt: expiresAt,
            cachedAt: _now().toUtc(),
          ));

      return SankakuMediaResolution(
        profileId: key.profileId,
        postId: key.postId,
        status: SankakuMediaResolutionStatus.refreshed,
        sourceUrl: refreshed.sourceUrl,
        thumbnailUrl: refreshed.thumbnailUrl,
        sampleUrl: refreshed.sampleUrl,
        originalUrl: refreshed.originalUrl,
        expiresAt: expiresAt,
        fromCache: false,
      );
    } on KitsuNetworkException catch (e) {
      if (cancelToken.isCancelled) return _cancelled(key);
      return _mapNetworkException(key, e);
    } catch (_) {
      return SankakuMediaResolution(
        profileId: key.profileId,
        postId: key.postId,
        status: SankakuMediaResolutionStatus.networkError,
        errorMessage: 'Failed to refresh media URLs',
      );
    } finally {
      _limiter.release();
    }
  }

  SankakuMediaResolution _mapNetworkException(
    _ProfilePostKey key,
    KitsuNetworkException e,
  ) {
    switch (e.code) {
      case NetworkErrorCode.unauthorized:
      case NetworkErrorCode.expiredToken:
      case NetworkErrorCode.forbidden:
        return SankakuMediaResolution(
          profileId: key.profileId,
          postId: key.postId,
          status: SankakuMediaResolutionStatus.authRequired,
          errorMessage: e.message ?? 'Authentication required',
        );
      case NetworkErrorCode.rateLimited:
        _pruneExpiredWindows(_now().toUtc());
        final cooldown = (e.retryAfter != null && e.retryAfter! > Duration.zero)
            ? e.retryAfter!
            : _defaultRateLimitCooldown;
        _rateLimitUntilByProfile[key.profileId] = _now().toUtc().add(cooldown);
        return SankakuMediaResolution(
          profileId: key.profileId,
          postId: key.postId,
          status: SankakuMediaResolutionStatus.rateLimited,
          retryAfter: cooldown,
          errorMessage: e.message ?? 'Rate limit exceeded',
        );
      case NetworkErrorCode.notFound:
      case NetworkErrorCode.postDeleted:
      case NetworkErrorCode.mediaUnavailable:
        _memoryCache.remove(key);
        return SankakuMediaResolution(
          profileId: key.profileId,
          postId: key.postId,
          status: SankakuMediaResolutionStatus.deletedOrUnavailable,
          errorMessage: e.message ?? 'Post deleted or unavailable',
        );
      case NetworkErrorCode.offline:
      case NetworkErrorCode.timeout:
      case NetworkErrorCode.serverUnavailable:
      case NetworkErrorCode.invalidResponse:
      case NetworkErrorCode.cancelled:
      case NetworkErrorCode.unknown:
        return SankakuMediaResolution(
          profileId: key.profileId,
          postId: key.postId,
          status: SankakuMediaResolutionStatus.networkError,
          errorMessage: e.message ?? 'Network error while refreshing media',
        );
    }
  }

  Duration? _remainingRateLimitCooldown(int profileId, DateTime nowUtc) {
    final until = _rateLimitUntilByProfile[profileId];
    if (until == null) return null;
    final remaining = until.difference(nowUtc);
    if (remaining <= Duration.zero) {
      _rateLimitUntilByProfile.remove(profileId);
      return null;
    }
    return remaining;
  }

  bool _isEntryExpiredForVariant(
    _CachedMediaEntry entry,
    MediaVariant variant,
    DateTime nowUtc,
  ) {
    final url = _selectVariantUrl(
      variant: variant,
      thumbnailUrl: entry.thumbnailUrl,
      sampleUrl: entry.sampleUrl,
      originalUrl: entry.originalUrl,
    );
    if (url == null) return true;

    final parsedExpiry = parseSignedUrlExpiry(url) ?? entry.expiresAt;
    if (parsedExpiry != null) {
      return !parsedExpiry.isAfter(nowUtc.add(_expirySafetyMargin));
    }

    return nowUtc.difference(entry.cachedAt) >= _memoryCacheFallbackTtl;
  }
}

bool _isUrlExpiredOrExpiringHelper(
  String? url, {
  required Duration safetyMargin,
  DateTime? now,
}) =>
    isUrlExpiredOrExpiring(
      url,
      safetyMargin: safetyMargin,
      now: now,
    );

String? _selectVariantUrl({
  required MediaVariant variant,
  required String? thumbnailUrl,
  required String? sampleUrl,
  required String? originalUrl,
}) {
  switch (variant) {
    case MediaVariant.thumbnail:
      return _firstNonEmpty(thumbnailUrl, sampleUrl, originalUrl);
    case MediaVariant.sample:
      return _firstNonEmpty(sampleUrl, originalUrl, thumbnailUrl);
    case MediaVariant.original:
      return _firstNonEmpty(originalUrl, sampleUrl, thumbnailUrl);
  }
}

String? _firstNonEmpty(String? a, String? b, String? c) {
  if (a != null && a.trim().isNotEmpty) return a;
  if (b != null && b.trim().isNotEmpty) return b;
  if (c != null && c.trim().isNotEmpty) return c;
  return null;
}

@immutable
class _ProfilePostKey {
  const _ProfilePostKey(this.profileId, this.postId);

  final int profileId;
  final String postId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _ProfilePostKey &&
          other.profileId == profileId &&
          other.postId == postId;

  @override
  int get hashCode => Object.hash(profileId, postId);
}

class _CachedMediaEntry {
  const _CachedMediaEntry({
    required this.sourceUrl,
    required this.thumbnailUrl,
    required this.sampleUrl,
    required this.originalUrl,
    required this.expiresAt,
    required this.cachedAt,
  });

  final String? sourceUrl;
  final String? thumbnailUrl;
  final String? sampleUrl;
  final String? originalUrl;
  final DateTime? expiresAt;
  final DateTime cachedAt;
}

class _ErrorRetryWindow {
  _ErrorRetryWindow({
    required this.windowStart,
    required this.attempts,
  });

  final DateTime windowStart;
  int attempts;
}

class _BoundedConcurrencyQueue {
  _BoundedConcurrencyQueue(this._maxConcurrent);

  final int _maxConcurrent;
  int _active = 0;
  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();

  Future<void> acquire() {
    if (_active < _maxConcurrent) {
      _active += 1;
      return Future<void>.value();
    }
    final completer = Completer<void>();
    _waiters.addLast(completer);
    return completer.future;
  }

  void release() {
    if (_waiters.isNotEmpty) {
      final next = _waiters.removeFirst();
      next.complete();
      return;
    }
    if (_active > 0) {
      _active -= 1;
    }
  }
}
