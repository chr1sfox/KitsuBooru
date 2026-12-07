import 'package:drift/drift.dart';

import '../kitsu_database.dart';
import '../tables/app_settings_table.dart';

part 'settings_dao.g.dart';

@DriftAccessor(tables: [AppSettings])
class SettingsDao extends DatabaseAccessor<KitsuDatabase>
    with _$SettingsDaoMixin {
  SettingsDao(super.attachedDatabase);

  static const int singletonRowId = 1;

  Future<void> _ensureSingletonRow() async {
    await into(appSettings).insert(
      const AppSettingsCompanion(id: Value(singletonRowId)),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<AppSetting> getSettings() async {
    await _ensureSingletonRow();
    return (select(appSettings)..where((t) => t.id.equals(singletonRowId)))
        .getSingle();
  }

  Stream<AppSetting> watchSettings() async* {
    await _ensureSingletonRow();
    yield* (select(appSettings)..where((t) => t.id.equals(singletonRowId)))
        .watchSingle();
  }

  Future<AppSetting> updateSettings(AppSettingsCompanion patch) async {
    await _ensureSingletonRow();
    final sanitized = patch.copyWith(
      id: const Value.absent(),
      updatedAt: patch.updatedAt.present
          ? patch.updatedAt
          : Value(DateTime.now().toUtc()),
    );
    await (update(appSettings)..where((t) => t.id.equals(singletonRowId)))
        .write(sanitized);
    return (select(appSettings)..where((t) => t.id.equals(singletonRowId)))
        .getSingle();
  }

  Future<void> setActiveProfileId(int? profileId) async {
    await updateSettings(
      AppSettingsCompanion(activeProfileId: Value(profileId)),
    );
  }

  Future<void> setActiveIconSkin(String iconSkin) async {
    await updateSettings(
      AppSettingsCompanion(activeIconSkin: Value(iconSkin)),
    );
  }

  Future<void> setThemeMode(String themeMode) async {
    await updateSettings(
      AppSettingsCompanion(themeMode: Value(themeMode)),
    );
  }

  Future<void> setLocaleCode(String? localeCode) async {
    await updateSettings(
      AppSettingsCompanion(localeCode: Value(localeCode)),
    );
  }
}
