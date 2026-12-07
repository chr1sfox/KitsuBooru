import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru_adapter.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/models/auth_type.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/providers/core_providers.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';

bool supportsAccountBlacklist(BooruApiType apiType, AuthType authType) =>
    (apiType == BooruApiType.danbooru || apiType == BooruApiType.e621) &&
    authType != AuthType.anonymous;

/// Only non-secret site rules and preferences are persisted in the profile.
/// Sync progress and errors belong exclusively to the current app session.
class AccountBlacklistState {
  const AccountBlacklistState({
    this.enabled = true,
    this.rules = const [],
    this.syncedAt,
    this.isSyncing = false,
    this.hasError = false,
  });

  final bool enabled;
  final List<String> rules;
  final DateTime? syncedAt;
  final bool isSyncing;
  final bool hasError;

  factory AccountBlacklistState.fromCustomSettingsJson(String? raw) {
    try {
      final settings = raw == null ? null : jsonDecode(raw);
      final account = settings is Map ? settings['accountBlacklist'] : null;
      if (account is! Map) return const AccountBlacklistState();
      final rules = account['rules'];
      final timestamp = account['syncedAt'];
      return AccountBlacklistState(
        enabled: account['enabled'] is bool ? account['enabled'] as bool : true,
        rules: rules is List
            ? List.unmodifiable(rules.whereType<String>())
            : const [],
        syncedAt:
            timestamp is String ? DateTime.tryParse(timestamp)?.toUtc() : null,
      );
    } on FormatException {
      return const AccountBlacklistState();
    }
  }
}

final _accountBlacklistProfileProvider =
    StreamProvider.autoDispose.family<Profile?, int>((ref, id) {
  final dao = ref.watch(profilesDaoProvider);
  return (dao.select(dao.profiles)..where((table) => table.id.equals(id)))
      .watchSingleOrNull();
});

typedef AccountBlacklistSyncStatus = ({bool isSyncing, bool hasError});

final accountBlacklistStateProvider =
    Provider.autoDispose.family<AccountBlacklistState, int>((ref, profileId) {
  final profile =
      ref.watch(_accountBlacklistProfileProvider(profileId)).valueOrNull;
  final cached =
      AccountBlacklistState.fromCustomSettingsJson(profile?.customSettingsJson);
  final status =
      ref.watch(accountBlacklistControllerProvider.select((s) => s[profileId]));
  return AccountBlacklistState(
    enabled: cached.enabled,
    rules: cached.rules,
    syncedAt: cached.syncedAt,
    isSyncing: status?.isSyncing ?? false,
    hasError: status?.hasError ?? false,
  );
});

final accountBlacklistControllerProvider = NotifierProvider<
    AccountBlacklistController,
    Map<int, AccountBlacklistSyncStatus>>(AccountBlacklistController.new);

