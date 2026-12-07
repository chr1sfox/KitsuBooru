import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// 100% synthetic, anonymized Boorusama 4.6.3 backup builders for tests.
///
/// SECURITY: Never place real user data, tokens, passwords, or backup files
/// here. All credentials below are obvious synthetic placeholders.
class SyntheticBoorusamaFixtures {
  static const String fakeApiKey = 'SYNTHETIC_API_KEY_PLACEHOLDER_001';
  static const String fakePassHash = 'SYNTHETIC_PASS_HASH_PLACEHOLDER_002';
  static const String fakeProxyUser = 'synthetic_proxy_user';
  static const String fakeProxyPass = 'SYNTHETIC_PROXY_SECRET_003';
  static const String fakeLogin = 'synthetic_test_user';

  static Map<String, dynamic> buildManifestJson({
    bool includeDeferredDbFiles = true,
    List<String> failed = const <String>[],
    List<String> skipped = const <String>[],
  }) {
    return <String, dynamic>{
      'version': 1,
      'appVersion': '4.6.3',
      'exportDate': '2026-01-15T12:00:00.000Z',
      'sourceFiles': <String, String>{
        'profiles': 'boorusama_profiles_20260115.json',
        'bookmarks': 'boorusama_bookmarks_20260115.json',
        'blacklisted_tags': 'boorusama_blacklisted_tags_20260115.json',
        'settings': 'boorusama_settings_20260115.json',
        'favorite_tags': 'boorusama_favorite_tags_20260115.json',
        if (includeDeferredDbFiles) 'search_histories': 'search_histories.db',
        if (includeDeferredDbFiles) 'downloads': 'downloads.db',
      },
      'failed': failed,
      'skipped': skipped,
    };
  }

  static String buildProfilesJsonString({
    bool withTrailingGarbage = false,
    bool includeUnknownEngine = false,
    bool includeMalformedEntry = false,
  }) {
    final profiles = <dynamic>[
      <String, dynamic>{
        'id': 1,
        'booruId': 21,
        'booruIdHint': 21,
        'url': 'https://gelbooru.com/',
        'name': 'Gelbooru Anonymous',
        'login': null,
        'apiKey': null,
        'passHash': null,
        'deletedItemBehavior': 0,
        'ratingFilter': 0,
        'bannedPostVisibility': 0,
        'alwaysIncludeTags': '["highres"]',
        'blacklistedTags': <String, dynamic>{
          'combinationMode': 'merge',
          'blacklistedTags': '["profile_hidden_tag_1"]',
          'enable': true,
        },
      },
      <String, dynamic>{
        'id': 2,
        'booruId': 21,
        'booruIdHint': 21,
        'url': 'https://gelbooru.com/',
        'name': 'Gelbooru Main Auth',
        'login': fakeLogin,
        'apiKey': fakeApiKey,
        'passHash': fakePassHash,
        'deletedItemBehavior': 1,
        'ratingFilter': 2,
        'bannedPostVisibility': 1,
        'customDownloadFileNameFormat': '{id}_{md5}.{extension}',
        'customBulkDownloadFileNameFormat': '{artist}/{id}.{extension}',
        'postGestures': <String, dynamic>{'swipeDown': 'close'},
        'thumbnailActions': <String>['bookmark', 'download'],
        'listing': <String, dynamic>{
          'enable': true,
          'settings': <String, dynamic>{'gridSize': 'normal'},
        },
        'alwaysIncludeTags': '["score:>10","animated"]',
        'blacklistedTags': <String, dynamic>{
          'combinationMode': 'replace',
          'blacklistedTags': '["spoiler_tag","lowres"]',
          'enable': true,
        },
        'proxySettings': <String, dynamic>{
          'type': 'http',
          'host': 'proxy.example.invalid',
          'port': 8080,
          'username': fakeProxyUser,
          'password': fakeProxyPass,
          'enable': false,
        },
      },
      <String, dynamic>{
        'id': 3,
        'booruId': 20,
        'url': 'https://danbooru.donmai.us/',
        'name': 'Danbooru Synthetic',
        'login': fakeLogin,
        'apiKey': fakeApiKey,
        'blacklistedTags': <String, dynamic>{
          'combinationMode': 'merge',
          'blacklistedTags': '[]',
          'enable': true,
        },
      },
      <String, dynamic>{
        'id': 4,
        'booruId': 27,
        'url': 'https://sankaku.app/',
        'name': 'Sankaku App Synthetic',
      },
      if (includeUnknownEngine)
        <String, dynamic>{
          'id': 99,
          'booruId': 999,
          'url': 'https://custom-engine.example.invalid/',
          'name': 'Unknown Engine Profile',
        },
      if (includeMalformedEntry)
        <String, dynamic>{
          'id': 100,
          'booruId': 20,
          'url': 'not a valid url :::',
          'name': 'Broken URL Profile',
        },
    ];

    final jsonText = jsonEncode(<String, dynamic>{
      'version': 1,
      'exportVersion': '4.6.3',
      'date': '2026-01-15T12:00:00.000Z',
      'data': profiles,
    });

    if (withTrailingGarbage) {
      return '$jsonText,"oldKey":"leftover_buffer_tail"}]}GARBAGE_BYTES';
    }
    return jsonText;
  }

