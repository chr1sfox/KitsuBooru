import 'dart:async';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/in_memory_secure_credential_store.dart';
import 'package:kitsu/features/booru_adapters/booru_adapters.dart';
import 'package:kitsu/features/privacy/privacy.dart';
import 'package:kitsu/features/profiles/providers/profile_manager_provider.dart';

void main() {
  test('external dialog finishing after resume', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final c = container.read(appLockControllerProvider.notifier);
    c.unlockDirect();
    final done = Completer<void>();
    final f = c.runWithoutAutoLock(() => done.future);
    final now = DateTime.now();
    c.onAppBackgrounded(now.subtract(const Duration(minutes: 2)),
        appLockEnabled: true, timeoutSeconds: 30);
    await c.onAppResumed(now: now, appLockEnabled: true, timeoutSeconds: 30);
    done.complete();
    await f;
    expect(container.read(appLockControllerProvider).isLocked, isTrue);
  });
  test('changing site requires renewed credentials', () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      secureCredentialStoreProvider
          .overrideWithValue(InMemorySecureCredentialStore())
    ]);
    addTearDown(container.dispose);
    final m = container.read(profileManagerProvider);
    final id = await m.createProfile(
        name: 'Synthetic',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://first.example.test',
        authType: AuthType.apiKey,
        credentials: const ProfileCredentials(
            login: 'synthetic', apiKey: 'synthetic-placeholder'));
    await m.updateProfile(
        profileId: id,
        name: 'Synthetic',
        authType: AuthType.apiKey,
        baseUrl: 'https://second.example.test');
    final p = (await db.profilesDao.getProfileById(id))!;
    final s = (await db.serversDao.getServerById(p.serverId))!;
    final site = buildSiteContextFromEntities(server: s, profile: p);
    final scope = DanbooruAdapter.buildAuthConfig(
        site, await m.loadProfileCredentials(id));
    expect(scope.hasCredentials && scope.isHostAllowed('second.example.test'),
        isFalse);
  });
  for (final type in [BooruApiType.danbooru, BooruApiType.e621]) {
    test('$type Basic uses the selected password', () {
      final site = BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: type,
          baseUrl: 'https://synthetic.example.test',
          authType: AuthType.basic);
      const mixed = ProfileCredentials(
          login: 'synthetic',
          apiKey: 'prior-placeholder',
          password: 'selected-placeholder');
      const selected = ProfileCredentials(
          login: 'synthetic', password: 'selected-placeholder');
      expect(
          buildScopedAuthConfigForSite(siteContext: site, credentials: mixed)
                  .authHeaders['Authorization'] ==
              buildScopedAuthConfigForSite(
                      siteContext: site, credentials: selected)
                  .authHeaders['Authorization'],
          isTrue);
    });
  }
}
