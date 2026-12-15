import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru.dart';
import '../../../core/providers/core_providers.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';
import '../../blacklist/blacklist.dart';
import '../../search/search.dart';
import '../../settings/settings.dart';
import '../controllers/feed_controller.dart';
import '../models/feed_models.dart';

enum FeedNavCommandType { scrollToTop, resetSearch }

class FeedNavCommand {
  const FeedNavCommand(this.seq, this.type);
  final int seq;
  final FeedNavCommandType type;
}

final feedNavCommandProvider =
    NotifierProvider<FeedNavCommandNotifier, FeedNavCommand?>(
        FeedNavCommandNotifier.new);

class FeedNavCommandNotifier extends Notifier<FeedNavCommand?> {
  @override
  FeedNavCommand? build() => null;

  void trigger(FeedNavCommandType type) =>
      state = FeedNavCommand((state?.seq ?? 0) + 1, type);
}

/// Fail closed until the active profile's blacklist has loaded.
final feedPostFilterProvider = Provider<FeedPostFilter>((ref) {
  return _pendingBlacklist;
});

/// One long-lived feed controller per active profile ID.
final StateNotifierProviderFamily<FeedController, FeedState, int>
    feedControllerProvider =
    StateNotifierProvider.family<FeedController, FeedState, int>(
        (ref, profileId) {
  final sessionsDao = ref.watch(feedSessionsDaoProvider);
  final controller = FeedController(
    profileId: profileId,
    adapterResolver: () =>
        ref.read(booruAdapterForProfileProvider(profileId).future),
    sessionsDao: sessionsDao,
    rawQuery: () => ref
        .read(profileSearchControllerProvider(profileId))
        .valueOrNull
        ?.rawQuery,
    retentionLimit: () =>
        ref
            .read(kitsuSettingsControllerProvider)
            .valueOrNull
            ?.ramBudgetConfig
            .maxRetainedFeedPosts ??
        RamBudgetConfig.defaultMaxRetainedFeedPosts,
    postFilter: ref.watch(feedPostFilterProvider),
  );
  var disposed = false;
  var initialized = false;
  var initializing = false;
  ref.onDispose(() => disposed = true);
  Future<void> initialize() async {
    if (disposed || initialized || initializing) return;
    initializing = true;
    try {
      final engine =
          await ref.read(effectiveBlacklistProvider(profileId).future);
      final query =
          await ref.read(profileSearchControllerProvider(profileId).future);
      if (disposed) return;
      final config =
          await ref.read(effectiveFeedConfigProvider(profileId).future);
      if (disposed) return;
      controller.setHideBookmarked(config.hideBookmarked);
      controller.setHideViewed(config.hideViewed);
      await controller.updatePostFilter(_filterFor(engine));
      await controller.restoreOrLoadQuery(query.effectiveTags,
          sortOrder: query.sortOrder, ratingFilter: query.ratingFilter);
      initialized = true;
    } catch (_) {
      // The screen presents dependency errors. A later successful retry restarts
      // initialization without replacing an already initialized controller.
    } finally {
      initializing = false;
    }
  }

  // Listen instead of watch: rule edits and credential refreshes must keep
  // this controller and scroll position intact while taking effect immediately.
  ref.listen(booruAdapterForProfileProvider(profileId), (_, next) {
    if (next.isLoading) {
      controller.replaceAdapter(null);
      return;
    }
    final adapter = next.asData?.value;
    if (adapter != null) {
      controller.replaceAdapter(adapter);
      if (initialized) {
        controller.reloadIfFailedEmpty();
      } else {
        unawaited(initialize());
      }
    }
  });
  ref.listen(effectiveBlacklistProvider(profileId), (_, next) {
    final engine = next.asData?.value;
    // Keep the previous compiled filter during refresh. Applying an empty
    // placeholder here collapses the grid's extent and resets scroll position.
    if (engine != null) {
      unawaited(controller.updatePostFilter(_filterFor(engine)));
      unawaited(initialize());
    }
  });
  ref.listen(profileSearchControllerProvider(profileId), (_, next) {
    if (next.asData != null) unawaited(initialize());
  });
  ref.listen(effectiveFeedConfigProvider(profileId), (_, next) {
    final config = next.asData?.value;
    if (config != null) {
      controller.setHideBookmarked(config.hideBookmarked);
      controller.setHideViewed(config.hideViewed);
      unawaited(initialize());
    }
  });
  unawaited(initialize());
  return controller;
});

FeedFilterResult _pendingBlacklist(List<BooruPost> posts) => FeedFilterResult(
    visiblePosts: const [], hiddenPosts: List.unmodifiable(posts));

FeedPostFilter _filterFor(EffectiveBlacklistEngine engine) => (posts) {
      // This UI counter is explicitly scoped to currently retained session posts.
      // Re-evaluate matches even during bypass, so its count remains meaningful.
      final evaluator = engine.withBypass(false)..resetSession();
      final result = evaluator.evaluateBatch(posts);
      return FeedFilterResult(
        visiblePosts: engine.isBypassed ? posts : result.visiblePosts,
        hiddenPosts: engine.isBypassed ? const [] : result.hiddenPosts,
        uniqueHiddenCount: result.uniqueHiddenCount,
        matchesByRuleId: {
          for (final entry in result.matchesByRuleId.entries)
            entry.key.toString(): entry.value,
        },
      );
    };
