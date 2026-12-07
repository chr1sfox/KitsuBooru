import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/booru/booru.dart';

/// Parsed pre-existing `id:` constraints extracted from a user's Gelbooru
/// search query.
///
/// All bounds are normalized to half-open integer intervals:
/// `[inclusiveLowerBound, exclusiveUpperBound)`.
@immutable
class GelbooruIdConstraints {
  const GelbooruIdConstraints({
    this.exactId,
    this.inclusiveLowerBound,
    this.exclusiveUpperBound,
    this.hasImpossibleRange = false,
  });

  /// Present when the user requested a single exact post (e.g. `id:12345`).
  final int? exactId;

  /// Smallest allowed post ID (inclusive), derived from `id:>M` (`M + 1`),
  /// `id:>=M` (`M`), or `id:M..N` (`M`).
  final int? inclusiveLowerBound;

  /// Upper bound on post ID (exclusive), derived from `id:<N` (`N`),
  /// `id:<=N` (`N + 1`), or `id:M..N` (`N + 1`).
  final int? exclusiveUpperBound;

  /// `true` when conflicting user `id:` tags leave zero possible IDs
  /// (e.g. `id:>500 id:<500` or `id:10 id:20`).
  final bool hasImpossibleRange;

  /// Whether further descending cursor pagination is impossible by definition.
  bool get preventsFurtherPagination => exactId != null || hasImpossibleRange;

  /// Whether a candidate descending cursor (`id:<candidateCursor`) can still
  /// yield at least one post satisfying the user's lower bound.
  bool canCursorAdvanceTo(int candidateCursor) {
    if (preventsFurtherPagination) return false;
    if (candidateCursor <= 1) return false;
    final lower = inclusiveLowerBound;
    if (lower != null && candidateCursor <= lower) {
      return false;
    }
    return true;
  }

  /// Effective exclusive upper bound obtained by tightening the user's
  /// existing upper bound (if any) with [cursor].
  int effectiveUpperBoundForCursor(int cursor) {
    final existingUpper = exclusiveUpperBound;
    if (existingUpper == null) return cursor;
    return cursor < existingUpper ? cursor : existingUpper;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GelbooruIdConstraints &&
        other.exactId == exactId &&
        other.inclusiveLowerBound == inclusiveLowerBound &&
        other.exclusiveUpperBound == exclusiveUpperBound &&
        other.hasImpossibleRange == hasImpossibleRange;
  }

  @override
  int get hashCode => Object.hash(
        exactId,
        inclusiveLowerBound,
        exclusiveUpperBound,
        hasImpossibleRange,
      );
}

/// Planned wire-level Gelbooru query parameters for a single page request.
@immutable
class GelbooruPagePlan {
  const GelbooruPagePlan({
    required this.usesCursorMode,
    required this.pid,
    required this.tags,
    required this.constraints,
    this.appliedCursor,
    this.skipNetworkFetch = false,
  });

  /// `true` when using `id:<cursor` + constant `pid=0`; `false` when using
  /// fallback offset `pid` pagination.
  final bool usesCursorMode;

  /// 0-based `pid` query parameter sent to Gelbooru (`0` in cursor mode).
  final int pid;

  /// Final raw Booru tags to send in the `tags` query parameter.
  final List<String> tags;

  /// Parsed pre-existing `id:` constraints from the original query.
  final GelbooruIdConstraints constraints;

  /// Active descending exclusive upper bound (`id:<appliedCursor`), if any.
  final int? appliedCursor;

  /// `true` when constraints prove no further results can exist without even
  /// issuing a network request.
  final bool skipNetworkFetch;
}

/// Outcome of processing a single raw page through [GelbooruCursorPaginator].
@immutable
class GelbooruCursorPageOutcome {
  const GelbooruCursorPageOutcome({
    required this.visiblePosts,
    required this.rawPostCount,
    required this.hiddenCount,
    required this.duplicateCount,
    required this.rawMinPostId,
    required this.nextCursor,
    required this.hasMore,
    this.reachedEnd = false,
    this.stoppedByLoopGuard = false,
    this.stoppedByEmptyPageLimit = false,
  });

  /// Deduplicated posts that survived the optional local filter (e.g.
  /// blacklist).
  final List<BooruPost> visiblePosts;

