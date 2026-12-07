import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/booru/booru.dart';
import '../../../core/database/database.dart';
import '../../../core/models/booru_api_type.dart';
import '../cache/ram_budget_manager.dart';
import '../models/feed_models.dart';

/// Decoded active-session payload. It is intentionally a small restoration
/// snapshot, not an archive of everything previously fetched.
class FeedSessionSnapshot {
  const FeedSessionSnapshot({
    required this.profileId,
    required this.apiType,
    required this.queryTags,
    required this.sortOrder,
    required this.ratingFilter,
    required this.posts,
    required this.nextCursor,
    required this.nextPage,
    required this.hasMore,
    required this.anchorPostId,
    required this.scrollOffset,
  });

  final int profileId;
  final BooruApiType apiType;
  final List<String> queryTags;
  final PostSortOrder sortOrder;
  final PostRating? ratingFilter;
  final List<BooruPost> posts;
  final String? nextCursor;
  final int? nextPage;
  final bool hasMore;
  final String? anchorPostId;
  final double scrollOffset;
}

/// Bounded JSON codec for the one active feed session stored per profile.
class FeedSessionCodec {
  const FeedSessionCodec({this.config = const RamBudgetConfig()});

  final RamBudgetConfig config;

  FeedSessionsCompanion encode(
      {required int profileId, required FeedState state}) {
    final snapshotLimit = config.maxSessionSnapshotPosts < 0
        ? 0
        : config.maxSessionSnapshotPosts;
    final totalPosts = state.rawPosts.length;
    final startIndex =
        totalPosts > snapshotLimit ? totalPosts - snapshotLimit : 0;
    final retainedPosts = startIndex == 0
        ? state.rawPosts
        : state.rawPosts.sublist(startIndex);
    final truncatedFromFront = startIndex > 0;
    final droppedAllPosts = totalPosts > 0 && retainedPosts.isEmpty;

    final boundedPosts =
        retainedPosts.map(_encodePost).toList(growable: false);
    final nextCursor = droppedAllPosts ? null : state.nextCursor;
    final nextPage = droppedAllPosts ? 1 : state.nextPage;
    final hasMore = droppedAllPosts ? true : state.hasMore;
    final keepAnchor = !truncatedFromFront ||
        (state.anchorPostId != null &&
            retainedPosts.any((post) => post.postId == state.anchorPostId));
    final anchorPostId = keepAnchor ? state.anchorPostId : null;
    final scrollOffset = truncatedFromFront
        ? 0.0
        : (state.scrollOffset.isFinite && state.scrollOffset > 0
            ? state.scrollOffset
            : 0.0);

    final filters = <String, Object?>{
      'apiType': state.apiType.storageKey,
      'queryTags': state.queryTags,
      'ratingFilter': state.ratingFilter?.name,
      'nextPage': nextPage,
      'hasMore': hasMore,
    };
    return FeedSessionsCompanion.insert(
      profileId: profileId,
      searchQuery: Value(state.queryTags.join(' ')),
      sortMode: Value(state.sortOrder.name),
      filtersJson: Value(jsonEncode(filters)),
      paginationCursor: Value(nextCursor),
      visiblePostId: Value(anchorPostId),
      scrollOffset: Value(scrollOffset),
      snapshotPostsJson: Value(jsonEncode(boundedPosts)),
    );
  }

