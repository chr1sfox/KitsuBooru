import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru.dart';
import '../../../core/database/daos/feed_sessions_dao.dart';
import '../../../core/database/database.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/network/network_exception.dart';
import '../../booru_adapters/gelbooru/gelbooru_cursor_paginator.dart';
import '../cache/ram_budget_manager.dart';
import '../models/feed_models.dart';
import '../persistence/feed_session_codec.dart';

typedef FeedAdapterResolver = Future<BooruAdapter> Function();

/// Owns the active feed independently from any particular screen/widget.
class FeedController extends StateNotifier<FeedState> {
  FeedController({
    required int profileId,
    required FeedAdapterResolver adapterResolver,
    required FeedSessionsDao sessionsDao,
    FeedPostFilter? postFilter,
    this.rawQuery,
    int Function()? retentionLimit,
    this.ramBudget = const RamBudgetConfig(),
    this.pageSize = 40,
    this.maxAutoSkipPages = 5,
  })  : _retentionLimit = retentionLimit,
        _adapterResolver = adapterResolver,
        _sessionsDao = sessionsDao,
        _postFilter = postFilter ?? FeedFilterResult.allVisible,
        _sessionCodec = FeedSessionCodec(config: ramBudget),
        super(FeedState(profileId: profileId));

  final FeedAdapterResolver _adapterResolver;
  final String? Function()? rawQuery;
  final int Function()? _retentionLimit;
  int? get retainedPostLimit => _retentionLimit?.call();
  final FeedSessionsDao _sessionsDao;
  final FeedPostFilter _postFilter;
  final RamBudgetConfig ramBudget;
  final FeedSessionCodec _sessionCodec;
  final int pageSize;
  final int maxAutoSkipPages;

  BooruAdapter? _adapter;
  BooruAdapter? _adapterOverride;
  CancelToken? _activeCancelToken;
  GelbooruCursorPaginator? _gelbooruPaginator;
  bool _disposed = false;
  int _trimmedFrontCount = 0;
  int _trimRevision = 0;

  /// Total number of leading posts explicitly trimmed in the current feed
  /// session. Resets on `loadInitial`, `search`, `refresh`, `switchProfile`,
  /// and `restoreSession`.
  int get trimmedFrontCount => _trimmedFrontCount;

  /// Monotonic counter incremented whenever leading posts are explicitly
  /// trimmed via [trimRetainedPosts].
  int get trimRevision => _trimRevision;

  @override
  void dispose() {
    _disposed = true;
    _activeCancelToken?.cancel('Feed controller disposed');
    super.dispose();
  }

  /// Replaces the active adapter (for example when profile credentials or
  /// server settings change) and cancels any in-flight request issued with the
  /// previous adapter.
  void replaceAdapter([BooruAdapter? adapter]) {
    if (_disposed) return;
    if (adapter != null && identical(_adapter, adapter)) return;
    final replacingExisting =
        adapter == null || (_adapter != null && !identical(_adapter, adapter));
    if (replacingExisting) {
      _cancelActive('Profile adapter changed');
    }
    _adapterOverride = adapter;
    _adapter = adapter;
    final apiChanged = adapter != null && state.apiType != adapter.apiType;
    if (replacingExisting) {
      state = state.copyWith(
        apiType: adapter?.apiType,
        isLoadingInitial: false,
        isLoadingMore: false,
        isRefreshing: false,
      );
    } else if (apiChanged) {
      state = state.copyWith(apiType: adapter.apiType);
    }
    if (adapter != null && (replacingExisting || apiChanged)) {
      if (apiChanged) {
        _resetPagination();
      } else {
        _resetPagination(
          restoreCursor: state.nextCursor,
          restoreNextPage: state.nextPage,
          seedPosts: state.rawPosts,
        );
      }
    }
  }

  Future<void> loadInitial() async {
    _cancelActive('Initial feed load superseded the previous request');
    final previousPaginator = _gelbooruPaginator;
    state = state.copyWith(
      isLoadingInitial: true,
      isLoadingMore: false,
      isRefreshing: false,
      clearError: true,
    );
    final token = _newToken();
    try {
      final adapter = await _ensureAdapter();
      if (!_isCurrent(token)) return;
      state = state.copyWith(apiType: adapter.apiType);
      _resetPagination();
      await _fetchPages(token, replaceExisting: true);
    } catch (error) {
      if (_isCurrent(token)) {
        _gelbooruPaginator = previousPaginator;
        _setError(error, pagination: false);
      }
    } finally {
      if (_isCurrent(token)) {
        state = state.copyWith(isLoadingInitial: false, isRefreshing: false);
      }
    }
  }

