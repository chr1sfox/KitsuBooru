import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booru/booru.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/models/models.dart';
import '../../../core/network/network.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/site_verification_service.dart';
import '../danbooru/danbooru.dart';
import '../e621/e621.dart';
import '../gelbooru/gelbooru.dart';
import '../moebooru/moebooru.dart';
import '../sankaku/sankaku.dart';
import '../shimmie2/shimmie2.dart';
import '../zerochan/zerochan.dart';

/// Creates a [BooruAdapterRegistry] pre-populated with all 8 verified Kitsu
/// Booru engine adapters.
BooruAdapterRegistry createDefaultBooruAdapterRegistry() {
  return BooruAdapterRegistry(
    factories: <BooruApiType, BooruAdapterFactory>{
      BooruApiType.danbooru: DanbooruAdapter.fromDependencies,
      BooruApiType.gelbooru: GelbooruAdapter.fromDependencies,
      BooruApiType.gelbooruV2: GelbooruAdapter.fromDependencies,
      BooruApiType.moebooru: MoebooruAdapter.fromDependencies,
      BooruApiType.e621: E621Adapter.fromDependencies,
      BooruApiType.zerochan: ZerochanAdapter.new,
      BooruApiType.sankaku: SankakuAdapter.new,
      BooruApiType.shimmie2: Shimmie2Adapter.new,
    },
  );
}

/// Builds a strictly domain-scoped [ScopedAuthConfig] tailored to
/// `siteContext.apiType` and [credentials].
ScopedAuthConfig buildScopedAuthConfigForSite({
  required BooruSiteContext siteContext,
  ProfileCredentials? credentials,
}) {
  switch (siteContext.apiType) {
    case BooruApiType.danbooru:
      return DanbooruAdapter.buildAuthConfig(siteContext, credentials);
    case BooruApiType.gelbooru:
    case BooruApiType.gelbooruV2:
      return GelbooruAdapter.buildAuthConfig(siteContext, credentials);
    case BooruApiType.moebooru:
      return MoebooruAdapter.buildAuthConfig(siteContext, credentials);
    case BooruApiType.e621:
      return E621Adapter.buildAuthConfig(siteContext, credentials);
    case BooruApiType.zerochan:
      return ZerochanAdapter.buildScopedAuthConfig(
        siteContext: siteContext,
        credentials: credentials,
      );
    case BooruApiType.sankaku:
      return SankakuAdapter.buildScopedAuthConfig(
        siteContext: siteContext,
        credentials: credentials,
      );
    case BooruApiType.shimmie2:
      return Shimmie2Adapter.buildScopedAuthConfig(
        siteContext: siteContext,
        credentials: credentials,
      );
    case BooruApiType.unknown:
      return const ScopedAuthConfig.anonymous();
  }
}

/// Creates a [Dio] client with domain-scoped authentication, bounded retries,
/// and engine-appropriate descriptive `User-Agent` for [siteContext].
/// Sankaku token rotation updates this client's auth interceptor in place via
/// [KitsuHttpClient.updateAuthConfig], without invalidating the profile provider.
Dio createScopedDioForSite({
  required BooruSiteContext siteContext,
  ProfileCredentials? credentials,
  HttpClientAdapter? httpClientAdapter,
  DateTime Function()? now,
}) {
  final authConfig = buildScopedAuthConfigForSite(
    siteContext: siteContext,
    credentials: credentials,
  );

  final userAgent = switch (siteContext.apiType) {
    BooruApiType.zerochan => ZerochanAdapter.buildUserAgent(
        username: credentials?.login,
        customUserAgent: siteContext.extraConfig['userAgent'] as String?,
      ),
    BooruApiType.e621 => E621Adapter.buildUserAgent(
        username: siteContext.authType == AuthType.anonymous
            ? null
            : credentials?.login,
      ),
    _ => KitsuHttpClient.defaultUserAgent,
  };

  return KitsuHttpClient.createDio(
    authConfig: authConfig,
    userAgent: userAgent,
    now: now,
    httpClientAdapter: httpClientAdapter,
  );
}

