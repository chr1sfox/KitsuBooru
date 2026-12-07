import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/daos/settings_dao.dart';
import '../../../core/database/kitsu_database.dart';
import '../../../core/providers/core_providers.dart';

final recentSearchTagsProvider =
    AsyncNotifierProvider<RecentSearchTagsController, List<String>>(
        RecentSearchTagsController.new);

class RecentSearchTagsController extends AsyncNotifier<List<String>> {
  Future<void> _pending = Future.value();
  bool _disposed = false;

  @override
  Future<List<String>> build() async {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    try {
      final dao = ref.watch(settingsDaoProvider);
      // Reading history must not write the singleton or invalidate unrelated
      // settings streams just because the composer was opened.
      final row = await (dao.select(dao.appSettings)
            ..where((table) => table.id.equals(SettingsDao.singletonRowId)))
          .getSingleOrNull();
      return row == null
          ? const <String>[]
          : _readTags(_decode(row.searchSettingsJson));
    } catch (_) {
      // Isolated composers and unavailable storage still support session history.
      return const <String>[];
    }
  }

  /// Promotes the last submitted token first, preserving case and negation.
  Future<void> recordTags(Iterable<String> tags) {
    final submitted =
        tags.map((tag) => tag.trim()).where((tag) => tag.isNotEmpty).toList();
    if (submitted.isEmpty) return _pending;
    return _update((current) => _sanitize([...submitted.reversed, ...current]));
  }

  Future<void> removeTag(String tag) => _update((current) =>
      List<String>.unmodifiable(current.where((item) => item != tag.trim())));

  Future<void> clearAll() => _update((_) => const <String>[]);

  Future<void> _update(List<String> Function(List<String>) change) {
    // Wait for the initial read and serialize edits, including rapid chip deletes.
    final result = _pending.then((_) async {
      final current = await future;
      if (_disposed) return;
      final next = change(current);
      state = AsyncData(next);
      try {
        final dao = ref.read(settingsDaoProvider);
        final db = ref.read(kitsuDatabaseProvider);
        await db.transaction(() async {
          final row = await dao.getSettings();
          final json = _decode(row.searchSettingsJson);
          json['recentTags'] = next;
          await dao.updateSettings(AppSettingsCompanion(
            searchSettingsJson: Value(jsonEncode(json)),
          ));
        });
      } catch (_) {
        // Keep the optimistic in-memory history if persistence is unavailable.
      }
    });
    // Public mutations are safe to fire and forget from the composer.
    _pending = result.catchError((Object _) {});
    return _pending;
  }

  static Map<String, dynamic> _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Older or malformed search settings safely start with empty history.
    }
    return <String, dynamic>{};
  }

  static List<String> _readTags(Map<String, dynamic> json) {
    final tags = json['recentTags'];
    return tags is List
        ? _sanitize(tags.whereType<String>())
        : const <String>[];
  }

  static List<String> _sanitize(Iterable<String> tags) {
    final unique = <String>{};
    for (final tag in tags) {
      final trimmed = tag.trim();
      if (trimmed.isEmpty) continue;
      unique.add(trimmed);
      if (unique.length == 20) break;
    }
    return List<String>.unmodifiable(unique);
  }
}