  /// Raw count of posts returned by the server BEFORE deduplication or local
  /// filtering.
  final int rawPostCount;

  /// Number of unique posts hidden by the local filter on this page.
  final int hiddenCount;

  /// Number of posts dropped as duplicates of previously seen post IDs.
  final int duplicateCount;

  /// Minimum numeric post ID observed in the RAW unfiltered server response.
  final int? rawMinPostId;

  /// Next descending cursor (`id:<nextCursor`) if cursor mode can continue.
  final int? nextCursor;

  /// Whether another page can be fetched.
  final bool hasMore;

  /// Whether the feed reached its natural end (empty/short raw page or lower
  /// bound reached).
  final bool reachedEnd;

  /// Whether pagination halted because the server returned a non-advancing
  /// cursor (preventing an infinite loop).
  final bool stoppedByLoopGuard;

  /// Whether pagination paused/stopped after reaching
  /// [GelbooruCursorPaginator.maxConsecutiveEmptyFilteredPages].
  final bool stoppedByEmptyPageLimit;
}

/// Stable descending ID-cursor paginator for Gelbooru 0.2.5 and Gelbooru V2
/// (Rule34) — implements the mandatory Gelbooru pagination fix (Spec §8).
///
/// Key guarantees:
/// 1. Keeps `pid=0` constant across all cursor pages while injecting
///    `id:<rawMinPostId` to bypass Gelbooru's ~900-post `pid` offset ceiling.
/// 2. Computes `rawMinPostId` strictly BEFORE local blacklist filtering, so
///    even 100%-blacklisted pages advance cleanly without skipping or stalling.
/// 3. Respects pre-existing `id:<N`, `id:<=N`, `id:>M`, `id:>=M`, `id:M..N`,
///    and `id:X` constraints without emitting conflicting duplicate tags.
/// 4. Enforces strict monotonic cursor progress (`nextCursor < previousCursor`)
///    and deduplicates seen post IDs to guard against infinite loops.
/// 5. Automatically falls back to standard 0-based `pid` pagination for
///    non-newest sorts (`score`, `oldest`, `random`) or explicit `sort:` /
///    `order:` metatags.
class GelbooruCursorPaginator {
  GelbooruCursorPaginator({
    List<String> baseTags = const <String>[],
    this.limit = 40,
    this.sortOrder = PostSortOrder.newest,
    this.ratingFilter,
    this.maxConsecutiveEmptyFilteredPages = 10,
  })  : assert(limit > 0, 'limit must be positive'),
        assert(
          maxConsecutiveEmptyFilteredPages > 0,
          'maxConsecutiveEmptyFilteredPages must be positive',
        ),
        baseTags = List<String>.unmodifiable(
          baseTags.map((t) => t.trim()).where((t) => t.isNotEmpty),
        ),
        constraints = analyzeIdConstraints(baseTags),
        usesCursorMode = isCursorCompatible(
          tags: baseTags,
          sortOrder: sortOrder,
        ) {
    if (constraints.hasImpossibleRange) {
      _hasMore = false;
    }
  }

  /// Original user search tags (raw, never translated).
  final List<String> baseTags;

  /// Requested page size per API call.
  final int limit;

  /// Requested feed sort order.
  final PostSortOrder sortOrder;

  /// Optional rating filter applied to requests.
  final PostRating? ratingFilter;

  /// Maximum consecutive fully-blacklisted raw pages allowed before signalling
  /// [GelbooruCursorPageOutcome.stoppedByEmptyPageLimit].
  final int maxConsecutiveEmptyFilteredPages;

  /// Parsed `id:` constraints from [baseTags].
  final GelbooruIdConstraints constraints;

  /// Whether this session uses `id:<cursor` + `pid=0` (`true`) or fallback
  /// offset `pid` pagination (`false`).
  final bool usesCursorMode;

  final Set<int> _seenNumericIds = <int>{};
  final Set<String> _seenStringIds = <String>{};

  int? _currentCursor;
  int _nextPage = 1;
  bool _hasMore = true;
  int _fetchedRawPostCount = 0;
  int _consecutiveEmptyFilteredPages = 0;

  /// Last descending cursor (`rawMinPostId`) observed, or `null` before page 1.
  int? get currentCursor => _currentCursor;

  /// Next 1-based page index (used in `pid` fallback mode).
  int get nextPage => _nextPage;