  Future<void> search(
    List<String> tags, {
    PostSortOrder? sortOrder,
    PostRating? ratingFilter,
    bool clearRatingFilter = false,
  }) async {
    _cancelActive('Feed query changed');
    _trimmedFrontCount = 0;
    state = state.copyWith(
      queryTags: List.unmodifiable(
          tags.map((tag) => tag.trim()).where((tag) => tag.isNotEmpty)),
      sortOrder: sortOrder,
      ratingFilter: ratingFilter,
      clearRatingFilter: clearRatingFilter,
      rawPosts: const [],
      visiblePosts: const [],
      hiddenPosts: const [],
      uniqueHiddenCount: 0,
      matchesByRuleId: const {},
      selectedPosts: const {},
      hasMore: true,
      nextPage: 1,
      clearNextCursor: true,
      clearAnchorPostId: true,
      scrollOffset: 0,
      autoSkipStoppedByLimit: false,
      stoppedByLoopGuard: false,
    );
    await loadInitial();
  }

  Future<void> setSortOrder(PostSortOrder sortOrder) => search(state.queryTags,
      sortOrder: sortOrder, ratingFilter: state.ratingFilter);

  Future<void> setRatingFilter(PostRating? rating) => search(
        state.queryTags,
        sortOrder: state.sortOrder,
        ratingFilter: rating,
        clearRatingFilter: rating == null,
      );

  Future<void> switchProfile({
    required int profileId,
    required BooruAdapter adapter,
  }) async {
    _cancelActive('Active profile changed');
    _adapter = adapter;
    _adapterOverride = adapter;
    _trimmedFrontCount = 0;
    final row = await _sessionsDao.getSessionForProfile(profileId);
    if (_disposed) return;
    final snapshot = row == null ? null : _sessionCodec.decode(row);
    state = FeedState(
      profileId: profileId,
      apiType: adapter.apiType,
      queryTags: snapshot?.queryTags ?? const [],
      sortOrder: snapshot?.sortOrder ?? PostSortOrder.newest,
      ratingFilter: snapshot?.ratingFilter,
    );
    _resetPagination();
    await loadInitial();
  }

  Future<void> refresh() async {
    _cancelActive('Feed refresh superseded the previous request');
    final previousPaginator = _gelbooruPaginator;
    state = state.copyWith(
      isRefreshing: true,
      isLoadingInitial: false,
      isLoadingMore: false,
      clearError: true,
    );
    final token = _newToken();
    try {
      final adapter = await _ensureAdapter();
      if (!_isCurrent(token)) return;
      if (state.apiType != adapter.apiType) {
        state = state.copyWith(apiType: adapter.apiType);
      }
      _resetPagination();
      await _fetchPages(token, replaceExisting: true);
    } catch (error) {
      if (_isCurrent(token)) {
        _gelbooruPaginator = previousPaginator;
        _setError(error, pagination: false);
      }
    } finally {
      if (_isCurrent(token)) state = state.copyWith(isRefreshing: false);
    }
  }

  /// Concurrent calls collapse into the already-running pagination request.
  Future<void> loadMore() async {
    if (state.isLoadingInitial ||
        state.isLoadingMore ||
        state.isRefreshing ||
        !state.hasMore ||
        _disposed) return;
    _cancelActive('Pagination request superseded');
    state = state.copyWith(isLoadingMore: true, clearError: true);
    final token = _newToken();
    try {
      final adapter = await _ensureAdapter();
      if (!_isCurrent(token)) return;
      state = state.copyWith(apiType: adapter.apiType);
      await _fetchPages(token);
    } catch (error) {
      if (_isCurrent(token)) _setError(error, pagination: true);
    } finally {
      if (_isCurrent(token)) state = state.copyWith(isLoadingMore: false);
    }
  }

  Future<void> retryLoadMore() => loadMore();

  /// Reloads the initial page after an adapter/credential update when the
  /// previous load failed with no visible posts.
  void reloadIfFailedEmpty() {
    if (_disposed) return;
    if (state.rawPosts.isEmpty &&
        state.error != null &&
        !state.isLoadingInitial) {
      unawaited(loadInitial());
    }
  }

