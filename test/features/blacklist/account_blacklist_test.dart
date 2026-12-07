import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/blacklist/blacklist.dart';
import 'package:kitsu/features/blacklist/presentation/blacklist_screen.dart';
import 'package:kitsu/features/booru_adapters/danbooru/danbooru_adapter.dart';
import 'package:kitsu/features/booru_adapters/e621/e621_adapter.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

class _RecordingHttp implements HttpClientAdapter {
  FutureOr<ResponseBody> Function(RequestOptions) handler =
      (_) => _json({'blacklisted_tags': 'site_tag'});
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, {int status = 200}) =>
    ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });

BooruSiteContext _site(BooruApiType type, AuthType auth) => BooruSiteContext(
    serverId: 1,
    profileId: 1,
    apiType: type,
    baseUrl: 'https://synthetic.example',
    apiUrl: 'https://synthetic.example/api',
    authType: auth);

Future<T> _waitFor<T>(ProviderContainer container,
    ProviderListenable<T> provider, bool Function(T) predicate) async {
  final done = Completer<T>();
  final subscription = container.listen(provider, (_, value) {
    if (!done.isCompleted && predicate(value)) done.complete(value);
  }, fireImmediately: true);
  try {
    return await done.future.timeout(const Duration(seconds: 5));
  } finally {
    subscription.close();
  }
}