  /// Whether another page may be requested.
  bool get hasMore => _hasMore;

  /// Unmodifiable snapshot of all numeric post IDs seen so far.
  Set<int> get seenPostIds => Set<int>.unmodifiable(_seenNumericIds);

  /// Total raw posts returned by the server across all consumed pages.
  int get fetchedRawPostCount => _fetchedRawPostCount;

  /// Current streak of consecutive raw pages where local filtering hid 100%
  /// of posts.
  int get consecutiveEmptyFilteredPages => _consecutiveEmptyFilteredPages;

  static final RegExp _sortOrOrderTagPattern = RegExp(
    r'^-?(?:sort|order):',
    caseSensitive: false,
  );

  static final RegExp _idRangePattern = RegExp(
    r'^id:(\d*)\.\.(\d*)$',
    caseSensitive: false,
  );

  static final RegExp _idComparePattern = RegExp(
    r'^id:(<=|>=|<|>)(\d+)$',
    caseSensitive: false,
  );

  static final RegExp _idExactPattern = RegExp(
    r'^id:(\d+)$',
    caseSensitive: false,
  );

  /// Returns `true` when descending `id:<cursor` pagination is safe for
  /// [tags] and [sortOrder].
  static bool isCursorCompatible({
    required List<String> tags,
    required PostSortOrder sortOrder,
  }) {
    if (sortOrder != PostSortOrder.newest) {
      return false;
    }
    for (final rawTag in tags) {
      final trimmed = rawTag.trim();
      if (_sortOrOrderTagPattern.hasMatch(trimmed)) {
        return false;
      }
    }
    return true;
  }

  /// Parses all positive `id:` constraints present in [tags].
  static GelbooruIdConstraints analyzeIdConstraints(List<String> tags) {
    int? exactId;
    int? inclusiveLower;
    int? exclusiveUpper;
    var impossible = false;

    void tightenLower(int candidate) {
      if (inclusiveLower == null || candidate > inclusiveLower!) {
        inclusiveLower = candidate;
      }
    }

    void tightenUpper(int candidate) {
      if (exclusiveUpper == null || candidate < exclusiveUpper!) {
        exclusiveUpper = candidate;
      }
    }

    for (final rawTag in tags) {
      final token = rawTag.trim();
      if (token.isEmpty) continue;

      final exactMatch = _idExactPattern.firstMatch(token);
      if (exactMatch != null) {
        final parsed = int.tryParse(exactMatch.group(1)!);
        if (parsed != null) {
          if (exactId != null && exactId != parsed) {
            impossible = true;
          }
          exactId = parsed;
          tightenLower(parsed);
          tightenUpper(parsed + 1);
        }
        continue;
      }

      final compareMatch = _idComparePattern.firstMatch(token);
      if (compareMatch != null) {
        final op = compareMatch.group(1)!;
        final parsed = int.tryParse(compareMatch.group(2)!);
        if (parsed != null) {
          switch (op) {
            case '<':
              tightenUpper(parsed);
              break;
            case '<=':
              tightenUpper(parsed + 1);
              break;
            case '>':
              tightenLower(parsed + 1);
              break;
            case '>=':
              tightenLower(parsed);
              break;
          }
        }
        continue;
      }

      final rangeMatch = _idRangePattern.firstMatch(token);
      if (rangeMatch != null) {
        final lowStr = rangeMatch.group(1)!;
        final highStr = rangeMatch.group(2)!;
        if (lowStr.isNotEmpty) {
          final low = int.tryParse(lowStr);
          if (low != null) tightenLower(low);
        }
        if (highStr.isNotEmpty) {
          final high = int.tryParse(highStr);
          if (high != null) tightenUpper(high + 1);
        }
      }
    }

    if (inclusiveLower != null &&
        exclusiveUpper != null &&
        inclusiveLower! >= exclusiveUpper!) {
      impossible = true;
    }
    if (exclusiveUpper != null && exclusiveUpper! <= 0) {
      impossible = true;
    }

    return GelbooruIdConstraints(
      exactId: exactId,
      inclusiveLowerBound: inclusiveLower,
      exclusiveUpperBound: exclusiveUpper,
      hasImpossibleRange: impossible,
    );
  }

