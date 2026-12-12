import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/kitsu_database.dart';
import '../../../core/models/models.dart';
import '../../../core/network/network.dart';
import '../../../core/providers/core_providers.dart';
import '../../bookmarks/providers/bookmarks_providers.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';
import '../models/booru_site_presets.dart';

final profileManagerProvider =
    Provider<ProfileManager>((ref) => ProfileManager(ref));
final managedServersProvider = StreamProvider.autoDispose<List<Server>>(
  (ref) => ref.watch(serversDaoProvider).watchAllServers(),
);
final managedProfilesProvider = StreamProvider<List<Profile>>(
  (ref) => ref.watch(profilesDaoProvider).watchAllProfiles(),
);

class ProfileCredentialSummary {
  const ProfileCredentialSummary(this.login, this.hasApiKey, this.hasPassword,
      this.hasPassHash, this.hasCookie, this.hasOAuthToken);
  final String? login;
  final bool hasApiKey, hasPassword, hasPassHash, hasCookie, hasOAuthToken;
  bool get hasSecret =>
      hasApiKey || hasPassword || hasPassHash || hasCookie || hasOAuthToken;
}

enum ProfileConnectionStatus { success, invalidCredentials, networkError }

class ProfileManager {
  ProfileManager(this.ref);
  final Ref ref;

  /// Reads from secure storage for in-memory editing only.
  Future<ProfileCredentials?> loadProfileCredentials(int profileId) async {
    final profile =
        await ref.read(profilesDaoProvider).getProfileById(profileId);
    if (profile == null) throw StateError('Profile not found');
    return ref.read(profileRepositoryProvider).readCredentials(profile);
  }

  Future<ProfileCredentialSummary> loadProfileCredentialSummary(
      int profileId) async {
    final c = await loadProfileCredentials(profileId);
    bool present(String? v) => v != null && v.isNotEmpty;
    return ProfileCredentialSummary(
        c?.login,
        present(c?.apiKey),
        present(c?.password),
        present(c?.passHash),
        present(c?.cookie),
        present(c?.oauthAccessToken));
  }