  static String buildBookmarksJsonString({
    bool includeInvalidRecord = false,
  }) {
    final bookmarks = <dynamic>[
      // 1. Gelbooru with postId == null -> extracted from sourceUrl query `id`
      <String, dynamic>{
        'id': 10,
        'booruId': 21,
        'createdAt': '2026-01-10T10:00:00.000Z',
        'updatedAt': '2026-01-10T10:00:00.000Z',
        'thumbnailUrl': 'https://cdn.example.invalid/thumb/1001.jpg',
        'sampleUrl': 'https://cdn.example.invalid/sample/1001.jpg',
        'originalUrl': 'https://cdn.example.invalid/orig/1001.png',
        'sourceUrl':
            'https://gelbooru.com/index.php?page=post&s=view&id=1001',
        'realSourceUrl': 'https://artist.example.invalid/art/1',
        'width': 1920,
        'height': 1080,
        'md5': 'a1b2c3d4e5f60001',
        'tags': <String>['fox_ears', 'landscape', 'rating:general'],
        'format': '.PNG',
        'postId': null,
        'sitePostId': null,
        'metadata': <String, dynamic>{'score': 42},
      },
      // 2. Danbooru with explicit postId
      <String, dynamic>{
        'id': 11,
        'booruId': 20,
        'createdAt': '2026-01-11T10:00:00.000Z',
        'updatedAt': '2026-01-11T10:00:00.000Z',
        'thumbnailUrl': 'https://cdn.example.invalid/thumb/3003.jpg',
        'sampleUrl': 'https://cdn.example.invalid/sample/3003.jpg',
        'originalUrl': 'https://cdn.example.invalid/orig/3003.avif',
        'sourceUrl': 'https://danbooru.donmai.us/posts/3003',
        'width': 1200,
        'height': 1600,
        'md5': 'a1b2c3d4e5f60002',
        'tags': <String>['kitsu', 'original'],
        'format': '.avif',
        'postId': 3003,
        'sitePostId': null,
      },
      // 3. Sankaku.app alphanumeric postId extracted from sourceUrl
      <String, dynamic>{
        'id': 12,
        'booruId': 27,
        'createdAt': '2026-01-12T10:00:00.000Z',
        'updatedAt': '2026-01-12T10:00:00.000Z',
        'thumbnailUrl': 'https://cdn.example.invalid/sankaku/expiring_thumb',
        'sampleUrl': 'https://cdn.example.invalid/sankaku/expiring_sample',
        'originalUrl': 'https://cdn.example.invalid/sankaku/expiring_orig',
        'sourceUrl': 'https://sankaku.app/post/AbCdEf98765',
        'width': 2048,
        'height': 2048,
        'md5': 'a1b2c3d4e5f60003',
        'tags': <String>['scenery'],
        'format': 'jpg',
        'postId': null,
        'sitePostId': '',
      },
      // 4. e621 bookmark without matching imported profile -> auto-stub profile
      <String, dynamic>{
        'id': 13,
        'booruId': 25,
        'createdAt': '2026-01-13T10:00:00.000Z',
        'updatedAt': '2026-01-13T10:00:00.000Z',
        'thumbnailUrl': 'https://cdn.example.invalid/e621/4005_t.jpg',
        'sourceUrl': 'https://e621.net/posts/4005',
        'width': 800,
        'height': 600,
        'md5': 'a1b2c3d4e5f60004',
        'tags': <String>['fox', 'forest'],
        'format': 'png',
        'postId': null,
        'sitePostId': null,
      },
      // 5. Fallback to md5 when sourceUrl has no ID and postId is null
      <String, dynamic>{
        'id': 14,
        'booruId': 21,
        'createdAt': '2026-01-14T10:00:00.000Z',
        'updatedAt': '2026-01-14T10:00:00.000Z',
        'thumbnailUrl': 'https://cdn.example.invalid/tmp/t.jpg',
        'sourceUrl': 'https://gelbooru.com/',
        'md5': 'DEADBEEF12345678',
        'tags': <String>['mystery'],
        'format': '.webp',
        'postId': null,
        'sitePostId': null,
      },
      if (includeInvalidRecord) ...<dynamic>[
        // Missing both postId and md5 -> skipped cleanly
        <String, dynamic>{
          'id': 15,
          'booruId': 21,
          'thumbnailUrl': 'https://cdn.example.invalid/tmp/no_id.jpg',
          'sourceUrl': 'https://gelbooru.com/',
          'md5': null,
          'postId': null,
          'sitePostId': null,
        },
        // Malformed non-map entry -> skipped cleanly
        'corrupted_bookmark_entry',
      ],
    ];

    return jsonEncode(<String, dynamic>{
      'version': 1,
      'exportVersion': '4.6.3',
      'date': '2026-01-15T12:00:00.000Z',
      'data': bookmarks,
    });
  }