  /// Computes wire-level `pid` and rewritten `tags` for a single Gelbooru
  /// [FeedPageRequest].
  static GelbooruPagePlan planRequest(FeedPageRequest request) {
    final cleanedTags = request.tags
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final constraints = analyzeIdConstraints(cleanedTags);
    final cursorCompatible = isCursorCompatible(
      tags: cleanedTags,
      sortOrder: request.sortOrder,
    );

    if (!cursorCompatible) {
      return GelbooruPagePlan(
        usesCursorMode: false,
        pid: request.page - 1,
        tags: cleanedTags,
        constraints: constraints,
      );
    }

    final parsedCursor =
        request.cursor != null ? int.tryParse(request.cursor!.trim()) : null;

    if (constraints.hasImpossibleRange) {
      return GelbooruPagePlan(
        usesCursorMode: true,
        pid: 0,
        tags: cleanedTags,
        constraints: constraints,
        skipNetworkFetch: true,
      );
    }

    // Initial page (no cursor yet): keep pid=0 and original tags untouched.
    if (parsedCursor == null) {
      return GelbooruPagePlan(
        usesCursorMode: true,
        pid: 0,
        tags: cleanedTags,
        constraints: constraints,
      );
    }

    // Continuation page with a cursor: check whether cursor can yield any IDs.
    if (!constraints.canCursorAdvanceTo(parsedCursor)) {
      return GelbooruPagePlan(
        usesCursorMode: true,
        pid: 0,
        tags: cleanedTags,
        constraints: constraints,
        appliedCursor: parsedCursor,
        skipNetworkFetch: true,
      );
    }

    final tightenedUpper =
        constraints.effectiveUpperBoundForCursor(parsedCursor);
    if (constraints.inclusiveLowerBound != null &&
        tightenedUpper <= constraints.inclusiveLowerBound!) {
      return GelbooruPagePlan(
        usesCursorMode: true,
        pid: 0,
        tags: cleanedTags,
        constraints: constraints,
        appliedCursor: tightenedUpper,
        skipNetworkFetch: true,
      );
    }

    final rewrittenTags = _rewriteTagsWithUpperBound(
      cleanedTags,
      exclusiveUpperBound: tightenedUpper,
      constraints: constraints,
    );

    return GelbooruPagePlan(
      usesCursorMode: true,
      pid: 0,
      tags: rewrittenTags,
      constraints: constraints,
      appliedCursor: tightenedUpper,
    );
  }

  /// Rewrites [tags] so that the effective exclusive upper bound is
  /// [exclusiveUpperBound], preserving the intersected
  /// [constraints.inclusiveLowerBound] and tightening any pre-existing `id:<N`,
  /// `id:<=N`, or `id:M..N` constraint without emitting conflicting duplicate
  /// `id:` tags.
  static List<String> _rewriteTagsWithUpperBound(
    List<String> tags, {
    required int exclusiveUpperBound,
    required GelbooruIdConstraints constraints,
  }) {
    final hasLowerBoundedRangeTag = tags.any((tag) {
      final m = _idRangePattern.firstMatch(tag);
      return m != null && m.group(1)!.isNotEmpty;
    });

    final result = <String>[];
    var boundEmitted = false;

    if (hasLowerBoundedRangeTag && constraints.inclusiveLowerBound != null) {
      final unifiedRange =
          'id:${constraints.inclusiveLowerBound}..${exclusiveUpperBound - 1}';
      for (final tag in tags) {
        final isRange = _idRangePattern.hasMatch(tag);
        final isCompare = _idComparePattern.hasMatch(tag);
        if (isRange || isCompare) {
          if (!boundEmitted) {
            result.add(unifiedRange);
            boundEmitted = true;
          }
          continue;
        }
        result.add(tag);
      }
      if (!boundEmitted) {
        result.add(unifiedRange);
      }
      return result;
    }

    for (final tag in tags) {
      final rangeMatch = _idRangePattern.firstMatch(tag);
      if (rangeMatch != null) {
        // Open lower range `id:..N` becomes `id:<exclusiveUpperBound`.
        if (!boundEmitted) {
          result.add('id:<$exclusiveUpperBound');
          boundEmitted = true;
        }
        continue;
      }

      final compareMatch = _idComparePattern.firstMatch(tag);
      if (compareMatch != null) {
        final op = compareMatch.group(1)!;
        if (op == '<' || op == '<=') {
          if (!boundEmitted) {
            result.add('id:<$exclusiveUpperBound');
            boundEmitted = true;
          }
          continue;
        }
      }

      result.add(tag);
    }

    if (!boundEmitted) {
      result.add('id:<$exclusiveUpperBound');
    }

    return result;
  }

