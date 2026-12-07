import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/daos/blacklists_dao.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/models/blacklist_scope.dart';
import '../../../core/providers/core_providers.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';
import '../engine/blacklist_rule_parser.dart';
import '../engine/effective_blacklist_engine.dart';
import 'account_blacklist_provider.dart';

class BlacklistTarget {
  const BlacklistTarget.global()
      : scope = BlacklistScope.global,
        id = null;
  const BlacklistTarget.server(int serverId)
      : scope = BlacklistScope.server,
        id = serverId;
  const BlacklistTarget.profile(int profileId)
      : scope = BlacklistScope.profile,
        id = profileId;
  final BlacklistScope scope;
  final int? id;

  bool contains(Blacklist list) =>
      list.scope == scope &&
      switch (scope) {
        BlacklistScope.global => true,
        BlacklistScope.server => list.serverId == id,
        BlacklistScope.profile => list.profileId == id,
      };

  @override
  bool operator ==(Object other) =>
      other is BlacklistTarget && other.scope == scope && other.id == id;
  @override
  int get hashCode => Object.hash(scope, id);
}

class BlacklistSnapshot {
  BlacklistSnapshot(
      Iterable<Blacklist> blacklists, Iterable<BlacklistRule> rules)
      : blacklists = List.unmodifiable(blacklists),
        rules = List.unmodifiable(rules);
  final List<Blacklist> blacklists;
  final List<BlacklistRule> rules;

  BlacklistSnapshot forTarget(BlacklistTarget target) {
    final lists = blacklists.where(target.contains).toList();
    final ids = lists.map((list) => list.id).toSet();
    return BlacklistSnapshot(
        lists, rules.where((rule) => ids.contains(rule.blacklistId)));
  }
}

/// A joined watch yields a coherent list/rule snapshot after each transaction.
/// Uses DAO table accessors because the Stage 1 DAO has no watch methods.
final blacklistSnapshotProvider =
    StreamProvider.autoDispose<BlacklistSnapshot>((ref) {
  final dao = ref.watch(blacklistsDaoProvider);
  final query = dao.select(dao.blacklists).join([
    leftOuterJoin(dao.blacklistRules,
        dao.blacklistRules.blacklistId.equalsExp(dao.blacklists.id)),
  ])
    ..orderBy([
      OrderingTerm.asc(dao.blacklists.id),
      OrderingTerm.asc(dao.blacklistRules.sortOrder),
      OrderingTerm.asc(dao.blacklistRules.id)
    ]);
  return query.watch().map((rows) {
    final lists = <int, Blacklist>{};
    final rules = <BlacklistRule>[];
    for (final row in rows) {
      final list = row.readTable(dao.blacklists);
      lists[list.id] = list;
      final rule = row.readTableOrNull(dao.blacklistRules);
      if (rule != null) rules.add(rule);
    }
    return BlacklistSnapshot(lists.values, rules);
  });
});

final globalBlacklistsProvider =
    Provider.autoDispose<AsyncValue<BlacklistSnapshot>>((ref) => ref
        .watch(blacklistSnapshotProvider)
        .whenData(
            (snapshot) => snapshot.forTarget(const BlacklistTarget.global())));
final serverBlacklistsProvider = Provider.autoDispose
    .family<AsyncValue<BlacklistSnapshot>, int>((ref, id) => ref
        .watch(blacklistSnapshotProvider)
        .whenData(
            (snapshot) => snapshot.forTarget(BlacklistTarget.server(id))));
final profileBlacklistsProvider = Provider.autoDispose
    .family<AsyncValue<BlacklistSnapshot>, int>((ref, id) => ref
        .watch(blacklistSnapshotProvider)
        .whenData(
            (snapshot) => snapshot.forTarget(BlacklistTarget.profile(id))));

final _blacklistProfileProvider =
    StreamProvider.autoDispose.family<Profile?, int>((ref, id) {
  final dao = ref.watch(profilesDaoProvider);
  return (dao.select(dao.profiles)..where((table) => table.id.equals(id)))
      .watchSingleOrNull();
});

final _blacklistServerProvider =
    StreamProvider.autoDispose.family<Server?, int>((ref, id) {
  final dao = ref.watch(serversDaoProvider);
  return (dao.select(dao.servers)..where((table) => table.id.equals(id)))
      .watchSingleOrNull();
});

