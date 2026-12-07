import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/booru/booru.dart';
import '../../../core/database/database.dart';
import '../../../core/providers/core_providers.dart';
import 'feed_providers.dart';

/// Only reads bookmark identities for the bounded set of loaded feed posts.
final feedBookmarkIdsProvider =
    StreamProvider.autoDispose.family<Set<String>, int>((ref, id) {
  final posts = ref.watch(feedControllerProvider(id).select((s) => s.rawPosts));
  final dao = ref.watch(bookmarksDaoProvider);
  return (dao.select(dao.bookmarks)
        ..where((t) =>
            t.profileId.equals(id) & t.postId.isIn(posts.map((p) => p.postId))))
      .watch()
      .map((rows) => rows.map((r) => r.postId).toSet());
});

final feedActionsProvider = Provider((ref) => FeedActions(ref));

class FeedActions {
  FeedActions(this.ref);
  final Ref ref;
  final Set<(int, String)> _busy = {};

  static String encodeBookmarkMetadata(BooruPost post) {
    final encodedCategories = <String, String>{
      for (final entry in post.tagCategories.entries)
        if (entry.value != TagCategory.unknown) entry.key: entry.value.name,
    };
    final map = <String, dynamic>{
      if (post.rawMetadata != null) ...post.rawMetadata!,
      'rating': post.rating.name,
      if (post.score != null) 'score': post.score,
      'isAnimated': post.isAnimated,
      'isVideo': post.isVideo,
      if (encodedCategories.isNotEmpty) 'tagCategories': encodedCategories,
    };
    try {
      return jsonEncode(map);
    } on JsonUnsupportedObjectError {
      final safe = <String, dynamic>{
        'rating': post.rating.name,
        if (post.score != null) 'score': post.score,
        'isAnimated': post.isAnimated,
        'isVideo': post.isVideo,
        if (encodedCategories.isNotEmpty) 'tagCategories': encodedCategories,
      };
      return jsonEncode(safe);
    }
  }

  BookmarksCompanion _entry(int id, BooruPost post) =>
      BookmarksCompanion.insert(
        profileId: id,
        postId: post.postId,
        md5: Value(post.md5),
        sourceUrl: Value(post.sourceUrl),
        realSourceUrl: Value(post.realSourceUrl),
        mediaFormat: Value(post.mediaFormat),
        width: Value(post.width),
        height: Value(post.height),
        tagsJson: Value(jsonEncode(post.tags)),
        metadataJson: Value(encodeBookmarkMetadata(post)),
        cachedThumbnailUrl: Value(post.thumbnailUrl),
        cachedSampleUrl: Value(post.sampleUrl),
        cachedOriginalUrl: Value(post.originalUrl),
      );

  Future<void> toggleBookmark(int profileId, BooruPost post) async {
    final key = (profileId, post.postId);
    if (!_busy.add(key)) return;
    try {
      final dao = ref.read(bookmarksDaoProvider);
      await dao.attachedDatabase.transaction(() async {
        final existing =
            await dao.getBookmarkByProfileAndPostId(profileId, post.postId);
        if (existing == null) {
          await dao.insertBookmarkOrIgnore(_entry(profileId, post));
        } else {
          await dao.deleteBookmark(existing.id);
        }
      });
    } finally {
      _busy.remove(key);
    }
  }

  Future<void> bookmarkPosts(int profileId, Iterable<BooruPost> posts) async {
    await ref.read(bookmarksDaoProvider).insertBookmarksBatchIgnore(
        posts.map((post) => _entry(profileId, post)).toList());
  }
}
