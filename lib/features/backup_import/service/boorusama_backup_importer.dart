import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/database/database.dart';
import '../../../core/models/models.dart';
import '../../../core/security/security.dart';
import '../../search/providers/favorite_tags_provider.dart';
import '../models/models.dart';
import '../parser/parser.dart';

/// Transactional, idempotent Boorusama 4.6.3 backup importer.
///
/// Guarantees:
/// - Read-only preview via [previewFile], [previewFiles], and [previewBytes]
///   (never writes to SQLite or [SecureCredentialStore]).
/// - Atomic SQLite transaction with chunked batch inserts (default 500 rows per
///   chunk) suitable for 25,000+ bookmarks.
/// - Strict secret isolation: credentials are written ONLY to
///   [SecureCredentialStore] and never stored in SQLite or logged.
/// - Compensating rollback: every key modified in [SecureCredentialStore] is
///   tracked; if any SQLite or SecureStorage operation throws during import,
///   SQLite rolls back AND newly written SecureStorage keys are deleted via
///   `deleteAll` while any overwritten keys are restored to their prior values.
class BoorusamaBackupImporter {
  const BoorusamaBackupImporter({
    required this.database,
    required this.credentialStore,
    this.parser = const BoorusamaBackupParser(),
    this.bookmarkChunkSize = 500,
  });

  final KitsuDatabase database;
  final SecureCredentialStore credentialStore;
  final BoorusamaBackupParser parser;
  final int bookmarkChunkSize;

  /// Read-only preview of a single `.zip` or `.json` file (parsed in Isolate).
  Future<ImportPreview> previewFile(
    String filePath, {
    bool useIsolate = true,
  }) async {
    final bundle = useIsolate
        ? await parser.parseFileInIsolate(filePath)
        : parser.parseFileSync(filePath);
    return ImportPreview.fromBundle(bundle);
  }

  /// Read-only preview of one or more `.zip` / `.json` files.
  Future<ImportPreview> previewFiles(
    List<String> filePaths, {
    bool useIsolate = true,
  }) async {
    final bundle = useIsolate
        ? await parser.parseFilesInIsolate(filePaths)
        : parser.parseFilesSync(filePaths);
    return ImportPreview.fromBundle(bundle);
  }

  /// Read-only preview from raw `.zip` or `.json` bytes.
  Future<ImportPreview> previewBytes(
    Uint8List bytes, {
    String? fileName,
    bool useIsolate = true,
  }) async {
    final bundle = useIsolate
        ? await parser.parseBytesInIsolate(bytes, fileName: fileName)
        : parser.parseBytes(bytes, fileName: fileName);
    return ImportPreview.fromBundle(bundle);
  }

