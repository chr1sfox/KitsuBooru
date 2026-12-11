import 'dart:math' as math;

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru.dart';
import '../../../core/database/daos/bookmarks_dao.dart';
import '../../../core/providers/core_providers.dart';
import '../../blacklist/blacklist.dart';
import '../../booru_adapters/booru_adapters.dart';
import '../../search/search.dart';
import '../../settings/settings.dart';
import '../controllers/feed_controller.dart';
import '../models/feed_models.dart';

/// Identity equality deliberately gives every pushed route its own session,
/// including two routes for the same profile and query.
class TagFeedLaunchArgs {
  TagFeedLaunchArgs({
    required this.profile,
    required this.initialQuery,
    PostSortOrder? sortOrder,
    this.ratingFilter,
  }) : sortOrder = sortOrder ?? PostSortOrder.newest;

  static const maxStackDepth = 8;
  final ProfileWithServer profile;
  final String initialQuery;
  final PostSortOrder sortOrder;
  final PostRating? ratingFilter;
}

final tagSearchFeedProvider = StateNotifierProvider.autoDispose
    .family<TagSearchFeedController, FeedState, TagFeedLaunchArgs>((ref, args) {
  final id = args.profile.profile.id;
  var disposed = false;
  ref.onDispose(() => disposed = true);
  late final TagSearchFeedController controller;
  void applyBlacklist(EffectiveBlacklistEngine engine) {
    if (disposed) return;
    controller.updatePostFilter((posts) {
      final result =
          (engine.withBypass(false)..resetSession()).evaluateBatch(posts);
      return FeedFilterResult(
          visiblePosts: engine.isBypassed ? posts : result.visiblePosts,
          hiddenPosts: engine.isBypassed ? const [] : result.hiddenPosts,
          uniqueHiddenCount: result.uniqueHiddenCount);
    });
  }

  controller = TagSearchFeedController(
      profileId: id,
      sessionsDao: ref.read(feedSessionsDaoProvider),
      adapterResolver: () async {
        // Reuse warm dependencies synchronously and start all cold reads
        // together. Still fail closed until the blacklist is ready.
        var engine = ref.read(effectiveBlacklistProvider(id)).valueOrNull;
        var config = ref.read(effectiveFeedConfigProvider(id)).valueOrNull;
        var preferences =
            ref.read(kitsuSettingsControllerProvider).valueOrNull;
        var adapter = ref.read(booruAdapterForProfileProvider(id)).valueOrNull;
        if (engine == null ||
            config == null ||
            preferences == null ||
            adapter == null) {
          await Future.wait<void>([
            if (engine == null)
              ref.read(effectiveBlacklistProvider(id).future).then((value) {
                engine = value;
              }),
            if (config == null)
              ref.read(effectiveFeedConfigProvider(id).future).then((value) {
                config = value;
              }),
            if (preferences == null)
              ref.read(kitsuSettingsControllerProvider.future).then((value) {
                preferences = value;
              }),
            if (adapter == null)
              ref.read(booruAdapterForProfileProvider(id).future).then((value) {
                adapter = value;
              }),
          ]);
        }
        if (disposed) throw StateError('Tag feed disposed');
        applyBlacklist(engine!);
        controller.setHideBookmarked(config!.hideBookmarked);
        controller.setHideViewed(config!.hideViewed);
        controller
            .setPostLimit(preferences!.ramBudgetConfig.maxRetainedFeedPosts);
        return adapter!;
      },
      maxPosts: math.max(
          1,
          math.min(
              300,
              ref
                      .read(kitsuSettingsControllerProvider)
                      .valueOrNull
                      ?.ramBudgetConfig
                      .maxRetainedFeedPosts ??
                  300)));
  ref.listen(effectiveBlacklistProvider(id), (_, next) {
    final engine = next.asData?.value;
    if (engine != null) applyBlacklist(engine);
  });
  ref.listen(effectiveFeedConfigProvider(id), (_, next) {
    final config = next.asData?.value;
    if (config == null || disposed) return;
    controller.setHideBookmarked(config.hideBookmarked);
    controller.setHideViewed(config.hideViewed);
  });
  ref.listen(kitsuSettingsControllerProvider, (_, next) {
    final preferences = next.asData?.value;
    if (preferences != null && !disposed) {
      controller.setPostLimit(preferences.ramBudgetConfig.maxRetainedFeedPosts);
    }
  });
  return controller;
});

/// Reuses verified pagination and cancellation without writing the profile's
/// persisted main-feed session. Pagination stops at the route's memory budget,
/// so scrolling never silently shifts existing card indices.
class TagSearchFeedController extends FeedController {
  TagSearchFeedController({
    required super.profileId,
    required super.adapterResolver,
    required super.sessionsDao,
    required int maxPosts,
  })  : _maxPosts = math.max(1, math.min(300, maxPosts)),
        super(pageSize: math.max(1, math.min(40, maxPosts)));

  int _maxPosts;
  int get maxPosts => _maxPosts;

  void setPostLimit(int limit) {
    _maxPosts = math.max(1, math.min(300, limit));
    _enforcePostLimit();
  }

  void _enforcePostLimit() {
    if (state.rawPosts.length < maxPosts) return;
    final retained =
        List<BooruPost>.unmodifiable(state.rawPosts.take(maxPosts));
    final ids = retained.map((post) => post.postId).toSet();
    final hidden =
        state.hiddenPosts.where((post) => ids.contains(post.postId)).toList();
    // Keep the leading cards and their indices stable at the final page. These
    // ephemeral sessions stop paging at the cap instead of moving the viewport.
    state = state.copyWith(
        rawPosts: retained,
        visiblePosts: List.unmodifiable(
            state.visiblePosts.where((post) => ids.contains(post.postId))),
        hiddenPosts: List.unmodifiable(hidden),
        uniqueHiddenCount: hidden.length,
        hasMore: false);
  }

  @override
  Future<void> saveSession() async {
    _enforcePostLimit();
  }
}

Stream<Set<String>> watchProfileBookmarkIdsForPosts(
  BookmarksDao dao,
  int profileId,
  Iterable<String> postIds,
) =>
    (dao.select(dao.bookmarks)
          ..where((t) => t.profileId.equals(profileId) & t.postId.isIn(postIds)))
        .watch()
        .map((rows) => rows.map((row) => row.postId).toSet());

final tagFeedBookmarkIdsProvider = StreamProvider.autoDispose
    .family<Set<String>, TagFeedLaunchArgs>((ref, args) {
  final posts =
      ref.watch(tagSearchFeedProvider(args).select((s) => s.rawPosts));
  final dao = ref.watch(bookmarksDaoProvider);
  return watchProfileBookmarkIdsForPosts(
      dao, args.profile.profile.id, posts.map((p) => p.postId));
});