  Future<void> updatePostFilter(FeedPostFilter filter) async {
    _runtimePostFilter = filter;
    _reapplyFilters();
  }

  FeedPostFilter? _runtimePostFilter;

  void setHideBookmarked(bool hide) {
    state = state.copyWith(hideBookmarked: hide);
    _reapplyFilters();
  }

  void setHideViewed(bool hide) {
    state = state.copyWith(hideViewed: hide);
    _reapplyFilters();
  }

  void setBookmarkedPostIds(Set<String> ids) {
    state = state.copyWith(bookmarkedPostIds: Set.unmodifiable(ids));
    _reapplyFilters();
  }

  void markPostViewed(String postId) {
    if (_disposed || state.viewedPostIds.contains(postId)) return;
    state = state.copyWith(
        viewedPostIds: Set.unmodifiable({...state.viewedPostIds, postId}));
    _reapplyFilters();
  }

  void setShowingHidden(bool value) =>
      state = state.copyWith(isShowingHidden: value);

  void toggleSelection(String postId) {
    final selected = {...state.selectedPosts};
    if (selected.remove(postId) == null) {
      final post = state.rawPosts.where((p) => p.postId == postId).firstOrNull;
      if (post == null) return;
      selected[postId] = post;
    }
    state = state.copyWith(selectedPosts: Map.unmodifiable(selected));
  }

  void selectAllVisible() => state = state.copyWith(
        selectedPosts: Map.unmodifiable({
          ...state.selectedPosts,
          for (final post
              in state.isShowingHidden ? state.rawPosts : state.visiblePosts)
            post.postId: post,
        }),
      );

  void clearSelection() => state = state.copyWith(selectedPosts: const {});

  void updateScrollAnchor(
      {required String? visiblePostId, required double scrollOffset}) {
    state = state.copyWith(
      anchorPostId: visiblePostId,
      clearAnchorPostId: visiblePostId == null,
      scrollOffset:
          scrollOffset.isFinite && scrollOffset > 0 ? scrollOffset : 0,
    );
    unawaited(saveSession());
  }

  Future<void> saveSession() async {
    final profileId = state.profileId;
    if (profileId == null) return;
    await _sessionsDao.upsertSession(_sessionCodec.encode(
        profileId: profileId, state: state, rawQuery: rawQuery?.call()));
  }

  /// Loads fresh newest posts for the profile's restored search query, sort
  /// order, and rating filter instead of replaying stale cached posts/cursors
  /// from a previous app session.
  Future<void> restoreOrLoadQuery(
    List<String> tags, {
    required PostSortOrder sortOrder,
    PostRating? ratingFilter,
  }) async {
    try {
      await search(
        tags,
        sortOrder: sortOrder,
        ratingFilter: ratingFilter,
        clearRatingFilter: ratingFilter == null,
      );
    } catch (error) {
      if (!_disposed) _setError(error, pagination: false);
    }
  }

  /// Explicitly restores a persisted bounded snapshot (posts, contiguous
  /// cursor/page, filters, and scroll anchor) for [profileId].
  Future<bool> restoreSession({int? profileId}) async {
    final targetProfileId = profileId ?? state.profileId;
    if (targetProfileId == null) return false;
    final row = await _sessionsDao.getSessionForProfile(targetProfileId);
    if (row == null) return false;
    final snapshot = _sessionCodec.decode(row);
    if (snapshot == null) return false;
    _cancelActive('Restoring persisted feed session');
    _trimmedFrontCount = 0;
    state = FeedState(
      profileId: targetProfileId,
      apiType: snapshot.apiType,
      queryTags: snapshot.queryTags,
      sortOrder: snapshot.sortOrder,
      ratingFilter: snapshot.ratingFilter,
      rawPosts: snapshot.posts,
      visiblePosts: snapshot.posts,
      hasMore: snapshot.hasMore,
      nextCursor: snapshot.nextCursor,
      nextPage: snapshot.nextPage,
      anchorPostId: snapshot.anchorPostId,
      scrollOffset: snapshot.scrollOffset,
    );
    _reapplyFilters();
    _resetPagination(
      restoreCursor: snapshot.nextCursor,
      restoreNextPage: snapshot.nextPage,
      seedPosts: snapshot.posts,
    );
    return true;
  }

