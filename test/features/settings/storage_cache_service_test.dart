import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:path/path.dart' as p;

class _TrackingImageCache extends ImageCache {
  int clears = 0;
  int liveClears = 0;
  @override
  void clear() {
    clears++;
    super.clear();
  }

  @override
  void clearLiveImages() {
    liveClears++;
    super.clearLiveImages();
  }
}

void main() {
  late Directory root;
  late Directory images;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('kitsu_settings_cache_');
    images = await Directory(p.join(root.path, 'images')).create();
  });
  tearDown(() => root.delete(recursive: true));

  test('counts only the injected image directory, recursively', () async {
    await File(p.join(images.path, 'one')).writeAsBytes([1, 2, 3]);
    final nested = await Directory(p.join(images.path, 'nested')).create();
    await File(p.join(nested.path, 'two')).writeAsBytes([4, 5]);
    await File(p.join(root.path, 'kitsu.sqlite')).writeAsBytes([0, 0, 0, 0]);
    final service = StorageCacheService(cacheDirectory: () async => images);
    expect(await service.approximateDiskCacheBytes(), 5);
  });

  test('missing cache directory reports zero', () async {
    final service = StorageCacheService(
        cacheDirectory: () async => Directory(p.join(root.path, 'missing')));
    expect(await service.approximateDiskCacheBytes(), 0);
  });

  test('clears live/RAM images and delegates disk clearing only', () async {
    final cache = _TrackingImageCache();
    final database = await File(p.join(root.path, 'kitsu.sqlite'))
        .writeAsString('synthetic-db');
    final credentials = await File(p.join(root.path, 'synthetic-secure-store'))
        .writeAsString('synthetic-placeholder');
    final image =
        await File(p.join(images.path, 'one')).writeAsBytes([1, 2, 3]);
    var diskCalls = 0;
    final service = StorageCacheService(
        cacheDirectory: () async => images,
        imageCache: cache,
        emptyDiskCache: () async {
          diskCalls++;
          await image.delete();
        });
    await service.clearImageCaches();
    expect(diskCalls, 1);
    expect(cache.clears, 2);
    expect(cache.liveClears, 2);
    expect(await service.approximateDiskCacheBytes(), 0);
    expect(await database.readAsString(), 'synthetic-db');
    expect(await credentials.readAsString(), 'synthetic-placeholder');
  });

  test('disk eviction failure still clears RAM and propagates failure',
      () async {
    final cache = _TrackingImageCache();
    final service = StorageCacheService(
        imageCache: cache,
        emptyDiskCache: () async =>
            throw const FileSystemException('synthetic'));
    await expectLater(
        service.clearImageCaches(), throwsA(isA<FileSystemException>()));
    expect(cache.clears, 1);
    expect(cache.liveClears, 1);
  });

  test('clearImageCaches also sweeps orphaned files left in the cache folder',
      () async {
    final cache = _TrackingImageCache();
    final tracked =
        await File(p.join(images.path, 'tracked.jpg')).writeAsBytes([1, 2, 3]);
    final orphan = await File(p.join(images.path, 'orphan.webp'))
        .writeAsBytes(List<int>.filled(256, 7));
    final outside = await File(p.join(root.path, 'keep.sqlite'))
        .writeAsString('do-not-delete');

    final service = StorageCacheService(
      cacheDirectory: () async => images,
      imageCache: cache,
      emptyDiskCache: () async {
        // Simulate DefaultCacheManager only deleting its indexed entry.
        await tracked.delete();
      },
    );

    await service.clearImageCaches();
    expect(await tracked.exists(), isFalse);
    expect(await orphan.exists(), isFalse);
    expect(await service.approximateDiskCacheBytes(), 0);
    expect(await outside.readAsString(), 'do-not-delete');
  });

  test('enforceDiskCacheLimit removes oldest files first and preserves newest',
      () async {
    final oldest = await File(p.join(images.path, 'old.jpg'))
        .writeAsBytes(List<int>.filled(100, 1));
    final middle = await File(p.join(images.path, 'mid.jpg'))
        .writeAsBytes(List<int>.filled(100, 2));
    final newest = await File(p.join(images.path, 'new.jpg'))
        .writeAsBytes(List<int>.filled(100, 3));
    final outside = await File(p.join(root.path, 'kitsu.sqlite'))
        .writeAsBytes(List<int>.filled(500, 9));

    final now = DateTime.utc(2026, 12, 7, 12, 0);
    await oldest.setLastAccessed(now.subtract(const Duration(days: 3)));
    await oldest.setLastModified(now.subtract(const Duration(days: 3)));
    await middle.setLastAccessed(now.subtract(const Duration(days: 2)));
    await middle.setLastModified(now.subtract(const Duration(days: 2)));
    await newest.setLastAccessed(now.subtract(const Duration(days: 1)));
    await newest.setLastModified(now.subtract(const Duration(days: 1)));

    final service = StorageCacheService(cacheDirectory: () async => images);
    expect(await service.approximateDiskCacheBytes(), 300);

    // Cap at 150 bytes -> target 90% (135 bytes) -> deletes old & mid, keeps new.
    final remaining = await service.enforceDiskCacheLimit(150);
    expect(remaining, 100);
    expect(await oldest.exists(), isFalse);
    expect(await middle.exists(), isFalse);
    expect(await newest.exists(), isTrue);
    expect(await outside.exists(), isTrue);
    expect(await service.approximateDiskCacheBytes(), 100);
  });
}
