import 'package:drift/drift.dart';

import 'profiles_table.dart';

/// Single active feed session per [Profiles] row (NOT a historical archive).
class FeedSessions extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get profileId => integer()
      .unique()
      .references(Profiles, #id, onDelete: KeyAction.cascade)();

  TextColumn get searchQuery => text().withDefault(const Constant(''))();

  TextColumn get sortMode => text().nullable()();

  TextColumn get filtersJson => text().nullable()();

  TextColumn get paginationCursor => text().nullable()();

  TextColumn get visiblePostId => text().nullable()();

  RealColumn get scrollOffset => real().withDefault(const Constant(0.0))();

  /// Bounded snapshot of recently loaded posts encoded as JSON.
  TextColumn get snapshotPostsJson => text().nullable()();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
