import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/in_memory_secure_credential_store.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';
import 'package:kitsu/features/profiles/models/booru_site_presets.dart';
import 'package:kitsu/features/profiles/providers/profile_manager_provider.dart';
import 'package:kitsu/features/profiles/presentation/profile_editor_dialog.dart';
import 'package:kitsu/features/profiles/presentation/profile_editor_screen.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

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
  error: 'Error',
);

class _Http implements HttpClientAdapter {
  _Http(this.engine);
  final BooruApiType engine;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    // Account sync must not prevent a successfully authenticated feed loading.
    final account = options.uri.path == '/users/me.json';
    final Object body = account
        ? {'success': false}
        : switch (engine) {
            BooruApiType.zerochan => {
                'items': [
                  {
                    'id': '12345',
                    'width': '120',
                    'height': '160',
                    'thumbnail': 'https://s3.zerochan.net/synthetic.avif',
                    'tag': 'Synthetic',
                    'tags': ['Synthetic'],
                  }
                ],
              },
            BooruApiType.e621 => {
                'posts': [
                  {
                    'id': 12345,
                    'file': {'url': 'https://static1.e621.net/synthetic.jpg'},
                    'rating': 's',
                    'tags': {
                      'general': ['synthetic']
                    },
                  }
                ],
              },
            _ => [
                {
                  'id': 12345,
                  'file_url': 'https://safebooru.org/synthetic.jpg',
                  'tags': 'synthetic',
                  'rating': 's',
                }
              ],
          };
    return ResponseBody.fromString(jsonEncode(body), account ? 401 : 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType]
        });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  for (final (siteName, authenticated) in [
    ('Safebooru', false),
    ('Zerochan', false),
    ('e621', false),
    ('e621', true),
    ('e926', true),
  ]) {
    testWidgets(
        'first $siteName editor saves and activates (API key: $authenticated)',
        (tester) async {
      final preset = booruSitePresets.firstWhere((p) => p.name == siteName);
      if (siteName == 'Safebooru') {
        expect(preset.baseUrl, 'https://safebooru.org');
        expect(preset.apiType, BooruApiType.gelbooruV2);
      }
      if (siteName == 'Zerochan') {
        expect(preset.baseUrl, 'https://www.zerochan.net');
      }
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      final store = InMemorySecureCredentialStore();
      final http = _Http(preset.apiType);
      final container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        secureCredentialStoreProvider.overrideWithValue(store),
        booruHttpClientAdapterProvider.overrideWithValue(http),
      ]);
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await tester.pump();
        await tester.runAsync(db.close);
        await tester.binding.setSurfaceSize(null);
      });
      final active = Completer<ProfileWithServer>();
      await tester.runAsync(() async {
        container.listen(activeProfileProvider, (_, next) {
          final value = next.asData?.value;
          if (value != null && !active.isCompleted) active.complete(value);
        }, fireImmediately: true);
        expect(
            await container
                .read(activeProfileProvider.future)
                .timeout(const Duration(seconds: 5)),
            isNull);
      });
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
              builder: (context) => Scaffold(
                      body: TextButton(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) =>
                          ProfileEditorScreen(labels: _labels, preset: preset),
                    )),
                    child: const Text('Open editor'),
                  ))),
        ),
      ));
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      if (authenticated) {
        await tester
            .ensureVisible(find.byType(DropdownButtonFormField<AuthType>));
        await tester.tap(find.byType(DropdownButtonFormField<AuthType>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('API key').last);
        await tester.pumpAndSettle();
        final username = find.widgetWithText(TextField, 'Username');
        await tester.ensureVisible(username);
        await tester.enterText(username, 'synthetic-user');
        final secret = find.ancestor(
            of: find.byTooltip('Show'), matching: find.byType(TextField));
        await tester.ensureVisible(secret);
        await tester.enterText(secret, 'synthetic-key');
      }
      await tester.runAsync(() => tester.tap(find.text('Save')));
      for (var i = 0; i < 80 && !active.isCompleted; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
      }
      expect(active.isCompleted, isTrue);
      final current = (await tester
          .runAsync(() => active.future.timeout(const Duration(seconds: 5))))!;
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileEditorScreen), findsNothing);
      final profile = current.profile;
      expect(profile.authType,
          authenticated ? AuthType.apiKey : AuthType.anonymous);
      expect(
          (await tester.runAsync(db.settingsDao.getSettings))!.activeProfileId,
          profile.id);
      if (authenticated) {
        final credentials = await tester
            .runAsync(() => store.readCredentials(profile.secureStorageKey!));
        expect(credentials!.login, 'synthetic-user');
        expect(credentials.apiKey, 'synthetic-key');
        expect(profile.username, isNull);
        expect(
            profile.customSettingsJson ?? '', isNot(contains('synthetic-key')));
      } else {
        expect(profile.secureStorageKey, isNull);
        expect(store.writeCallCount, 0);
      }
    });

    test(
        'first $siteName profile loads feed through real providers (API key: $authenticated)',
        () async {
      final preset = booruSitePresets.firstWhere((p) => p.name == siteName);
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      final store = InMemorySecureCredentialStore();
      final http = _Http(preset.apiType);
      final container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        secureCredentialStoreProvider.overrideWithValue(store),
        booruHttpClientAdapterProvider.overrideWithValue(http),
      ]);
      addTearDown(() async {
        container.dispose();
        await db.close();
      });
      expect(await container.read(activeProfileProvider.future), isNull);
      final id = await container.read(profileManagerProvider).createProfile(
            preset: preset,
            name: 'Synthetic account',
            authType: authenticated ? AuthType.apiKey : AuthType.anonymous,
            credentials: authenticated
                ? const ProfileCredentials(
                    login: 'synthetic-user',
                    apiKey: 'synthetic-key',
                  )
                : null,
          );
      final loaded = Completer<FeedState>();
      container.listen(feedControllerProvider(id), (_, next) {
        if (!loaded.isCompleted &&
            (next.visiblePosts.isNotEmpty || next.error != null)) {
          loaded.complete(next);
        }
      }, fireImmediately: true);
      final state = await loaded.future.timeout(const Duration(seconds: 5));
      expect(state.error, isNull);
      expect(state.visiblePosts.single.postId, '12345');
      final feed =
          http.requests.firstWhere((r) => r.uri.path != '/users/me.json');
      expect(feed.uri.host, Uri.parse(preset.baseUrl).host);
      if (authenticated) {
        expect(
            await container
                .read(accountBlacklistControllerProvider.notifier)
                .sync(id),
            isFalse);
        expect(
            container
                .read(feedControllerProvider(id))
                .visiblePosts
                .single
                .postId,
            '12345');
        expect(feed.headers['Authorization'],
            'Basic ${base64Encode(utf8.encode('synthetic-user:synthetic-key'))}');
        expect(feed.headers['User-Agent'],
            'Kitsu/1.0 (by synthetic-user on e621)');
        expect(feed.uri.queryParameters, isNot(contains('api_key')));
        expect(feed.uri.queryParameters, isNot(contains('login')));
      } else {
        expect(feed.headers, isNot(contains('Authorization')));
        expect(http.requests.where((r) => r.uri.path == '/users/me.json'),
            isEmpty);
      }
      if (siteName == 'Zerochan') {
        expect(feed.headers['User-Agent'], 'Kitsu/1.0 - KitsuClient');
      }
    });
  }
}
