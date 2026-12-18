import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/booru/booru.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/network/network.dart';
import '../../blacklist/blacklist.dart';
import '../../booru_adapters/providers/booru_adapter_providers.dart';
import '../../booru_adapters/sankaku/sankaku_media_refresh_service.dart';
import '../../booru_adapters/sankaku/sankaku_url_utils.dart';
import '../models/bookmark_models.dart';

/// Evicts a single cached media key on explicit user retry so stale CDN
/// placeholder/hotlink responses are replaced immediately.
///
/// Defaults to a no-op under `flutter test` where platform `path_provider`
/// channels are unavailable; tests can override this provider directly.
final bookmarkMediaCacheEvictorProvider =
    Provider<Future<void> Function(String cacheKey)>((ref) {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return (_) async {};
  }
  return (cacheKey) async {
    try {
      await CachedNetworkImage.evictFromCache('', cacheKey: cacheKey);
    } catch (_) {
      // Never block bookmark refresh on cache eviction errors.
    }
  };
});

final bookmarksControllerProvider =
    AsyncNotifierProvider<BookmarksController, BookmarksState>(
        BookmarksController.new);

class BookmarksState {
  const BookmarksState(
      {this.entries = const [],
      this.folders = const [],
      this.profiles = const [],
      this.servers = const [],
      this.serverBookmarkCounts = const {},
      this.filter = const BookmarkFilterState(),
      this.selectedIds = const {},
      this.media = const {},
      this.hasMore = true,
      this.loadingMore = false,
      this.offset = 0});
  final List<BookmarkEntry> entries;
  final List<BookmarkFolder> folders;
  final List<Profile> profiles;
  final List<Server> servers;
  final Map<int, int> serverBookmarkCounts;
  final BookmarkFilterState filter;
  final Set<int> selectedIds;
  final Map<(int, String), BookmarkMediaState> media;
  final bool hasMore, loadingMore;
  final int offset;
  BookmarksState copyWith(
          {List<BookmarkEntry>? entries,
          List<BookmarkFolder>? folders,
          List<Profile>? profiles,
          List<Server>? servers,
          Map<int, int>? serverBookmarkCounts,
          BookmarkFilterState? filter,
          Set<int>? selectedIds,
          Map<(int, String), BookmarkMediaState>? media,
          bool? hasMore,
          bool? loadingMore,
          int? offset}) =>
      BookmarksState(
          entries: entries ?? this.entries,
          folders: folders ?? this.folders,
          profiles: profiles ?? this.profiles,
          servers: servers ?? this.servers,
          serverBookmarkCounts:
              serverBookmarkCounts ?? this.serverBookmarkCounts,
          filter: filter ?? this.filter,
          selectedIds: selectedIds ?? this.selectedIds,
          media: media ?? this.media,
          hasMore: hasMore ?? this.hasMore,
          loadingMore: loadingMore ?? this.loadingMore,
          offset: offset ?? this.offset);
}

class BookmarksController extends AsyncNotifier<BookmarksState> {
  static const pageSize = 60;
  static const _tableUpdateDebounceDuration = Duration(milliseconds: 50);
  int _generation = 0;
  StreamSubscription<Set<TableUpdate>>? _tableUpdatesSub;
  Timer? _tableUpdateDebounce;
  int _internalDbMutations = 0;
  int _activeMediaRefreshes = 0;
  bool _reloadingFromTableUpdate = false;
  bool _pendingTableUpdateReload = false;
  bool _disposed = false;

  KitsuDatabase get db => ref.read(kitsuDatabaseProvider);

  static const _bookmarkSortModeKey = 'bookmarkSortMode';

  Future<BookmarkSortMode> _loadPersistedSortMode() async {
    try {
      final row = await ref.read(settingsDaoProvider).getSettings();
      final decoded = jsonDecode(row.feedSettingsJson);
      if (decoded is Map) {
        final raw = decoded[_bookmarkSortModeKey]?.toString();
        for (final mode in BookmarkSortMode.values) {
          if (mode.name == raw) return mode;
        }
      }
    } catch (_) {
      // Fall back to default sort mode if settings JSON is unavailable.
    }
    return BookmarkSortMode.newestAdded;
  }

