import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/search/search.dart';
import 'search_test.dart' as helpers;

void main() {
  test('switches profiles and persists each query independently', () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final server = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Example',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://example.test'));
    final first = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
        serverId: server,
        name: 'first',
        alwaysIncludeTagsJson: const Value('["fixed"]')));
    final second = await db.profilesDao.insertProfile(
        ProfilesCompanion.insert(serverId: server, name: 'second'));
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      booruAdapterForProfileProvider(first)
          .overrideWith((ref) async => helpers.adapter()),
      booruAdapterForProfileProvider(second)
          .overrideWith((ref) async => helpers.adapter()),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    expect((await container.read(activeProfileProvider.future))!.profile.id,
        first);
    await container.read(activeProfileProvider.notifier).switchProfile(second);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await container.read(activeProfileProvider.future))!.profile.id,
        second);
    await container.read(profileSearchControllerProvider(first).future);
    await container
        .read(profileSearchControllerProvider(first).notifier)
        .setQuery('Cat -dog');
    await container.read(profileSearchControllerProvider(second).future);
    await container
        .read(profileSearchControllerProvider(second).notifier)
        .setQuery('other');
    expect((await db.feedSessionsDao.getSessionForProfile(first))!.searchQuery,
        'Cat -dog');
    expect((await db.feedSessionsDao.getSessionForProfile(second))!.searchQuery,
        'other');
    container.invalidate(profileSearchControllerProvider(first));
    final restored =
        await container.read(profileSearchControllerProvider(first).future);
    expect(restored.rawQuery, 'Cat -dog');
    expect(restored.effectiveTags, ['Cat', '-dog', 'fixed']);
    await db.profilesDao.deleteProfile(second);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await container.read(activeProfileProvider.future))!.profile.id,
        first);
  });
}