  static String buildBlacklistedTagsJsonString({
    bool includeEmptyEntry = false,
  }) {
    final items = <dynamic>[
      <String, dynamic>{
        'id': 1,
        'name': 'ai_generated',
        'isActive': true,
        'createdDate': '2026-01-01T00:00:00.000Z',
        'updatedDate': '2026-01-02T00:00:00.000Z',
      },
      <String, dynamic>{
        'id': 2,
        'name': 'gore -medical',
        'isActive': false,
        'createdDate': '2026-01-01T00:00:00.000Z',
        'updatedDate': '2026-01-02T00:00:00.000Z',
      },
      if (includeEmptyEntry)
        <String, dynamic>{
          'id': 3,
          'name': '   ',
          'isActive': true,
        },
    ];

    return jsonEncode(<String, dynamic>{
      'version': 1,
      'exportVersion': '4.6.3',
      'date': '2026-01-15T12:00:00.000Z',
      'data': items,
    });
  }

  static String buildSettingsJsonString({
    int currentBooruConfigId = 2,
    dynamic booruConfigIdOrders = '2 1 3 4',
  }) {
    return jsonEncode(<String, dynamic>{
      'version': 1,
      'exportVersion': '4.6.3',
      'date': '2026-01-15T12:00:00.000Z',
      'data': <Map<String, dynamic>>[
        <String, dynamic>{
          'themeMode': 'amoledDark',
          'imageListType': 'masonry',
          'gridSize': 'normal',
          'imageQuality': 'high',
          'imageQualityInFullView': 'original',
          'language': 'ru-RU',
          'currentBooruConfigId': currentBooruConfigId,
          'booruConfigIdOrders': booruConfigIdOrders,
          'postsPerPage': 60,
          'safeMode': false,
          'hideBlacklist': true,
          'downloadQuality': 'original',
          'downloadNetworkPolicy': 'wifiOnly',
          'downloadFileExistedBehavior': 'skip',
          'imageGridSpacing': 4.0,
          'imageBorderRadius': 8.0,
          'imageGridPadding': 8.0,
          'imageGridAspectRatio': 0.75,
          'reduceAnimations': false,
          'videoAudioDefaultState': 'mute',
          'animatedPostsDefaultState': 'autoplay',
          'swipeMode': 'horizontal',
        },
      ],
    });
  }

  static String buildFavoriteTagsJsonString() {
    return jsonEncode(<String, dynamic>{
      'version': 1,
      'exportVersion': '4.6.3',
      'date': '2026-01-15T12:00:00.000Z',
      'data': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'fox_ears',
          'labels': <String>['characters', 'favorites'],
          'createdAt': '2026-01-05T00:00:00.000Z',
          'updatedAt': '2026-01-05T00:00:00.000Z',
        },
        <String, dynamic>{
          'name': 'scenery',
          'labels': <String>['backgrounds'],
        },
      ],
    });
  }

  static Uint8List buildFullZipBytes({
    bool profilesWithTrailingGarbage = true,
    bool includeDeferredDbFiles = true,
    bool includeInvalidRecords = false,
    bool includeUnknownEngine = false,
    int currentBooruConfigId = 2,
    String? overrideBookmarksJson,
  }) {
    final archive = Archive();

    archive.addFile(
      ArchiveFile.string(
        'manifest.json',
        jsonEncode(
          buildManifestJson(includeDeferredDbFiles: includeDeferredDbFiles),
        ),
      ),
    );
    archive.addFile(
      ArchiveFile.string(
        'boorusama_profiles_20260115.json',
        buildProfilesJsonString(
          withTrailingGarbage: profilesWithTrailingGarbage,
          includeUnknownEngine: includeUnknownEngine,
          includeMalformedEntry: includeInvalidRecords,
        ),
      ),
    );
    archive.addFile(
      ArchiveFile.string(
        'boorusama_bookmarks_20260115.json',
        overrideBookmarksJson ??
            buildBookmarksJsonString(
              includeInvalidRecord: includeInvalidRecords,
            ),
      ),
    );
    archive.addFile(
      ArchiveFile.string(
        'boorusama_blacklisted_tags_20260115.json',
        buildBlacklistedTagsJsonString(
          includeEmptyEntry: includeInvalidRecords,
        ),
      ),
    );
    archive.addFile(
      ArchiveFile.string(
        'boorusama_settings_20260115.json',
        buildSettingsJsonString(currentBooruConfigId: currentBooruConfigId),
      ),
    );
    archive.addFile(
      ArchiveFile.string(
        'boorusama_favorite_tags_20260115.json',
        buildFavoriteTagsJsonString(),
      ),
    );

    if (includeDeferredDbFiles) {
      archive.addFile(
        ArchiveFile.bytes(
          'search_histories.db',
          utf8.encode('SYNTHETIC_SQLITE_PLACEHOLDER'),
        ),
      );
      archive.addFile(
        ArchiveFile.bytes(
          'downloads.db',
          utf8.encode('SYNTHETIC_SQLITE_PLACEHOLDER'),
        ),
      );
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }
}
