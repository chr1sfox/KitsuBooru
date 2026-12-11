import 'dart:convert';

import 'package:drift/drift.dart';
import '../../booru/booru_models.dart';

import '../kitsu_database.dart';
import '../tables/bookmark_folder_items_table.dart';
import '../tables/bookmark_folders_table.dart';
import '../tables/bookmarks_table.dart';

part 'bookmarks_dao.g.dart';

@DriftAccessor(tables: [Bookmarks, BookmarkFolders, BookmarkFolderItems])
class BookmarksDao extends DatabaseAccessor<KitsuDatabase>
    with _$BookmarksDaoMixin {
  BookmarksDao(super.attachedDatabase);

  Future<Bookmark?> getBookmarkById(int id) {
    return (select(bookmarks)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Bookmark?> getBookmarkByProfileAndPostId(
    int profileId,
    String postId,
  ) {
    return (select(bookmarks)
          ..where(
            (t) => t.profileId.equals(profileId) & t.postId.equals(postId),
          ))
        .getSingleOrNull();
  }

  Future<List<Bookmark>> getBookmarksForProfile(
    int profileId, {
    int limit = 50,
    int offset = 0,
  }) {
    return (select(bookmarks)
          ..where((t) => t.profileId.equals(profileId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.addedAt),
            (t) => OrderingTerm.desc(t.id),
          ])
          ..limit(limit, offset: offset))
        .get();
  }

  Future<int> countBookmarks({int? profileId}) async {
    final countExp = bookmarks.id.count();
    final query = selectOnly(bookmarks)..addColumns([countExp]);
    if (profileId != null) {
      query.where(bookmarks.profileId.equals(profileId));
    }
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  Future<int> insertBookmark(BookmarksCompanion entry) {
    return into(bookmarks).insert(entry);
  }

  /// Inserts a bookmark if `(profileId, postId)` does not already exist.
  ///
  /// Wrapped in a transaction (savepoint when nested) so the `after > before`
  /// check is atomic even when invoked outside an outer transaction.
  /// Returns `true` if a new row was inserted, or `false` if ignored as a
  /// duplicate.
  Future<bool> insertBookmarkOrIgnore(BookmarksCompanion entry) {
    return transaction(() async {
      final before = await countBookmarks();
      await into(bookmarks).insert(entry, mode: InsertMode.insertOrIgnore);
      final after = await countBookmarks();
      return after > before;
    });
  }

  /// Inserts [entries] in chunks of [chunkSize] using `INSERT OR IGNORE`,
  /// skipping duplicates on `UNIQUE(profileId, postId)`.
  ///
  /// Wrapped in a transaction (savepoint when nested) so the `after - before`
  /// count delta is atomic even when invoked outside an outer transaction.
  /// Designed for importing 25,000+ bookmarks efficiently.
  /// Returns the exact count of newly inserted rows.
  Future<int> insertBookmarksBatchIgnore(
    List<BookmarksCompanion> entries, {
    int chunkSize = 500,
    void Function(int processed, int total)? onChunkProcessed,
  }) async {
    if (entries.isEmpty) return 0;
    if (chunkSize <= 0) {
      throw ArgumentError.value(chunkSize, 'chunkSize', 'Must be positive');
    }

    return transaction(() async {
      final before = await countBookmarks();
      final total = entries.length;

      for (var start = 0; start < total; start += chunkSize) {
        final end = (start + chunkSize > total) ? total : start + chunkSize;
        final chunk = entries.sublist(start, end);
        await batch((b) {
          b.insertAll(bookmarks, chunk, mode: InsertMode.insertOrIgnore);
        });
        onChunkProcessed?.call(end, total);
      }

      final after = await countBookmarks();
      return after - before;
    });
  }

  /// Updates cached CDN URLs for an existing `(profileId, postId)` bookmark
  /// without altering its primary key or folder memberships.
  Future<int> updateCachedUrls({
    required int profileId,
    required String postId,
    String? sourceUrl,
    String? thumbnailUrl,
    String? sampleUrl,
    String? originalUrl,
  }) {
    return (update(bookmarks)
          ..where(
            (t) => t.profileId.equals(profileId) & t.postId.equals(postId),
          ))
        .write(
      BookmarksCompanion(
        sourceUrl: sourceUrl != null && sourceUrl.trim().isNotEmpty
            ? Value(sourceUrl)
            : const Value.absent(),
        cachedThumbnailUrl:
            thumbnailUrl != null ? Value(thumbnailUrl) : const Value.absent(),
        cachedSampleUrl:
            sampleUrl != null ? Value(sampleUrl) : const Value.absent(),
        cachedOriginalUrl:
            originalUrl != null ? Value(originalUrl) : const Value.absent(),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// Merges resolved non-secret tag category names into an existing bookmark's
  /// `metadataJson` without overwriting other metadata fields.
  Future<int> updateBookmarkTagCategories({
    required int profileId,
    required String postId,
    Map<String, String> tagCategories = const {},
    PostRating? rating,
  }) =>
      transaction(() async {
        final hasRating = rating != null && rating != PostRating.unknown;
        if (tagCategories.isEmpty && !hasRating) return 0;
        final existing = await getBookmarkByProfileAndPostId(profileId, postId);
        if (existing == null) return 0;

        final map = <String, dynamic>{};
        final rawMeta = existing.metadataJson;
        if (rawMeta != null && rawMeta.isNotEmpty) {
          try {
            final decoded = jsonDecode(rawMeta);
            if (decoded is Map) {
              for (final entry in decoded.entries) {
                map[entry.key.toString()] = entry.value;
              }
            }
          } on FormatException {
            // Replace malformed metadata cleanly when merging categories.
          }
        }

        final merged = <String, String>{};
        if (map['tagCategories'] is Map) {
          for (final entry in (map['tagCategories'] as Map).entries) {
            final key = entry.key.toString().trim();
            final value = entry.value?.toString().trim();
            if (key.isNotEmpty && value != null && value.isNotEmpty) {
              merged[key] = value;
            }
          }
        }
        var changed = false;
        for (final entry in tagCategories.entries) {
          final key = entry.key.trim();
          final value = entry.value.trim();
          if (key.isEmpty || value.isEmpty || value == 'unknown') continue;
          if (merged[key] != value) {
            merged[key] = value;
            changed = true;
          }
        }
        if (hasRating && map['rating'] != rating.name) {
          map['rating'] = rating.name;
          changed = true;
        }
        if (!changed) return 0;

        if (merged.isNotEmpty) map['tagCategories'] = merged;
        return (update(bookmarks)..where((t) => t.id.equals(existing.id)))
            .write(
          BookmarksCompanion(
            metadataJson: Value(jsonEncode(map)),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
      });

  Future<int> deleteBookmark(int id) {
    return (delete(bookmarks)..where((t) => t.id.equals(id))).go();
  }

  // --- Folders ---

  Future<List<BookmarkFolder>> getAllFolders() {
    return (select(bookmarkFolders)
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<BookmarkFolder?> getFolderByName(String name) {
    return (select(bookmarkFolders)..where((t) => t.name.equals(name)))
        .getSingleOrNull();
  }

  Future<BookmarkFolder> upsertFolderByName(
    String name, {
    int sortOrder = 0,
  }) async {
    final existing = await getFolderByName(name);
    if (existing != null) {
      return existing;
    }
    final id = await into(bookmarkFolders).insert(
      BookmarkFoldersCompanion.insert(
        name: name,
        sortOrder: Value(sortOrder),
      ),
    );
    return (select(bookmarkFolders)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> addBookmarkToFolder({
    required int folderId,
    required int bookmarkId,
  }) async {
    await into(bookmarkFolderItems).insert(
      BookmarkFolderItemsCompanion.insert(
        folderId: folderId,
        bookmarkId: bookmarkId,
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<int> removeBookmarkFromFolder({
    required int folderId,
    required int bookmarkId,
  }) {
    return (delete(bookmarkFolderItems)
          ..where(
            (t) =>
                t.folderId.equals(folderId) & t.bookmarkId.equals(bookmarkId),
          ))
        .go();
  }

  Future<List<Bookmark>> getBookmarksInFolder(
    int folderId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final query = select(bookmarks).join([
      innerJoin(
        bookmarkFolderItems,
        bookmarkFolderItems.bookmarkId.equalsExp(bookmarks.id),
      ),
    ])
      ..where(bookmarkFolderItems.folderId.equals(folderId))
      ..orderBy([
        OrderingTerm.desc(bookmarkFolderItems.addedAt),
        OrderingTerm.desc(bookmarks.id),
      ])
      ..limit(limit, offset: offset);

    final rows = await query.get();
    return rows.map((row) => row.readTable(bookmarks)).toList();
  }

  Future<int> deleteFolder(int folderId) {
    return (delete(bookmarkFolders)..where((t) => t.id.equals(folderId))).go();
  }
}