  /// Computes the minimum positive numeric post ID from a raw list of posts.
  static int? computeRawMinPostId(List<BooruPost> rawPosts) {
    int? minId;
    for (final post in rawPosts) {
      final id = post.numericId ?? int.tryParse(post.postId);
      if (id == null || id <= 0) continue;
      if (minId == null || id < minId) {
        minId = id;
      }
    }
    return minId;
  }

  /// Builds the next [FeedPageRequest] for this pagination session.
  FeedPageRequest nextRequest({CancelToken? cancelToken}) {
    if (usesCursorMode) {
      return FeedPageRequest(
        tags: baseTags,
        page: 1,
        cursor: _currentCursor?.toString(),
        limit: limit,
        sortOrder: sortOrder,
        ratingFilter: ratingFilter,
        cancelToken: cancelToken,
      );
    }
    return FeedPageRequest(
      tags: baseTags,
      page: _nextPage,
      cursor: null,
      limit: limit,
      sortOrder: sortOrder,
      ratingFilter: ratingFilter,
      cancelToken: cancelToken,
    );
  }

  /// Consumes a raw [FeedPageResult] returned by the adapter, advancing cursor
  /// state BEFORE applying the optional local [filter] (e.g. blacklist).
  ///
  /// [filter] should return `true` to keep a post visible and `false` to hide
  /// it.
  GelbooruCursorPageOutcome consumePage(
    FeedPageResult rawPage, {
    bool Function(BooruPost post)? filter,
  }) {
    final rawCount = rawPage.rawPostCount;
    _fetchedRawPostCount += rawCount;

    final rawMinId =
        rawPage.rawMinPostId ?? computeRawMinPostId(rawPage.posts);

    // Deduplicate while preserving server order.
    final uniquePosts = <BooruPost>[];
    var duplicateCount = 0;
    for (final post in rawPage.posts) {
      final numericId = post.numericId ?? int.tryParse(post.postId);
      if (numericId != null) {
        if (_seenNumericIds.add(numericId)) {
          uniquePosts.add(post);
        } else {
          duplicateCount++;
        }
      } else {
        if (_seenStringIds.add(post.postId)) {
          uniquePosts.add(post);
        } else {
          duplicateCount++;
        }
      }
    }

    // Apply optional local filter (e.g. blacklist) AFTER capturing rawMinId.
    final visiblePosts = <BooruPost>[];
    var hiddenCount = 0;
    for (final post in uniquePosts) {
      if (filter == null || filter(post)) {
        visiblePosts.add(post);
      } else {
        hiddenCount++;
      }
    }

    // Fallback `pid` pagination mode.
    if (!usesCursorMode) {
      final reachedEnd = rawCount == 0 || rawCount < limit || !rawPage.hasMore;
      if (reachedEnd) {
        _hasMore = false;
      } else {
        _nextPage = rawPage.nextPage ?? (_nextPage + 1);
      }
      final stoppedByEmptyLimit = _updateEmptyPageStreak(
        rawCount: rawCount,
        visibleCount: visiblePosts.length,
        canContinue: _hasMore,
      );
      if (stoppedByEmptyLimit) {
        _hasMore = false;
      }
      return GelbooruCursorPageOutcome(
        visiblePosts: visiblePosts,
        rawPostCount: rawCount,
        hiddenCount: hiddenCount,
        duplicateCount: duplicateCount,
        rawMinPostId: rawMinId,
        nextCursor: null,
        hasMore: _hasMore,
        reachedEnd: reachedEnd,
        stoppedByEmptyPageLimit: stoppedByEmptyLimit,
      );
    }

    // Cursor pagination mode:
    // 1. Exact ID or impossible user constraints -> never paginate further.
    if (constraints.preventsFurtherPagination) {
      _hasMore = false;
      return GelbooruCursorPageOutcome(
        visiblePosts: visiblePosts,
        rawPostCount: rawCount,
        hiddenCount: hiddenCount,
        duplicateCount: duplicateCount,
        rawMinPostId: rawMinId,
        nextCursor: null,
        hasMore: false,
        reachedEnd: true,
      );
    }

    // 2. Empty raw API response -> true end of feed.
    if (rawCount == 0 || rawMinId == null) {
      _hasMore = false;
      return GelbooruCursorPageOutcome(
        visiblePosts: visiblePosts,
        rawPostCount: rawCount,
        hiddenCount: hiddenCount,
        duplicateCount: duplicateCount,
        rawMinPostId: rawMinId,
        nextCursor: null,
        hasMore: false,
        reachedEnd: true,
      );
    }

    // 3. Monotonic progress / loop guard: cursor MUST strictly decrease.
    final previousCursor = _currentCursor;
    if (previousCursor != null && rawMinId >= previousCursor) {
      _hasMore = false;
      return GelbooruCursorPageOutcome(
        visiblePosts: visiblePosts,
        rawPostCount: rawCount,
        hiddenCount: hiddenCount,
        duplicateCount: duplicateCount,
        rawMinPostId: rawMinId,
        nextCursor: null,
        hasMore: false,
        stoppedByLoopGuard: true,
      );
    }

    // Advance cursor from the UNFILTERED raw response.
    _currentCursor = rawMinId;

    // 4. Only lower bound exhaustion ends a non-empty, advancing page.
    // Deleted/hidden server posts can leave short pages with older posts ahead.
    final lowerBoundExhausted = !constraints.canCursorAdvanceTo(rawMinId);
    final reachedEnd = lowerBoundExhausted;

    if (reachedEnd) {
      _hasMore = false;
      return GelbooruCursorPageOutcome(
        visiblePosts: visiblePosts,
        rawPostCount: rawCount,
        hiddenCount: hiddenCount,
        duplicateCount: duplicateCount,
        rawMinPostId: rawMinId,
        nextCursor: null,
        hasMore: false,
        reachedEnd: true,
      );
    }

    // 5. Check consecutive 100%-blacklisted page guard.
    final stoppedByEmptyLimit = _updateEmptyPageStreak(
      rawCount: rawCount,
      visibleCount: visiblePosts.length,
      canContinue: true,
    );
    if (stoppedByEmptyLimit) {
      _hasMore = false;
      return GelbooruCursorPageOutcome(
        visiblePosts: visiblePosts,
        rawPostCount: rawCount,
        hiddenCount: hiddenCount,
        duplicateCount: duplicateCount,
        rawMinPostId: rawMinId,
        nextCursor: rawMinId,
        hasMore: false,
        stoppedByEmptyPageLimit: true,
      );
    }

    _hasMore = true;
    return GelbooruCursorPageOutcome(
      visiblePosts: visiblePosts,
      rawPostCount: rawCount,
      hiddenCount: hiddenCount,
      duplicateCount: duplicateCount,
      rawMinPostId: rawMinId,
      nextCursor: rawMinId,
      hasMore: true,
    );
  }

