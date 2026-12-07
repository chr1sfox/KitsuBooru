import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/models/blacklist_scope.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/bookmarks/bookmarks.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_media_refresh_service.dart';
import 'package:kitsu/features/feed/providers/feed_actions_provider.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/network/network.dart';

class FakeAdapter implements BooruAdapter {
  FakeAdapter(this.status);
  final int status;
  @override
  Future<RefreshedPostMedia> refreshPostMedia(String postId,
      {dynamic cancelToken}) async {
    if (status == 200) {
      return RefreshedPostMedia(
          postId: postId, thumbnailUrl: 'https://example.test/new.jpg');
    }
    throw KitsuNetworkException(
        code: status == 401
            ? NetworkErrorCode.unauthorized
            : status == 429
                ? NetworkErrorCode.rateLimited
                : NetworkErrorCode.notFound,
        message: 'synthetic',
        statusCode: status);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late KitsuDatabase db;
  late ProviderContainer container;
  late int p1;
  late int p2;
  late int s1;
  late int s2;
  Future<int> add(int profile, String post,
          {String tags = '[]', String? md5}) =>
      db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
          profileId: profile,
          postId: post,
          tagsJson: Value(tags),
          md5: Value(md5)));
  BookmarksState current() =>
      container.read(bookmarksControllerProvider).requireValue;
  BookmarksController ctrl() =>
      container.read(bookmarksControllerProvider.notifier);
  setUp(() async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    s1 = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'A',
        apiType: BooruApiType.sankaku,
        baseUrl: 'https://a.example'));
    s2 = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'B',
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://b.example'));
    p1 = await db.profilesDao
        .insertProfile(ProfilesCompanion.insert(serverId: s1, name: 'one'));
    p2 = await db.profilesDao
        .insertProfile(ProfilesCompanion.insert(serverId: s2, name: 'two'));
    container = ProviderContainer(
        overrides: [kitsuDatabaseProvider.overrideWithValue(db)]);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });
  test('folder CRUD and move preserve bookmarks', () async {
    final id = await add(p1, '1');
    await container.read(bookmarksControllerProvider.future);
    await ctrl().createFolder('One');
    await ctrl().createFolder('Two');
    final a = current().folders.firstWhere((f) => f.name == 'One').id;
    final b = current().folders.firstWhere((f) => f.name == 'Two').id;
    await ctrl().addBookmarksToFolder(a, [id]);
    await ctrl().moveBookmarksToFolder(a, b, [id]);
    expect(current().entries.single.folderIds, {b});
    await ctrl().renameFolder(b, 'Renamed');
    expect(current().folders.any((f) => f.name == 'Renamed'), isTrue);
    await ctrl().deleteFolder(b);
    expect(await db.bookmarksDao.getBookmarkById(id), isNotNull);
  });
  test('filters profiles, servers, tags, md5, IDs and sorts in SQLite',
      () async {
    await add(p1, '10', tags: '["cat"]', md5: 'abc');
    await add(p2, '20', tags: '["dog"]');
    await container.read(bookmarksControllerProvider.future);
    await ctrl().setFilter(BookmarkFilterState(selectedProfileId: p1));
    expect(current().entries.single.bookmark.postId, '10');
    await ctrl().setFilter(BookmarkFilterState(selectedServerId: s2));
    expect(current().entries.single.bookmark.postId, '20');
    for (final q in ['cat', 'abc', '10']) {
      await ctrl().setFilter(BookmarkFilterState(searchQuery: q));
      expect(current().entries.single.bookmark.postId, '10');
    }
    await ctrl().setFilter(
        const BookmarkFilterState(sortMode: BookmarkSortMode.postIdAsc));
    expect(current().entries.map((e) => e.bookmark.postId), ['10', '20']);
    await ctrl().setFilter(
        const BookmarkFilterState(sortMode: BookmarkSortMode.postIdDesc));
    expect(current().entries.map((e) => e.bookmark.postId), ['20', '10']);
  });
  test('pages and deletes only selected loaded bookmarks', () async {
    for (var i = 0; i < 65; i++) {
      await add(p1, '$i');
    }
    await container.read(bookmarksControllerProvider.future);
    expect(current().entries, hasLength(60));
    expect(current().hasMore, isTrue);
    ctrl().selectAllLoaded();
    expect(current().selectedIds, hasLength(60));
    ctrl().clearSelection();
    ctrl().toggleSelection(current().entries.first.bookmark.id);
    await ctrl().deleteSelectedBookmarks();
    expect(await db.bookmarksDao.countBookmarks(), 64);
    await ctrl().loadMore();
    expect(current().entries, hasLength(64));
  });
  test('blacklist is opt-in and does not delete', () async {
    await add(p1, '1', tags: '["hidden"]');
    await add(p1, '2');
    final list = await db.blacklistsDao.insertBlacklist(
        BlacklistsCompanion.insert(
            scope: BlacklistScope.global, name: 'global'));
    await db.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
        blacklistId: list, expression: 'hidden'));
    await container.read(bookmarksControllerProvider.future);
    expect(current().entries, hasLength(2));
    await ctrl().setFilter(const BookmarkFilterState(applyBlacklist: true));
    expect(current().entries.single.bookmark.postId, '2');
    expect(await db.bookmarksDao.countBookmarks(), 2);
  });
  for (final status in [200, 401, 429, 404]) {
    test('Sankaku refresh $status preserves identity', () async {
      final id = await add(p1, 'x');
      container.dispose();
      container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        sankakuMediaRefreshServiceProvider.overrideWithValue(
            SankakuMediaRefreshService(
                bookmarksDao: db.bookmarksDao,
                adapterResolver: (_) async => FakeAdapter(status)))
      ]);
      await container.read(bookmarksControllerProvider.future);
      await ctrl().refreshExpiredMediaForBookmark(current().entries.single,
          forceRefresh: true);
      expect(await db.bookmarksDao.countBookmarks(), 1);
      expect(await db.bookmarksDao.getBookmarkById(id), isNotNull);
      final media = current().media[(p1, 'x')]!;
      if (status == 200) {
        expect((await db.bookmarksDao.getBookmarkById(id))!.cachedThumbnailUrl,
            'https://example.test/new.jpg');
      }
      if (status == 401) expect(media.authRequired, isTrue);
      if (status == 429) expect(media.rateLimited, isTrue);
      if (status == 404) expect(media.deletedOrUnavailable, isTrue);
    });
  }

  test('persists and restores rating and score for bookmark blacklist rules',
      () async {
    final actions = container.read(feedActionsProvider);
    await actions.bookmarkPosts(p2, const [
      BooruPost(
        postId: '101',
        rating: PostRating.explicit,
        score: 50,
        tags: ['safe_tag'],
        rawMetadata: {'file_size': 12345},
      ),
      BooruPost(
        postId: '102',
        rating: PostRating.general,
        score: 3,
        tags: ['safe_tag'],
      ),
      BooruPost(
        postId: '103',
        rating: PostRating.general,
        score: 12,
        tags: ['safe_tag'],
        isAnimated: true,
        rawMetadata: {'custom_note': 'preserved'},
      ),
    ]);
    final list = await db.blacklistsDao.insertBlacklist(
        BlacklistsCompanion.insert(
            scope: BlacklistScope.global, name: 'global'));
    await db.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
        blacklistId: list, expression: 'rating:explicit'));
    await db.blacklistsDao.insertRule(BlacklistRulesCompanion.insert(
        blacklistId: list, expression: 'score:<5'));

    await container.read(bookmarksControllerProvider.future);
    expect(current().entries, hasLength(3));
    final byId = {
      for (final entry in current().entries)
        entry.bookmark.postId: entry.toBooruPost(),
    };
    expect(byId['101']!.rating, PostRating.explicit);
    expect(byId['101']!.score, 50);
    expect(byId['101']!.rawMetadata?['file_size'], 12345);
    expect(byId['102']!.rating, PostRating.general);
    expect(byId['102']!.score, 3);
    expect(byId['103']!.rating, PostRating.general);
    expect(byId['103']!.score, 12);
    expect(byId['103']!.isAnimated, isTrue);
    expect(byId['103']!.rawMetadata?['custom_note'], 'preserved');

    await ctrl().setFilter(const BookmarkFilterState(applyBlacklist: true));
    expect(current().entries.map((e) => e.bookmark.postId), ['103']);
    expect(await db.bookmarksDao.countBookmarks(), 3);
  });

  test('postId sort orders numeric IDs numerically and alphanumeric IDs cleanly',
      () async {
    await add(p2, '9');
    await add(p2, '99');
    await add(p2, '100');
    await add(p1, 'abc123');
    await add(p1, '9abc');
    await add(p1, 'xyz789');

    await container.read(bookmarksControllerProvider.future);

    await ctrl().setFilter(
        const BookmarkFilterState(sortMode: BookmarkSortMode.postIdDesc));
    expect(
      current().entries.map((e) => e.bookmark.postId).toList(),
      ['100', '99', '9', 'xyz789', 'abc123', '9abc'],
    );

    await ctrl().setFilter(
        const BookmarkFilterState(sortMode: BookmarkSortMode.postIdAsc));
    expect(
      current().entries.map((e) => e.bookmark.postId).toList(),
      ['9', '99', '100', '9abc', 'abc123', 'xyz789'],
    );
  });

  test(
      'live Drift table updates reload bookmarks immediately when added or removed externally',
      () async {
    await container.read(bookmarksControllerProvider.future);
    expect(current().entries, isEmpty);

    final actions = container.read(feedActionsProvider);
    const postA = BooruPost(
      postId: '501',
      rating: PostRating.general,
      score: 10,
      tags: ['fox'],
    );
    const postB = BooruPost(
      postId: '502',
      rating: PostRating.general,
      score: 20,
      tags: ['wolf'],
    );

    // Add via FeedActions (as from Feed/Viewer) without manually calling refresh().
    await actions.toggleBookmark(p2, postA);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(current().entries.map((e) => e.bookmark.postId), ['501']);
    expect(current().serverBookmarkCounts[s2], 1);

    // Batch insert (as from Import) also updates live.
    await actions.bookmarkPosts(p1, const [postB]);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(current().entries.map((e) => e.bookmark.postId).toSet(),
        {'501', '502'});
    expect(current().serverBookmarkCounts[s1], 1);
    expect(current().serverBookmarkCounts[s2], 1);

    // Toggle off removes it live without restarting the tab.
    await actions.toggleBookmark(p2, postA);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(current().entries.map((e) => e.bookmark.postId), ['502']);
    expect(current().serverBookmarkCounts[s2], isNull);
  });

  test('supports multi-tag and -tag negation search plus local tag suggestions',
      () async {
    final b1 =
        await add(p1, '1', tags: '["cat_ears","blue_eyes","solo"]');
    final b2 =
        await add(p1, '2', tags: '["cat_ears","red_eyes","solo"]');
    await add(p1, '3', tags: '["cat","blue_eyes"]');
    await add(p2, '4', tags: '["cat_tail","blue_eyes","fox_ears"]');

    await container.read(bookmarksControllerProvider.future);
    await ctrl().createFolder('Favorites');
    final favFolderId =
        current().folders.firstWhere((f) => f.name == 'Favorites').id;
    await ctrl().addBookmarksToFolder(favFolderId, [b1, b2]);

    // Multi-tag AND + -tag negation (with NULL md5 rows preserved!).
    await ctrl().setFilter(
        const BookmarkFilterState(searchQuery: 'cat_ears -red_eyes'));
    expect(current().entries.map((e) => e.bookmark.postId), ['1']);

    // Negating exact tag `-cat` excludes post '3' (`cat`) without excluding `cat_ears`.
    await ctrl().setFilter(
        const BookmarkFilterState(searchQuery: 'blue_eyes -cat'));
    expect(
        current().entries.map((e) => e.bookmark.postId).toSet(), {'1', '4'});

    // Local tag suggestions across all bookmarks for prefix 'cat'.
    await ctrl().setFilter(const BookmarkFilterState());
    final allCat = await ctrl().suggestLocalTags('cat');
    expect(allCat.map((s) => (s.name, s.postCount)).toList(), [
      ('cat_ears', 2),
      ('cat', 1),
      ('cat_tail', 1),
    ]);

    // Leading '-' in prefix still suggests matching positive tags.
    final negatedPrefix = await ctrl().suggestLocalTags('-cat_');
    expect(negatedPrefix.map((s) => s.name).toList(), ['cat_ears', 'cat_tail']);

    // Scope to server s2 -> only tags from server s2's bookmarks are counted.
    await ctrl().setFilter(BookmarkFilterState(selectedServerId: s2));
    final s2Tags = await ctrl().suggestLocalTags('cat');
    expect(s2Tags.map((s) => (s.name, s.postCount)).toList(), [('cat_tail', 1)]);

    // Scope to Favorites folder -> only b1 and b2 tags are counted.
    await ctrl().setFilter(BookmarkFilterState(selectedFolderId: favFolderId));
    final favTags = await ctrl().suggestLocalTags('');
    expect(favTags.take(2).map((s) => (s.name, s.postCount)).toList(), [
      ('cat_ears', 2),
      ('solo', 2),
    ]);
  });

  test(
      'bookmark metadata preserves tagCategories, merges updates, and persists sort mode across restarts',
      () async {
    final s1 = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'E621',
        apiType: BooruApiType.e621,
        baseUrl: 'https://e621.example.test'));
    final p1 = await db.profilesDao
        .insertProfile(ProfilesCompanion.insert(serverId: s1, name: 'Main'));

    const post = BooruPost(
      postId: '9901',
      tags: ['artist_fox', 'kitsu_chan', 'fox', 'solo'],
      tagCategories: <String, TagCategory>{
        'artist_fox': TagCategory.artist,
        'kitsu_chan': TagCategory.character,
        'fox': TagCategory.species,
        'solo': TagCategory.general,
      },
      rating: PostRating.general,
      score: 42,
    );
    await container.read(feedActionsProvider).toggleBookmark(p1, post);
    await container.read(bookmarksControllerProvider.future);
    await ctrl().refresh();

    final loaded = current().entries.single.toBooruPost();
    expect(loaded.tagCategories, post.tagCategories);
    expect(loaded.score, 42);
    expect(loaded.rating, PostRating.general);

    // Merging additional resolved categories preserves existing metadata fields.
    final updated = await db.bookmarksDao.updateBookmarkTagCategories(
      profileId: p1,
      postId: '9901',
      tagCategories: const <String, String>{
        'hi_res': 'meta',
      },
    );
    expect(updated, 1);
    await ctrl().refresh();
    final merged = current().entries.single.toBooruPost();
    expect(merged.tagCategories['artist_fox'], TagCategory.artist);
    expect(merged.tagCategories['hi_res'], TagCategory.meta);
    expect(merged.score, 42);

    // Persisted BookmarkSortMode survives provider container recreation.
    await ctrl().setFilter(
        const BookmarkFilterState(sortMode: BookmarkSortMode.postIdAsc));
    // Allow unawaited settings persistence transaction to complete.
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final secondContainer = ProviderContainer(
        overrides: [kitsuDatabaseProvider.overrideWithValue(db)]);
    addTearDown(secondContainer.dispose);
    final restored =
        await secondContainer.read(bookmarksControllerProvider.future);
    expect(restored.filter.sortMode, BookmarkSortMode.postIdAsc);
  });
}
