import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/booru_api_type.dart';
import 'booru_models.dart';

abstract interface class TagCategoryCacheStorage {
  Future<String?> readServerPayload(String serverFileKey);
  Future<void> writeServerPayload(String serverFileKey, String payload);
  Future<void> clearAll();
}

class FileTagCategoryCacheStorage implements TagCategoryCacheStorage {
  FileTagCategoryCacheStorage({Future<Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider ?? getApplicationCacheDirectory;

  final Future<Directory> Function() _directoryProvider;

  Future<Directory> _cacheDir() async {
    final base = await _directoryProvider();
    final dir = Directory(p.join(base.path, 'kitsu_tag_categories_v1'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  File _fileFor(Directory dir, String serverFileKey) {
    final safe = serverFileKey.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return File(p.join(dir.path, '$safe.json'));
  }

  @override
  Future<String?> readServerPayload(String serverFileKey) async {
    try {
      final dir = await _cacheDir();
      final file = _fileFor(dir, serverFileKey);
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeServerPayload(String serverFileKey, String payload) async {
    try {
      final dir = await _cacheDir();
      final file = _fileFor(dir, serverFileKey);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await tmp.rename(file.path);
    } catch (_) {
      // Tag category cache persistence is strictly best-effort.
    }
  }

  @override
  Future<void> clearAll() async {
    try {
      final dir = await _cacheDir();
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Best-effort cleanup.
    }
  }
}

class InMemoryTagCategoryCacheStorage implements TagCategoryCacheStorage {
  final Map<String, String> files = {};

  @override
  Future<String?> readServerPayload(String serverFileKey) async =>
      files[serverFileKey];

  @override
  Future<void> writeServerPayload(String serverFileKey, String payload) async {
    files[serverFileKey] = payload;
  }

  @override
  Future<void> clearAll() async {
    files.clear();
  }
}

class _CachedTagEntry {
  _CachedTagEntry({required this.category, required this.expiresAtMs});
  final TagCategory category;
  final int expiresAtMs;
}

/// Persistent, server-scoped LRU+TTL cache for Booru tag categories.
///
/// Design properties:
/// - Scoped per `(apiType, host)` so sibling profiles on the same site share
///   cached categories while different sites never collide.
/// - Synchronous in-memory lookup (`lookupSync`) once hydrated so UI sheets
///   render known categories on frame 0 without flickering or N+1 queries.
/// - Bounded per-server tag entries (`maxEntriesPerServer`) and bounded loaded
///   servers in RAM (`maxServersInMemory`) to keep memory strictly capped.
/// - Never invents or guesses categories; only stores non-unknown categories
///   observed from API responses.
class PersistentTagCategoryCache {
  PersistentTagCategoryCache({
    TagCategoryCacheStorage? storage,
    this.ttl = const Duration(days: 14),
    this.maxEntriesPerServer = 4000,
    this.maxServersInMemory = 12,
    this.flushDebounce = const Duration(milliseconds: 600),
    DateTime Function()? clock,
  })  : _storage = storage ?? FileTagCategoryCacheStorage(),
        _clock = clock ?? DateTime.now;

  final TagCategoryCacheStorage _storage;
  final Duration ttl;
  final int maxEntriesPerServer;
  final int maxServersInMemory;
  final Duration flushDebounce;
  final DateTime Function() _clock;

  final Map<String, Map<String, _CachedTagEntry>>
      _servers = <String, Map<String, _CachedTagEntry>>{};
  final Map<String, Future<void>> _hydrating = {};
  final Map<String, Timer> _flushTimers = {};

  static String serverKeyFor({
    required BooruApiType apiType,
    required String baseUrl,
  }) {
    final trimmed = baseUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.host.isNotEmpty) {
      final host = uri.host.toLowerCase();
      final port = uri.hasPort ? '_p${uri.port}' : '';
      final normalizedPath = uri.path.replaceAll(RegExp(r'^/+|/+$'), '');
      final pathSuffix = normalizedPath.isEmpty ? '' : '_$normalizedPath';
      return '${apiType.name}_$host$port$pathSuffix';
    }
    return '${apiType.name}_${trimmed.toLowerCase()}';
  }

  static String normalizeTag(String tag) =>
      tag.trim().toLowerCase().replaceAll(' ', '_');

  bool isHydrated(String serverKey) => _servers.containsKey(serverKey);

  /// Loads persisted entries for [serverKey] into memory (idempotent & coalesced).
  Future<void> hydrate(String serverKey) {
    if (_servers.containsKey(serverKey)) {
      _touchServer(serverKey);
      return Future.value();
    }
    return _hydrating.putIfAbsent(serverKey, () async {
      try {
        final raw = await _storage.readServerPayload(serverKey);
        final map = <String, _CachedTagEntry>{};
        final nowMs = _clock().toUtc().millisecondsSinceEpoch;
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic> &&
              decoded['v'] == 1 &&
              decoded['entries'] is Map<String, dynamic>) {
            final entries = decoded['entries'] as Map<String, dynamic>;
            for (final entry in entries.entries) {
              if (map.length >= maxEntriesPerServer) break;
              final val = entry.value;
              if (val is! List || val.length < 2) continue;
              final catName = val[0];
              final expiresAtMs = val[1];
              if (catName is! String || expiresAtMs is! int) continue;
              if (expiresAtMs <= nowMs) continue;
              final category = _parseCategory(catName);
              if (category == null || category == TagCategory.unknown) continue;
              map[normalizeTag(entry.key)] = _CachedTagEntry(
                category: category,
                expiresAtMs: expiresAtMs,
              );
            }
          }
        }
        _servers[serverKey] = map;
        _evictExcessServers();
      } catch (_) {
        _servers.putIfAbsent(serverKey, () => <String, _CachedTagEntry>{});
      } finally {
        _hydrating.remove(serverKey);
      }
    });
  }

  /// Synchronous O(k) lookup from RAM for already-hydrated servers.
  Map<String, TagCategory> lookupSync(
    String serverKey,
    Iterable<String> tagNames,
  ) {
    final map = _servers[serverKey];
    if (map == null || map.isEmpty) return const {};
    _touchServer(serverKey);
    final nowMs = _clock().toUtc().millisecondsSinceEpoch;
    final found = <String, TagCategory>{};
    for (final rawTag in tagNames) {
      final norm = normalizeTag(rawTag);
      if (norm.isEmpty) continue;
      final entry = map[norm];
      if (entry == null) continue;
      if (entry.expiresAtMs <= nowMs) {
        map.remove(norm);
        continue;
      }
      // Refresh LRU position.
      map.remove(norm);
      map[norm] = entry;
      found[rawTag] = entry.category;
    }
    return found;
  }

  /// Hydrates [serverKey] if needed and returns all known non-expired categories.
  Future<Map<String, TagCategory>> lookup(
    String serverKey,
    Iterable<String> tagNames,
  ) async {
    await hydrate(serverKey);
    return lookupSync(serverKey, tagNames);
  }

  /// Merges freshly resolved categories into RAM and schedules debounced disk flush.
  /// Unknown tags are ignored so the cache never invents categories.
  Future<void> putAll(
    String serverKey,
    Map<String, TagCategory> categories, {
    bool flushImmediately = false,
  }) async {
    if (categories.isEmpty) return;
    await hydrate(serverKey);
    final map =
        _servers.putIfAbsent(serverKey, () => <String, _CachedTagEntry>{});
    _touchServer(serverKey);
    final expiresAtMs = _clock().toUtc().add(ttl).millisecondsSinceEpoch;
    var changed = false;
    for (final entry in categories.entries) {
      if (entry.value == TagCategory.unknown) continue;
      final norm = normalizeTag(entry.key);
      if (norm.isEmpty) continue;
      map.remove(norm);
      map[norm] = _CachedTagEntry(
        category: entry.value,
        expiresAtMs: expiresAtMs,
      );
      changed = true;
    }
    while (map.length > maxEntriesPerServer) {
      map.remove(map.keys.first);
    }
    _evictExcessServers();
    if (!changed) return;
    if (flushImmediately || flushDebounce == Duration.zero) {
      await flush(serverKey);
    } else {
      _flushTimers[serverKey]?.cancel();
      _flushTimers[serverKey] = Timer(flushDebounce, () {
        _flushTimers.remove(serverKey);
        unawaited(flush(serverKey));
      });
    }
  }

  Future<void> flush(String serverKey) async {
    _flushTimers.remove(serverKey)?.cancel();
    final map = _servers[serverKey];
    if (map == null) return;
    final nowMs = _clock().toUtc().millisecondsSinceEpoch;
    final encodedEntries = <String, List<Object>>{};
    map.removeWhere((_, entry) => entry.expiresAtMs <= nowMs);
    for (final entry in map.entries) {
      encodedEntries[entry.key] = [entry.value.category.name, entry.value.expiresAtMs];
    }
    final payload = jsonEncode({
      'v': 1,
      'entries': encodedEntries,
    });
    await _storage.writeServerPayload(serverKey, payload);
  }

  Future<void> clearAll() async {
    for (final timer in _flushTimers.values) {
      timer.cancel();
    }
    _flushTimers.clear();
    _servers.clear();
    await _storage.clearAll();
  }

  void dispose() {
    for (final timer in _flushTimers.values) {
      timer.cancel();
    }
    _flushTimers.clear();
  }

  void _touchServer(String serverKey) {
    final existing = _servers.remove(serverKey);
    if (existing != null) {
      _servers[serverKey] = existing;
    }
  }

  void _evictExcessServers() {
    while (_servers.length > maxServersInMemory) {
      final oldestKey = _servers.keys.first;
      _flushTimers.remove(oldestKey)?.cancel();
      _servers.remove(oldestKey);
    }
  }

  static TagCategory? _parseCategory(String name) {
    for (final value in TagCategory.values) {
      if (value.name == name) return value;
    }
    return null;
  }
}