  /// Imports a parsed [BoorusamaBackupBundle] atomically into SQLite and
  /// [SecureCredentialStore].
  Future<ImportReport> importBundle(
    BoorusamaBackupBundle bundle, {
    void Function(ImportProgress progress)? onProgress,
  }) async {
    final stopwatch = Stopwatch()..start();

    // Tracks prior values of every key touched in SecureCredentialStore so we
    // can perform an exact compensating rollback on failure.
    // Value is `null` if the key did not previously exist (delete on rollback),
    // or the prior `ProfileCredentials` if it was overwritten (restore on rollback).
    final credentialRollbackLog = <String, ProfileCredentials?>{};

    final totalWorkItems = bundle.profiles.length +
        bundle.bookmarks.length +
        bundle.globalBlacklistRules.length +
        bundle.favoriteTags.length +
        (bundle.settings != null ? 1 : 0);
    var processedWorkItems = 0;

    void emitProgress(BackupSectionKind section) {
      onProgress?.call(
        ImportProgress(
          stage: ImportStage.importing,
          processedItems: processedWorkItems,
          totalItems: totalWorkItems,
          currentSection: section,
        ),
      );
    }

    try {
      final report = await database.transaction<ImportReport>(() async {
        final createdServerIds = <int>{};
        final reusedServerIds = <int>{};
        final serversByBaseUrl = <String, Server>{};

        var profilesCreated = 0;
        var profilesUpdated = 0;
        var stubProfilesCreated = 0;
        var credentialsStored = 0;
        var profileBlacklistRulesImported = 0;
        var profileBlacklistRulesSkippedDuplicate = 0;

        final profileIdMapping = <int, int>{};
        final runtimeWarnings = <ImportWarning>[...bundle.warnings];
        final runtimeSkipped = <ImportSkippedItem>[...bundle.skippedItems];

        final orderIds = bundle.settings?.booruConfigIdOrders ?? const <int>[];
        final orderIndexBySourceId = <int, int>{
          for (var i = 0; i < orderIds.length; i++) orderIds[i]: i,
        };

        // Load existing servers & profiles for host/id matching.
        final existingServers = await database.serversDao.getAllServers();
        for (final server in existingServers) {
          serversByBaseUrl[server.baseUrl] = server;
        }
        final knownProfiles = <Profile>[
          ...await database.profilesDao.getAllProfiles(),
        ];

        void registerKnownProfile(Profile saved) {
          final existingIndex =
              knownProfiles.indexWhere((p) => p.id == saved.id);
          if (existingIndex >= 0) {
            knownProfiles[existingIndex] = saved;
          } else {
            knownProfiles.add(saved);
          }
        }

        // Helper to upsert a server once and track created vs reused cleanly.
        Future<Server> ensureServer({
          required String normalizedBaseUrl,
          required String displayName,
          required BooruApiType apiType,
        }) async {
          final cached = serversByBaseUrl[normalizedBaseUrl];
          if (cached != null) {
            if (!createdServerIds.contains(cached.id)) {
              reusedServerIds.add(cached.id);
            }
            return cached;
          }

          final result = await database.serversDao.upsertByBaseUrlWithStatus(
            ServersCompanion.insert(
              name: displayName,
              apiType: apiType,
              baseUrl: normalizedBaseUrl,
            ),
          );
          serversByBaseUrl[normalizedBaseUrl] = result.server;
          if (result.inserted) {
            createdServerIds.add(result.server.id);
          } else {
            reusedServerIds.add(result.server.id);
          }
          return result.server;
        }

        // 1. Import Servers & Profiles (+ credentials to SecureCredentialStore).
        emitProgress(BackupSectionKind.profiles);
        for (var i = 0; i < bundle.profiles.length; i++) {
          final parsed = bundle.profiles[i];
          final apiType = BooruApiType.fromBoorusamaId(parsed.booruId);
          final server = await ensureServer(
            normalizedBaseUrl: parsed.normalizedBaseUrl,
            displayName: parsed.host,
            apiType: apiType,
          );

          // Check existing profile to preserve existing secureStorageKey on re-import.
          Profile? existingProfile =
              await database.profilesDao.getProfileByServerAndSourceProfileId(
            server.id,
            parsed.originalId,
          );
          existingProfile ??=
              await database.profilesDao.getProfileByServerAndName(
            server.id,
            parsed.name,
          );

          final authType = _inferAuthType(parsed);
          String? secureStorageKey = existingProfile?.secureStorageKey;

          if (parsed.hasAnyCredentials) {
            final credentials = ProfileCredentials(
              login: parsed.login,
              apiKey: parsed.apiKey,
              passHash: parsed.passHash,
              password: parsed.password,
              oauthAccessToken: parsed.token,
              proxyUsername: parsed.proxyUsername,
              proxyPassword: parsed.proxyPassword,
            );

            secureStorageKey ??= _allocateSecureKey(
              parsed.originalId,
              server.id,
              knownProfiles,
            );

            if (!credentialRollbackLog.containsKey(secureStorageKey)) {
              credentialRollbackLog[secureStorageKey] =
                  await credentialStore.readCredentials(secureStorageKey);
            }
            await credentialStore.writeCredentials(
              secureStorageKey,
              credentials,
            );
            credentialsStored++;
          }

          final sortOrder =
              orderIndexBySourceId[parsed.originalId] ?? (orderIds.length + i);

          final nonSecretCustomSettings = parsed.toNonSecretCustomSettings();
          final upsertResult = await database.profilesDao.upsertImportedProfile(
            ProfilesCompanion(
              serverId: Value(server.id),
              name: Value(parsed.name),
              // Keep login strictly inside SecureCredentialStore, never SQLite.
              username: const Value(null),
              authType: Value(authType),
              secureStorageKey: Value(secureStorageKey),
              sortOrder: Value(sortOrder),
              alwaysIncludeTagsJson: Value(
                parsed.alwaysIncludeTags.isEmpty
                    ? null
                    : jsonEncode(parsed.alwaysIncludeTags),
              ),
              customSettingsJson: Value(
                nonSecretCustomSettings.isEmpty
                    ? null
                    : jsonEncode(nonSecretCustomSettings),
              ),
              sourceProfileId: Value(parsed.originalId),
            ),
          );

          final savedProfile = upsertResult.profile;
          registerKnownProfile(savedProfile);
          profileIdMapping[parsed.originalId] = savedProfile.id;

          if (upsertResult.inserted) {
            profilesCreated++;
          } else {
            profilesUpdated++;
          }

          // Import profile-level blacklist rules if present.
          if (parsed.blacklistedTags.isNotEmpty) {
            final profileBlacklist =
                await database.blacklistsDao.ensureProfileBlacklist(
              savedProfile.id,
              name: '${parsed.name} Blacklist',
              combinationMode: parsed.blacklistedTagsCombinationMode,
              isEnabled: parsed.blacklistedTagsEnabled,
            );

            final ruleCompanions = <BlacklistRulesCompanion>[];
            for (var r = 0; r < parsed.blacklistedTags.length; r++) {
              final expr = parsed.blacklistedTags[r].trim();
              if (expr.isEmpty) continue;
              ruleCompanions.add(
                BlacklistRulesCompanion.insert(
                  blacklistId: profileBlacklist.id,
                  expression: expr,
                  isEnabled: const Value(true),
                  sortOrder: Value(r),
                ),
              );
            }

            if (ruleCompanions.isNotEmpty) {
              final inserted = await database.blacklistsDao
                  .insertRulesBatchIgnore(ruleCompanions);
              profileBlacklistRulesImported += inserted;
              profileBlacklistRulesSkippedDuplicate +=
                  ruleCompanions.length - inserted;
            }
          }

          processedWorkItems++;
          emitProgress(BackupSectionKind.profiles);
        }

        // 2. Link and batch-insert Bookmarks (chunked for 25,000+ scale).
        final serversById = <int, Server>{
          for (final s in serversByBaseUrl.values) s.id: s,
        };
        final hostByServerId = <int, String>{
          for (final s in serversByBaseUrl.values)
            s.id: extractNormalizedHost(s.baseUrl) ?? s.baseUrl,
        };
        final resolvedProfileByHostCache = <String, int>{};
        final stubWarnedHosts = <String>{};

        Future<int?> resolveBookmarkProfileId(
          ParsedBoorusamaBookmark bookmark,
        ) async {
          final host = bookmark.host;
          if (host != null && host.isNotEmpty) {
            final cachedId = resolvedProfileByHostCache[host];
            if (cachedId != null) {
              return cachedId;
            }

            final matchingProfiles = knownProfiles.where((profile) {
              final serverHost = hostByServerId[profile.serverId];
              return serverHost == host;
            }).toList();

            if (matchingProfiles.isNotEmpty) {
              final winner = _selectPreferredProfile(
                matchingProfiles,
                activeSourceProfileId: bundle.settings?.currentBooruConfigId,
                orderIndexBySourceId: orderIndexBySourceId,
              );
              if (!createdServerIds.contains(winner.serverId)) {
                reusedServerIds.add(winner.serverId);
              }
              resolvedProfileByHostCache[host] = winner.id;
              return winner.id;
            }

            // No profile exists for this host -> auto-create anonymous Server +
            // Profile stub so bookmarks are never orphaned.
            final apiType = BooruApiType.fromBoorusamaId(bookmark.booruId);
            final stubBaseUrl = normalizeServerBaseUrl(
                  bookmark.booruUrl ?? 'https://$host',
                ) ??
                'https://$host';
            final stubServer = await ensureServer(
              normalizedBaseUrl: stubBaseUrl,
              displayName: host,
              apiType: apiType,
            );
            serversById[stubServer.id] = stubServer;
            hostByServerId[stubServer.id] =
                extractNormalizedHost(stubServer.baseUrl) ?? host;

            final stubName = '$host (Imported)';
            final stubResult = await database.profilesDao.upsertImportedProfile(
              ProfilesCompanion(
                serverId: Value(stubServer.id),
                name: Value(stubName),
                username: const Value(null),
                authType: const Value(AuthType.anonymous),
                secureStorageKey: const Value(null),
                sortOrder: Value(orderIds.length + knownProfiles.length),
                sourceProfileId: const Value(null),
              ),
            );
            registerKnownProfile(stubResult.profile);
            resolvedProfileByHostCache[host] = stubResult.profile.id;

            if (stubResult.inserted) {
              stubProfilesCreated++;
            }
            if (stubWarnedHosts.add(host)) {
              runtimeWarnings.add(
                ImportWarning(
                  code: ImportWarningCode.profileStubAutoCreated,
                  section: BackupSectionKind.bookmarks,
                  booruId: bookmark.booruId,
                  detailKey: host,
                ),
              );
            }
            return stubResult.profile.id;
          }

          // No host available on bookmark -> fallback to matching by engine type.
          if (bookmark.booruId != null) {
            final apiType = BooruApiType.fromBoorusamaId(bookmark.booruId);
            if (apiType != BooruApiType.unknown) {
              final matchingByEngine = knownProfiles.where((profile) {
                final server = serversById[profile.serverId];
                return server?.apiType == apiType;
              }).toList();
              if (matchingByEngine.isNotEmpty) {
                return _selectPreferredProfile(
                  matchingByEngine,
                  activeSourceProfileId: bundle.settings?.currentBooruConfigId,
                  orderIndexBySourceId: orderIndexBySourceId,
                ).id;
              }
            }
          }

          return null;
        }

        final bookmarkCompanions = <BookmarksCompanion>[];
        for (var i = 0; i < bundle.bookmarks.length; i++) {
          final bookmark = bundle.bookmarks[i];
          final profileId = await resolveBookmarkProfileId(bookmark);
          if (profileId == null) {
            runtimeSkipped.add(
              ImportSkippedItem(
                section: BackupSectionKind.bookmarks,
                reason: ImportSkipReason.invalidUrl,
                recordIndex: i,
                itemReference: bookmark.postId,
              ),
            );
            continue;
          }

          bookmarkCompanions.add(
            BookmarksCompanion(
              profileId: Value(profileId),
              postId: Value(bookmark.postId),
              md5: Value(bookmark.md5),
              sourceUrl: Value(bookmark.sourceUrl),
              realSourceUrl: Value(bookmark.realSourceUrl),
              mediaFormat: Value(bookmark.mediaFormat),
              width: Value(bookmark.width),
              height: Value(bookmark.height),
              tagsJson: Value(jsonEncode(bookmark.tags)),
              metadataJson: Value(
                bookmark.metadata == null
                    ? null
                    : jsonEncode(bookmark.metadata),
              ),
              cachedThumbnailUrl: Value(bookmark.thumbnailUrl),
              cachedSampleUrl: Value(bookmark.sampleUrl),
              cachedOriginalUrl: Value(bookmark.originalUrl),
              addedAt: bookmark.createdAt != null
                  ? Value(bookmark.createdAt!.toUtc())
                  : const Value.absent(),
              updatedAt: bookmark.updatedAt != null
                  ? Value(bookmark.updatedAt!.toUtc())
                  : const Value.absent(),
            ),
          );
        }

        final baseProcessedBeforeBookmarks = processedWorkItems;
        var bookmarksImported = 0;
        var bookmarksSkippedDuplicate = 0;

        if (bookmarkCompanions.isNotEmpty) {
          bookmarksImported =
              await database.bookmarksDao.insertBookmarksBatchIgnore(
            bookmarkCompanions,
            chunkSize: bookmarkChunkSize,
            onChunkProcessed: (processed, total) {
              processedWorkItems = baseProcessedBeforeBookmarks + processed;
              emitProgress(BackupSectionKind.bookmarks);
            },
          );
          bookmarksSkippedDuplicate =
              bookmarkCompanions.length - bookmarksImported;
        }
        processedWorkItems =
            baseProcessedBeforeBookmarks + bundle.bookmarks.length;
        emitProgress(BackupSectionKind.bookmarks);

        // 3. Import Global Blacklist Rules.
        var globalBlacklistRulesImported = 0;
        var globalBlacklistRulesSkippedDuplicate = 0;
        if (bundle.globalBlacklistRules.isNotEmpty) {
          final globalBlacklist =
              await database.blacklistsDao.ensureGlobalBlacklist();
          final ruleCompanions = <BlacklistRulesCompanion>[];
          for (var i = 0; i < bundle.globalBlacklistRules.length; i++) {
            final rule = bundle.globalBlacklistRules[i];
            ruleCompanions.add(
              BlacklistRulesCompanion(
                blacklistId: Value(globalBlacklist.id),
                expression: Value(rule.expression),
                isEnabled: Value(rule.isEnabled),
                sortOrder: Value(i),
                createdAt: rule.createdAt != null
                    ? Value(rule.createdAt!.toUtc())
                    : const Value.absent(),
                updatedAt: rule.updatedAt != null
                    ? Value(rule.updatedAt!.toUtc())
                    : const Value.absent(),
              ),
            );
          }

          globalBlacklistRulesImported = await database.blacklistsDao
              .insertRulesBatchIgnore(ruleCompanions);
          globalBlacklistRulesSkippedDuplicate =
              ruleCompanions.length - globalBlacklistRulesImported;
        }
        processedWorkItems += bundle.globalBlacklistRules.length;
        emitProgress(BackupSectionKind.blacklistedTags);

        // 4. Import Global Settings & Active Profile Mapping.
        var settingsImported = false;
        int? mappedActiveProfileId;
        final parsedSettings = bundle.settings;
        if (parsedSettings != null) {
          final existingSettings = await database.settingsDao.getSettings();

          if (parsedSettings.currentBooruConfigId != null) {
            mappedActiveProfileId =
                profileIdMapping[parsedSettings.currentBooruConfigId];
            if (mappedActiveProfileId == null) {
              final existingActive =
                  await database.profilesDao.getProfileBySourceProfileId(
                parsedSettings.currentBooruConfigId!,
              );
              mappedActiveProfileId = existingActive?.id;
            }
          }

          final mergedFeed = _mergeJsonSettings(
            existingSettings.feedSettingsJson,
            parsedSettings.toFeedSettingsMap(),
          );
          final mergedViewer = _mergeJsonSettings(
            existingSettings.viewerSettingsJson,
            parsedSettings.toViewerSettingsMap(),
          );
          final mergedDownload = _mergeJsonSettings(
            existingSettings.downloadSettingsJson,
            parsedSettings.toDownloadSettingsMap(),
          );

          await database.settingsDao.updateSettings(
            AppSettingsCompanion(
              themeMode: parsedSettings.themeMode != null
                  ? Value(parsedSettings.themeMode!)
                  : const Value.absent(),
              localeCode: parsedSettings.language != null
                  ? Value(parsedSettings.language)
                  : const Value.absent(),
              activeProfileId: mappedActiveProfileId != null
                  ? Value(mappedActiveProfileId)
                  : const Value.absent(),
              feedSettingsJson: Value(mergedFeed),
              viewerSettingsJson: Value(mergedViewer),
              downloadSettingsJson: Value(mergedDownload),
            ),
          );
          settingsImported = true;
          processedWorkItems++;
          emitProgress(BackupSectionKind.settings);
        }

        var favoriteTagsImported = 0;
        if (bundle.favoriteTags.isNotEmpty) {
          final existingSettings = await database.settingsDao.getSettings();
          final searchJson = <String, dynamic>{};
          try {
            final decoded = jsonDecode(existingSettings.searchSettingsJson);
            if (decoded is Map<String, dynamic>) searchJson.addAll(decoded);
          } on FormatException {
            // Malformed settings start with an empty map.
          }
          final rawFavorites = searchJson['favoriteTags'];
          final existing = FavoriteTagsController.mergeFavoriteTags(
              rawFavorites is List
                  ? rawFavorites.whereType<String>()
                  : const [],
              const []);
          final merged = FavoriteTagsController.mergeFavoriteTags(
              existing, bundle.favoriteTags.map((tag) => tag.name));
          favoriteTagsImported = merged
              .where(
                  (tag) => !FavoriteTagsController.containsTag(existing, tag))
              .length;
          searchJson['favoriteTags'] = merged;
          await database.settingsDao.updateSettings(AppSettingsCompanion(
            searchSettingsJson: Value(jsonEncode(searchJson)),
          ));
          processedWorkItems += bundle.favoriteTags.length;
          emitProgress(BackupSectionKind.favoriteTags);
        }

        stopwatch.stop();
        return ImportReport(
          serversCreated: createdServerIds.length,
          serversReused: reusedServerIds.length,
          profilesCreated: profilesCreated,
          profilesUpdated: profilesUpdated,
          stubProfilesCreated: stubProfilesCreated,
          credentialsStored: credentialsStored,
          bookmarksImported: bookmarksImported,
          bookmarksSkippedDuplicate: bookmarksSkippedDuplicate,
          globalBlacklistRulesImported: globalBlacklistRulesImported,
          globalBlacklistRulesSkippedDuplicate:
              globalBlacklistRulesSkippedDuplicate,
          profileBlacklistRulesImported: profileBlacklistRulesImported,
          profileBlacklistRulesSkippedDuplicate:
              profileBlacklistRulesSkippedDuplicate,
          settingsImported: settingsImported,
          favoriteTagsImported: favoriteTagsImported,
          favoriteTagsDeferred: 0,
          profileIdMapping: Map<int, int>.unmodifiable(profileIdMapping),
          activeProfileId: mappedActiveProfileId,
          warnings: List<ImportWarning>.unmodifiable(runtimeWarnings),
          skippedItems: List<ImportSkippedItem>.unmodifiable(runtimeSkipped),
          duration: stopwatch.elapsed,
        );
      });

      onProgress?.call(
        ImportProgress(
          stage: ImportStage.completed,
          processedItems: totalWorkItems,
          totalItems: totalWorkItems,
        ),
      );
      return report;
    } catch (_) {
      // Compensating rollback for SecureCredentialStore so NO orphan secrets
      // remain and any overwritten secrets are restored cleanly.
      await _rollbackSecureStorage(credentialRollbackLog);
      rethrow;
    }
  }