  static String normalizeUrl(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw ArgumentError('HTTPS URL required');
    }
    return uri
        .replace(path: uri.path.replaceFirst(RegExp(r'/+$'), ''))
        .toString();
  }

  static bool changesOrigin(Server server, String baseUrl, String? apiUrl) {
    String origin(String url) => Uri.parse(normalizeUrl(url)).origin;
    final api = apiUrl == null || apiUrl.trim().isEmpty ? baseUrl : apiUrl;
    return origin(server.baseUrl) != origin(baseUrl) ||
        origin(server.apiUrl?.trim().isNotEmpty == true
                ? server.apiUrl!
                : server.baseUrl) !=
            origin(api);
  }

  Future<int> createProfile(
      {BooruSitePreset? preset,
      String? baseUrl,
      String? apiUrl,
      BooruApiType? apiType,
      required String name,
      AuthType authType = AuthType.anonymous,
      ProfileCredentials? credentials,
      List<String> alwaysIncludeTags = const [],
      bool setActive = true}) async {
    final uri = Uri.tryParse((preset?.baseUrl ?? baseUrl ?? '').trim());
    final type = preset?.apiType ?? apiType;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        type == null ||
        type == BooruApiType.unknown ||
        name.trim().isEmpty) {
      throw ArgumentError(
          'A name, HTTPS site URL and supported engine are required');
    }
    final normalized =
        uri.replace(path: uri.path.replaceFirst(RegExp(r'/+$'), '')).toString();
    final servers = ref.read(serversDaoProvider);
    var server = await servers.getServerByBaseUrl(normalized);
    if (server != null && server.apiType != type) {
      throw StateError('The site already uses a different engine');
    }
    server ??= await servers.upsertByBaseUrl(ServersCompanion.insert(
        name: preset?.name ?? name.trim(),
        apiType: type,
        baseUrl: normalized,
        apiUrl: Value(apiUrl == null || apiUrl.trim().isEmpty
            ? null
            : normalizeUrl(apiUrl))));
    final profiles = ref.read(profilesDaoProvider);
    final serverId = server.id;
    final store = ref.read(secureCredentialStoreProvider);
    String? createdCredentialKey;
    try {
      // Publish the row, credential reference and activation together. Otherwise
      // the first-profile fallback can create an adapter before Keystore saves.
      return await ref.read(kitsuDatabaseProvider).transaction(() async {
        final all = await profiles.getAllProfiles();
        final id = await profiles.insertProfile(ProfilesCompanion.insert(
            serverId: serverId,
            name: name.trim(),
            authType: Value(authType),
            sortOrder: Value(all.isEmpty
                ? 0
                : all.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b) +
                    1),
            alwaysIncludeTagsJson: Value(jsonEncode(alwaysIncludeTags))));
        if (credentials != null && credentials.isNotEmpty) {
          final key = store.buildKey('local-$id');
          await ref.read(profileRepositoryProvider).saveCredentials(
              profileId: id, secureStorageKey: key, credentials: credentials);
          createdCredentialKey = key;
        }
        if (setActive) {
          await ref.read(settingsDaoProvider).setActiveProfileId(id);
        }
        return id;
      });
    } catch (_) {
      // SQLite rolls back the row; compensate any successful Keystore write.
      if (createdCredentialKey != null) {
        await store.deleteCredentials(createdCredentialKey!);
      }
      rethrow;
    }
  }

  Future<void> updateProfile(
      {required int profileId,
      required String name,
      required AuthType authType,
      ProfileCredentials? credentials,
      bool keepExistingCredentials = true,
      String? baseUrl,
      String? apiUrl,
      BooruApiType? apiType,
      List<String> alwaysIncludeTags = const []}) async {
    if (name.trim().isEmpty) throw ArgumentError('A name is required');
    final dao = ref.read(profilesDaoProvider);
    final db = ref.read(kitsuDatabaseProvider);
    var changedOrigin = false;
    late bool authTypeChanged;
    await db.transaction(() async {
      final profile = await dao.getProfileById(profileId);
      if (profile == null) throw StateError('Profile not found');
      int serverId = profile.serverId;
      if (baseUrl != null) {
        final servers = ref.read(serversDaoProvider);
        final current = await servers.getServerById(serverId);
        if (current == null) throw StateError('Server not found');
        final url = normalizeUrl(baseUrl);
        final api = apiUrl == null || apiUrl.trim().isEmpty
            ? null
            : normalizeUrl(apiUrl);
        final type = apiType ?? current.apiType;
        changedOrigin = changesOrigin(current, url, api);
        if (changedOrigin && profile.secureStorageKey != null) {
          // Never reuse a prefilled secret, even if the editor changed auth type.
          keepExistingCredentials = false;
          credentials = null;
          authType = AuthType.anonymous;
        }
        if (type == BooruApiType.unknown) {
          throw ArgumentError('Unsupported engine');
        }
        if (url != current.baseUrl ||
            api != current.apiUrl ||
            type != current.apiType) {
          final existing = await servers.getServerByBaseUrl(url);
          final shared = (await dao.getProfilesByServer(serverId)).length > 1;
          if (existing != null && existing.id != current.id) {
            if (existing.apiType != type || existing.apiUrl != api) {
              throw StateError(
                  'Site configuration conflicts with an existing server');
            }
            serverId = existing.id;
          } else if (shared) {
            if (url == current.baseUrl) {
              throw StateError('Shared site requires a different URL');
            }
            serverId = (await servers.upsertByBaseUrl(ServersCompanion.insert(
                    name: name.trim(),
                    apiType: type,
                    baseUrl: url,
                    apiUrl: Value(api))))
                .id;
          } else {
            await (db.update(db.servers)..where((s) => s.id.equals(serverId)))
                .write(ServersCompanion(
                    baseUrl: Value(url),
                    apiUrl: Value(api),
                    apiType: Value(type)));
          }
        }
      }
      bool isNonEmpty(String? value) => value != null && value.isNotEmpty;

      await dao.updateProfileById(
          profileId,
          ProfilesCompanion(
              name: Value(name.trim()),
              serverId: Value(serverId),
              authType: Value(authType),
              alwaysIncludeTagsJson: Value(jsonEncode(alwaysIncludeTags))));
      authTypeChanged = authType != profile.authType;
      final hasPrimaryCredentialInput = isNonEmpty(credentials?.login) ||
          isNonEmpty(credentials?.password) ||
          isNonEmpty(credentials?.apiKey) ||
          isNonEmpty(credentials?.passHash) ||
          isNonEmpty(credentials?.cookie);
      final hasOAuthAccessTokenInput =
          isNonEmpty(credentials?.oauthAccessToken);
      final shouldClearExistingOAuth = !keepExistingCredentials ||
          authTypeChanged ||
          hasPrimaryCredentialInput;

      if (!keepExistingCredentials || credentials != null || authTypeChanged) {
        final store = ref.read(secureCredentialStoreProvider);
        final existing = keepExistingCredentials
            ? await ref.read(profileRepositoryProvider).readCredentials(profile)
            : null;
        if (!keepExistingCredentials ||
            credentials != null ||
            existing != null) {
          final merged = !keepExistingCredentials && credentials == null
              ? const ProfileCredentials()
              : ProfileCredentials(
                  login: credentials?.login ?? existing?.login,
                  apiKey: credentials?.apiKey ?? existing?.apiKey,
                  password: credentials?.password ?? existing?.password,
                  passHash: credentials?.passHash ?? existing?.passHash,
                  cookie: credentials?.cookie ?? existing?.cookie,
                  oauthAccessToken: isNonEmpty(credentials?.oauthAccessToken)
                      ? credentials!.oauthAccessToken
                      : (shouldClearExistingOAuth
                          ? null
                          : existing?.oauthAccessToken),
                  oauthRefreshToken: isNonEmpty(credentials?.oauthRefreshToken)
                      ? credentials!.oauthRefreshToken
                      : (shouldClearExistingOAuth || hasOAuthAccessTokenInput
                          ? null
                          : existing?.oauthRefreshToken),
                  proxyUsername:
                      credentials?.proxyUsername ?? existing?.proxyUsername,
                  proxyPassword:
                      credentials?.proxyPassword ?? existing?.proxyPassword,
                );
          final key =
              profile.secureStorageKey ?? store.buildKey('local-$profileId');
          await ref.read(profileRepositoryProvider).saveCredentials(
              profileId: profileId, secureStorageKey: key, credentials: merged);
        }
      }
    });
    ref.invalidate(booruAdapterForProfileProvider(profileId));
    if (changedOrigin ||
        !keepExistingCredentials ||
        credentials != null ||
        authTypeChanged) {
      ref.read(sankakuMediaRefreshServiceProvider).clearProfileState(profileId);
      if (ref.exists(bookmarksControllerProvider)) {
        ref
            .read(bookmarksControllerProvider.notifier)
            .clearMediaForProfile(profileId);
      }
    }
  }

  Future<int> duplicateProfile(int profileId) async {
    final profile =
        await ref.read(profilesDaoProvider).getProfileById(profileId);
    if (profile == null) throw StateError('Profile not found');
    final server =
        await ref.read(serversDaoProvider).getServerById(profile.serverId);
    if (server == null) throw StateError('Server not found');
    final tags = profile.alwaysIncludeTagsJson == null
        ? <String>[]
        : (jsonDecode(profile.alwaysIncludeTagsJson!) as List)
            .whereType<String>()
            .toList();
    final id = await createProfile(
        baseUrl: server.baseUrl,
        apiType: server.apiType,
        name: profile.name,
        authType: profile.authType,
        alwaysIncludeTags: tags,
        credentials:
            await ref.read(profileRepositoryProvider).readCredentials(profile),
        setActive: false);
    await ref.read(profilesDaoProvider).updateProfileById(
        id,
        ProfilesCompanion(
            username: Value(profile.username),
            customSettingsJson: Value(profile.customSettingsJson)));
    return id;
  }

  Future<void> deleteProfile(int profileId) async {
    final settings = await ref.read(settingsDaoProvider).getSettings();
    await ref
        .read(profileRepositoryProvider)
        .deleteProfileWithCredentials(profileId);
    if (settings.activeProfileId == profileId) {
      final remaining = await ref.read(profilesDaoProvider).getAllProfiles();
      await ref
          .read(settingsDaoProvider)
          .setActiveProfileId(remaining.isEmpty ? null : remaining.first.id);
    }
    ref.read(sankakuMediaRefreshServiceProvider).clearProfileState(profileId);
    if (ref.exists(bookmarksControllerProvider)) {
      ref
          .read(bookmarksControllerProvider.notifier)
          .clearMediaForProfile(profileId);
    }
    ref.invalidate(booruAdapterForProfileProvider(profileId));
  }

  Future<void> reorderProfiles(List<int> ids) async {
    final dao = ref.read(profilesDaoProvider);
    final existing = await dao.getAllProfiles();
    if (ids.length != existing.length ||
        ids.toSet().length != ids.length ||
        !ids.toSet().containsAll(existing.map((p) => p.id))) {
      throw ArgumentError('Invalid profile order');
    }
    await ref.read(kitsuDatabaseProvider).transaction(() async {
      for (var i = 0; i < ids.length; i++) {
        await dao.updateProfileById(
            ids[i], ProfilesCompanion(sortOrder: Value(i)));
      }
    });
  }

  Future<ProfileConnectionStatus> testProfileConnection(int profileId) async {
    try {
      final adapter =
          await ref.read(booruAdapterForProfileProvider(profileId).future);
      return await adapter.validateCredentials()
          ? ProfileConnectionStatus.success
          : ProfileConnectionStatus.invalidCredentials;
    } on KitsuNetworkException {
      return ProfileConnectionStatus.networkError;
    } catch (_) {
      return ProfileConnectionStatus.networkError;
    }
  }
}
