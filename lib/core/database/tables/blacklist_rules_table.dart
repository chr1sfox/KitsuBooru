import 'package:drift/drift.dart';

import 'blacklists_table.dart';

/// Individual raw blacklist rule expressions belonging to a [Blacklists] row.
@TableIndex(name: 'idx_blacklist_rules_blacklist_id', columns: {#blacklistId})
class BlacklistRules extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get blacklistId =>
      integer().references(Blacklists, #id, onDelete: KeyAction.cascade)();

  /// Raw Booru blacklist rule expression (never translated).
  TextColumn get expression => text()();

  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {blacklistId, expression},
      ];
}
