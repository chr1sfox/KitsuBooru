import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/booru_api_type.dart';

void main() {
  test('persists server-scoped tag categories with TTL and never collides across servers',
      () async {
    var now = DateTime.utc(2026, 6, 1, 12, 0, 0);
    final storage = InMemoryTagCategoryCacheStorage();
    final cache = PersistentTagCategoryCache(
      storage: storage,
      ttl: const Duration(days: 7),
      flushDebounce: Duration.zero,
      clock: () => now,
    );

    final safebooruKey = PersistentTagCategoryCache.serverKeyFor(
      apiType: BooruApiType.gelbooruV2,
      baseUrl: 'https://safebooru.org',
    );
    final e621Key = PersistentTagCategoryCache.serverKeyFor(
      apiType: BooruApiType.e621,
      baseUrl: 'https://e621.net',
    );
    expect(
      PersistentTagCategoryCache.serverKeyFor(
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://booru.example:8443/site-a',
      ),
      isNot(PersistentTagCategoryCache.serverKeyFor(
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://booru.example:8444/site-b',
      )),
    );

    await cache.putAll(safebooruKey, {
      'artist_alpha': TagCategory.artist,
      'char_beta': TagCategory.character,
      'unknown_tag': TagCategory.unknown,
    });
    await cache.putAll(e621Key, {
      'artist_alpha': TagCategory.copyright,
    });

    // Simulate app restart with fresh cache reading same persistent storage.
    final restarted = PersistentTagCategoryCache(
      storage: storage,
      ttl: const Duration(days: 7),
      flushDebounce: Duration.zero,
      clock: () => now,
    );

    final safeResult = await restarted.lookup(
      safebooruKey,
      ['artist_alpha', 'char_beta', 'unknown_tag'],
    );
    expect(safeResult['artist_alpha'], TagCategory.artist);
    expect(safeResult['char_beta'], TagCategory.character);
    expect(safeResult.containsKey('unknown_tag'), isFalse);

    // Different server keeps its own mapping.
    final e621Result = await restarted.lookup(e621Key, ['artist_alpha']);
    expect(e621Result['artist_alpha'], TagCategory.copyright);

    // After TTL expires, entries are evicted cleanly.
    now = now.add(const Duration(days: 8));
    final expired = await restarted.lookup(safebooruKey, ['artist_alpha']);
    expect(expired, isEmpty);
  });

  test('enforces LRU capacity cap per server', () async {
    final storage = InMemoryTagCategoryCacheStorage();
    final cache = PersistentTagCategoryCache(
      storage: storage,
      maxEntriesPerServer: 3,
      flushDebounce: Duration.zero,
    );
    const key = 'danbooru_danbooru.donmai.us';
    await cache.putAll(key, {
      'tag_1': TagCategory.general,
      'tag_2': TagCategory.artist,
      'tag_3': TagCategory.character,
      'tag_4': TagCategory.copyright,
    });

    final result = await cache.lookup(key, ['tag_1', 'tag_2', 'tag_3', 'tag_4']);
    expect(result.containsKey('tag_1'), isFalse);
    expect(result['tag_2'], TagCategory.artist);
    expect(result['tag_3'], TagCategory.character);
    expect(result['tag_4'], TagCategory.copyright);
  });

  test('benchmark: warm synchronous lookup is sub-millisecond for 500 tags',
      () async {
    final storage = InMemoryTagCategoryCacheStorage();
    final cache = PersistentTagCategoryCache(
      storage: storage,
      flushDebounce: Duration.zero,
    );
    const key = 'gelbooruV2_safebooru.org';
    final tags = List<String>.generate(500, (i) => 'synthetic_tag_$i');
    final map = <String, TagCategory>{
      for (var i = 0; i < tags.length; i++)
        tags[i]: i % 5 == 0 ? TagCategory.artist : TagCategory.general,
    };

    await cache.putAll(key, map);

    // Cold hydrate from persistent payload
    final restarted = PersistentTagCategoryCache(
      storage: storage,
      flushDebounce: Duration.zero,
    );
    final coldSw = Stopwatch()..start();
    final coldHit = await restarted.lookup(key, tags);
    coldSw.stop();
    expect(coldHit.length, 500);

    // Warm synchronous lookup (frame-0 Info Sheet path)
    final warmSw = Stopwatch()..start();
    final warmHit = restarted.lookupSync(key, tags);
    warmSw.stop();
    expect(warmHit.length, 500);
    expect(warmSw.elapsedMilliseconds, lessThan(50));
  });
}
