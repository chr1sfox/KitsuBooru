import 'package:drift/drift.dart';

import '../kitsu_database.dart';
import '../tables/profiles_table.dart';

part 'profiles_dao.g.dart';

@DriftAccessor(tables: [Profiles])
class ProfilesDao extends DatabaseAccessor<KitsuDatabase>
    with _$ProfilesDaoMixin {
  ProfilesDao(super.attachedDatabase);

  Future<List<Profile>> getAllProfiles() {
    return (select(profiles)
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Stream<List<Profile>> watchAllProfiles() {
    return (select(profiles)
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  Future<List<Profile>> getProfilesByServer(int serverId) {
    return (select(profiles)
          ..where((t) => t.serverId.equals(serverId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  Future<Profile?> getProfileById(int id) {
    return (select(profiles)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Profile?> getProfileBySourceProfileId(int sourceProfileId) async {
    final matches = await (select(profiles)
          ..where((t) => t.sourceProfileId.equals(sourceProfileId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(2))
        .get();
    if (matches.length == 1) {
      return matches.first;
    }
    return null;
  }

  Future<Profile?> getProfileByServerAndSourceProfileId(
    int serverId,
    int sourceProfileId,
  ) {
    return (select(profiles)
          ..where(
            (t) =>
                t.serverId.equals(serverId) &
                t.sourceProfileId.equals(sourceProfileId),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<Profile?> getProfileByServerAndName(int serverId, String name) {
    return (select(profiles)
          ..where((t) => t.serverId.equals(serverId) & t.name.equals(name))
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<int> insertProfile(ProfilesCompanion entry) {
    return into(profiles).insert(entry);
  }

  Future<int> updateProfileById(int id, ProfilesCompanion entry) {
    final patch = entry.copyWith(
      id: const Value.absent(),
      updatedAt: entry.updatedAt.present
          ? entry.updatedAt
          : Value(DateTime.now().toUtc()),
    );
    return (update(profiles)..where((t) => t.id.equals(id))).write(patch);
  }

  /// Idempotently inserts or updates a profile during backup import.
  ///
  /// Matches by `(serverId, sourceProfileId)` first (when `serverId` is present
  /// and `sourceProfileId` is present and non-null), then falls back to
  /// `(serverId, name)`. Never matches or overwrites a profile belonging to a
  /// different server.
  Future<({Profile profile, bool inserted})> upsertImportedProfile(
    ProfilesCompanion entry,
  ) async {
    Profile? existing;
    if (entry.serverId.present &&
        entry.sourceProfileId.present &&
        entry.sourceProfileId.value != null) {
      existing = await getProfileByServerAndSourceProfileId(
        entry.serverId.value,
        entry.sourceProfileId.value!,
      );
    }
    if (existing == null && entry.serverId.present && entry.name.present) {
      existing = await getProfileByServerAndName(
        entry.serverId.value,
        entry.name.value,
      );
    }

    if (existing == null) {
      final id = await into(profiles).insert(entry);
      final inserted = await (select(profiles)..where((t) => t.id.equals(id)))
          .getSingle();
      return (profile: inserted, inserted: true);
    }

    final existingId = existing.id;
    final patch = entry.copyWith(
      id: const Value.absent(),
      createdAt: const Value.absent(),
      updatedAt: entry.updatedAt.present
          ? entry.updatedAt
          : Value(DateTime.now().toUtc()),
    );
    await (update(profiles)..where((t) => t.id.equals(existingId)))
        .write(patch);
    final updated = await (select(profiles)
          ..where((t) => t.id.equals(existingId)))
        .getSingle();
    return (profile: updated, inserted: false);
  }

  Future<int> deleteProfile(int id) {
    return (delete(profiles)..where((t) => t.id.equals(id))).go();
  }

  Future<int> countProfiles() async {
    final countExp = profiles.id.count();
    final query = selectOnly(profiles)..addColumns([countExp]);
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }
}