class AccountBlacklistController
    extends Notifier<Map<int, AccountBlacklistSyncStatus>> {
  final _attempted = <int>{};
  final _inFlight = <int, Future<bool>>{};
  final _tokens = <int, CancelToken>{};
  bool _disposed = false;

  @override
  Map<int, AccountBlacklistSyncStatus> build() {
    ref.onDispose(() {
      _disposed = true;
      for (final token in _tokens.values) {
        token.cancel();
      }
    });
    return const {};
  }

  void _setStatus(int id, {bool isSyncing = false, bool hasError = false}) {
    if (!_disposed) {
      state = Map.unmodifiable(
          {...state, id: (isSyncing: isSyncing, hasError: hasError)});
    }
  }

  /// Always re-read inside the transaction so concurrent toggles and syncs
  /// preserve both each other and unrelated settings keys.
  Future<void> _patch(int profileId, Map<String, Object?> patch,
      {Profile? expectedProfile}) async {
    final dao = ref.read(profilesDaoProvider);
    await dao.attachedDatabase.transaction(() async {
      final profile = await dao.getProfileById(profileId);
      if (profile == null) {
        throw StateError('Account blacklist profile missing');
      }
      if (expectedProfile != null &&
          (profile.serverId != expectedProfile.serverId ||
              profile.authType != expectedProfile.authType ||
              profile.secureStorageKey != expectedProfile.secureStorageKey ||
              profile.username != expectedProfile.username)) {
        throw StateError('Account changed while syncing blacklist');
      }
      // Refuse to overwrite malformed settings rather than discarding them.
      final settings = profile.customSettingsJson?.trim().isNotEmpty != true
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(
              jsonDecode(profile.customSettingsJson!) as Map);
      final cached = AccountBlacklistState.fromCustomSettingsJson(
          profile.customSettingsJson);
      final account = settings['accountBlacklist'];
      settings['accountBlacklist'] = {
        if (account is Map) ...Map<String, dynamic>.from(account),
        'enabled': cached.enabled,
        'rules': cached.rules,
        'syncedAt': cached.syncedAt?.toIso8601String(),
        ...patch,
      };
      await dao.updateProfileById(profileId,
          ProfilesCompanion(customSettingsJson: Value(jsonEncode(settings))));
    });
  }

  Future<void> setEnabled(int profileId, bool enabled) =>
      _patch(profileId, {'enabled': enabled});

  Future<bool> sync(int profileId) {
    if (_disposed) return Future.value(false);
    return _inFlight.putIfAbsent(profileId, () async {
      try {
        return await _sync(profileId);
      } finally {
        _inFlight.remove(profileId);
      }
    });
  }

  Future<bool> _sync(int profileId) async {
    final token = CancelToken();
    _tokens[profileId] = token;
    _setStatus(profileId, isSyncing: true);
    try {
      final profile =
          await ref.read(profilesDaoProvider).getProfileById(profileId);
      if (_disposed || profile == null) return false;
      final server =
          await ref.read(serversDaoProvider).getServerById(profile.serverId);
      if (_disposed ||
          server == null ||
          !supportsAccountBlacklist(server.apiType, profile.authType)) {
        return false;
      }
      final adapter =
          await ref.read(booruAdapterForProfileProvider(profileId).future);
      if (_disposed) return false;
      if (adapter is! AccountBlacklistResolver) {
        throw StateError('Adapter has no account blacklist resolver');
      }
      final rules = await (adapter as AccountBlacklistResolver)
          .fetchAccountBlacklist(cancelToken: token);
      if (_disposed) return false;
      await _patch(
          profileId,
          {
            'rules': rules,
            'syncedAt': DateTime.now().toUtc().toIso8601String(),
          },
          expectedProfile: profile);
      return true;
    } catch (_) {
      // Neither raw responses nor auth failures are logged. Keep the last cache.
      _setStatus(profileId, hasError: true);
      return false;
    } finally {
      _tokens.remove(profileId);
      if (!_disposed && (state[profileId]?.isSyncing ?? false)) {
        _setStatus(profileId);
      }
    }
  }

  /// No timers, retries, or awaited dependency on compilation/offline browsing.
  void ensureSyncedOnce(int profileId) {
    if (_disposed || !_attempted.add(profileId)) return;
    unawaited(Future.microtask(() async {
      try {
        if (_disposed) return;
        final profile =
            await ref.read(profilesDaoProvider).getProfileById(profileId);
        if (_disposed ||
            profile == null ||
            AccountBlacklistState.fromCustomSettingsJson(
                        profile.customSettingsJson)
                    .syncedAt !=
                null) return;
        final server =
            await ref.read(serversDaoProvider).getServerById(profile.serverId);
        if (_disposed ||
            server == null ||
            !supportsAccountBlacklist(server.apiType, profile.authType)) return;
        await sync(profileId);
      } catch (_) {
        // Best effort, including provider/container teardown during a lookup.
      }
    }));
  }
}
