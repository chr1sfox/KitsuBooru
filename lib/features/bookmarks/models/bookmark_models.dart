import 'dart:convert';
import '../../../core/booru/booru.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/models/booru_api_type.dart';
import '../../booru_adapters/sankaku/sankaku_media_refresh_service.dart';

enum BookmarkSortMode { newestAdded, oldestAdded, postIdDesc, postIdAsc }

class BookmarkFilterState {
  const BookmarkFilterState(
      {this.selectedFolderId,
      this.selectedProfileId,
      this.selectedServerId,
      this.searchQuery = '',
      this.sortMode = BookmarkSortMode.newestAdded,
      this.applyBlacklist = false});
  final int? selectedFolderId, selectedProfileId, selectedServerId;
  final String searchQuery;
  final BookmarkSortMode sortMode;
  final bool applyBlacklist;
  BookmarkFilterState copyWith(
          {Object? selectedFolderId = _unset,
          Object? selectedProfileId = _unset,
          Object? selectedServerId = _unset,
          String? searchQuery,
          BookmarkSortMode? sortMode,
          bool? applyBlacklist}) =>
      BookmarkFilterState(
          selectedFolderId: identical(selectedFolderId, _unset)
              ? this.selectedFolderId
              : selectedFolderId as int?,
          selectedProfileId: identical(selectedProfileId, _unset)
              ? this.selectedProfileId
              : selectedProfileId as int?,
          selectedServerId: identical(selectedServerId, _unset)
              ? this.selectedServerId
              : selectedServerId as int?,
          searchQuery: searchQuery ?? this.searchQuery,
          sortMode: sortMode ?? this.sortMode,
          applyBlacklist: applyBlacklist ?? this.applyBlacklist);
}

const _unset = Object();

class BookmarkEntry {
  BookmarkEntry(
      {required this.bookmark,
      required this.apiType,
      required this.serverName,
      this.serverBaseUrl,
      required this.profileName,
      required this.folderIds})
      : tags = _parseTags(bookmark.tagsJson),
        metadata = _parseMetadata(bookmark.metadataJson);
  final Bookmark bookmark;
  final List<String> tags;
  final Map<String, dynamic>? metadata;
  final BooruApiType apiType;
  final String serverName, profileName;
  final String? serverBaseUrl;
  final Set<int> folderIds;
  static List<String> _parseTags(String json) {
    try {
      final value = jsonDecode(json);
      return value is List
          ? List.unmodifiable(value.whereType<String>())
          : const [];
    } on FormatException {
      return const [];
    }
  }

  static Map<String, dynamic>? _parseMetadata(String? json) {
    if (json == null || json.isEmpty) return null;
    try {
      final value = jsonDecode(json);
      if (value is Map) {
        return Map<String, dynamic>.unmodifiable(
            value.map((k, v) => MapEntry(k.toString(), v)));
      }
      return null;
    } on FormatException {
      return null;
    }
  }