  Future<void> _persistSortMode(BookmarkSortMode mode) async {
    try {
      final dao = ref.read(settingsDaoProvider);
      await db.transaction(() async {
        final row = await dao.getSettings();
        final map = <String, dynamic>{};
        try {
          final decoded = jsonDecode(row.feedSettingsJson);
          if (decoded is Map) {
            for (final entry in decoded.entries) {
              map[entry.key.toString()] = entry.value;
            }
          }
        } on FormatException {
          // Preserve defaults if existing JSON is malformed.
        }
        if (map[_bookmarkSortModeKey] == mode.name) return;
        map[_bookmarkSortModeKey] = mode.name;
        await dao.updateSettings(
          AppSettingsCompanion(feedSettingsJson: Value(jsonEncode(map))),
        );
      });
    } catch (_) {
      // Persisting sort mode preference must not block bookmark filtering.
    }
  }

  @override
  Future<BookmarksState> build() async {
    _disposed = false;
    _subscribeToTableUpdates();
    final sortMode = await _loadPersistedSortMode();
    final initial = BookmarksState(
        folders: await ref.read(bookmarksDaoProvider).getAllFolders(),
        profiles: await ref.read(profilesDaoProvider).getAllProfiles(),
        servers: await ref.read(serversDaoProvider).getAllServers(),
        serverBookmarkCounts: await _loadServerCounts(),
        filter: BookmarkFilterState(sortMode: sortMode));
    return _page(initial);
  }

  void _subscribeToTableUpdates() {
    _tableUpdatesSub?.cancel();
    _tableUpdatesSub = db
        .tableUpdates(TableUpdateQuery.onAllTables([
          db.bookmarks,
          db.bookmarkFolders,
          db.bookmarkFolderItems,
          db.blacklists,
          db.blacklistRules,
          db.servers,
          db.profiles,
        ]))
        .listen(_onTableUpdates);
    ref.onDispose(() {
      _disposed = true;
      _tableUpdateDebounce?.cancel();
      _tableUpdateDebounce = null;
      _tableUpdatesSub?.cancel();
      _tableUpdatesSub = null;
    });
  }

  void _onTableUpdates(Set<TableUpdate> updates) {
    if (_disposed || _internalDbMutations > 0) return;
    if (state.valueOrNull?.filter.applyBlacklist != true &&
        updates.every((u) =>
            u.table == db.blacklists.actualTableName ||
            u.table == db.blacklistRules.actualTableName)) return;
    if (_activeMediaRefreshes > 0 &&
        updates.every((u) =>
            u.table == db.bookmarks.actualTableName &&
            u.kind == UpdateKind.update)) {
      return;
    }
    _tableUpdateDebounce?.cancel();
    _tableUpdateDebounce = Timer(_tableUpdateDebounceDuration, () {
      _tableUpdateDebounce = null;
      if (!_disposed) unawaited(_runDebouncedTableReload());
    });
  }

  Future<void> _runDebouncedTableReload() async {
    if (_disposed) return;
    if (_reloadingFromTableUpdate) {
      _pendingTableUpdateReload = true;
      return;
    }
    _reloadingFromTableUpdate = true;
    try {
      do {
        _pendingTableUpdateReload = false;
        await _reload();
      } while (_pendingTableUpdateReload && !_disposed);
    } finally {
      _reloadingFromTableUpdate = false;
    }
  }

  Future<T> _suppressTableUpdates<T>(Future<T> Function() action) async {
    _internalDbMutations++;
    try {
      return await action();
    } finally {
      await Future<void>.microtask(() {});
      _internalDbMutations--;
    }
  }

  Future<Map<int, int>> _loadServerCounts() async {
    final b = db.bookmarks;
    final p = db.profiles;
    final countExp = b.id.count();
    final query = db.selectOnly(b)
      ..addColumns([p.serverId, countExp])
      ..join([innerJoin(p, p.id.equalsExp(b.profileId))])
      ..groupBy([p.serverId]);
    final rows = await query.get();
    return {
      for (final row in rows)
        if (row.read(p.serverId) != null)
          row.read(p.serverId)!: row.read(countExp) ?? 0,
    };
  }