  /// Explicitly trims leading posts beyond [maxPosts] (defaulting to
  /// [RamBudgetConfig.maxRetainedFeedPosts]) in an anchor-aware way instead of
  /// silently shifting item indices from index 0 during mid-scroll pagination.
  ///
  /// Returns the number of posts removed from the front of `rawPosts`.
  int trimRetainedPosts({int? maxPosts}) {
    if (_disposed) return 0;
    final limit = maxPosts ?? ramBudget.maxRetainedFeedPosts;
    final previous = state;
    final retained = _retainPosts(previous, limit);
    if (!identical(retained, previous)) state = retained;
    return previous.rawPosts.length - retained.rawPosts.length;
  }

  FeedState _retainPosts(FeedState current, int limit) {
    final posts = current.rawPosts;
    if (posts.length <= limit || posts.isEmpty) return current;
    final removed = limit <= 0 ? posts.length : posts.length - limit;
    final retained = List<BooruPost>.unmodifiable(posts.skip(removed));
    final keepAnchor =
        retained.any((post) => post.postId == current.anchorPostId);
    _trimmedFrontCount += removed;
    _trimRevision++;
    final filtered = _computeFilter(retained);
    return current.copyWith(
      rawPosts: retained,
      visiblePosts: filtered.visiblePosts,
      hiddenPosts: filtered.hiddenPosts,
      uniqueHiddenCount: filtered.uniqueHiddenCount,
      matchesByRuleId: filtered.matchesByRuleId,
      anchorPostId:
          keepAnchor ? current.anchorPostId : retained.firstOrNull?.postId,
      clearAnchorPostId: retained.isEmpty,
      scrollOffset: keepAnchor ? current.scrollOffset : 0,
    );
  }

  Future<BooruAdapter> _ensureAdapter() async {
    final override = _adapterOverride;
    if (override != null) return override;
    final resolved = await _adapterResolver();
    _adapter = resolved;
    return resolved;
  }

  CancelToken _newToken() {
    final token = CancelToken();
    _activeCancelToken = token;
    return token;
  }

  void _cancelActive(String reason) {
    final token = _activeCancelToken;
    if (token != null && !token.isCancelled) token.cancel(reason);
  }

  bool _isCurrent(CancelToken token) =>
      !_disposed && identical(token, _activeCancelToken) && !token.isCancelled;

  void _resetPagination({
    String? restoreCursor,
    int? restoreNextPage,
    List<BooruPost> seedPosts = const [],
  }) {
    _gelbooruPaginator = null;
    if (state.apiType == BooruApiType.gelbooru ||
        state.apiType == BooruApiType.gelbooruV2) {
      final paginator = GelbooruCursorPaginator(
        baseTags: state.queryTags,
        limit: pageSize,
        sortOrder: state.sortOrder,
        ratingFilter: state.ratingFilter,
      );
      _gelbooruPaginator = paginator;
      if (paginator.usesCursorMode) {
        final cursor = int.tryParse(restoreCursor ?? '');
        if (cursor != null && cursor > 0) {
          paginator.consumePage(FeedPageResult(
            posts: seedPosts,
            hasMore: true,
            rawMinPostId: cursor,
            rawPostCount: seedPosts.isEmpty ? 1 : seedPosts.length,
          ));
        }
      } else if (restoreNextPage != null && restoreNextPage > 1) {
        paginator.consumePage(FeedPageResult(
          posts: seedPosts,
          hasMore: true,
          rawPostCount: pageSize,
          nextPage: restoreNextPage,
        ));
      }
    }
  }

