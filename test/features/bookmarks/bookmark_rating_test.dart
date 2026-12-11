import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/features/bookmarks/models/bookmark_models.dart';
import 'package:kitsu/features/feed/providers/feed_actions_provider.dart';

void main() {
  late KitsuDatabase db;
  late int profileId;
  setUp(() async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final server = await db.serversDao.insertServer(ServersCompanion.insert(
        name: 'Synthetic server',
        apiType: BooruApiType.gelbooruV2,
        baseUrl: 'https://booru.example.test'));
    profileId = await db.profilesDao.insertProfile(
        ProfilesCompanion.insert(serverId: server, name: 'Synthetic profile'));
  });
  tearDown(() => db.close());

  Future<BookmarkEntry> entry(Map<String, dynamic> metadata,
      {BooruApiType apiType = BooruApiType.gelbooruV2}) async {
    final id = await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
        profileId: profileId,
        postId: '42',
        metadataJson: Value(jsonEncode(metadata))));
    return BookmarkEntry(
        bookmark: (await db.bookmarksDao.getBookmarkById(id))!,
        apiType: apiType,
        serverName: 'Synthetic',
        profileName: 'Synthetic',
        folderIds: {});
  }

  for (final code in {
    'g': PostRating.general,
    'general': PostRating.general,
    'safe': PostRating.general,
    'sensitive': PostRating.sensitive,
    'q': PostRating.questionable,
    'questionable': PostRating.questionable,
    'e': PostRating.explicit,
    'explicit': PostRating.explicit
  }.entries) {
    test('bookmark rating accepts ${code.key}', () async {
      expect(
          (await entry({'rating': ' ${code.key.toUpperCase()} '}))
              .toBooruPost()
              .rating,
          code.value);
    });
  }
  for (final type in BooruApiType.values) {
    test('short s respects ${type.name} semantics', () async {
      expect(
          (await entry({'rating': 's'}, apiType: type)).toBooruPost().rating,
          type == BooruApiType.danbooru || type == BooruApiType.gelbooru
              ? PostRating.sensitive
              : PostRating.general);
    });
  }
  for (final metadata in [
    {'postRating': 'q'},
    {
      'rating': 'unknown',
      'rawMetadata': {'rating': 'e'}
    },
    {
      'rawMetadata': {'postRating': 'safe'}
    },
  ]) {
    test('legacy rating fallback $metadata', () async {
      expect((await entry(metadata)).toBooruPost().rating,
          isNot(PostRating.unknown));
    });
  }
  test('missing ratings remain unknown', () async {
    expect((await entry({})).toBooruPost().rating, PostRating.unknown);
  });

  test(
      'bookmark creation stores normalized known rating even with raw metadata',
      () async {
    for (final rating
        in PostRating.values.where((r) => r != PostRating.unknown)) {
      final json = FeedActions.encodeBookmarkMetadata(BooruPost(
          postId: '42',
          rating: rating,
          rawMetadata: const {'rating': 'unknown', 'score': 5}));
      expect((jsonDecode(json) as Map)['rating'], rating.name);
    }
  });

  test(
      'DAO merges rating and categories atomically, retaining metadata and folders',
      () async {
    final original = await entry({
      'score': 5,
      'tagCategories': {'old_tag': 'artist'}
    });
    final folder = await db.bookmarksDao.upsertFolderByName('Synthetic folder');
    await db.bookmarksDao.addBookmarkToFolder(
        folderId: folder.id, bookmarkId: original.bookmark.id);
    await Future.wait([
      db.bookmarksDao.updateBookmarkTagCategories(
          profileId: profileId, postId: '42', rating: PostRating.explicit),
      db.bookmarksDao.updateBookmarkTagCategories(
          profileId: profileId,
          postId: '42',
          tagCategories: {'new_tag': 'character'}),
    ]);
    final saved =
        (await db.bookmarksDao.getBookmarkById(original.bookmark.id))!;
    expect(jsonDecode(saved.metadataJson!), {
      'score': 5,
      'rating': 'explicit',
      'tagCategories': {'old_tag': 'artist', 'new_tag': 'character'}
    });
    expect(
        await db.bookmarksDao.updateBookmarkTagCategories(
            profileId: profileId, postId: '42', rating: PostRating.unknown),
        0);
    expect(await db.bookmarksDao.countBookmarks(), 1);
    final memberships = await db.select(db.bookmarkFolderItems).get();
    expect(memberships.single.folderId, folder.id);
  });
}
