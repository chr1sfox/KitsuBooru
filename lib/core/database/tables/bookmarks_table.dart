import 'package:drift/drift.dart';

import 'profiles_table.dart';

/// Saved post bookmarks scoped to a [Profiles] row.
///
/// Unique identity is `(profileId, postId)` — cached CDN URLs are explicitly
/// ephemeral and NEVER used as identity.
@TableIndex(name: 'idx_bookmarks_profile_id', columns: {#profileId})
@TableIndex(
  name: 'idx_bookmarks_profile_added_at',
  columns: {#profileId, #addedAt},
)
@TableIndex(name: 'idx_bookmarks_md5', columns: {#md5})
class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();

  /// Post identifier as text (supports numeric IDs, alphanumeric Sankaku hash
  /// IDs, and deterministic `md5:<md5>` fallback).
  TextColumn get postId => text()();

  TextColumn get md5 => text().nullable()();

  TextColumn get sourceUrl => text().nullable()();

  TextColumn get realSourceUrl => text().nullable()();

  /// Normalized file extension without leading dot (e.g. `png`, `jpg`, `mp4`,
  /// `avif`).
  TextColumn get mediaFormat => text().nullable()();

  RealColumn get width => real().nullable()();

  RealColumn get height => real().nullable()();

  /// JSON array of raw Booru tags.
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();

  TextColumn get metadataJson => text().nullable()();

  /// Cached/ephemeral thumbnail URL (may expire on engines like Sankaku).
  TextColumn get cachedThumbnailUrl => text().nullable()();

  /// Cached/ephemeral sample URL (may expire on engines like Sankaku).
  TextColumn get cachedSampleUrl => text().nullable()();

  /// Cached/ephemeral original URL (may expire on engines like Sankaku).
  TextColumn get cachedOriginalUrl => text().nullable()();

  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {profileId, postId},
      ];
}