  /// Convenience helper that fetches the next page from [adapter] and consumes
  /// it into this paginator session.
  Future<GelbooruCursorPageOutcome> fetchNextPage(
    BooruAdapter adapter, {
    bool Function(BooruPost post)? filter,
    CancelToken? cancelToken,
  }) async {
    if (!_hasMore) {
      return GelbooruCursorPageOutcome(
        visiblePosts: const <BooruPost>[],
        rawPostCount: 0,
        hiddenCount: 0,
        duplicateCount: 0,
        rawMinPostId: _currentCursor,
        nextCursor: null,
        hasMore: false,
        reachedEnd: true,
      );
    }
    final request = nextRequest(cancelToken: cancelToken);
    final rawPage = await adapter.fetchPosts(request);
    return consumePage(rawPage, filter: filter);
  }

  bool _updateEmptyPageStreak({
    required int rawCount,
    required int visibleCount,
    required bool canContinue,
  }) {
    if (!canContinue) {
      return false;
    }
    if (rawCount > 0 && visibleCount == 0) {
      _consecutiveEmptyFilteredPages++;
      return _consecutiveEmptyFilteredPages >= maxConsecutiveEmptyFilteredPages;
    }
    _consecutiveEmptyFilteredPages = 0;
    return false;
  }
}
