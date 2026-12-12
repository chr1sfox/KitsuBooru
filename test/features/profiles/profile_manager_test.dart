import 'package:kitsu/l10n/generated/app_localizations.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/in_memory_secure_credential_store.dart';
import 'package:kitsu/features/bookmarks/providers/bookmarks_providers.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_media_refresh_service.dart';
import 'package:kitsu/features/profiles/providers/profile_manager_provider.dart';
import 'package:kitsu/features/profiles/presentation/profile_editor_dialog.dart';
import 'package:kitsu/features/profiles/presentation/profile_editor_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/features/profiles/models/booru_site_presets.dart';
import '../bookmarks/bookmarks_controller_test.dart' show FakeAdapter;

const _labels = ProfilesLabels(
    title: 'Profiles',
    add: 'Add',
    edit: 'Edit',
    name: 'Name',
    site: 'Site',
    customSite: 'Custom',
    url: 'URL',
    engine: 'Engine',
    auth: 'Auth',
    login: 'Login',
    secret: 'Secret',
    show: 'Show',
    hide: 'Hide',
    tags: 'Tags',
    save: 'Save',
    cancel: 'Cancel',
    delete: 'Delete',
    duplicate: 'Duplicate',
    test: 'Test',
    success: 'Success',
    failure: 'Failure',
    error: 'Error');

const _savedCredentials = ProfileCredentials(
    login: 'synthetic-user',
    apiKey: 'synthetic-api-key',
    password: 'synthetic-password',
    passHash: 'synthetic-pass-hash',
    cookie: 'synthetic-cookie',
    oauthAccessToken: 'synthetic-access-token',
    oauthRefreshToken: 'synthetic-refresh-token');

Future<void> _settleDatabase(WidgetTester tester) async {
  await tester
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

Future<
        ({
          ProfileManager manager,
          InMemorySecureCredentialStore store,
          KitsuDatabase db,
          int id
        })>
    _openEditor(WidgetTester tester,
        {Locale locale = const Locale('en'),
        AuthType auth = AuthType.apiKey,
        BooruApiType engine = BooruApiType.danbooru,
        ProfileCredentials? credentials = _savedCredentials}) async {
  final db = KitsuDatabase.forTesting(NativeDatabase.memory());
  final store = InMemorySecureCredentialStore();
  final container = ProviderContainer(overrides: [
    kitsuDatabaseProvider.overrideWithValue(db),
    secureCredentialStoreProvider.overrideWithValue(store),
  ]);
  final manager = container.read(profileManagerProvider);
  final id = (await tester.runAsync(() => manager.createProfile(
      baseUrl: 'https://site.example.test',
      apiType: engine,
      name: 'Synthetic profile',
      authType: auth,
      credentials: credentials)))!;
  final profile =
      (await tester.runAsync(() => db.profilesDao.getProfileById(id)))!;
  await tester.binding.setSurfaceSize(const Size(800, 1200));
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.runAsync(db.close);
    await tester.binding.setSurfaceSize(null);
  });
  await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => ProfileEditorScreen(
                                  labels: _labels, profile: profile))),
                      child: const Text('Open editor')))))));
  await tester.tap(find.text('Open editor'));
  await _settleDatabase(tester);
  expect(find.byType(CircularProgressIndicator), findsNothing);
  return (manager: manager, store: store, db: db, id: id);
}

Finder get _secretField => find.ancestor(
    of: find.byTooltip('Show').evaluate().isNotEmpty
        ? find.byTooltip('Show')
        : find.byTooltip('Hide'),
    matching: find.byType(TextField));