/// Builds a non-secret [BooruSiteContext] from Drift [Server] and [Profile]
/// rows. Never embeds raw secrets — only forwards [Profile.secureStorageKey].
BooruSiteContext buildSiteContextFromEntities({
  required Server server,
  required Profile profile,
}) {
  return BooruSiteContext(
    serverId: server.id,
    profileId: profile.id,
    apiType: server.apiType,
    baseUrl: server.baseUrl,
    apiUrl: server.apiUrl,
    authType: profile.authType,
    secureStorageKey: profile.secureStorageKey,
    extraConfig: _parseExtraConfigJson(server.extraConfigJson),
  );
}

Map<String, dynamic> _parseExtraConfigJson(String? rawJson) {
  if (rawJson == null || rawJson.trim().isEmpty) {
    return const <String, dynamic>{};
  }
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is Map<String, dynamic>) {
      return Map<String, dynamic>.unmodifiable(decoded);
    }
    if (decoded is Map) {
      return Map<String, dynamic>.unmodifiable(
          Map<String, dynamic>.from(decoded));
    }
  } on FormatException {
    // Ignore malformed non-secret config JSON rather than crashing adapter setup.
  }
  return const <String, dynamic>{};
}

/// Provides the central [BooruAdapterRegistry] containing all 8 supported
/// Booru engines.
final booruAdapterRegistryProvider = Provider<BooruAdapterRegistry>((ref) {
  return createDefaultBooruAdapterRegistry();
});

/// Optional injectable [HttpClientAdapter] override for deterministic unit and
/// integration tests (defaults to `null`, using Dio's platform HTTP adapter).
final booruHttpClientAdapterProvider = Provider<HttpClientAdapter?>((ref) {
  return null;
});

/// Resolves an authenticated, domain-scoped [BooruAdapter] for a persisted
/// profile ID.
final booruAdapterForProfileProvider =
    FutureProvider.family<BooruAdapter, int>((ref, profileId) async {
  final profilesDao = ref.watch(profilesDaoProvider);
  final serversDao = ref.watch(serversDaoProvider);
  final profileRepository = ref.watch(profileRepositoryProvider);
  final credentialStore = ref.watch(secureCredentialStoreProvider);
  final registry = ref.watch(booruAdapterRegistryProvider);
  final httpClientAdapter = ref.watch(booruHttpClientAdapterProvider);

  final profile = await profilesDao.getProfileById(profileId);
  if (profile == null) {
    throw StateError('Profile $profileId not found.');
  }

  final server = await serversDao.getServerById(profile.serverId);
  if (server == null) {
    throw StateError(
      'Server ${profile.serverId} for profile $profileId not found.',
    );
  }

  final siteContext = buildSiteContextFromEntities(
    server: server,
    profile: profile,
  );
  final credentials = await profileRepository.readCredentials(profile);

  final dio = createScopedDioForSite(
    siteContext: siteContext,
    credentials: credentials,
    httpClientAdapter: httpClientAdapter,
  );
  ref.onDispose(() => dio.close(force: false));

  return registry.create(
    BooruAdapterDependencies(
      siteContext: siteContext,
      dio: dio,
      credentials: credentials,
      credentialStore: credentialStore,
      siteWebSessionStore: ref.watch(siteWebSessionStoreProvider),
    ),
  );
});

/// Provides the app-wide [SankakuMediaRefreshService] wired to [BookmarksDao]
/// and [booruAdapterForProfileProvider].
final sankakuMediaRefreshServiceProvider =
    Provider<SankakuMediaRefreshService>((ref) {
  final bookmarksDao = ref.watch(bookmarksDaoProvider);
  return SankakuMediaRefreshService(
    bookmarksDao: bookmarksDao,
    adapterResolver: (profileId) =>
        ref.read(booruAdapterForProfileProvider(profileId).future),
  );
});