  Future<void> _rollbackSecureStorage(
    Map<String, ProfileCredentials?> rollbackLog,
  ) async {
    if (rollbackLog.isEmpty) {
      return;
    }

    final newlyWrittenKeys = <String>[];
    final priorEntriesToRestore = <MapEntry<String, ProfileCredentials>>[];

    for (final entry in rollbackLog.entries) {
      if (entry.value == null) {
        newlyWrittenKeys.add(entry.key);
      } else {
        priorEntriesToRestore.add(MapEntry(entry.key, entry.value!));
      }
    }

    if (newlyWrittenKeys.isNotEmpty) {
      try {
        await credentialStore.deleteAll(newlyWrittenKeys);
      } catch (_) {
        // Best-effort per-key cleanup if batch delete fails partially.
        for (final key in newlyWrittenKeys) {
          try {
            await credentialStore.deleteCredentials(key);
          } catch (_) {}
        }
      }
    }

    for (final entry in priorEntriesToRestore) {
      try {
        await credentialStore.writeCredentials(entry.key, entry.value);
      } catch (_) {}
    }
  }

  String _allocateSecureKey(
    int originalProfileId,
    int serverId,
    List<Profile> knownProfiles,
  ) {
    final usedKeys = knownProfiles
        .map((p) => p.secureStorageKey)
        .whereType<String>()
        .toSet();
    final primary = credentialStore.buildKey('boorusama_$originalProfileId');
    if (!usedKeys.contains(primary)) {
      return primary;
    }
    final secondary =
        credentialStore.buildKey('boorusama_${originalProfileId}_s$serverId');
    if (!usedKeys.contains(secondary)) {
      return secondary;
    }
    var suffix = 2;
    while (true) {
      final candidate = credentialStore.buildKey(
        'boorusama_${originalProfileId}_s${serverId}_$suffix',
      );
      if (!usedKeys.contains(candidate)) {
        return candidate;
      }
      suffix++;
    }
  }

