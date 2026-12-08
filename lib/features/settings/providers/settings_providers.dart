import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/kitsu_database.dart';
import '../../../core/providers/core_providers.dart';
import '../models/kitsu_settings_models.dart';
import '../services/storage_cache_service.dart';

final storageCacheServiceProvider =
    Provider<StorageCacheService>((ref) => StorageCacheService());

final settingsImageCacheProvider =
    Provider<ImageCache>((ref) => PaintingBinding.instance.imageCache);

enum SettingsFailure { load, save }

final kitsuSettingsControllerProvider =
    AsyncNotifierProvider<KitsuSettingsController, KitsuAppPreferences>(
        KitsuSettingsController.new);

class KitsuSettingsController extends AsyncNotifier<KitsuAppPreferences> {
  Future<void> _pending = Future.value();
  bool _disposed = false;
  KitsuAppPreferences _confirmed = const KitsuAppPreferences();
  final _edits = <KitsuAppPreferences Function(KitsuAppPreferences)>[];

  @override
  Future<KitsuAppPreferences> build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    final dao = ref.watch(settingsDaoProvider);
    final first = Completer<KitsuAppPreferences>();
    final subscription = dao.watchSettings().listen((row) {
      final preferences = KitsuAppPreferences.fromAppSetting(row);
      if (!first.isCompleted) {
        _confirmed = preferences;
        first.complete(preferences);
      } else if (_edits.isEmpty) {
        _confirmed = preferences;
        state = AsyncData(preferences);
      }
    }, onError: (Object _, StackTrace stack) {
      if (!first.isCompleted) {
        first.completeError(SettingsFailure.load, stack);
      } else if (_edits.isEmpty) {
        state = AsyncError(SettingsFailure.load, stack);
      }
    });
    ref.onDispose(subscription.cancel);
    return first.future;
  }

  /// Publishes immediately so controls animate on the next frame. Persistence
  /// stays serialized and reads the latest row to preserve external profile edits.
  /// Changes must be pure: queued changes are replayed after a save or rollback.
  Future<void> updatePreferences(
      KitsuAppPreferences Function(KitsuAppPreferences current) change) {
    final previous = state.valueOrNull;
    if (previous == null) {
      return future.then((_) => updatePreferences(change));
    }
    try {
      final next = change(previous);
      _edits.add(change);
      state = AsyncData(next);
    } catch (_) {
      return Future.error(SettingsFailure.save);
    }
    final dao = ref.read(settingsDaoProvider);
    final db = ref.read(kitsuDatabaseProvider);
    final result = _pending.then((_) async {
      var rollback = _confirmed;
      try {
        final saved = await db.transaction(() async {
          final row = await dao.getSettings();
          rollback = KitsuAppPreferences.fromAppSetting(row);
          final next = change(rollback);
          return dao.updateSettings(next.toCompanion(existing: row));
        });
        _confirmed = KitsuAppPreferences.fromAppSetting(saved);
      } catch (_) {
        _confirmed = rollback;
        throw SettingsFailure.save;
      } finally {
        _edits.removeAt(0);
        if (!_disposed) {
          // A finished write must never revert a newer optimistic switch value.
          state = AsyncData(_edits.fold(_confirmed, (p, edit) => edit(p)));
        }
      }
    });
    _pending = result.catchError((Object _) {});
    return result;
  }

  Future<void> setFlagSecureEnabled(bool value) =>
      updatePreferences((p) => p.copyWith(flagSecureEnabled: value));
  Future<void> setHideInRecentsEnabled(bool value) =>
      updatePreferences((p) => p.copyWith(hideInRecentsEnabled: value));
  Future<void> setAppLockEnabled(bool value) =>
      updatePreferences((p) => p.copyWith(appLockEnabled: value));
  Future<void> setBiometricUnlockEnabled(bool value) =>
      updatePreferences((p) => p.copyWith(biometricUnlockEnabled: value));
  Future<void> setPinRecoveryEnabled(bool value) =>
      updatePreferences((p) => p.copyWith(pinRecoveryEnabled: value));
  Future<void> setAppLockTimeoutSeconds(int value) {
    if (!const [0, 30, 60, 300].contains(value)) {
      return Future.error(ArgumentError.value(value));
    }
    return updatePreferences((p) => p.copyWith(appLockTimeoutSeconds: value));
  }

  Future<void> setThemeMode(KitsuThemeMode value) =>
      updatePreferences((p) => p.copyWith(themeMode: value));
  Future<void> setColorPalette(KitsuColorPalette value) =>
      updatePreferences((p) => p.copyWith(colorPalette: value));
  Future<void> setUseDynamicColor(bool value) =>
      updatePreferences((p) => p.copyWith(useDynamicColor: value));
  Future<void> setNsfwBlurMode(NsfwBlurMode value) =>
      updatePreferences((p) => p.copyWith(nsfwBlurMode: value));
  Future<void> setFeedLongPressAction(FeedLongPressAction value) =>
      updatePreferences((p) => p.copyWith(feedLongPressAction: value));
  Future<void> setFeedBookmarkButtonMode(FeedBookmarkButtonMode value) =>
      updatePreferences((p) => p.copyWith(feedBookmarkButtonMode: value));
  Future<void> setViewerLongPressAction(ViewerLongPressAction value) =>
      updatePreferences((p) => p.copyWith(viewerLongPressAction: value));
  Future<void> setLocaleCode(String? value) => updatePreferences(
      (p) => p.copyWith(localeCode: value, clearLocale: value == null));
  Future<void> setReduceAnimations(bool value) =>
      updatePreferences((p) => p.copyWith(reduceAnimations: value));
  Future<void> setActiveIconSkin(String value) =>
      updatePreferences((p) => p.copyWith(activeIconSkin: value));
  Future<void> setActiveProfileId(int? value) => updatePreferences((p) =>
      p.copyWith(activeProfileId: value, clearActiveProfile: value == null));
  Future<void> setFeedConfig(FeedViewConfig value) =>
      updatePreferences((p) => p.copyWith(feedConfig: value));
  Future<void> updateFeed(FeedViewConfig Function(FeedViewConfig) change) =>
      updatePreferences((p) => p.copyWith(feedConfig: change(p.feedConfig)));
  Future<void> setViewerSettings(ViewerSettings value) =>
      updatePreferences((p) => p.copyWith(viewerSettings: value));
  Future<void> updateViewer(ViewerSettings Function(ViewerSettings) change) =>
      updatePreferences(
          (p) => p.copyWith(viewerSettings: change(p.viewerSettings)));
  Future<void> setDownloadSettings(DownloadSettings value) =>
      updatePreferences((p) => p.copyWith(downloadSettings: value));
  Future<void> updateDownloads(
          DownloadSettings Function(DownloadSettings) change) =>
      updatePreferences(
          (p) => p.copyWith(downloadSettings: change(p.downloadSettings)));
  Future<void> setRamBudgetConfig(RamBudgetConfig value) =>
      updatePreferences((p) => p.copyWith(ramBudgetConfig: value));
  Future<void> setMaxDiskCacheBytes(int value) =>
      updatePreferences((p) => p.copyWith(maxDiskCacheBytes: value));
}