  /// Counts tags locally across bookmarks in the active folder/profile/server
  /// scope without any network calls.
  Future<List<BooruTagSuggestion>> suggestLocalTags(
    String prefix, {
    int limit = 25,
  }) async {
    if (limit <= 0) return const [];
    final rawPrefix = prefix.trim();
    final strippedPrefix =
        rawPrefix.startsWith('-') ? rawPrefix.substring(1) : rawPrefix;
    final needle = strippedPrefix.toLowerCase();

    final b = db.bookmarks;
    final p = db.profiles;
    final filter = state.valueOrNull?.filter ?? const BookmarkFilterState();
    final query = db.selectOnly(b)
      ..addColumns([b.tagsJson])
      ..join([innerJoin(p, p.id.equalsExp(b.profileId))]);
    if (filter.selectedFolderId != null) {
      final sub = db.selectOnly(db.bookmarkFolderItems)
        ..addColumns([db.bookmarkFolderItems.bookmarkId])
        ..where(
            db.bookmarkFolderItems.folderId.equals(filter.selectedFolderId!));
      query.where(b.id.isInQuery(sub));
    }
    if (filter.selectedProfileId != null) {
      query.where(b.profileId.equals(filter.selectedProfileId!));
    }
    if (filter.selectedServerId != null) {
      query.where(p.serverId.equals(filter.selectedServerId!));
    }
    if (needle.isNotEmpty) {
      query.where(b.tagsJson.lower().contains(needle));
    }

    final rows = await query.get();
    final counts = <String, int>{};
    final canonicalName = <String, String>{};
    for (final row in rows) {
      final rawJson = row.read(b.tagsJson);
      if (rawJson == null || rawJson.isEmpty || rawJson == '[]') continue;
      final List<dynamic> decoded;
      try {
        final value = jsonDecode(rawJson);
        if (value is! List) continue;
        decoded = value;
      } on FormatException {
        continue;
      }
      final seenInPost = <String>{};
      for (final item in decoded) {
        if (item is! String || item.isEmpty) continue;
        final lower = item.toLowerCase();
        if (needle.isNotEmpty && !lower.contains(needle)) continue;
        if (!seenInPost.add(lower)) continue;
        canonicalName.putIfAbsent(lower, () => item);
        counts[lower] = (counts[lower] ?? 0) + 1;
      }
    }

    final entries = counts.entries.toList()
      ..sort((a, b) {
        if (needle.isNotEmpty) {
          final aStarts = a.key.startsWith(needle);
          final bStarts = b.key.startsWith(needle);
          if (aStarts != bStarts) return aStarts ? -1 : 1;
        }
        final countCmp = b.value.compareTo(a.value);
        if (countCmp != 0) return countCmp;
        return a.key.compareTo(b.key);
      });

    return List<BooruTagSuggestion>.unmodifiable(
      entries.take(limit).map((e) => BooruTagSuggestion(
            name: canonicalName[e.key]!,
            postCount: e.value,
          )),
    );
  }