  static AuthType _inferAuthType(ParsedBoorusamaProfile profile) {
    if (_isNonEmpty(profile.apiKey)) return AuthType.apiKey;
    if (_isNonEmpty(profile.passHash)) return AuthType.passHash;
    if (_isNonEmpty(profile.token)) return AuthType.oauth;
    if (_isNonEmpty(profile.password)) return AuthType.basic;
    return AuthType.anonymous;
  }

  static bool _isNonEmpty(String? value) =>
      value != null && value.trim().isNotEmpty;

  /// Tie-breaking profile selector when multiple profiles share the same host:
  /// 1. Active profile (`settings.currentBooruConfigId`)
  /// 2. Authenticated profile in `booruConfigIdOrders` order
  /// 3. Lowest original profile id (then lowest local id)
  static Profile _selectPreferredProfile(
    List<Profile> candidates, {
    required int? activeSourceProfileId,
    required Map<int, int> orderIndexBySourceId,
  }) {
    if (candidates.length == 1) {
      return candidates.first;
    }

    final sorted = List<Profile>.from(candidates)
      ..sort((a, b) {
        // 1. Active profile wins.
        final aIsActive = activeSourceProfileId != null &&
            a.sourceProfileId == activeSourceProfileId;
        final bIsActive = activeSourceProfileId != null &&
            b.sourceProfileId == activeSourceProfileId;
        if (aIsActive != bIsActive) {
          return aIsActive ? -1 : 1;
        }

        // 2. Authenticated profile wins.
        final aIsAuth =
            a.authType != AuthType.anonymous || a.secureStorageKey != null;
        final bIsAuth =
            b.authType != AuthType.anonymous || b.secureStorageKey != null;
        if (aIsAuth != bIsAuth) {
          return aIsAuth ? -1 : 1;
        }

        // 3. `booruConfigIdOrders` order.
        const maxOrder = 1 << 30;
        final aOrder = a.sourceProfileId != null
            ? (orderIndexBySourceId[a.sourceProfileId!] ?? maxOrder)
            : maxOrder;
        final bOrder = b.sourceProfileId != null
            ? (orderIndexBySourceId[b.sourceProfileId!] ?? maxOrder)
            : maxOrder;
        if (aOrder != bOrder) {
          return aOrder.compareTo(bOrder);
        }

        // 4. Lowest original profile id.
        final aSource = a.sourceProfileId ?? maxOrder;
        final bSource = b.sourceProfileId ?? maxOrder;
        if (aSource != bSource) {
          return aSource.compareTo(bSource);
        }

        // 5. Deterministic local id tie-breaker.
        return a.id.compareTo(b.id);
      });

    return sorted.first;
  }

  static String _mergeJsonSettings(
    String existingJson,
    Map<String, dynamic> incoming,
  ) {
    if (incoming.isEmpty) {
      return existingJson;
    }
    final merged = <String, dynamic>{};
    try {
      final decoded = jsonDecode(existingJson);
      if (decoded is Map) {
        merged.addAll(Map<String, dynamic>.from(decoded));
      }
    } on FormatException {
      // Fall back to empty base map if existing JSON was malformed.
    }
    merged.addAll(incoming);
    return jsonEncode(merged);
  }
}
