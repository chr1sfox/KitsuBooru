import 'package:drift/drift.dart';

import '../kitsu_database.dart';
import '../tables/feed_sessions_table.dart';

part 'feed_sessions_dao.g.dart';

@DriftAccessor(tables: [FeedSessions])
class FeedSessionsDao extends DatabaseAccessor<KitsuDatabase>
    with _$FeedSessionsDaoMixin {
  FeedSessionsDao(super.attachedDatabase);

  Future<FeedSession?> getSessionForProfile(int profileId) {
    return (select(feedSessions)..where((t) => t.profileId.equals(profileId)))
        .getSingleOrNull();
  }

  /// Inserts or updates the single active feed session for `entry.profileId`.
  Future<FeedSession> upsertSession(FeedSessionsCompanion entry) async {
    if (!entry.profileId.present) {
      throw ArgumentError(
        'FeedSessionsCompanion.profileId must be present for upsert',
      );
    }
    final profileId = entry.profileId.value;
    final now = DateTime.now().toUtc();
    final existing = await getSessionForProfile(profileId);
    if (existing == null) {
      final id = await into(feedSessions).insert(
        entry.copyWith(
          updatedAt: entry.updatedAt.present ? entry.updatedAt : Value(now),
        ),
      );
      return (select(feedSessions)..where((t) => t.id.equals(id))).getSingle();
    }

    final patch = entry.copyWith(
      id: const Value.absent(),
      profileId: const Value.absent(),
      updatedAt: entry.updatedAt.present ? entry.updatedAt : Value(now),
    );
    await (update(feedSessions)..where((t) => t.id.equals(existing.id)))
        .write(patch);
    return (select(feedSessions)..where((t) => t.id.equals(existing.id)))
        .getSingle();
  }

  Future<int> deleteSessionForProfile(int profileId) {
    return (delete(feedSessions)..where((t) => t.profileId.equals(profileId)))
        .go();
  }
}
