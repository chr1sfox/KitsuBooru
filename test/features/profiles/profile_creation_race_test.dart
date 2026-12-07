import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/in_memory_secure_credential_store.dart';
import 'package:kitsu/features/profiles/providers/profile_manager_provider.dart';
import 'package:kitsu/features/search/search.dart';

class _DelayedStore extends InMemorySecureCredentialStore {
  final writing = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> writeCredentials(
      String key, ProfileCredentials credentials) async {
    writing.complete();
    await release.future;
    await super.writeCredentials(key, credentials);
  }
}

void main() {
  for (final failActivation in [false, true]) {
    test(
        'profile creation rolls back metadata and secrets (activation failure: $failActivation)',
        () async {
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      final store = InMemorySecureCredentialStore(
        failOnWriteCallNumber: failActivation ? null : 1,
      );
      final container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        secureCredentialStoreProvider.overrideWithValue(store),
      ]);
      addTearDown(() async {
        container.dispose();
        await db.close();
      });
      await db.settingsDao.getSettings();
      if (failActivation) {
        await db.customStatement('''
          CREATE TRIGGER reject_activation BEFORE UPDATE OF active_profile_id ON settings
          BEGIN SELECT RAISE(ABORT, 'synthetic activation failure'); END
        ''');
      }
      await expectLater(
          container.read(profileManagerProvider).createProfile(
                name: 'Synthetic account',
                baseUrl: 'https://e621.net',
                apiType: BooruApiType.e621,
                authType: AuthType.apiKey,
                credentials: const ProfileCredentials(
                    login: 'synthetic-user', apiKey: 'synthetic-key'),
              ),
          throwsA(isA<Exception>()));
      expect(await db.profilesDao.getAllProfiles(), isEmpty);
      expect((await db.settingsDao.getSettings()).activeProfileId, isNull);
      expect(store.isEmpty, isTrue);
    });
  }

  test(
      'first authenticated profile is published only after secure storage is ready',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final store = _DelayedStore();
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      secureCredentialStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final published = <Profile>[];
    container.listen(activeProfileProvider, (_, next) {
      final profile = next.asData?.value?.profile;
      if (profile != null) published.add(profile);
    }, fireImmediately: true);
    expect(await container.read(activeProfileProvider.future), isNull);
    final creating = container.read(profileManagerProvider).createProfile(
          name: 'Synthetic account',
          baseUrl: 'https://e621.net',
          apiType: BooruApiType.e621,
          authType: AuthType.apiKey,
          credentials: const ProfileCredentials(
              login: 'synthetic-user', apiKey: 'synthetic-key'),
        );
    await store.writing.future;
    // Let SQLite watch notifications propagate while the Keystore is blocked.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final publishedBeforeCredentials = List<Profile>.of(published);
    store.release.complete();
    final id = await creating;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(publishedBeforeCredentials, isEmpty,
        reason: 'The feed must never cache an adapter from a partial profile');
    expect(published, isNotEmpty);
    expect(published.every((p) => p.secureStorageKey != null), isTrue);
    expect(published.last.id, id);
  });
}