  Future<void> _fetchPages(
    CancelToken token, {
    bool replaceExisting = false,
  }) async {
    var fetchedPages = 0;
    var autoSkipped = 0;
    var shouldContinue = true;
    var stoppedOnFilteredPage = false;
    while (shouldContinue &&
        fetchedPages <= maxAutoSkipPages &&
        _isCurrent(token)) {
      final replacingFirstPage = replaceExisting && fetchedPages == 0;
      final adapter = await _ensureAdapter();
      if (!_isCurrent(token)) return;
      final request =
          _nextRequest(adapter, token, forceInitialPage: replacingFirstPage);
      final page = await adapter.fetchPosts(request);
      if (!_isCurrent(token)) return;
      final basePosts =
          replacingFirstPage ? const <BooruPost>[] : state.rawPosts;
      final previousCursor = replacingFirstPage ? null : state.nextCursor;
      var hasMore = page.hasMore;
      var nextCursor = page.nextCursor;
      var nextPage = page.nextPage;
      var loopGuard = replacingFirstPage ? false : state.stoppedByLoopGuard;

      if (_gelbooruPaginator != null) {
        final visiblePageIds = _computeFilter(page.posts)
            .visiblePosts
            .map((post) => post.postId)
            .toSet();
        final outcome = _gelbooruPaginator!.consumePage(
          page,
          filter: (post) => visiblePageIds.contains(post.postId),
        );
        hasMore = outcome.hasMore;
        nextCursor = outcome.nextCursor?.toString();
        nextPage = _gelbooruPaginator!.nextPage;
        loopGuard = loopGuard || outcome.stoppedByLoopGuard;
      } else if (_usesIdCursor(adapter.apiType) && page.nextCursor != null) {
        final oldId = int.tryParse(previousCursor ?? '');
        final newId = page.rawMinPostId ??
            GelbooruCursorPaginator.computeRawMinPostId(page.posts);
        if (oldId != null && newId != null && newId >= oldId) {
          hasMore = false;
          nextCursor = null;
          loopGuard = true;
        }
        if (page.rawPostCount == 0) hasMore = false;
        if (newId != null && page.rawPostCount > 0 && hasMore) {
          nextCursor = newId.toString();
        }
      } else {
        final candidate = page.nextCursor;
        if (candidate != null && candidate == previousCursor) {
          hasMore = false;
          nextCursor = null;
          loopGuard = true;
        }
      }

      if (replacingFirstPage) {
        _trimmedFrontCount = 0;
      }
      final mergedRaw =
          List<BooruPost>.unmodifiable(_mergeUnique(basePosts, page.posts));
      final limit = retainedPostLimit;
      final List<BooruPost> retained;
      var trimmed = false;
      var keepAnchor = false;
      if (limit != null && mergedRaw.length > limit && mergedRaw.isNotEmpty) {
        final removed = limit <= 0 ? mergedRaw.length : mergedRaw.length - limit;
        retained = List<BooruPost>.unmodifiable(mergedRaw.skip(removed));
        _trimmedFrontCount += removed;
        _trimRevision++;
        trimmed = true;
        keepAnchor = !replacingFirstPage &&
            retained.any((post) => post.postId == state.anchorPostId);
      } else {
        retained = mergedRaw;
      }
      final filtered = _computeFilter(retained);
      state = state.copyWith(
        rawPosts: retained,
        visiblePosts: filtered.visiblePosts,
        hiddenPosts: filtered.hiddenPosts,
        uniqueHiddenCount: filtered.uniqueHiddenCount,
        matchesByRuleId: filtered.matchesByRuleId,
        selectedPosts: replacingFirstPage ? const {} : state.selectedPosts,
        hasMore: hasMore,
        nextCursor: nextCursor,
        clearNextCursor: nextCursor == null,
        nextPage: nextPage ??
            (page.rawPostCount > 0 ? request.page + 1 : request.page),
        anchorPostId: trimmed
            ? (keepAnchor ? state.anchorPostId : retained.firstOrNull?.postId)
            : state.anchorPostId,
        clearAnchorPostId:
            trimmed ? retained.isEmpty : replacingFirstPage,
        scrollOffset: replacingFirstPage
            ? 0
            : (trimmed ? (keepAnchor ? state.scrollOffset : 0) : state.scrollOffset),
        stoppedByLoopGuard: loopGuard,
        autoSkipStoppedByLimit: false,
        clearError: true,
      );
      fetchedPages++;

      final rawCount = page.rawPostCount;
      final visibleCount = _visibleCountForPage(page.posts);
      final heavilyFiltered = rawCount > 0 && visibleCount * 5 < rawCount;
      stoppedOnFilteredPage = heavilyFiltered;
      shouldContinue =
          state.hasMore && heavilyFiltered && autoSkipped < maxAutoSkipPages;
      if (shouldContinue) autoSkipped++;
    }

    if (_isCurrent(token) && fetchedPages > 0) {
      await saveSession();
    }

    if (stoppedOnFilteredPage &&
        autoSkipped >= maxAutoSkipPages &&
        state.hasMore) {
      state = state.copyWith(autoSkipStoppedByLimit: true);
    }
  }

