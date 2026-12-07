import 'package:drift/drift.dart';

import '../../models/blacklist_scope.dart';
import '../kitsu_database.dart';
import '../tables/blacklist_rules_table.dart';
import '../tables/blacklists_table.dart';

part 'blacklists_dao.g.dart';

@DriftAccessor(tables: [Blacklists, BlacklistRules])
class BlacklistsDao extends DatabaseAccessor<KitsuDatabase>
    with _$BlacklistsDaoMixin {
  BlacklistsDao(super.attachedDatabase);

  Future<List<Blacklist>> getAllBlacklists() {
    return (select(blacklists)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  }

  Future<Blacklist?> getGlobalBlacklist() {
    return (select(blacklists)
          ..where((t) => t.scope.equals(BlacklistScope.global.storageKey))
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<Blacklist> ensureGlobalBlacklist({String name = 'Global'}) async {
    final existing = await getGlobalBlacklist();
    if (existing != null) return existing;
    final id = await into(blacklists).insert(
      BlacklistsCompanion.insert(
        scope: BlacklistScope.global,
        name: name,
      ),
    );
    return (select(blacklists)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<Blacklist?> getServerBlacklist(int serverId) {
    return (select(blacklists)
          ..where(
            (t) =>
                t.scope.equals(BlacklistScope.server.storageKey) &
                t.serverId.equals(serverId),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<Blacklist> ensureServerBlacklist(
    int serverId, {
    String name = 'Server',
    String combinationMode = 'merge',
    bool isEnabled = true,
  }) async {
    final existing = await getServerBlacklist(serverId);
    if (existing != null) return existing;
    final id = await into(blacklists).insert(
      BlacklistsCompanion.insert(
        scope: BlacklistScope.server,
        serverId: Value(serverId),
        name: name,
        combinationMode: Value(combinationMode),
        isEnabled: Value(isEnabled),
      ),
    );
    return (select(blacklists)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<Blacklist?> getProfileBlacklist(int profileId) {
    return (select(blacklists)
          ..where(
            (t) =>
                t.scope.equals(BlacklistScope.profile.storageKey) &
                t.profileId.equals(profileId),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<Blacklist> ensureProfileBlacklist(
    int profileId, {
    String name = 'Profile',
    String combinationMode = 'merge',
    bool isEnabled = true,
  }) async {
    final existing = await getProfileBlacklist(profileId);
    if (existing != null) {
      await (update(blacklists)..where((t) => t.id.equals(existing.id))).write(
        BlacklistsCompanion(
          name: Value(name),
          combinationMode: Value(combinationMode),
          isEnabled: Value(isEnabled),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
      return (select(blacklists)..where((t) => t.id.equals(existing.id)))
          .getSingle();
    }
    final id = await into(blacklists).insert(
      BlacklistsCompanion.insert(
        scope: BlacklistScope.profile,
        profileId: Value(profileId),
        name: name,
        combinationMode: Value(combinationMode),
        isEnabled: Value(isEnabled),
      ),
    );
    return (select(blacklists)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<int> insertBlacklist(BlacklistsCompanion entry) {
    return into(blacklists).insert(entry);
  }

  Future<int> updateBlacklistById(int id, BlacklistsCompanion entry) {
    final patch = entry.copyWith(
      id: const Value.absent(),
      updatedAt: entry.updatedAt.present
          ? entry.updatedAt
          : Value(DateTime.now().toUtc()),
    );
    return (update(blacklists)..where((t) => t.id.equals(id))).write(patch);
  }

  Future<int> deleteBlacklist(int id) {
    return (delete(blacklists)..where((t) => t.id.equals(id))).go();
  }

  // --- Rules ---

  Future<List<BlacklistRule>> getRulesForBlacklist(int blacklistId) {
    return (select(blacklistRules)
          ..where((t) => t.blacklistId.equals(blacklistId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<int> countRules({int? blacklistId}) async {
    final countExp = blacklistRules.id.count();
    final query = selectOnly(blacklistRules)..addColumns([countExp]);
    if (blacklistId != null) {
      query.where(blacklistRules.blacklistId.equals(blacklistId));
    }
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  Future<int> insertRule(BlacklistRulesCompanion entry) {
    return into(blacklistRules).insert(entry);
  }

  /// Inserts blacklist rules in chunks using `INSERT OR IGNORE`, skipping
  /// duplicates on `UNIQUE(blacklistId, expression)`.
  ///
  /// Returns the exact count of newly inserted rules.
  Future<int> insertRulesBatchIgnore(
    List<BlacklistRulesCompanion> entries, {
    int chunkSize = 500,
  }) async {
    if (entries.isEmpty) return 0;
    if (chunkSize <= 0) {
      throw ArgumentError.value(chunkSize, 'chunkSize', 'Must be positive');
    }

    final before = await countRules();
    final total = entries.length;

    for (var start = 0; start < total; start += chunkSize) {
      final end = (start + chunkSize > total) ? total : start + chunkSize;
      final chunk = entries.sublist(start, end);
      await batch((b) {
        b.insertAll(blacklistRules, chunk, mode: InsertMode.insertOrIgnore);
      });
    }

    final after = await countRules();
    return after - before;
  }

  Future<int> deleteRule(int id) {
    return (delete(blacklistRules)..where((t) => t.id.equals(id))).go();
  }
}
