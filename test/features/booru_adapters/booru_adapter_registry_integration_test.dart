import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/security.dart';
import 'package:kitsu/features/booru_adapters/booru_adapters.dart';

class _RecordingHttpClientAdapter implements HttpClientAdapter {
  _RecordingHttpClientAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> recordedRequests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    recordedRequests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  group('BooruAdapterRegistry & Riverpod Providers Integration', () {
    test('registers and resolves all 8 BooruApiType adapters with scoped Dio instances',
        () {
      final registry = createDefaultBooruAdapterRegistry();

      const expectedTypes = <BooruApiType>{
        BooruApiType.danbooru,
        BooruApiType.gelbooru,
        BooruApiType.gelbooruV2,
        BooruApiType.moebooru,
        BooruApiType.e621,
        BooruApiType.zerochan,
        BooruApiType.sankaku,
        BooruApiType.shimmie2,
      };

      expect(registry.registeredTypes, expectedTypes);
      expect(registry.supports(BooruApiType.unknown), isFalse);

      final testCases = <({
        BooruApiType type,
        String baseUrl,
        AuthType authType,
        ProfileCredentials credentials,
        Type adapterRuntimeType,
        String expectedAllowedHost,
      })>[
        (
          type: BooruApiType.danbooru,
          baseUrl: 'https://danbooru.donmai.us',
          authType: AuthType.apiKey,
          credentials: const ProfileCredentials(login: 'u', apiKey: 'k'),
          adapterRuntimeType: DanbooruAdapter,
          expectedAllowedHost: 'danbooru.donmai.us',
        ),
        (
          type: BooruApiType.gelbooru,
          baseUrl: 'https://gelbooru.com',
          authType: AuthType.apiKey,
          credentials: const ProfileCredentials(login: '42', apiKey: 'gk'),
          adapterRuntimeType: GelbooruAdapter,
          expectedAllowedHost: 'gelbooru.com',
        ),
        (
          type: BooruApiType.gelbooruV2,
          baseUrl: 'https://rule34.xxx',
          authType: AuthType.apiKey,
          credentials: const ProfileCredentials(login: '99', apiKey: 'rk'),
          adapterRuntimeType: GelbooruAdapter,
          expectedAllowedHost: 'api.rule34.xxx',
        ),
        (
          type: BooruApiType.moebooru,
          baseUrl: 'https://yande.re',
          authType: AuthType.passHash,
          credentials: const ProfileCredentials(login: 'm', passHash: 'ph'),
          adapterRuntimeType: MoebooruAdapter,
          expectedAllowedHost: 'yande.re',
        ),
        (
          type: BooruApiType.e621,
          baseUrl: 'https://e621.net',
          authType: AuthType.apiKey,
          credentials: const ProfileCredentials(login: 'e', apiKey: 'ek'),
          adapterRuntimeType: E621Adapter,
          expectedAllowedHost: 'e621.net',
        ),
        (
          type: BooruApiType.zerochan,
          baseUrl: 'https://www.zerochan.net',
          authType: AuthType.anonymous,
          credentials: const ProfileCredentials(login: 'z_user'),
          adapterRuntimeType: ZerochanAdapter,
          expectedAllowedHost: '',
        ),
        (
          type: BooruApiType.sankaku,
          baseUrl: 'https://chan.sankakucomplex.com',
          authType: AuthType.oauth,
          credentials: const ProfileCredentials(oauthAccessToken: 'stoken'),
          adapterRuntimeType: SankakuAdapter,
          expectedAllowedHost: 'sankakuapi.com',
        ),
        (
          type: BooruApiType.shimmie2,
          baseUrl: 'https://rule34.paheal.net',
          authType: AuthType.cookie,
          credentials: const ProfileCredentials(cookie: 'shm_session=abc'),
          adapterRuntimeType: Shimmie2Adapter,
          expectedAllowedHost: 'rule34.paheal.net',
        ),
      ];

      for (final tc in testCases) {
        final context = BooruSiteContext(
          serverId: tc.type.index + 1,
          profileId: tc.type.index + 100,
          apiType: tc.type,
          baseUrl: tc.baseUrl,
          authType: tc.authType,
        );

        final authConfig = buildScopedAuthConfigForSite(
          siteContext: context,
          credentials: tc.credentials,
        );

        if (tc.expectedAllowedHost.isNotEmpty) {
          expect(
            authConfig.isHostAllowed(tc.expectedAllowedHost),
            isTrue,
            reason: 'Expected ${tc.expectedAllowedHost} allowed for ${tc.type}',
          );
          expect(
            authConfig.isHostAllowed('evil.example.com'),
            isFalse,
            reason: 'Foreign host must NEVER be allowed for ${tc.type}',
          );
        }

        final dio = createScopedDioForSite(
          siteContext: context,
          credentials: tc.credentials,
          httpClientAdapter: _RecordingHttpClientAdapter(
            (_) async => _jsonResponse(<String, dynamic>{}),
          ),
        );
        addTearDown(() => dio.close(force: false));

        // Verify DomainScopedAuthInterceptor and RetryInterceptor are wired.
        expect(
          dio.interceptors.whereType<DomainScopedAuthInterceptor>(),
          hasLength(1),
        );
        expect(
          dio.interceptors.whereType<RetryInterceptor>(),
          hasLength(1),
        );

        final adapter = registry.create(
          BooruAdapterDependencies(
            siteContext: context,
            dio: dio,
            credentials: tc.credentials,
          ),
        );

        expect(adapter.runtimeType, tc.adapterRuntimeType);
        expect(adapter.apiType, tc.type);
      }

      // Unknown type throws UnsupportedBooruApiException.
      expect(
        () => registry.create(
          BooruAdapterDependencies(
            siteContext: const BooruSiteContext(
              serverId: 99,
              profileId: 999,
              apiType: BooruApiType.unknown,
              baseUrl: 'https://unknown.example.com',
            ),
            dio: KitsuHttpClient.createDio(),
          ),
        ),
        throwsA(isA<UnsupportedBooruApiException>()),
      );
    });

    test('Riverpod providers wire booruAdapterRegistryProvider, booruAdapterForProfileProvider, and sankakuMediaRefreshServiceProvider end-to-end',
        () async {
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      final store = InMemorySecureCredentialStore();
      addTearDown(db.close);

      final server = await db.serversDao.upsertByBaseUrl(
        ServersCompanion.insert(
          name: 'Sankaku Complex',
          apiType: BooruApiType.sankaku,
          baseUrl: 'https://chan.sankakucomplex.com',
        ),
      );

      const storageKey = 'kitsu.profile.int-test.creds';
      await store.writeCredentials(
        storageKey,
        const ProfileCredentials(oauthAccessToken: 'synthetic-provider-token'),
      );

      final profileId = await db.profilesDao.insertProfile(
        ProfilesCompanion.insert(
          serverId: server.id,
          name: 'Sankaku Main',
          authType: const Value(AuthType.oauth),
          secureStorageKey: const Value(storageKey),
        ),
      );

      final expiredEpoch =
          DateTime.now().toUtc().subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000;
      final freshEpoch =
          DateTime.now().toUtc().add(const Duration(hours: 4)).millisecondsSinceEpoch ~/
              1000;

      final bookmarkId = await db.bookmarksDao.insertBookmark(
        BookmarksCompanion.insert(
          profileId: profileId,
          postId: 'XbayejlPvaG',
          cachedThumbnailUrl: Value(
            'https://s.sankakucomplex.com/old.jpg?e=$expiredEpoch',
          ),
        ),
      );

      final mockHttp = _RecordingHttpClientAdapter((options) async {
        expect(options.uri.host, 'sankakuapi.com');
        expect(options.uri.path, '/posts/XbayejlPvaG');
        expect(
          options.headers['Authorization'],
          'Bearer synthetic-provider-token',
        );
        return _jsonResponse(<String, dynamic>{
          'id': 'XbayejlPvaG',
          'status': 'active',
          'rating': 's',
          'preview_url':
              'https://s.sankakucomplex.com/fresh_thumb.jpg?e=$freshEpoch&m=sig',
          'sample_url':
              'https://s.sankakucomplex.com/fresh_sample.jpg?e=$freshEpoch&m=sig',
          'file_url':
              'https://s.sankakucomplex.com/fresh_full.png?e=$freshEpoch&m=sig',
        });
      });

      final container = ProviderContainer(
        overrides: <Override>[
          kitsuDatabaseProvider.overrideWithValue(db),
          secureCredentialStoreProvider.overrideWithValue(store),
          booruHttpClientAdapterProvider.overrideWithValue(mockHttp),
        ],
      );
      addTearDown(container.dispose);

      final registry = container.read(booruAdapterRegistryProvider);
      expect(registry.registeredTypes, hasLength(8));

      final adapter =
          await container.read(booruAdapterForProfileProvider(profileId).future);
      expect(adapter, isA<SankakuAdapter>());

      final refreshService = container.read(sankakuMediaRefreshServiceProvider);
      final resolution = await refreshService.resolveBookmarkMedia(
        profileId: profileId,
        postId: 'XbayejlPvaG',
      );

      expect(resolution.status, SankakuMediaResolutionStatus.refreshed);
      expect(resolution.thumbnailUrl, contains('fresh_thumb.jpg'));
      expect(mockHttp.recordedRequests, hasLength(1));

      final updatedBookmark = await db.bookmarksDao.getBookmarkById(bookmarkId);
      expect(updatedBookmark?.cachedThumbnailUrl, contains('fresh_thumb.jpg'));
      expect(updatedBookmark?.cachedSampleUrl, contains('fresh_sample.jpg'));
      expect(updatedBookmark?.cachedOriginalUrl, contains('fresh_full.png'));
    });
  });
}