  FeedPageRequest _nextRequest(
    BooruAdapter adapter,
    CancelToken token, {
    bool forceInitialPage = false,
  }) {
    final paginator = _gelbooruPaginator;
    if (paginator != null) return paginator.nextRequest(cancelToken: token);
    final mode = adapter.capabilities.paginationMode;
    final idCursor = _usesIdCursor(adapter.apiType) ||
        mode == BooruPaginationMode.tokenCursor;
    return FeedPageRequest(
      tags: state.queryTags,
      page: forceInitialPage || (idCursor && state.nextCursor != null)
          ? 1
          : state.nextPage ?? 1,
      cursor: forceInitialPage ? null : (idCursor ? state.nextCursor : null),
      limit: pageSize,
      sortOrder: state.sortOrder,
      ratingFilter: state.ratingFilter,
      cancelToken: token,
    );
  }

  bool _usesIdCursor(BooruApiType type) =>
      type == BooruApiType.danbooru || type == BooruApiType.e621;

  int _visibleCountForPage(List<BooruPost> pagePosts) {
    final ids = pagePosts.map((post) => post.postId).toSet();
    return state.visiblePosts.where((post) => ids.contains(post.postId)).length;
  }

  List<BooruPost> _mergeUnique(
      List<BooruPost> current, List<BooruPost> incoming) {
    final seen = current.map((post) => post.postId).toSet();
    return [...current, ...incoming.where((post) => seen.add(post.postId))];
  }

  void _reapplyFilters() => _applyFilterToPosts(state.rawPosts);

  /// Keeps offered posts eligible when Hide viewed is their only filter.
  List<BooruPost> filterViewerPosts(
          List<BooruPost> posts, Set<String> offeredIds) =>
      state.isShowingHidden
          ? posts
          : _computeFilter(posts, offeredIds: offeredIds).visiblePosts;

  ({
    List<BooruPost> visiblePosts,
    List<BooruPost> hiddenPosts,
    int uniqueHiddenCount,
    Map<String, int> matchesByRuleId,
  }) _computeFilter(List<BooruPost> posts,
      {Set<String> offeredIds = const {}}) {
    final base = (_runtimePostFilter ?? _postFilter)(List.unmodifiable(posts));
    final visible = <BooruPost>[];
    final hidden = <BooruPost>[...base.hiddenPosts];
    final hiddenIds = hidden.map((post) => post.postId).toSet();
    for (final post in base.visiblePosts) {
      final hiddenByBookmark =
          state.hideBookmarked && state.bookmarkedPostIds.contains(post.postId);
      final hiddenByViewed =
          state.hideViewed &&
          state.viewedPostIds.contains(post.postId) &&
          !offeredIds.contains(post.postId);
      if (hiddenByBookmark || hiddenByViewed) {
        if (hiddenIds.add(post.postId)) hidden.add(post);
      } else {
        visible.add(post);
      }
    }
    final hiddenCount = {
      ...base.hiddenPosts.map((post) => post.postId),
      ...hidden.map((post) => post.postId)
    }.length;
    return (
      visiblePosts: List.unmodifiable(visible),
      hiddenPosts: List.unmodifiable(hidden),
      uniqueHiddenCount: mathMax(base.uniqueHiddenCount, hiddenCount),
      matchesByRuleId: Map.unmodifiable(base.matchesByRuleId),
    );
  }

  void _applyFilterToPosts(List<BooruPost> posts) {
    final filtered = _computeFilter(posts);
    state = state.copyWith(
      visiblePosts: filtered.visiblePosts,
      hiddenPosts: filtered.hiddenPosts,
      uniqueHiddenCount: filtered.uniqueHiddenCount,
      matchesByRuleId: filtered.matchesByRuleId,
    );
  }

  void _setError(Object error, {required bool pagination}) {
    if (_disposed) return;
    final networkError = error is KitsuNetworkException
        ? error
        : error is DioException
            ? mapDioException(error)
            : const KitsuNetworkException(code: NetworkErrorCode.unknown);
    if (networkError.code == NetworkErrorCode.cancelled) return;
    state = state.copyWith(
      error: FeedErrorInfo(
        code: networkError.code,
        statusCode: networkError.statusCode,
        retryAfter: networkError.retryAfter,
        isPaginationError: pagination,
      ),
    );
  }
}

int mathMax(int a, int b) => a > b ? a : b;