typedef SettingsLayers = ({
  SettingsOverrideLayer server,
  SettingsOverrideLayer profile,
});

/// A joined stream follows profile edits, server edits, reassignment, deletion,
/// and cascade deletion. Missing profiles safely inherit global preferences.
final settingsLayersProvider =
    StreamProvider.autoDispose.family<SettingsLayers, int?>((ref, profileId) {
  const empty = SettingsOverrideLayer();
  if (profileId == null) {
    return Stream.value((server: empty, profile: empty));
  }
  final db = ref.watch(kitsuDatabaseProvider);
  final query = db.select(db.profiles).join([
    leftOuterJoin(db.servers, db.servers.id.equalsExp(db.profiles.serverId)),
  ])
    ..where(db.profiles.id.equals(profileId));
  return query.watch().map((rows) {
    if (rows.isEmpty) return (server: empty, profile: empty);
    final row = rows.single;
    final profile = row.readTable(db.profiles);
    final server = row.readTableOrNull(db.servers);
    final extra = decodeSettingsJson(server?.extraConfigJson);
    final overrides = extra['settingsOverrides'];
    return (
      server: SettingsOverrideLayer.fromJson(
          overrides is Map<String, dynamic> ? overrides : {}),
      profile: SettingsOverrideLayer.fromJsonString(profile.customSettingsJson),
    );
  });
});

