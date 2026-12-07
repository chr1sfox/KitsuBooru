import 'package:drift/drift.dart';

import '../converters.dart';
import 'profiles_table.dart';
import 'servers_table.dart';

/// Blacklist containers scoped to `global`, `server`, or `profile`.
@TableIndex(name: 'idx_blacklists_scope', columns: {#scope})
@TableIndex(name: 'idx_blacklists_server_id', columns: {#serverId})
@TableIndex(name: 'idx_blacklists_profile_id', columns: {#profileId})
class Blacklists extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get scope => text().map(const BlacklistScopeConverter())();

  IntColumn get serverId => integer()
      .nullable()
      .references(Servers, #id, onDelete: KeyAction.cascade)();

  IntColumn get profileId => integer()
      .nullable()
      .references(Profiles, #id, onDelete: KeyAction.cascade)();

  TextColumn get name => text()();

  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();

  /// How this blacklist combines with parent levels (`merge` or `replace`).
  TextColumn get combinationMode =>
      text().withDefault(const Constant('merge'))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