  Future<BookmarksState> _page(BookmarksState current,
      {int? limitOverride}) async {
    final limit = limitOverride ?? pageSize;
    final b = db.bookmarks;
    final p = db.profiles;
    final s = db.servers;
    final f = current.filter;
    final query = db.select(b).join([
      innerJoin(p, p.id.equalsExp(b.profileId)),
      innerJoin(s, s.id.equalsExp(p.serverId))
    ]);
    if (f.selectedFolderId != null) {
      final sub = db.selectOnly(db.bookmarkFolderItems)
        ..addColumns([db.bookmarkFolderItems.bookmarkId])
        ..where(db.bookmarkFolderItems.folderId.equals(f.selectedFolderId!));
      query.where(b.id.isInQuery(sub));
    }
    if (f.selectedProfileId != null) {
      query.where(b.profileId.equals(f.selectedProfileId!));
    }
    if (f.selectedServerId != null) {
      query.where(p.serverId.equals(f.selectedServerId!));
    }
    final tokens = f.searchQuery
        .trim()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty);
    for (final rawToken in tokens) {
      if (rawToken.startsWith('-') && rawToken.length > 1) {
        final term = rawToken.substring(1).toLowerCase();
        final quotedTerm = jsonEncode(term);
        query.where(b.tagsJson.lower().contains(quotedTerm).not());
        query.where(b.postId.lower().equals(term).not());
        query.where(b.md5.isNull() | b.md5.lower().equals(term).not());
      } else {
        final term = rawToken.toLowerCase();
        query.where(b.tagsJson.lower().contains(term) |
            b.postId.lower().contains(term) |
            b.md5.lower().contains(term));
      }
    }
    final postIdColumn = '${b.aliasedName}.${b.postId.name}';
    final isNonNumericPostId = CustomExpression<int>(
      "CASE WHEN $postIdColumn != '' AND $postIdColumn NOT GLOB '*[^0-9]*' "
      'THEN 0 ELSE 1 END',
    );
    final numericPostId = CustomExpression<int>(
      "CASE WHEN $postIdColumn != '' AND $postIdColumn NOT GLOB '*[^0-9]*' "
      'THEN CAST($postIdColumn AS INTEGER) ELSE NULL END',
    );
    switch (f.sortMode) {
      case BookmarkSortMode.newestAdded:
        query.orderBy([OrderingTerm.desc(b.addedAt), OrderingTerm.desc(b.id)]);
      case BookmarkSortMode.oldestAdded:
        query.orderBy([OrderingTerm.asc(b.addedAt), OrderingTerm.asc(b.id)]);
      case BookmarkSortMode.postIdDesc:
        query.orderBy([
          OrderingTerm.asc(isNonNumericPostId),
          OrderingTerm.desc(numericPostId),
          OrderingTerm.desc(b.postId),
          OrderingTerm.desc(b.id),
        ]);
      case BookmarkSortMode.postIdAsc:
        query.orderBy([
          OrderingTerm.asc(isNonNumericPostId),
          OrderingTerm.asc(numericPostId),
          OrderingTerm.asc(b.postId),
          OrderingTerm.asc(b.id),
        ]);
    }
    query.limit(limit, offset: current.offset);
    final rows = await query.get();
    final ids = rows.map((r) => r.readTable(b).id).toList();
    final memberships = ids.isEmpty
        ? <BookmarkFolderItem>[]
        : await (db.select(db.bookmarkFolderItems)
              ..where((t) => t.bookmarkId.isIn(ids)))
            .get();
    final byBookmark = <int, Set<int>>{};
    for (final item in memberships) {
      (byBookmark[item.bookmarkId] ??= {}).add(item.folderId);
    }
    final engines = <int, EffectiveBlacklistEngine>{};
    if (f.applyBlacklist) {
      final snapshot = await ref.read(blacklistSnapshotProvider.future);
      for (final row in rows) {
        final profile = row.readTable(p);
        engines.putIfAbsent(
            profile.id,
            () => EffectiveBlacklistEngine.compile(
                profileId: profile.id,
                serverId: profile.serverId,
                blacklists: snapshot.blacklists,
                rules: snapshot.rules));
      }
    }
    final result = <BookmarkEntry>[];
    for (final row in rows) {
      final bookmark = row.readTable(b);
      final profile = row.readTable(p);
      final server = row.readTable(s);
      final entry = BookmarkEntry(
          bookmark: bookmark,
          apiType: server.apiType,
          serverName: server.name,
          serverBaseUrl: server.baseUrl,
          profileName: profile.name,
          folderIds: Set.unmodifiable(byBookmark[bookmark.id] ?? {}));
      if (!f.applyBlacklist ||
          engines[profile.id]!.matchingRuleIds(entry.toBooruPost()).isEmpty) {
        result.add(entry);
      }
    }
    return current.copyWith(
        entries: [...current.entries, ...result],
        offset: current.offset + rows.length,
        hasMore: rows.length == limit,
        loadingMore: false);
  }

  Future<void> setFilter(BookmarkFilterState filter) async {
    final current = state.valueOrNull;
    if (current == null) return;
    if (filter.sortMode != current.filter.sortMode) {
      unawaited(_persistSortMode(filter.sortMode));
    }
    final generation = ++_generation;
    final start = current.copyWith(
        filter: filter,
        entries: [],
        offset: 0,
        hasMore: true,
        loadingMore: true,
        selectedIds: {});
    state = AsyncData(start);
    try {
      final result = await _page(start);
      if (generation == _generation) state = AsyncData(result);
    } catch (e, st) {
      if (generation == _generation) state = AsyncError(e, st);
    }
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.loadingMore) return;
    final generation = _generation;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final result = await _page(current);
      if (generation == _generation) {
        final latest = state.valueOrNull;
        state = AsyncData(result.copyWith(
            selectedIds: latest?.selectedIds, media: latest?.media));
      }
    } catch (e, st) {
      if (generation == _generation) state = AsyncError(e, st);
    }
  }

  Future<void> refresh() => _reload();

  Future<void> _reload() async {
    _tableUpdateDebounce?.cancel();
    _tableUpdateDebounce = null;
    if (_disposed) return;
    final current = state.valueOrNull;
    if (current == null) return;
    final folders = await ref.read(bookmarksDaoProvider).getAllFolders();
    if (_disposed) return;
    final profiles = await ref.read(profilesDaoProvider).getAllProfiles();
    if (_disposed) return;
    final servers = await ref.read(serversDaoProvider).getAllServers();
    if (_disposed) return;
    final serverCounts = await _loadServerCounts();
    if (_disposed) return;
    final latest = state.valueOrNull;
    if (latest == null) return;
    var filter = latest.filter;
    if (filter.selectedFolderId != null &&
        !folders.any((f) => f.id == filter.selectedFolderId)) {
      filter = filter.copyWith(selectedFolderId: null);
    }
    if (filter.selectedProfileId != null &&
        !profiles.any((p) => p.id == filter.selectedProfileId)) {
      filter = filter.copyWith(selectedProfileId: null);
    }
    if (filter.selectedServerId != null &&
        !servers.any((s) => s.id == filter.selectedServerId)) {
      filter = filter.copyWith(selectedServerId: null);
    }
    final updated = latest.copyWith(
        folders: folders,
        profiles: profiles,
        servers: servers,
        serverBookmarkCounts: serverCounts,
        filter: filter);
    if (!identical(filter, latest.filter)) {
      state = AsyncData(updated);
      await setFilter(filter);
      return;
    }

    final generation = ++_generation;
    final targetLimit = latest.offset > pageSize ? latest.offset : pageSize;
    // Reset only the query input. Keep the rendered pages intact until the
    // replacement is ready so the scroll extent never temporarily collapses.
    final reloaded = await _page(updated.copyWith(entries: [], offset: 0),
        limitOverride: targetLimit);
    if (_disposed || generation != _generation) return;
    final live = state.valueOrNull;
    final availableIds = reloaded.entries.map((e) => e.bookmark.id).toSet();
    state = AsyncData(reloaded.copyWith(
        selectedIds: (live?.selectedIds ?? latest.selectedIds)
            .intersection(availableIds),
        media: live?.media ?? latest.media));
  }

  Future<void> createFolder(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await _suppressTableUpdates(
        () => ref.read(bookmarksDaoProvider).upsertFolderByName(trimmed));
    await _reload();
  }

  Future<void> renameFolder(int folderId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await _suppressTableUpdates(() => (db.update(db.bookmarkFolders)
          ..where((t) => t.id.equals(folderId)))
        .write(BookmarkFoldersCompanion(
            name: Value(trimmed), updatedAt: Value(DateTime.now().toUtc()))));
    await _reload();
  }

  Future<void> deleteFolder(int folderId) async {
    await _suppressTableUpdates(
        () => ref.read(bookmarksDaoProvider).deleteFolder(folderId));
    await _reload();
  }

  Future<void> addBookmarksToFolder(int folderId, Iterable<int> ids) async {
    await _suppressTableUpdates(() => db.transaction(() async {
          for (final id in ids) {
            await ref
                .read(bookmarksDaoProvider)
                .addBookmarkToFolder(folderId: folderId, bookmarkId: id);
          }
        }));
    await _reload();
  }

  Future<void> removeBookmarksFromFolder(
      int folderId, Iterable<int> ids) async {
    await _suppressTableUpdates(() => db.transaction(() async {
          for (final id in ids) {
            await ref
                .read(bookmarksDaoProvider)
                .removeBookmarkFromFolder(folderId: folderId, bookmarkId: id);
          }
        }));
    await _reload();
  }

  Future<void> moveBookmarksToFolder(
      int? fromFolderId, int toFolderId, Iterable<int> ids) async {
    if (fromFolderId == toFolderId) return;
    await _suppressTableUpdates(() => db.transaction(() async {
          for (final id in ids) {
            await ref
                .read(bookmarksDaoProvider)
                .addBookmarkToFolder(folderId: toFolderId, bookmarkId: id);
            if (fromFolderId != null) {
              await ref.read(bookmarksDaoProvider).removeBookmarkFromFolder(
                  folderId: fromFolderId, bookmarkId: id);
            }
          }
        }));
    await _reload();
  }

  void toggleSelection(int id) {
    final current = state.valueOrNull;
    if (current == null) return;
    final ids = {...current.selectedIds};
    if (!ids.add(id)) ids.remove(id);
    state = AsyncData(current.copyWith(selectedIds: ids));
  }

  void selectAllLoaded() {
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(current.copyWith(selectedIds: {
        ...current.selectedIds,
        ...current.entries.map((e) => e.bookmark.id)
      }));
    }
  }

  void clearSelection() {
    final current = state.valueOrNull;
    if (current != null) state = AsyncData(current.copyWith(selectedIds: {}));
  }

  Future<void> deleteSelectedBookmarks({int? only}) async {
    final ids =
        only == null ? state.valueOrNull?.selectedIds.toList() ?? [] : [only];
    await _suppressTableUpdates(() => db.transaction(() async {
          for (final id in ids) {
            await ref.read(bookmarksDaoProvider).deleteBookmark(id);
          }
        }));
    await _reload();
  }

  /// Clears cached/failed in-memory media resolution states for [profileId]
  /// (e.g. after updating credentials) so visible tiles re-resolve freshly.
  void clearMediaForProfile(int profileId) {
    final current = state.valueOrNull;
    if (current == null || current.media.isEmpty) return;
    final remaining = <(int, String), BookmarkMediaState>{
      for (final entry in current.media.entries)
        if (entry.key.$1 != profileId) entry.key: entry.value,
    };
    if (remaining.length == current.media.length) return;
    state = AsyncData(current.copyWith(media: remaining));
  }

  Future<void> refreshExpiredMediaForBookmark(BookmarkEntry entry,
      {bool afterLoadError = false, bool forceRefresh = false}) async {
    final bookmark = entry.bookmark;
    final key = (bookmark.profileId, bookmark.postId);
    if (entry.apiType != BooruApiType.sankaku) {
      if (!afterLoadError && !forceRefresh) return;
      await _refreshNonSankakuBookmarkMedia(entry, forceRefresh: forceRefresh);
      return;
    }
    void updateMedia(BookmarkMediaState media) {
      final current = state.valueOrNull;
      if (current != null) {
        state =
            AsyncData(current.copyWith(media: {...current.media, key: media}));
      }
    }

    if (state.valueOrNull?.media[key]?.loading == true) return;
    updateMedia(const BookmarkMediaState(loading: true));
    _activeMediaRefreshes++;
    try {
      final service = ref.read(sankakuMediaRefreshServiceProvider);
      if (forceRefresh) {
        service.resetErrorRetryWindow(
          profileId: bookmark.profileId,
          postId: bookmark.postId,
        );
        final evict = ref.read(bookmarkMediaCacheEvictorProvider);
        for (final variant in MediaVariant.values) {
          final cacheKey = buildStableMediaCacheKey(
            profileId: bookmark.profileId,
            postId: bookmark.postId,
            variant: variant,
          );
          await evict(cacheKey);
        }
      }
      final result = afterLoadError
          ? await service.resolveAfterMediaLoadError(
              profileId: bookmark.profileId,
              postId: bookmark.postId,
              bookmark: bookmark)
          : await service.resolveBookmarkMedia(
              profileId: bookmark.profileId,
              postId: bookmark.postId,
              bookmark: bookmark,
              forceRefresh: forceRefresh);
      if (result.isSuccess) {
        final updated =
            await ref.read(bookmarksDaoProvider).getBookmarkById(bookmark.id);
        final current = state.valueOrNull;
        if (current != null) {
          state = AsyncData(current.copyWith(media: {
            ...current.media,
            key: BookmarkMediaState(resolution: result)
          }, entries: [
            for (final e in current.entries)
              if (updated != null && e.bookmark.id == updated.id)
                BookmarkEntry(
                    bookmark: updated,
                    apiType: e.apiType,
                    serverName: e.serverName,
                    serverBaseUrl: e.serverBaseUrl,
                    profileName: e.profileName,
                    folderIds: e.folderIds)
              else
                e
          ]));
        }
      } else {
        updateMedia(BookmarkMediaState(resolution: result));
      }
    } catch (_) {
      updateMedia(BookmarkMediaState(
          resolution: SankakuMediaResolution(
              profileId: bookmark.profileId,
              postId: bookmark.postId,
              status: SankakuMediaResolutionStatus.networkError)));
    } finally {
      await Future<void>.microtask(() {});
      _activeMediaRefreshes--;
    }
  }

  Future<void> _refreshNonSankakuBookmarkMedia(
    BookmarkEntry entry, {
    required bool forceRefresh,
  }) async {
    final bookmark = entry.bookmark;
    final key = (bookmark.profileId, bookmark.postId);
    void updateMedia(BookmarkMediaState media) {
      final current = state.valueOrNull;
      if (current != null) {
        state =
            AsyncData(current.copyWith(media: {...current.media, key: media}));
      }
    }

    if (state.valueOrNull?.media[key]?.loading == true) return;
    updateMedia(const BookmarkMediaState(loading: true));
    _activeMediaRefreshes++;
    try {
      if (forceRefresh) {
        final evict = ref.read(bookmarkMediaCacheEvictorProvider);
        for (final rawUrl in [
          bookmark.cachedThumbnailUrl,
          bookmark.cachedSampleUrl,
          bookmark.cachedOriginalUrl,
        ]) {
          final url = BookmarkEntry.secureUrl(rawUrl);
          if (url != null) await evict(url);
        }
      }
      final adapter = await ref
          .read(booruAdapterForProfileProvider(bookmark.profileId).future);
      final refreshed = await adapter.refreshPostMedia(bookmark.postId);
      final hasAnyUrl = [
        refreshed.thumbnailUrl,
        refreshed.sampleUrl,
        refreshed.originalUrl,
      ].any((u) => BookmarkEntry.secureUrl(u) != null);

      if (refreshed.requiresAuth && !hasAnyUrl) {
        updateMedia(BookmarkMediaState(
            resolution: SankakuMediaResolution(
                profileId: bookmark.profileId,
                postId: bookmark.postId,
                status: SankakuMediaResolutionStatus.authRequired)));
        return;
      }
      if (refreshed.isDeleted || !hasAnyUrl) {
        updateMedia(BookmarkMediaState(
            resolution: SankakuMediaResolution(
                profileId: bookmark.profileId,
                postId: bookmark.postId,
                status: SankakuMediaResolutionStatus.deletedOrUnavailable)));
        return;
      }

      await ref.read(bookmarksDaoProvider).updateCachedUrls(
            profileId: bookmark.profileId,
            postId: bookmark.postId,
            sourceUrl: refreshed.sourceUrl,
            thumbnailUrl: refreshed.thumbnailUrl,
            sampleUrl: refreshed.sampleUrl,
            originalUrl: refreshed.originalUrl,
          );
      final updated =
          await ref.read(bookmarksDaoProvider).getBookmarkById(bookmark.id);
      final resolution = SankakuMediaResolution(
        profileId: bookmark.profileId,
        postId: bookmark.postId,
        status: SankakuMediaResolutionStatus.refreshed,
        sourceUrl: refreshed.sourceUrl,
        thumbnailUrl: refreshed.thumbnailUrl,
        sampleUrl: refreshed.sampleUrl,
        originalUrl: refreshed.originalUrl,
        expiresAt: refreshed.expiresAt,
      );
      final current = state.valueOrNull;
      if (current != null) {
        state = AsyncData(current.copyWith(media: {
          ...current.media,
          key: BookmarkMediaState(resolution: resolution),
        }, entries: [
          for (final e in current.entries)
            if (updated != null && e.bookmark.id == updated.id)
              BookmarkEntry(
                bookmark: updated,
                apiType: e.apiType,
                serverName: e.serverName,
                serverBaseUrl: e.serverBaseUrl,
                profileName: e.profileName,
                folderIds: e.folderIds,
              )
            else
              e,
        ]));
      }
    } on KitsuNetworkException catch (error) {
      final status = switch (error.code) {
        NetworkErrorCode.unauthorized ||
        NetworkErrorCode.expiredToken ||
        NetworkErrorCode.forbidden =>
          SankakuMediaResolutionStatus.authRequired,
        NetworkErrorCode.rateLimited =>
          SankakuMediaResolutionStatus.rateLimited,
        NetworkErrorCode.postDeleted ||
        NetworkErrorCode.notFound =>
          SankakuMediaResolutionStatus.deletedOrUnavailable,
        _ => SankakuMediaResolutionStatus.networkError,
      };
      updateMedia(BookmarkMediaState(
          resolution: SankakuMediaResolution(
              profileId: bookmark.profileId,
              postId: bookmark.postId,
              status: status)));
    } catch (_) {
      updateMedia(BookmarkMediaState(
          resolution: SankakuMediaResolution(
              profileId: bookmark.profileId,
              postId: bookmark.postId,
              status: SankakuMediaResolutionStatus.networkError)));
    } finally {
      await Future<void>.microtask(() {});
      _activeMediaRefreshes--;
    }
  }
}