void main() {
  for (final type in [BooruApiType.danbooru, BooruApiType.e621]) {
    group('$type account endpoint', () {
      late _RecordingHttp http;
      late Dio dio;
      AccountBlacklistResolver adapter(AuthType auth) =>
          type == BooruApiType.danbooru
              ? DanbooruAdapter(siteContext: _site(type, auth), dio: dio)
              : E621Adapter(siteContext: _site(type, auth), dio: dio);

      setUp(() {
        http = _RecordingHttp();
        dio = Dio()..httpClientAdapter = http;
      });
      tearDown(() => dio.close(force: true));

      test('parses lines, comments, duplicates and preserves compound rules',
          () async {
        http.handler = (_) => _json({
              'blacklisted_tags':
                  '  site_tag \r\n\n # comment\r\n rating:e\nsite_tag\nfox -tail\n',
            });
        final token = CancelToken();
        expect(
            await adapter(AuthType.apiKey)
                .fetchAccountBlacklist(cancelToken: token),
            ['site_tag', 'rating:e', 'fox -tail']);
        final request = http.requests.single;
        expect(request.method, 'GET');
        expect(
            request.path,
            endsWith(type == BooruApiType.danbooru
                ? '/api/profile.json'
                : '/api/users/me.json'));
        expect(request.cancelToken, same(token));
        if (type == BooruApiType.e621) {
          expect(
              request.headers['User-Agent'], KitsuHttpClient.defaultUserAgent);
        }
      });

      test('accepts list payloads and empty account rules', () async {
        http.handler = (_) => _json({
              'blacklisted_tags': [
                ' site_tag ',
                '',
                '# comment',
                'rating:e\nsite_tag',
                42
              ],
            });
        expect(await adapter(AuthType.basic).fetchAccountBlacklist(),
            ['site_tag', 'rating:e']);
        http.handler = (_) => _json({'blacklisted_tags': ''});
        expect(await adapter(AuthType.basic).fetchAccountBlacklist(), isEmpty);
      });

      test('anonymous never sends a request', () async {
        expect(
            await adapter(AuthType.anonymous).fetchAccountBlacklist(), isEmpty);
        expect(http.requests, isEmpty);
      });

      test('rejects invalid/error responses without exposing payloads',
          () async {
        for (final body in <Object>[
          [],
          {'success': false},
          {'blacklisted_tags': 42},
        ]) {
          http.handler = (_) => _json(body);
          await expectLater(adapter(AuthType.apiKey).fetchAccountBlacklist(),
              throwsA(isA<KitsuNetworkException>()));
        }
      });
    });
  }

  test('extra rules use negative IDs, skip invalid syntax and obey bypass', () {
    final now = DateTime.utc(2026);
    final engine = EffectiveBlacklistEngine.compile(
      profileId: 1,
      serverId: 1,
      blacklists: [
        Blacklist(
            id: 1,
            scope: BlacklistScope.global,
            name: '',
            isEnabled: true,
            combinationMode: 'merge',
            createdAt: now,
            updatedAt: now)
      ],
      rules: [
        BlacklistRule(
            id: 1,
            blacklistId: 1,
            expression: 'local_tag',
            isEnabled: true,
            sortOrder: 0,
            createdAt: now,
            updatedAt: now),
        BlacklistRule(
            id: 2,
            blacklistId: 1,
            expression: 'unknown:local',
            isEnabled: true,
            sortOrder: 1,
            createdAt: now,
            updatedAt: now),
      ],
      extraRuleExpressions: [
        ' ',
        'site_tag',
        'site_tag unknown:remote',
        'rating:e',
        '~fox'
      ],
    );
    const both = BooruPost(postId: 'both', tags: ['local_tag', 'site_tag']);
    const explicit = BooruPost(postId: 'explicit', rating: PostRating.explicit);
    const visible = BooruPost(postId: 'visible', tags: ['fox']);
    expect(engine.rules.map((r) => r.id), [1, -1, -3]);
    expect(
        engine.rules.where((r) => r.id < 0).every((r) => r.blacklistId == -1),
        isTrue);
    expect(engine.invalidRulesById.keys, unorderedEquals([2, -2, -4]));
    expect(engine.matchingRuleIds(both), {1, -1});
    expect(engine.evaluateBatch([both, explicit, visible]).visiblePosts,
        [visible]);
    expect(engine.withBypass(true).evaluateBatch([both, explicit]).visiblePosts,
        [both, explicit]);
    expect(engine.withBypass(false).matchingRuleIds(both), {1, -1});
  });

  test('local replacement and disabled containers never suppress account rules',
      () {
    final now = DateTime.utc(2026);
    final engine = EffectiveBlacklistEngine.compile(
        profileId: 1,
        serverId: 1,
        blacklists: [
          Blacklist(
              id: 1,
              scope: BlacklistScope.profile,
              profileId: 1,
              name: '',
              isEnabled: true,
              combinationMode: 'replace',
              createdAt: now,
              updatedAt: now)
        ],
        rules: const [],
        extraRuleExpressions: [
          'site_tag'
        ]);
    expect(
        engine
            .matchingRuleIds(const BooruPost(postId: '1', tags: ['site_tag'])),
        {-1});
  });

  test('support and tolerant non-secret cache parsing', () {
    for (final type in BooruApiType.values) {
      for (final auth in AuthType.values) {
        expect(
            supportsAccountBlacklist(type, auth),
            [BooruApiType.danbooru, BooruApiType.e621].contains(type) &&
                auth != AuthType.anonymous);
      }
    }
    for (final raw in [null, '', '{', '[]', '{"accountBlacklist":42}']) {
      final parsed = AccountBlacklistState.fromCustomSettingsJson(raw);
      expect(parsed.enabled, isTrue);
      expect(parsed.rules, isEmpty);
      expect(parsed.syncedAt, isNull);
    }
    final parsed = AccountBlacklistState.fromCustomSettingsJson(
        '{"accountBlacklist":{"enabled":false,"rules":["site_tag",42],"syncedAt":"invalid"}}');
    expect(parsed.enabled, isFalse);
    expect(parsed.rules, ['site_tag']);
    expect(parsed.syncedAt, isNull);
  });

  group('account controller and reactive filtering', () {
    late KitsuDatabase db;
    late ProviderContainer container;
    late _RecordingHttp http;
    late int profileId;
    late AccountBlacklistController controller;
    var failAdapter = false;
    const unrelated = {
      'settingsOverrides': {'gridColumns': 3},
      'defaultListedTags': ['synthetic'],
      'other': {'keep': true},
    };

    setUp(() async {
      db = KitsuDatabase.forTesting(NativeDatabase.memory());
      http = _RecordingHttp();
      failAdapter = false;
      final serverId = await db.serversDao.insertServer(ServersCompanion.insert(
          name: 'Synthetic site',
          apiType: BooruApiType.danbooru,
          baseUrl: 'https://synthetic.example'));
      profileId = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
          serverId: serverId,
          name: 'Synthetic account',
          authType: const Value(AuthType.apiKey),
          customSettingsJson: Value(jsonEncode(unrelated))));
      container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        booruAdapterForProfileProvider.overrideWith((ref, id) async {
          if (failAdapter) throw StateError('Synthetic adapter unavailable');
          final profile = (await db.profilesDao.getProfileById(id))!;
          final server = (await db.serversDao.getServerById(profile.serverId))!;
          final dio = Dio()..httpClientAdapter = http;
          ref.onDispose(() => dio.close(force: true));
          return DanbooruAdapter(
              siteContext: buildSiteContextFromEntities(
                  server: server, profile: profile),
              dio: dio);
        }),
      ]);
      controller = container.read(accountBlacklistControllerProvider.notifier);
      container.listen(accountBlacklistStateProvider(profileId), (_, __) {});
      container.listen(effectiveBlacklistProvider(profileId), (_, __) {});
      await container.read(effectiveBlacklistProvider(profileId).future);
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<EffectiveBlacklistEngine> engineWhere(
        bool Function(EffectiveBlacklistEngine) predicate) async {
      final value = await _waitFor(
          container,
          effectiveBlacklistProvider(profileId),
          (value) => value.asData != null && predicate(value.requireValue));
      return value.requireValue;
    }

    Future<AccountBlacklistState> accountWhere(
            bool Function(AccountBlacklistState) predicate) =>
        _waitFor(
            container, accountBlacklistStateProvider(profileId), predicate);

    Future<Map<String, dynamic>> settings() async =>
        jsonDecode((await db.profilesDao.getProfileById(profileId))!
            .customSettingsJson!) as Map<String, dynamic>;

    test('pure compilation never initializes adapters or creates local tables',
        () async {
      expect(
          container.exists(booruAdapterForProfileProvider(profileId)), isFalse);
      expect(http.requests, isEmpty);
      expect(await db.blacklistsDao.getAllBlacklists(), isEmpty);
      expect(await db.blacklistsDao.countRules(), 0);
    });

    test(
        'sync and toggle preserve settings and react without touching local rules',
        () async {
      final localId = await container
          .read(blacklistManagerControllerProvider.notifier)
          .addRule(const BlacklistTarget.global(), 'local_tag');
      final localLists = await db.blacklistsDao.getAllBlacklists();
      final localRules = await db.select(db.blacklistRules).get();
      await controller.setEnabled(profileId, false);
      expect(await controller.sync(profileId), isTrue);
      var cached = await accountWhere((s) => s.syncedAt != null && !s.enabled);
      expect(cached.rules, ['site_tag']);
      expect(cached.syncedAt!.isUtc, isTrue);
      var saved = await settings();
      for (final entry in unrelated.entries) {
        expect(saved[entry.key], entry.value);
      }
      expect(saved['accountBlacklist']['enabled'], isFalse);
      expect(saved['accountBlacklist']['rules'], ['site_tag']);
      var engine = await engineWhere((e) => e.rules.length == 1);
      expect(engine.rules.single.id, localId);
      await controller.setEnabled(profileId, true);
      engine = await engineWhere((e) => e.rules.length == 2);
      expect(
          engine.matchingRuleIds(
              const BooruPost(postId: 'site', tags: ['site_tag'])),
          {-1});
      await controller.setEnabled(profileId, false);
      engine = await engineWhere((e) => e.rules.length == 1);
      expect(
          engine.matchingRuleIds(
              const BooruPost(postId: 'site', tags: ['site_tag'])),
          isEmpty);
      cached = await accountWhere((s) => !s.enabled);
      expect(cached.rules, ['site_tag']);
      expect(await db.blacklistsDao.getAllBlacklists(), localLists);
      expect(await db.select(db.blacklistRules).get(), localRules);
      saved = await settings();
      expect(
          saved.keys, unorderedEquals([...unrelated.keys, 'accountBlacklist']));
    });

    test(
        'failure keeps cached rules and timestamp, exposes error and permits retry',
        () async {
      expect(await controller.sync(profileId), isTrue);
      final before = (await settings())['accountBlacklist'];
      http.handler = (_) => _json({'success': false}, status: 401);
      expect(await controller.sync(profileId), isFalse);
      final failed = await accountWhere((s) => s.hasError && !s.isSyncing);
      expect(failed.rules, ['site_tag']);
      expect((await settings())['accountBlacklist'], before);
      expect(
          (await engineWhere((e) => e.rules.isNotEmpty)).rules.single.id, -1);
      http.handler = (_) => _json({'blacklisted_tags': 'new_site_tag'});
      expect(await controller.sync(profileId), isTrue);
      await accountWhere(
          (s) => !s.hasError && s.rules.contains('new_site_tag'));
    });

    test(
        'concurrent sync is coalesced and preserves toggles and intervening settings',
        () async {
      final started = Completer<void>();
      final response = Completer<ResponseBody>();
      http.handler = (_) {
        started.complete();
        return response.future;
      };
      final first = controller.sync(profileId);
      expect(controller.sync(profileId), same(first));
      await started.future;
      expect(container.read(accountBlacklistStateProvider(profileId)).isSyncing,
          isTrue);
      await controller.setEnabled(profileId, false);
      final updated = await settings()
        ..['newSetting'] = 'preserved';
      await db.profilesDao.updateProfileById(profileId,
          ProfilesCompanion(customSettingsJson: Value(jsonEncode(updated))));
      response.complete(_json({'blacklisted_tags': 'site_tag'}));
      expect(await first, isTrue);
      final saved = await settings();
      expect(saved['newSetting'], 'preserved');
      expect(saved['accountBlacklist']['enabled'], isFalse);
      expect(saved['accountBlacklist']['rules'], ['site_tag']);
      expect(http.requests, hasLength(1));
    });

    test(
        'adapter-ready Feed compilation automatically syncs once without blocking',
        () async {
      final response = Completer<ResponseBody>();
      final started = Completer<void>();
      http.handler = (_) {
        started.complete();
        return response.future;
      };
      await container.read(booruAdapterForProfileProvider(profileId).future);
      container.invalidate(effectiveBlacklistProvider(profileId));
      // Rebuild the private compilation by an actual profile change.
      await db.profilesDao.updateProfileById(
          profileId, const ProfilesCompanion(name: Value('Synthetic renamed')));
      await started.future.timeout(const Duration(seconds: 5));
      final pending =
          await container.read(effectiveBlacklistProvider(profileId).future);
      expect(pending.rules, isEmpty);
      for (var i = 0; i < 10; i++) {
        controller.ensureSyncedOnce(profileId);
      }
      response.complete(_json({'blacklisted_tags': 'site_tag'}));
      await accountWhere((s) => s.syncedAt != null && !s.isSyncing);
      await engineWhere((e) => e.rules.length == 1);
      expect(http.requests, hasLength(1));
    });

    test(
        'background adapter failure is caught once and never blocks local filtering',
        () async {
      failAdapter = true;
      controller.ensureSyncedOnce(profileId);
      controller.ensureSyncedOnce(profileId);
      await accountWhere((s) => s.hasError);
      final engine =
          await container.read(effectiveBlacklistProvider(profileId).future);
      expect(engine.rules, isEmpty);
      expect(http.requests, isEmpty);
    });

    test('anonymous and unsupported profiles ignore cache and never fetch',
        () async {
      await db.profilesDao.updateProfileById(
          profileId,
          ProfilesCompanion(
              authType: const Value(AuthType.anonymous),
              customSettingsJson: Value(jsonEncode({
                'accountBlacklist': {
                  'rules': ['site_tag']
                }
              }))));
      expect(await controller.sync(profileId), isFalse);
      expect(
          (await container.read(effectiveBlacklistProvider(profileId).future))
              .rules,
          isEmpty);
      expect(http.requests, isEmpty);
      final profile = (await db.profilesDao.getProfileById(profileId))!;
      await (db.update(db.servers)..where((t) => t.id.equals(profile.serverId)))
          .write(const ServersCompanion(apiType: Value(BooruApiType.moebooru)));
      await db.profilesDao.updateProfileById(
          profileId, const ProfilesCompanion(authType: Value(AuthType.apiKey)));
      expect(await controller.sync(profileId), isFalse);
      expect(
          (await container.read(effectiveBlacklistProvider(profileId).future))
              .rules,
          isEmpty);
      expect(http.requests, isEmpty);
    });
  });

  testWidgets(
      'separate account card uses localized controls and shows sync errors',
      (tester) async {
    // SQLite watches must be created outside the widget test's fake clock.
    late KitsuDatabase db;
    late ProviderContainer container;
    final http = _RecordingHttp();
    await tester.runAsync(() async {
      db = KitsuDatabase.forTesting(NativeDatabase.memory());
      final serverId = await db.serversDao.insertServer(ServersCompanion.insert(
          name: 'Synthetic site',
          apiType: BooruApiType.danbooru,
          baseUrl: 'https://synthetic.example'));
      final profileId = await db.profilesDao.insertProfile(
          ProfilesCompanion.insert(
              serverId: serverId,
              name: 'Synthetic account',
              authType: const Value(AuthType.apiKey)));
      container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        booruAdapterForProfileProvider.overrideWith((ref, id) async {
          final dio = Dio()..httpClientAdapter = http;
          ref.onDispose(() => dio.close(force: true));
          return DanbooruAdapter(
              siteContext: _site(BooruApiType.danbooru, AuthType.apiKey),
              dio: dio);
        }),
      ]);
      expect(
          await container
              .read(accountBlacklistControllerProvider.notifier)
              .sync(profileId),
          isTrue);
      await container.read(activeProfileProvider.future);
      container.listen(accountBlacklistStateProvider(profileId), (_, __) {});
      container.read(feedControllerProvider(profileId));
      await _waitFor(container, feedControllerProvider(profileId),
          (s) => s.error != null || s.rawPosts.isNotEmpty);
    });
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    tester.view.physicalSize = const Size(800, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BlacklistScreen())));
    Future<void> flush() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await flush();
    expect(find.text('Site account blacklist'), findsOneWidget);
    expect(
        find.text(
            'Rules from your Synthetic site account (separate from Kitsu)'),
        findsOneWidget);
    expect(find.text('1 rules from account'), findsOneWidget);
    expect(find.byKey(const Key('scope-enabled')), findsOneWidget);
    await tester.tap(find.byKey(const Key('account-blacklist-enabled')));
    await flush();
    expect(
        tester
            .widget<SwitchListTile>(
                find.byKey(const Key('account-blacklist-enabled')))
            .value,
        isFalse);
    http.handler = (_) => _json({'success': false}, status: 401);
    await tester.tap(find.byKey(const Key('account-blacklist-sync')));
    await flush();
    expect(find.text('Could not sync account blacklist'), findsOneWidget);
    expect(await tester.runAsync(() => db.blacklistsDao.countRules()), 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await flush();
  });
}
