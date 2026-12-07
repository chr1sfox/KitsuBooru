import 'package:drift/drift.dart';

import '../kitsu_database.dart';
import '../tables/servers_table.dart';

part 'servers_dao.g.dart';

@DriftAccessor(tables: [Servers])
class ServersDao extends DatabaseAccessor<KitsuDatabase>
    with _$ServersDaoMixin {
  ServersDao(super.attachedDatabase);

  Future<List<Server>> getAllServers() {
    return (select(servers)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  }

  Stream<List<Server>> watchAllServers() {
    return (select(servers)..orderBy([(t) => OrderingTerm.asc(t.id)])).watch();
  }

  Future<Server?> getServerById(int id) {
    return (select(servers)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Server?> getServerByBaseUrl(String normalizedBaseUrl) {
    return (select(servers)..where((t) => t.baseUrl.equals(normalizedBaseUrl)))
        .getSingleOrNull();
  }

  Future<int> insertServer(ServersCompanion entry) {
    return into(servers).insert(entry);
  }

  Future<Server> upsertByBaseUrl(ServersCompanion entry) async {
    final result = await upsertByBaseUrlWithStatus(entry);
    return result.server;
  }

  /// Inserts a new server or updates the existing server matching [entry.baseUrl].
  ///
  /// Returns both the persisted [Server] row and whether it was newly inserted.
  Future<({Server server, bool inserted})> upsertByBaseUrlWithStatus(
    ServersCompanion entry,
  ) async {
    if (!entry.baseUrl.present) {
      throw ArgumentError('ServersCompanion.baseUrl must be present for upsert');
    }
    final normalizedUrl = entry.baseUrl.value;
    final existing = await getServerByBaseUrl(normalizedUrl);
    if (existing == null) {
      final id = await into(servers).insert(entry);
      final inserted = await (select(servers)..where((t) => t.id.equals(id)))
          .getSingle();
      return (server: inserted, inserted: true);
    }

    final patch = entry.copyWith(
      id: const Value.absent(),
      createdAt: const Value.absent(),
      updatedAt: entry.updatedAt.present
          ? entry.updatedAt
          : Value(DateTime.now().toUtc()),
    );
    await (update(servers)..where((t) => t.id.equals(existing.id))).write(patch);
    final updated = await (select(servers)
          ..where((t) => t.id.equals(existing.id)))
        .getSingle();
    return (server: updated, inserted: false);
  }

  Future<int> deleteServer(int id) {
    return (delete(servers)..where((t) => t.id.equals(id))).go();
  }

  Future<int> countServers() async {
    final countExp = servers.id.count();
    final query = selectOnly(servers)..addColumns([countExp]);
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }
}