final effectiveFeedConfigProvider = FutureProvider.autoDispose
    .family<FeedViewConfig, int?>((ref, profileId) async {
  final global = await ref.watch(kitsuSettingsControllerProvider.future);
  final layers = await ref.watch(settingsLayersProvider(profileId).future);
  return const SettingsInheritanceResolver().resolveFeed(
      global: global.feedConfig,
      server: layers.server,
      profile: layers.profile);
});

final effectiveViewerSettingsProvider = FutureProvider.autoDispose
    .family<ViewerSettings, int?>((ref, profileId) async {
  final global = await ref.watch(kitsuSettingsControllerProvider.future);
  final layers = await ref.watch(settingsLayersProvider(profileId).future);
  return const SettingsInheritanceResolver().resolveViewer(
      global: global.viewerSettings,
      server: layers.server,
      profile: layers.profile);
});

final effectiveDownloadSettingsProvider = FutureProvider.autoDispose
    .family<DownloadSettings, int?>((ref, profileId) async {
  final global = await ref.watch(kitsuSettingsControllerProvider.future);
  final layers = await ref.watch(settingsLayersProvider(profileId).future);
  return const SettingsInheritanceResolver().resolveDownload(
      global: global.downloadSettings,
      server: layers.server,
      profile: layers.profile);
});

/// Persistence seam for Wave 2's profile/server inheritance editor. Writes
/// only the allowlisted settings and preserves other non-settings JSON keys.
final settingsOverrideStoreProvider = Provider<SettingsOverrideStore>(
    (ref) => SettingsOverrideStore(ref.watch(kitsuDatabaseProvider)));

class SettingsOverrideStore {
  SettingsOverrideStore(this._database);
  final KitsuDatabase _database;

  Future<void> updateProfile(int id,
          SettingsOverrideLayer Function(SettingsOverrideLayer) change) =>
      _database.transaction(() async {
        final dao = _database.profilesDao;
        final row = await dao.getProfileById(id);
        if (row == null) return;
        final json = decodeSettingsJson(row.customSettingsJson);
        final next = change(SettingsOverrideLayer.fromJson(json));
        json.remove('feed');
        json.remove('viewer');
        json.remove('download');
        json.addAll(next.toJson());
        await dao.updateProfileById(
            id, ProfilesCompanion(customSettingsJson: Value(jsonEncode(json))));
      });

  Future<void> updateServer(int id,
          SettingsOverrideLayer Function(SettingsOverrideLayer) change) =>
      _database.transaction(() async {
        final row = await _database.serversDao.getServerById(id);
        if (row == null) return;
        final json = decodeSettingsJson(row.extraConfigJson);
        final current = json['settingsOverrides'];
        final next = change(SettingsOverrideLayer.fromJson(
            current is Map<String, dynamic> ? current : {}));
        if (next.isEmpty) {
          json.remove('settingsOverrides');
        } else {
          json['settingsOverrides'] = next.toJson();
        }
        await (_database.update(_database.servers)
              ..where((s) => s.id.equals(id)))
            .write(ServersCompanion(
                extraConfigJson: Value(jsonEncode(json)),
                updatedAt: Value(DateTime.now().toUtc())));
      });
}
