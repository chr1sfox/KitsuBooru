import 'package:drift/drift.dart';

import 'profiles_table.dart';

/// Singleton global settings row (`id = 1`) stored in the `settings` table.
@DataClassName('AppSetting')
class AppSettings extends Table {
  @override
  String get tableName => 'settings';

  IntColumn get id => integer().withDefault(const Constant(1))();

  /// Theme mode: `system`, `light`, `dark`, or `amoled`.
  TextColumn get themeMode => text().withDefault(const Constant('system'))();

  TextColumn get colorPalette =>
      text().withDefault(const Constant('fox_orange'))();

  IntColumn get activeProfileId => integer()
      .nullable()
      .references(Profiles, #id, onDelete: KeyAction.setNull)();

  /// Reserved for future Android `activity-alias` icon skin switching.
  TextColumn get activeIconSkin =>
      text().withDefault(const Constant('default'))();

  TextColumn get feedSettingsJson => text().withDefault(const Constant('{}'))();

  TextColumn get viewerSettingsJson =>
      text().withDefault(const Constant('{}'))();

  TextColumn get searchSettingsJson =>
      text().withDefault(const Constant('{}'))();

  TextColumn get cacheSettingsJson =>
      text().withDefault(const Constant('{}'))();

  TextColumn get downloadSettingsJson =>
      text().withDefault(const Constant('{}'))();

  /// User-selected locale override (`en`, `ru`), or null for system locale.
  TextColumn get localeCode => text().nullable()();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const ['CHECK (id = 1)'];
}
