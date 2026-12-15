import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/network/network_exception.dart';

enum FeedLayoutType { masonry, grid }

class FeedViewConfig {
  const FeedViewConfig({
    this.layoutType = FeedLayoutType.masonry,
    this.columnCount = 2,
    this.cardSpacing = 4,
    this.cardPadding = 0,
    this.borderRadius = 8,
    this.hideBookmarked = false,
    this.hideViewed = false,
    this.showMediaBadges = true,
  });

  final FeedLayoutType layoutType;
  final int columnCount;
  final double cardSpacing;
  final double cardPadding;
  final double borderRadius;
  final bool hideBookmarked;
  final bool hideViewed;
  final bool showMediaBadges;
}

class FeedFilterResult {
  const FeedFilterResult({
    required this.visiblePosts,
    required this.hiddenPosts,
    this.uniqueHiddenCount = 0,
    this.matchesByRuleId = const <String, int>{},
  });

  final List<BooruPost> visiblePosts;
  final List<BooruPost> hiddenPosts;
  final int uniqueHiddenCount;
  final Map<String, int> matchesByRuleId;

  factory FeedFilterResult.allVisible(List<BooruPost> posts) =>
      FeedFilterResult(
          visiblePosts: List.unmodifiable(posts), hiddenPosts: const []);
}

typedef FeedPostFilter = FeedFilterResult Function(List<BooruPost> rawPosts);

class FeedErrorInfo {
  const FeedErrorInfo({
    required this.code,
    this.statusCode,
    this.retryAfter,
    this.isPaginationError = false,
  });

  final NetworkErrorCode code;
  final int? statusCode;
  final Duration? retryAfter;
  final bool isPaginationError;
}

class FeedState {
  const FeedState({
    this.profileId,
    this.apiType = BooruApiType.unknown,
    this.queryTags = const [],
    this.sortOrder = PostSortOrder.newest,
    this.ratingFilter,
    this.rawPosts = const [],
    this.visiblePosts = const [],
    this.hiddenPosts = const [],
    this.uniqueHiddenCount = 0,
    this.matchesByRuleId = const {},
    this.hasMore = true,
    this.isLoadingInitial = false,
    this.isLoadingMore = false,
    this.isRefreshing = false,
    this.isShowingHidden = false,
    this.error,
    this.nextCursor,
    this.nextPage = 1,
    this.anchorPostId,
    this.scrollOffset = 0,
    this.selectedPosts = const {},
    this.hideBookmarked = false,
    this.hideViewed = false,
    this.viewedPostIds = const {},
    this.bookmarkedPostIds = const {},
    this.autoSkipStoppedByLimit = false,
    this.stoppedByLoopGuard = false,
  });

  final int? profileId;
  final BooruApiType apiType;
  final List<String> queryTags;
  final PostSortOrder sortOrder;
  final PostRating? ratingFilter;
  final List<BooruPost> rawPosts;
  final List<BooruPost> visiblePosts;
  final List<BooruPost> hiddenPosts;
  final int uniqueHiddenCount;
  final Map<String, int> matchesByRuleId;
  final bool hasMore;
  final bool isLoadingInitial;
  final bool isLoadingMore;
  final bool isRefreshing;
  final bool isShowingHidden;
  final FeedErrorInfo? error;
  final String? nextCursor;
  final int? nextPage;
  final String? anchorPostId;
  final double scrollOffset;
  // Only selected posts survive eviction from the scrolling window.
  final Map<String, BooruPost> selectedPosts;
  Set<String> get selectedPostIds => selectedPosts.keys.toSet();
  final bool hideBookmarked;
  final bool hideViewed;
  final Set<String> viewedPostIds;
  final Set<String> bookmarkedPostIds;
  final bool autoSkipStoppedByLimit;
  final bool stoppedByLoopGuard;

  FeedState copyWith({
    int? profileId,
    BooruApiType? apiType,
    List<String>? queryTags,
    PostSortOrder? sortOrder,
    PostRating? ratingFilter,
    bool clearRatingFilter = false,
    List<BooruPost>? rawPosts,
    List<BooruPost>? visiblePosts,
    List<BooruPost>? hiddenPosts,
    int? uniqueHiddenCount,
    Map<String, int>? matchesByRuleId,
    bool? hasMore,
    bool? isLoadingInitial,
    bool? isLoadingMore,
    bool? isRefreshing,
    bool? isShowingHidden,
    FeedErrorInfo? error,
    bool clearError = false,
    String? nextCursor,
    bool clearNextCursor = false,
    int? nextPage,
    String? anchorPostId,
    bool clearAnchorPostId = false,
    double? scrollOffset,
    Map<String, BooruPost>? selectedPosts,
    bool? hideBookmarked,
    bool? hideViewed,
    Set<String>? viewedPostIds,
    Set<String>? bookmarkedPostIds,
    bool? autoSkipStoppedByLimit,
    bool? stoppedByLoopGuard,
  }) =>
      FeedState(
        profileId: profileId ?? this.profileId,
        apiType: apiType ?? this.apiType,
        queryTags: queryTags ?? this.queryTags,
        sortOrder: sortOrder ?? this.sortOrder,
        ratingFilter:
            clearRatingFilter ? null : ratingFilter ?? this.ratingFilter,
        rawPosts: rawPosts ?? this.rawPosts,
        visiblePosts: visiblePosts ?? this.visiblePosts,
        hiddenPosts: hiddenPosts ?? this.hiddenPosts,
        uniqueHiddenCount: uniqueHiddenCount ?? this.uniqueHiddenCount,
        matchesByRuleId: matchesByRuleId ?? this.matchesByRuleId,
        hasMore: hasMore ?? this.hasMore,
        isLoadingInitial: isLoadingInitial ?? this.isLoadingInitial,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        isRefreshing: isRefreshing ?? this.isRefreshing,
        isShowingHidden: isShowingHidden ?? this.isShowingHidden,
        error: clearError ? null : error ?? this.error,
        nextCursor: clearNextCursor ? null : nextCursor ?? this.nextCursor,
        nextPage: nextPage ?? this.nextPage,
        anchorPostId:
            clearAnchorPostId ? null : anchorPostId ?? this.anchorPostId,
        scrollOffset: scrollOffset ?? this.scrollOffset,
        selectedPosts: selectedPosts ?? this.selectedPosts,
        hideBookmarked: hideBookmarked ?? this.hideBookmarked,
        hideViewed: hideViewed ?? this.hideViewed,
        viewedPostIds: viewedPostIds ?? this.viewedPostIds,
        bookmarkedPostIds: bookmarkedPostIds ?? this.bookmarkedPostIds,
        autoSkipStoppedByLimit:
            autoSkipStoppedByLimit ?? this.autoSkipStoppedByLimit,
        stoppedByLoopGuard: stoppedByLoopGuard ?? this.stoppedByLoopGuard,
      );
}

List<BooruPost> displayFeedPosts(FeedState state) =>
    state.isShowingHidden ? state.rawPosts : state.visiblePosts;