Future<void> _selectAuth(WidgetTester tester, String label) async {
  await tester.tap(find.byType(DropdownButtonFormField<AuthType>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'profile display previews global and site values on a narrow phone',
      (tester) async {
    final fixture = await _openEditor(tester, locale: const Locale('ru'));
    final container = ProviderScope.containerOf(
        tester.element(find.byType(ProfileEditorScreen)));
    final profile = (await tester
        .runAsync(() => fixture.db.profilesDao.getProfileById(fixture.id)))!;
    await tester.runAsync(() async {
      await container.read(kitsuSettingsControllerProvider.future);
      await container
          .read(kitsuSettingsControllerProvider.notifier)
          .setFeedConfig(const FeedViewConfig(columnCount: 4));
      await container.read(settingsOverrideStoreProvider).updateServer(
          profile.serverId,
          (_) => const SettingsOverrideLayer(
              feed: FeedSettingsOverrides(columnCount: 3)));
    });
    await tester.tap(find.text('Вид'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(360, 800));
    await _settleDatabase(tester);
    expect(find.text('Как в общих настройках (Мозаика)').hitTestable(),
        findsOneWidget);
    final siteOption = find.text('Как у площадки (3)');
    expect(siteOption.hitTestable(), findsOneWidget);
    await tester.tap(siteOption);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(siteOption.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await _settleDatabase(tester);
    // Drift defers closing the display tab's last stream by a zero timer.
    await tester.pump(Duration.zero);
    final saved = (await tester
        .runAsync(() => fixture.db.profilesDao.getProfileById(fixture.id)))!;
    expect(
        SettingsOverrideLayer.fromJsonString(saved.customSettingsJson)
            .feed
            .columnCount,
        isNull);
    expect(find.byType(ProfileEditorScreen), findsNothing);
  });

  for (final (auth, engine, expectedSecret) in [
    (AuthType.apiKey, BooruApiType.danbooru, 'synthetic-api-key'),
    (AuthType.basic, BooruApiType.sankaku, 'synthetic-password'),
    (AuthType.passHash, BooruApiType.moebooru, 'synthetic-pass-hash'),
    (AuthType.cookie, BooruApiType.danbooru, 'synthetic-cookie'),
    (AuthType.oauth, BooruApiType.sankaku, 'synthetic-access-token'),
  ]) {
    testWidgets('editor pre-fills and reveals saved ${auth.name} secret',
        (tester) async {
      final fixture = await _openEditor(tester, auth: auth, engine: engine);
      final field = tester.widget<TextField>(_secretField);
      expect(field.controller!.text, expectedSecret);
      expect(field.obscureText, isTrue);
      if (auth != AuthType.cookie && auth != AuthType.oauth) {
        expect(
            find.widgetWithText(TextField, 'synthetic-user'), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Show'));
      await tester.pump();
      expect(tester.widget<TextField>(_secretField).obscureText, isFalse);
      expect(tester.widget<TextField>(_secretField).controller!.text,
          expectedSecret);
      await tester.tap(find.byTooltip('Hide'));
      await tester.pump();
      expect(tester.widget<TextField>(_secretField).obscureText, isTrue);
      final writesBefore = fixture.store.writeCallCount;
      await tester.tap(find.text('Save'));
      await _settleDatabase(tester);
      expect(find.byType(ProfileEditorScreen), findsNothing);
      expect(await fixture.manager.loadProfileCredentials(fixture.id),
          _savedCredentials);
      expect(fixture.store.writeCallCount, writesBefore);
    });
  }

  testWidgets(
      'auth selection loads matching saved secrets without overwriting user edits',
      (tester) async {
    await _openEditor(tester);
    await tester.tap(find.byTooltip('Show'));
    await _selectAuth(tester, 'Login and password');
    expect(tester.widget<TextField>(_secretField).controller!.text,
        'synthetic-password');
    expect(tester.widget<TextField>(_secretField).obscureText, isTrue);
    await _selectAuth(tester, 'API key');
    expect(tester.widget<TextField>(_secretField).controller!.text,
        'synthetic-api-key');
    await tester.enterText(_secretField, 'synthetic-edited-secret');
    await _selectAuth(tester, 'Login and password');
    expect(tester.widget<TextField>(_secretField).controller!.text,
        'synthetic-edited-secret');
    await tester.enterText(_secretField, '');
    await _selectAuth(tester, 'API key');
    expect(tester.widget<TextField>(_secretField).controller!.text, isEmpty);
  });

  testWidgets('auth selection is empty when no secret is saved for that type',
      (tester) async {
    await _openEditor(tester,
        credentials: const ProfileCredentials(
            login: 'synthetic-user', apiKey: 'synthetic-api-key'));
    await _selectAuth(tester, 'Login and password');
    expect(tester.widget<TextField>(_secretField).controller!.text, isEmpty);
    await _selectAuth(tester, 'API key');
    expect(tester.widget<TextField>(_secretField).controller!.text,
        'synthetic-api-key');
  });

  testWidgets('saving a changed password clears stale OAuth tokens',
      (tester) async {
    final fixture = await _openEditor(tester,
        auth: AuthType.basic, engine: BooruApiType.sankaku);
    await tester.enterText(_secretField, 'synthetic-new-password');
    await tester.tap(find.text('Save'));
    await _settleDatabase(tester);
    final credentials =
        (await fixture.manager.loadProfileCredentials(fixture.id))!;
    expect(credentials.password, 'synthetic-new-password');
    expect(credentials.login, 'synthetic-user');
    expect(credentials.oauthAccessToken, isNull);
    expect(credentials.oauthRefreshToken, isNull);
  });

  testWidgets(
      'renaming and restoring edited credentials preserves OAuth tokens',
      (tester) async {
    final fixture = await _openEditor(tester,
        auth: AuthType.basic, engine: BooruApiType.sankaku);
    await tester.enterText(
        find.widgetWithText(TextField, 'Name'), 'Renamed profile');
    await tester.enterText(_secretField, 'synthetic-temporary-password');
    await tester.enterText(_secretField, 'synthetic-password');
    final writesBefore = fixture.store.writeCallCount;
    await tester.tap(find.text('Save'));
    await _settleDatabase(tester);
    expect(await fixture.manager.loadProfileCredentials(fixture.id),
        _savedCredentials);
    expect(fixture.store.writeCallCount, writesBefore);
    final row =
        (await fixture.db.customSelect('SELECT * FROM profiles').getSingle())
            .data;
    expect(row['name'], 'Renamed profile');
    for (final secret in _savedCredentials.toJson().values) {
      expect(row.values, isNot(contains(secret)));
    }
  });

  testWidgets('saving a changed login clears stale OAuth tokens',
      (tester) async {
    final fixture = await _openEditor(tester,
        auth: AuthType.basic, engine: BooruApiType.sankaku);
    await tester.enterText(
        find.widgetWithText(TextField, 'Login'), 'synthetic-new-user');
    await tester.tap(find.text('Save'));
    await _settleDatabase(tester);
    final credentials =
        (await fixture.manager.loadProfileCredentials(fixture.id))!;
    expect(credentials.login, 'synthetic-new-user');
    expect(credentials.password, 'synthetic-password');
    expect(credentials.oauthAccessToken, isNull);
    expect(credentials.oauthRefreshToken, isNull);
  });

  testWidgets(
      'explicit clearing removes credentials instead of resaving prefilled secret',
      (tester) async {
    final fixture = await _openEditor(tester);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(tester.widget<TextField>(_secretField).controller!.text, isEmpty);
    await _selectAuth(tester, 'Login and password');
    expect(tester.widget<TextField>(_secretField).controller!.text, isEmpty);
    await tester.tap(find.text('Save'));
    await _settleDatabase(tester);
    expect(await fixture.manager.loadProfileCredentials(fixture.id), isNull);
    expect(fixture.store.isEmpty, isTrue);
  });

  test('presets cover all supported engines and use HTTPS', () {
    expect(booruSitePresets.map((p) => p.apiType).toSet(),
        BooruApiType.values.where((e) => e != BooruApiType.unknown).toSet());
    expect(
        booruSitePresets.every((p) => Uri.parse(p.baseUrl).scheme == 'https'),
        isTrue);
  });
  test('profiles use independent secure keys and delete removes credentials',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final store = InMemorySecureCredentialStore();
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      secureCredentialStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final manager = container.read(profileManagerProvider);
    final id = await manager.createProfile(
        preset: booruSitePresets.first,
        name: 'Test',
        authType: AuthType.apiKey,
        credentials: const ProfileCredentials(
            login: 'synthetic', apiKey: 'example-secret'));
    final first = (await db.profilesDao.getProfileById(id))!;
    expect((await db.settingsDao.getSettings()).activeProfileId, id);
    final copyId = await manager.duplicateProfile(id);
    final copy = (await db.profilesDao.getProfileById(copyId))!;
    expect(copy.serverId, first.serverId);
    expect(copy.secureStorageKey, isNot(first.secureStorageKey));
    expect(await store.readCredentials(copy.secureStorageKey!),
        await store.readCredentials(first.secureStorageKey!));
    await manager.reorderProfiles([copyId, id]);
    expect((await db.profilesDao.getAllProfiles()).first.id, copyId);
    await manager.deleteProfile(id);
    expect(await store.readCredentials(first.secureStorageKey!), isNull);
    expect(await store.readCredentials(copy.secureStorageKey!), isNotNull);
    expect((await db.settingsDao.getSettings()).activeProfileId, copyId);
  });

  test('credential summary and shared server edits preserve other profiles',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final store = InMemorySecureCredentialStore();
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      secureCredentialStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final manager = container.read(profileManagerProvider);
    final first = await manager.createProfile(
        baseUrl: 'https://example.test',
        apiType: BooruApiType.danbooru,
        name: 'First',
        authType: AuthType.apiKey,
        credentials: const ProfileCredentials(
            login: 'synthetic-user', apiKey: 'synthetic-key'));
    final second = await manager.createProfile(
        baseUrl: 'https://example.test',
        apiType: BooruApiType.danbooru,
        name: 'Second');
    final summary = await manager.loadProfileCredentialSummary(first);
    expect(summary.login, 'synthetic-user');
    expect(summary.hasApiKey, isTrue);
    await expectLater(
        manager.updateProfile(
            profileId: first,
            name: 'First',
            authType: AuthType.apiKey,
            baseUrl: 'https://example.test',
            apiType: BooruApiType.gelbooru),
        throwsStateError);
    await manager.updateProfile(
        profileId: first,
        name: 'First',
        authType: AuthType.apiKey,
        baseUrl: 'https://other.example.test',
        apiUrl: 'https://api.example.test',
        apiType: BooruApiType.gelbooru);
    final moved = (await db.profilesDao.getProfileById(first))!;
    final untouched = (await db.profilesDao.getProfileById(second))!;
    expect(moved.serverId, isNot(untouched.serverId));
    expect((await db.serversDao.getServerById(moved.serverId))!.apiUrl,
        'https://api.example.test');
    expect((await db.serversDao.getServerById(untouched.serverId))!.apiType,
        BooruApiType.danbooru);
    expect(
        (await manager.loadProfileCredentialSummary(first)).hasApiKey, isFalse);
    expect(moved.secureStorageKey, isNull);
    expect(moved.authType, AuthType.anonymous);
  });

  testWidgets('editor offers presets and hides secrets', (tester) async {
    const labels = ProfilesLabels(
        title: 'Profiles',
        add: 'Add',
        edit: 'Edit',
        name: 'Name',
        site: 'Site',
        customSite: 'Custom',
        url: 'URL',
        engine: 'Engine',
        auth: 'Auth',
        login: 'Login',
        secret: 'Secret',
        show: 'Show',
        hide: 'Hide',
        tags: 'Tags',
        save: 'Save',
        cancel: 'Cancel',
        delete: 'Delete',
        duplicate: 'Duplicate',
        test: 'Test',
        success: 'Success',
        failure: 'Failure',
        error: 'Error');
    await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: ProfileEditorDialog(labels: labels)))));
    expect(find.text('Danbooru'), findsWidgets);
    await tester.tap(find.text('Anonymous'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('API key').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Show'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show'));
    await tester.pump();
    expect(find.byTooltip('Hide'), findsOneWidget);
  });

  test(
      'editing a Sankaku profile with new login/password clears stale OAuth tokens',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final store = InMemorySecureCredentialStore();
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      secureCredentialStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final manager = container.read(profileManagerProvider);
    final sankakuPreset =
        booruSitePresets.firstWhere((p) => p.apiType == BooruApiType.sankaku);
    final id = await manager.createProfile(
      preset: sankakuPreset,
      name: 'Sankaku Account A',
      authType: AuthType.basic,
      credentials: const ProfileCredentials(
        login: 'synthetic_user_a',
        password: 'synthetic_password_a',
        oauthAccessToken: 'synthetic_old_access_token',
        oauthRefreshToken: 'synthetic_old_refresh_token',
        proxyUsername: 'synthetic_proxy_user',
      ),
    );
    final profile = (await db.profilesDao.getProfileById(id))!;
    final key = profile.secureStorageKey!;

    // Renaming without credential or authType changes preserves OAuth tokens.
    await manager.updateProfile(
      profileId: id,
      name: 'Sankaku Renamed',
      authType: AuthType.basic,
    );
    final afterRename = (await store.readCredentials(key))!;
    expect(afterRename.oauthAccessToken, 'synthetic_old_access_token');
    expect(afterRename.oauthRefreshToken, 'synthetic_old_refresh_token');

    // Editing login/password with default keepExistingCredentials: true clears
    // stale OAuth tokens so requests never reuse the previous account's Bearer token.
    await manager.updateProfile(
      profileId: id,
      name: 'Sankaku Account B',
      authType: AuthType.basic,
      credentials: const ProfileCredentials(
        login: 'synthetic_user_b',
        password: 'synthetic_password_b',
      ),
    );
    final afterSwitch = (await store.readCredentials(key))!;
    expect(afterSwitch.login, 'synthetic_user_b');
    expect(afterSwitch.password, 'synthetic_password_b');
    expect(afterSwitch.oauthAccessToken, isNull);
    expect(afterSwitch.oauthRefreshToken, isNull);
    expect(afterSwitch.proxyUsername, 'synthetic_proxy_user');

    // Explicitly providing new OAuth tokens stores them, and changing authType
    // later clears them when no new tokens are supplied.
    await manager.updateProfile(
      profileId: id,
      name: 'Sankaku OAuth',
      authType: AuthType.oauth,
      credentials: const ProfileCredentials(
        oauthAccessToken: 'synthetic_new_access_token',
        oauthRefreshToken: 'synthetic_new_refresh_token',
      ),
    );
    final afterOAuth = (await store.readCredentials(key))!;
    expect(afterOAuth.oauthAccessToken, 'synthetic_new_access_token');
    expect(afterOAuth.oauthRefreshToken, 'synthetic_new_refresh_token');

    await manager.updateProfile(
      profileId: id,
      name: 'Sankaku Anonymous',
      authType: AuthType.anonymous,
    );
    final afterAuthChange = (await store.readCredentials(key))!;
    expect(afterAuthChange.oauthAccessToken, isNull);
    expect(afterAuthChange.oauthRefreshToken, isNull);
  });

  test(
      'updating Sankaku credentials clears stale bookmark media error states for that profile only',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final store = InMemorySecureCredentialStore();
    final refreshService = SankakuMediaRefreshService(
      bookmarksDao: db.bookmarksDao,
      adapterResolver: (_) async => FakeAdapter(404),
    );
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      secureCredentialStoreProvider.overrideWithValue(store),
      sankakuMediaRefreshServiceProvider.overrideWithValue(refreshService),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final manager = container.read(profileManagerProvider);
    final sankakuPreset =
        booruSitePresets.firstWhere((p) => p.apiType == BooruApiType.sankaku);
    final profileA = await manager.createProfile(
      preset: sankakuPreset,
      name: 'Sankaku A',
      authType: AuthType.basic,
      credentials: const ProfileCredentials(
        login: 'synthetic_a',
        password: 'synthetic_pass_a',
      ),
    );
    final profileB = await manager.createProfile(
      preset: sankakuPreset,
      name: 'Sankaku B',
      authType: AuthType.basic,
      setActive: false,
    );
    await db.bookmarksDao.insertBookmark(
      BookmarksCompanion.insert(profileId: profileA, postId: '1001'),
    );
    await db.bookmarksDao.insertBookmark(
      BookmarksCompanion.insert(profileId: profileB, postId: '2002'),
    );

    final state = await container.read(bookmarksControllerProvider.future);
    final controller = container.read(bookmarksControllerProvider.notifier);
    final entryA =
        state.entries.firstWhere((e) => e.bookmark.profileId == profileA);
    final entryB =
        state.entries.firstWhere((e) => e.bookmark.profileId == profileB);
    await controller.refreshExpiredMediaForBookmark(entryA,
        afterLoadError: true);
    await controller.refreshExpiredMediaForBookmark(entryB,
        afterLoadError: true);
    expect(
        container
            .read(bookmarksControllerProvider)
            .requireValue
            .media[(profileA, '1001')]
            ?.deletedOrUnavailable,
        isTrue);
    expect(
        container
            .read(bookmarksControllerProvider)
            .requireValue
            .media[(profileB, '2002')]
            ?.deletedOrUnavailable,
        isTrue);
    expect(refreshService.errorRetryWindowCount, 2);

    // Updating credentials on profileA clears profileA's media error state and
    // refresh retry window while leaving profileB intact.
    await manager.updateProfile(
      profileId: profileA,
      name: 'Sankaku A',
      authType: AuthType.basic,
      credentials: const ProfileCredentials(
        login: 'synthetic_a',
        password: 'synthetic_new_pass_a',
      ),
    );
    final afterMedia =
        container.read(bookmarksControllerProvider).requireValue.media;
    expect(afterMedia.containsKey((profileA, '1001')), isFalse);
    expect(afterMedia.containsKey((profileB, '2002')), isTrue);
    expect(refreshService.errorRetryWindowCount, 1);
  });
}
