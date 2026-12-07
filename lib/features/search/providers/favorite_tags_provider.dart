import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/daos/settings_dao.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/providers/core_providers.dart';

final favoriteTagsProvider =
    AsyncNotifierProvider<FavoriteTagsController, List<String>>(
        FavoriteTagsController.new);

class FavoriteTagsController extends AsyncNotifier<List<String>> {
  Future<void> _pending = Future.value();
  bool _disposed = false;

  @override
  Future<List<String>> build() async {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    try {
      final dao = ref.watch(settingsDaoProvider);
      // Opening the composer must not create or update the settings singleton.
      final row = await (dao.select(dao.appSettings)
            ..where((table) => table.id.equals(SettingsDao.singletonRowId)))
          .getSingleOrNull();
      return row == null
          ? const <String>[]
          : _readTags(_decode(row.searchSettingsJson));
    } catch (_) {
      return const <String>[];
    }
  }

  static String normalizeTagQuery(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  static bool containsTag(Iterable<String> tags, String raw) {
    final normalized = normalizeTagQuery(raw).toLowerCase();
    return normalized.isNotEmpty &&
        tags.any((tag) => normalizeTagQuery(tag).toLowerCase() == normalized);
  }

  /// Keeps existing order/casing and appends unique normalized queries.
  static List<String> mergeFavoriteTags(
    Iterable<String> existing,
    Iterable<String> incoming, {
    int maxCount = 200,
  }) {
    if (maxCount <= 0) return const <String>[];
    final seen = <String>{};
    final result = <String>[];
    for (final raw in [...existing, ...incoming]) {
      final tag = normalizeTagQuery(raw);
      if (tag.isEmpty || !seen.add(tag.toLowerCase())) continue;
      result.add(tag);
      if (result.length == maxCount) break;
    }
    return List<String>.unmodifiable(result);
  }

  Future<void> addTag(String raw) {
    final tag = normalizeTagQuery(raw);
    if (tag.isEmpty) return _pending;
    return _update((current) {
      final promoted = current.firstWhere((item) => containsTag([item], tag),
          orElse: () => tag);
      return mergeFavoriteTags([promoted], current);
    });
  }

  Future<void> removeTag(String raw) =>
      _update((current) => List<String>.unmodifiable(
          current.where((tag) => !containsTag([tag], raw))));

  Future<void> toggleTag(String raw) {
    final tag = normalizeTagQuery(raw);
    if (tag.isEmpty) return _pending;
    return _update((current) => containsTag(current, tag)
        ? List<String>.unmodifiable(
            current.where((item) => !containsTag([item], tag)))
        : mergeFavoriteTags([tag], current));
  }

  Future<void> addAll(Iterable<String> tags) {
    final incoming = tags.toList();
    if (incoming.isEmpty) return _pending;
    return _update((current) => mergeFavoriteTags(current, incoming));
  }

  Future<void> clearAll() => _update((_) => const <String>[]);

  Future<void> _update(List<String> Function(List<String>) change) {
    final result = _pending.then((_) async {
      final current = await future;
      if (_disposed) return;
      state = AsyncData(change(current));
      try {
        final dao = ref.read(settingsDaoProvider);
        final db = ref.read(kitsuDatabaseProvider);
        await db.transaction(() async {
          final row = await dao.getSettings();
          final json = _decode(row.searchSettingsJson);
          // Read inside the transaction, preserving recentTags and other keys,
          // as well as favorites imported since the provider's initial read.
          final next = change(_readTags(json));
          json['favoriteTags'] = next;
          await dao.updateSettings(AppSettingsCompanion(
            searchSettingsJson: Value(jsonEncode(json)),
          ));
          if (!_disposed) state = AsyncData(next);
        });
      } catch (_) {
        // Keep optimistic session favorites when storage is unavailable.
      }
    });
    _pending = result.catchError((Object _) {});
    return _pending;
  }

  static Map<String, dynamic> _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Malformed settings safely start with empty favorites.
    }
    return <String, dynamic>{};
  }

  static List<String> _readTags(Map<String, dynamic> json) {
    final tags = json['favoriteTags'];
    return tags is List
        ? mergeFavoriteTags(tags.whereType<String>(), const [])
        : const <String>[];
  }
}
