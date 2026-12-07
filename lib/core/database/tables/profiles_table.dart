import 'package:drift/drift.dart';

import '../converters.dart';
import 'servers_table.dart';

/// User profiles attached to a [Servers] row.
///
/// Secrets MUST NEVER be stored in this table; [secureStorageKey] references
/// the encrypted credential entry in `SecureCredentialStore`.
@TableIndex(name: 'idx_profiles_server_id', columns: {#serverId})
@TableIndex(name: 'idx_profiles_source_profile_id', columns: {#sourceProfileId})
class Profiles extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get serverId =>
      integer().references(Servers, #id, onDelete: KeyAction.cascade)();

  TextColumn get name => text()();

  /// Non-secret display username (if applicable).
  TextColumn get username => text().nullable()();

  TextColumn get authType => text()
      .map(const AuthTypeConverter())
      .withDefault(const Constant('anonymous'))();

  /// Reference key into `SecureCredentialStore`. UNIQUE when non-null.
  TextColumn get secureStorageKey => text().nullable().unique()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  TextColumn get alwaysIncludeTagsJson => text().nullable()();

  /// Non-secret per-profile settings overrides (e.g. ratingFilter, gestures,
  /// listing, non-secret proxy host/port/type/enabled). NEVER stores passwords.
  TextColumn get customSettingsJson => text().nullable()();

  /// Original Boorusama profile ID for idempotent re-import mapping.
  IntColumn get sourceProfileId => integer().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