  static int? _parseScore(Object? raw) {
    if (raw is int) return raw;
    if (raw is num && raw.isFinite) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  static Map<String, TagCategory> _parseTagCategories(Object? raw) {
    if (raw is! Map) return const <String, TagCategory>{};
    final parsed = <String, TagCategory>{};
    for (final entry in raw.entries) {
      final tag = entry.key.toString().trim();
      final name = entry.value?.toString().trim();
      if (tag.isEmpty || name == null || name.isEmpty) continue;
      for (final category in TagCategory.values) {
        if (category.name == name && category != TagCategory.unknown) {
          parsed[tag] = category;
          break;
        }
      }
    }
    return parsed;
  }

  PostRating _parseRating(Map<String, dynamic>? meta) {
    final nested = meta?['rawMetadata'];
    for (final raw in [
      meta?['rating'],
      meta?['postRating'],
      if (nested is Map) nested['rating'],
      if (nested is Map) nested['postRating']
    ]) {
      if (raw is! String) continue;
      final value = raw.trim().toLowerCase();
      final full = PostRating.fromName(value);
      if (full != PostRating.unknown) return full;
      final short = switch (value) {
        'g' => PostRating.general,
        's' =>
          apiType == BooruApiType.danbooru || apiType == BooruApiType.gelbooru
              ? PostRating.sensitive
              : PostRating.general,
        'q' => PostRating.questionable,
        'e' => PostRating.explicit,
        _ => PostRating.unknown,
      };
      if (short != PostRating.unknown) return short;
    }
    return PostRating.unknown;
  }

  static String? secureUrl(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.replaceFirst(
        RegExp(r'^http://', caseSensitive: false), 'https://');
  }

  BooruPost toBooruPost() {
    var sourceUrl = secureUrl(bookmark.sourceUrl);
    if (apiType == BooruApiType.sankaku) {
      const hosts = {
        'sankaku.app',
        'chan.sankakucomplex.com',
        'beta.sankakucomplex.com',
        'sankakucomplex.com',
      };
      final source = Uri.tryParse(sourceUrl ?? '');
      final sourceHost = source?.host.toLowerCase() ?? '';
      final legacy = hosts.contains(sourceHost) &&
          RegExp(r'^/post/(?:show/)?[^/]+/?$').hasMatch(source!.path);
      if (sourceUrl == null || legacy) {
        final serverHost =
            Uri.tryParse(secureUrl(serverBaseUrl) ?? '')?.host.toLowerCase() ??
                '';
        final host = hosts.contains(sourceHost)
            ? sourceHost
            : hosts.contains(serverHost)
                ? serverHost
                : 'chan.sankakucomplex.com';
        sourceUrl =
            'https://$host/posts/${Uri.encodeComponent(bookmark.postId.trim())}';
      }
    }
    var ext = bookmark.mediaFormat?.trim().toLowerCase() ?? '';
    if (ext.isEmpty) {
      final url = secureUrl(bookmark.cachedOriginalUrl) ??
          secureUrl(bookmark.cachedSampleUrl) ??
          secureUrl(bookmark.cachedThumbnailUrl);
      final path = Uri.tryParse(url ?? '')?.path ?? '';
      final filename = path.split('/').last;
      final dot = filename.lastIndexOf('.');
      if (dot >= 0) ext = filename.substring(dot + 1).toLowerCase();
    }
    final meta = metadata;
    final rating = _parseRating(meta);
    final score = _parseScore(meta?['score']);
    final isVideo = meta?['isVideo'] == true ||
        const {'mp4', 'webm', 'm4v', 'mov', 'mkv', 'avi'}.contains(ext);
    final isAnimated = meta?['isAnimated'] == true ||
        ext == 'gif' ||
        tags.any((tag) =>
            tag.toLowerCase() == 'animated_gif' ||
            tag.toLowerCase() == 'animated');
    final tagCategories = _parseTagCategories(meta?['tagCategories']);
    return BooruPost(
      postId: bookmark.postId,
      numericId: int.tryParse(bookmark.postId),
      md5: bookmark.md5,
      sourceUrl: sourceUrl,
      realSourceUrl: bookmark.realSourceUrl,
      thumbnailUrl: secureUrl(bookmark.cachedThumbnailUrl),
      sampleUrl: secureUrl(bookmark.cachedSampleUrl),
      originalUrl: secureUrl(bookmark.cachedOriginalUrl),
      mediaFormat: bookmark.mediaFormat?.trim().isNotEmpty == true
          ? bookmark.mediaFormat
          : (ext.isNotEmpty ? ext : null),
      width: bookmark.width,
      height: bookmark.height,
      rating: rating,
      score: score,
      tags: tags,
      tagCategories: tagCategories,
      isVideo: isVideo,
      isAnimated: isAnimated,
      rawMetadata: meta,
    );
  }
}

class BookmarkMediaState {
  const BookmarkMediaState({this.loading = false, this.resolution});
  final bool loading;
  final SankakuMediaResolution? resolution;
  bool get authRequired =>
      resolution?.status == SankakuMediaResolutionStatus.authRequired;
  bool get rateLimited =>
      resolution?.status == SankakuMediaResolutionStatus.rateLimited;
  bool get deletedOrUnavailable =>
      resolution?.status == SankakuMediaResolutionStatus.deletedOrUnavailable;
  bool get networkError =>
      resolution?.status == SankakuMediaResolutionStatus.networkError ||
      resolution?.status == SankakuMediaResolutionStatus.retryLimitReached;
}
