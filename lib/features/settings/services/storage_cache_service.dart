import 'dart:io';

import 'package:flutter/painting.dart';
// Transitive dependency of cached_network_image; pubspec is owned by Wave 2.
// ignore: depend_on_referenced_packages
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../feed/cache/ram_budget_manager.dart';

typedef CacheDirectoryLoader = Future<Directory> Function();

/// Owns image caches only. Never traverses app documents, SQLite, downloads,
/// or secure storage. Directory and clearing seams avoid platform I/O in tests.
class StorageCacheService {
  StorageCacheService({
    CacheDirectoryLoader? cacheDirectory,
    Future<void> Function()? emptyDiskCache,
    ImageCache? imageCache,
  })  : _cacheDirectory = cacheDirectory ?? _defaultDirectory,
        _emptyDiskCache = emptyDiskCache ?? _emptyDefaultCache,
        _hasCustomCacheDirectory = cacheDirectory != null,
        _imageCache = imageCache;

  final CacheDirectoryLoader _cacheDirectory;
  final Future<void> Function() _emptyDiskCache;
  final bool _hasCustomCacheDirectory;
  final ImageCache? _imageCache;

  static Future<Directory> _defaultDirectory() async => Directory(
      p.join((await getTemporaryDirectory()).path, DefaultCacheManager.key));

  static Future<void> _emptyDefaultCache() =>
      DefaultCacheManager().emptyCache();

  /// Approximate: concurrent eviction/downloads can change the total. Does not
  /// follow links; disappearing or unreadable files contribute zero bytes.
  Future<int> approximateDiskCacheBytes() async {
    final directory = await _cacheDirectory();
    if (await FileSystemEntity.type(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return 0;
    }
    var bytes = 0;
    try {
      await for (final entity
          in directory.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        try {
          bytes += await entity.length();
        } on FileSystemException {
          // A cache entry can disappear while being counted.
        }
      }
    } on FileSystemException {
      // Return the subtotal if the directory changes during enumeration.
    }
    return bytes;
  }

  /// Trims the image cache directory to at most [maxBytes] by removing the
  /// oldest files first (LRU by last-accessed / last-modified timestamp).
  ///
  /// Strictly scoped to the image cache directory; never follows symlinks or
  /// touches SQLite, downloads, app documents, or secure storage.
  Future<int> enforceDiskCacheLimit(int maxBytes) async {
    final cap = maxBytes < 0 ? 0 : maxBytes;
    final directory = await _cacheDirectory();
    if (await FileSystemEntity.type(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return 0;
    }

    final entries = <({File file, int size, DateTime lastUsed})>[];
    var totalBytes = 0;
    try {
      await for (final entity
          in directory.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        try {
          final stat = await entity.stat();
          if (stat.type != FileSystemEntityType.file) continue;
          final size = stat.size;
          final lastUsed =
              stat.accessed.isAfter(stat.modified) ? stat.accessed : stat.modified;
          entries.add((file: entity, size: size, lastUsed: lastUsed));
          totalBytes += size;
        } on FileSystemException {
          // Ignore files removed concurrently.
        }
      }
    } on FileSystemException {
      return totalBytes;
    }

    if (totalBytes <= cap) {
      return totalBytes;
    }

    // Target 90% of the cap when trimming so we don't thrash on the next image.
    final targetBytes = cap == 0 ? 0 : (cap * 9) ~/ 10;
    entries.sort((a, b) => a.lastUsed.compareTo(b.lastUsed));

    for (final entry in entries) {
      if (totalBytes <= targetBytes) break;
      try {
        await entry.file.delete();
        totalBytes = (totalBytes - entry.size).clamp(0, totalBytes);
      } on FileSystemException {
        // Ignore files already deleted or temporarily locked.
      }
    }
    return totalBytes;
  }

  Future<void> clearImageCaches() async {
    clearImageCache(_imageCache ?? PaintingBinding.instance.imageCache);
    await _emptyDiskCache();
    // Sweep any orphaned files left in the image cache folder (e.g. files no
    // longer tracked by DefaultCacheManager's metadata index).
    if (_hasCustomCacheDirectory ||
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      await _sweepOrphanedCacheFiles();
    }
    // Drop references added while disk eviction was in progress too.
    clearImageCache(_imageCache ?? PaintingBinding.instance.imageCache);
  }

  Future<void> _sweepOrphanedCacheFiles() async {
    try {
      final directory = await _cacheDirectory();
      if (await FileSystemEntity.type(directory.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        return;
      }
      await for (final entity
          in directory.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        try {
          await entity.delete();
        } on FileSystemException {
          // Ignore concurrently removed files.
        }
      }
    } on FileSystemException {
      // Best-effort orphan cleanup after emptyDiskCache succeeded.
    }
  }
}