enum BlacklistManagerErrorCode {
  profileNotFound,
  ruleNotFound,
  duplicateRule,
  invalidTag
}

class BlacklistManagerException implements Exception {
  const BlacklistManagerException(this.code);
  final BlacklistManagerErrorCode code;
}

final _compiledBlacklistProvider = FutureProvider.autoDispose
    .family<EffectiveBlacklistEngine, int>((ref, profileId) async {
  // Watch both dependencies before awaiting either one.
  final profileFuture = ref.watch(_blacklistProfileProvider(profileId).future);
  final snapshotFuture = ref.watch(blacklistSnapshotProvider.future);
  final profile = await profileFuture;
  if (profile == null) {
    throw const BlacklistManagerException(
        BlacklistManagerErrorCode.profileNotFound);
  }
  final snapshot = await snapshotFuture;
  final server =
      await ref.watch(_blacklistServerProvider(profile.serverId).future);
  final accountState =
      AccountBlacklistState.fromCustomSettingsJson(profile.customSettingsJson);
  final supported = server != null &&
      supportsAccountBlacklist(server.apiType, profile.authType);
  if (supported &&
      accountState.syncedAt == null &&
      ref.exists(booruAdapterForProfileProvider(profileId))) {
    // Feed already owns the adapter. Pure local filtering must never initialize
    // credentials/networking (including in tests without an adapter override).
    ref
        .read(accountBlacklistControllerProvider.notifier)
        .ensureSyncedOnce(profileId);
  }
  return EffectiveBlacklistEngine.compile(
      profileId: profileId,
      serverId: profile.serverId,
      blacklists: snapshot.blacklists,
      rules: snapshot.rules,
      extraRuleExpressions:
          supported && accountState.enabled ? accountState.rules : const []);
});

/// Async until profile and DAO rules are loaded. Consumers must await this
/// before exposing posts; loading/error is never treated as an empty blacklist.
/// Bypass updates reuse compilation and preserve this profile session's counts.
final effectiveBlacklistProvider = FutureProvider.autoDispose
    .family<EffectiveBlacklistEngine, int>((ref, profileId) async {
  final compiled = ref.watch(_compiledBlacklistProvider(profileId).future);
  final bypassed = ref.watch(blacklistSessionBypassProvider(profileId));
  return (await compiled).withBypass(bypassed);
});

final blacklistManagerControllerProvider =
    NotifierProvider<BlacklistManagerController, Set<int>>(
        BlacklistManagerController.new);
final blacklistSessionBypassProvider = Provider.family<bool, int>((ref, id) =>
    ref.watch(
        blacklistManagerControllerProvider.select((ids) => ids.contains(id))));

class BlacklistRuleSearchResult {
  const BlacklistRuleSearchResult(this.blacklist, this.rule);
  final Blacklist blacklist;
  final BlacklistRule rule;
}

/// All writes are serialized by Drift transactions, including deduplication.
/// Container names are supplied by localized UI; empty names have no UI text.
class BlacklistManagerController extends Notifier<Set<int>> {
  static const _parser = BlacklistRuleParser();
  BlacklistsDao get _dao => ref.read(blacklistsDaoProvider);

  @override
  Set<int> build() => const {};

  void toggleSessionBypass(int profileId) =>
      setSessionBypass(profileId, !state.contains(profileId));
  void setSessionBypass(int profileId, bool bypassed) {
    final next = {...state};
    bypassed ? next.add(profileId) : next.remove(profileId);
    state = Set.unmodifiable(next);
  }

  Future<BlacklistSnapshot> loadScope(BlacklistTarget target) async {
    final lists =
        (await _dao.getAllBlacklists()).where(target.contains).toList();
    final rules = <BlacklistRule>[];
    for (final list in lists) {
      rules.addAll(await _dao.getRulesForBlacklist(list.id));
    }
    return BlacklistSnapshot(lists, rules);
  }

  Future<Blacklist> _ensureScope(BlacklistTarget target, String name) async {
    final existing = (await _dao.getAllBlacklists()).where(target.contains);
    if (existing.isNotEmpty) return existing.first;
    // Do not call ensureProfileBlacklist: it resets imported replace/enabled
    // metadata on an existing row. New containers always use default merge.
    final id = await _dao.insertBlacklist(BlacklistsCompanion.insert(
      scope: target.scope,
      serverId: Value(target.scope == BlacklistScope.server ? target.id : null),
      profileId:
          Value(target.scope == BlacklistScope.profile ? target.id : null),
      name: name,
    ));
    return (await _dao.getAllBlacklists()).firstWhere((list) => list.id == id);
  }