  FeedSessionSnapshot? decode(FeedSession session) {
    try {
      final filterJson = session.filtersJson == null
          ? const <String, dynamic>{}
          : jsonDecode(session.filtersJson!);
      if (filterJson is! Map) return null;
      final filters = Map<String, dynamic>.from(filterJson);
      final rawPosts = session.snapshotPostsJson == null
          ? const <dynamic>[]
          : jsonDecode(session.snapshotPostsJson!);
      if (rawPosts is! List) return null;
      final decodedPosts = <BooruPost>[];
      final snapshotLimit = config.maxSessionSnapshotPosts < 0
          ? 0
          : config.maxSessionSnapshotPosts;
      final rawStart = rawPosts.length > snapshotLimit
          ? rawPosts.length - snapshotLimit
          : 0;
      for (final raw in rawPosts.sublist(rawStart)) {
        if (raw is Map) {
          final post = _decodePost(Map<String, dynamic>.from(raw));
          if (post != null) decodedPosts.add(post);
        }
      }
      final rawTags = filters['queryTags'];
      final tags = rawTags is List
          ? rawTags.whereType<String>().toList(growable: false)
          : session.searchQuery
              .split(RegExp(r'\s+'))
              .where((tag) => tag.isNotEmpty)
              .toList(growable: false);
      final ratingName = filters['ratingFilter'];
      final rating = ratingName is String
          ? PostRating.values
              .where((value) => value.name == ratingName)
              .firstOrNull
          : null;
      final sortOrder = PostSortOrder.values
              .where((value) => value.name == session.sortMode)
              .firstOrNull ??
          PostSortOrder.newest;
      final scrollOffset =
          session.scrollOffset.isFinite && session.scrollOffset > 0
              ? session.scrollOffset
              : 0.0;
      return FeedSessionSnapshot(
        profileId: session.profileId,
        apiType: BooruApiType.fromStorageKey(filters['apiType'] as String?),
        queryTags: tags,
        sortOrder: sortOrder,
        ratingFilter: rating,
        posts: List.unmodifiable(decodedPosts),
        nextCursor: session.paginationCursor,
        nextPage:
            filters['nextPage'] is int ? filters['nextPage'] as int : null,
        hasMore: filters['hasMore'] is bool ? filters['hasMore'] as bool : true,
        anchorPostId: session.visiblePostId,
        scrollOffset: scrollOffset,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Map<String, Object?> _encodePost(BooruPost post) => <String, Object?>{
        'id': post.postId,
        'numericId': post.numericId,
        'md5': post.md5,
        'sourceUrl': post.sourceUrl,
        'realSourceUrl': post.realSourceUrl,
        'thumbnailUrl': post.thumbnailUrl,
        'sampleUrl': post.sampleUrl,
        'originalUrl': post.originalUrl,
        'mediaFormat': post.mediaFormat,
        'width': post.width,
        'height': post.height,
        'rating': post.rating.name,
        'score': post.score,
        'tags': post.tags,
        'tagCategories':
            post.tagCategories.map((key, value) => MapEntry(key, value.name)),
        'createdAt': post.createdAt?.toIso8601String(),
        'isAnimated': post.isAnimated,
        'isVideo': post.isVideo,
        'parentId': post.parentId,
        'hasChildren': post.hasChildren,
        'urlExpiresAt': post.urlExpiresAt?.toIso8601String(),
      };

  BooruPost? _decodePost(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final categoriesRaw = json['tagCategories'];
    final categories = <String, TagCategory>{};
    if (categoriesRaw is Map) {
      for (final entry in categoriesRaw.entries) {
        if (entry.key is String && entry.value is String) {
          categories[entry.key as String] = TagCategory.values
                  .where((value) => value.name == entry.value)
                  .firstOrNull ??
              TagCategory.unknown;
        }
      }
    }
    final createdAt = _parseDate(json['createdAt']);
    final expiresAt = _parseDate(json['urlExpiresAt']);
    final rawTags = json['tags'];
    return BooruPost(
      postId: id,
      numericId: json['numericId'] is int ? json['numericId'] as int : null,
      md5: json['md5'] as String?,
      sourceUrl: json['sourceUrl'] as String?,
      realSourceUrl: json['realSourceUrl'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      sampleUrl: json['sampleUrl'] as String?,
      originalUrl: json['originalUrl'] as String?,
      mediaFormat: json['mediaFormat'] as String?,
      width: (json['width'] as num?)?.toDouble(),
      height: (json['height'] as num?)?.toDouble(),
      rating: PostRating.values
              .where((value) => value.name == json['rating'])
              .firstOrNull ??
          PostRating.unknown,
      score: json['score'] is int ? json['score'] as int : null,
      tags: rawTags is List ? rawTags.whereType<String>().toList() : const [],
      tagCategories: Map.unmodifiable(categories),
      createdAt: createdAt,
      isAnimated: json['isAnimated'] == true,
      isVideo: json['isVideo'] == true,
      parentId: json['parentId'] as String?,
      hasChildren: json['hasChildren'] == true,
      urlExpiresAt: expiresAt,
    );
  }

  DateTime? _parseDate(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