  Future<int> addRule(BlacklistTarget target, String expression,
      {String scopeName = '', bool isEnabled = true}) {
    final normalized = _parser.parse(expression).expression;
    return _dao.attachedDatabase.transaction(() async {
      final list = await _ensureScope(target, scopeName);
      for (final rule in await _dao.getRulesForBlacklist(list.id)) {
        if (_parser.normalize(rule.expression) == normalized) return rule.id;
      }
      return _dao.insertRule(BlacklistRulesCompanion.insert(
          blacklistId: list.id,
          expression: normalized,
          isEnabled: Value(isEnabled)));
    });
  }

  Future<int> quickAddTag(BlacklistTarget target, String tag,
      {String scopeName = ''}) {
    final parsed = _parser.parse(tag);
    if (parsed.conditions.length != 1 ||
        parsed.conditions.single.isNegated ||
        parsed.expression.contains(':')) {
      throw const BlacklistManagerException(
          BlacklistManagerErrorCode.invalidTag);
    }
    return addRule(target, parsed.expression, scopeName: scopeName);
  }

  Future<BlacklistRule> _getRule(int ruleId) async {
    final rule = await (_dao.select(_dao.blacklistRules)
          ..where((table) => table.id.equals(ruleId)))
        .getSingleOrNull();
    if (rule == null) {
      throw const BlacklistManagerException(
          BlacklistManagerErrorCode.ruleNotFound);
    }
    return rule;
  }

  Future<void> editRule(int ruleId, String expression) {
    final normalized = _parser.parse(expression).expression;
    return _dao.attachedDatabase.transaction(() async {
      final rule = await _getRule(ruleId);
      final siblings = await _dao.getRulesForBlacklist(rule.blacklistId);
      if (siblings.any((other) =>
          other.id != ruleId &&
          _parser.normalize(other.expression) == normalized)) {
        throw const BlacklistManagerException(
            BlacklistManagerErrorCode.duplicateRule);
      }
      await (_dao.update(_dao.blacklistRules)
            ..where((table) => table.id.equals(ruleId)))
          .write(BlacklistRulesCompanion(
              expression: Value(normalized),
              updatedAt: Value(DateTime.now().toUtc())));
    });
  }

  Future<void> toggleRule(int ruleId) =>
      _dao.attachedDatabase.transaction(() async {
        final rule = await _getRule(ruleId);
        await (_dao.update(_dao.blacklistRules)
              ..where((table) => table.id.equals(ruleId)))
            .write(BlacklistRulesCompanion(
                isEnabled: Value(!rule.isEnabled),
                updatedAt: Value(DateTime.now().toUtc())));
      });

  Future<void> deleteRule(int ruleId) async {
    await _dao.deleteRule(ruleId);
  }

  /// If multiple imported containers share a scope, toggle all together.
  Future<void> toggleScope(BlacklistTarget target, {String scopeName = ''}) =>
      _dao.attachedDatabase.transaction(() async {
        final list = await _ensureScope(target, scopeName);
        final lists =
            (await _dao.getAllBlacklists()).where(target.contains).toList();
        final enabled = !lists.any((entry) => entry.isEnabled);
        for (final entry in lists.isEmpty ? [list] : lists) {
          await _dao.updateBlacklistById(
              entry.id, BlacklistsCompanion(isEnabled: Value(enabled)));
        }
      });

  Future<List<BlacklistRuleSearchResult>> searchRules(String query,
      {Iterable<BlacklistTarget>? targets}) async {
    final normalized = _parser.normalize(query);
    final results = <BlacklistRuleSearchResult>[];
    for (final list in await _dao.getAllBlacklists()) {
      if (targets != null && !targets.any((target) => target.contains(list))) {
        continue;
      }
      for (final rule in await _dao.getRulesForBlacklist(list.id)) {
        if (_parser.normalize(rule.expression).contains(normalized)) {
          results.add(BlacklistRuleSearchResult(list, rule));
        }
      }
    }
    return results;
  }
}
