import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/backup_import/models/models.dart';
import 'package:kitsu/features/backup_import/parser/parser.dart';

import 'synthetic_fixtures.dart';

void main() {
  group('tolerantJsonDecode', () {
    test('parses valid JSON without recovery warning', () {
      const input = '{"version":1,"data":[{"id":1,"name":"ok"}]}';
      final result = tolerantJsonDecode(input);

      expect(result.recoveredTrailingBytes, isFalse);
      expect(result.trailingByteCount, 0);
      expect((result.data as Map<String, dynamic>)['version'], 1);
    });

    test('recovers valid root object followed by trailing garbage bytes', () {
      const valid = '{"version":1,"data":[{"name":"braces } ] \\" \\\\"}]}';
      const garbage = ',"staleField":true}]}trailing_junk_123';
      final result = tolerantJsonDecode('$valid$garbage');

      expect(result.recoveredTrailingBytes, isTrue);
      expect(result.trailingByteCount, utf8.encode(garbage).length);
      final map = result.data as Map<String, dynamic>;
      expect(map['version'], 1);
      final data = map['data'] as List<dynamic>;
      expect((data.first as Map<String, dynamic>)['name'], 'braces } ] " \\');
    });

    test(
        'strips UTF-8 BOM and recovers trailing invalid UTF-8 bytes with exact count',
        () {
      final validBytes =
          utf8.encode('\uFEFF{"version":1,"name":"Кицу 🦊","data":[]}');
      final trailingBadUtf8 = <int>[0x2C, 0xFF, 0xFE, 0x7D, 0x00];
      final combined = Uint8List.fromList(<int>[
        ...validBytes,
        ...trailingBadUtf8,
      ]);

      final result = tolerantJsonDecodeBytes(combined);

      expect(result.recoveredTrailingBytes, isTrue);
      expect(result.trailingByteCount, equals(trailingBadUtf8.length));
      final map = result.data as Map<String, dynamic>;
      expect(map['version'], 1);
      expect(map['name'], 'Кицу 🦊');
    });

    test(
        'rejects invalid UTF-8 bytes inside JSON string even when trailing garbage exists',
        () {
      // Invalid raw UTF-8 bytes (0xFF, 0xFE) inside the JSON payload + trailing garbage.
      final malformedPayloadWithAsciiGarbage = Uint8List.fromList(<int>[
        ...utf8.encode('{"version":1,"name":"corrupt_'),
        0xFF,
        0xFE,
        ...utf8.encode('"}'),
        ...utf8.encode(',"stale":true}TRAILING'),
      ]);

      expect(
        () => tolerantJsonDecodeBytes(malformedPayloadWithAsciiGarbage),
        throwsA(isA<FormatException>()),
      );

      // Invalid raw UTF-8 bytes both inside the JSON payload AND in trailing garbage.
      final malformedPayloadWithBinaryGarbage = Uint8List.fromList(<int>[
        0xEF, 0xBB, 0xBF, // UTF-8 BOM
        ...utf8.encode('{"version":1,"name":"bad_'),
        0xC3, 0x28, // invalid 2-byte UTF-8 sequence
        ...utf8.encode('"}'),
        0x2C, 0xFF, 0xFE, 0x7D,
      ]);

      expect(
        () => tolerantJsonDecodeBytes(malformedPayloadWithBinaryGarbage),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects genuinely truncated JSON cleanly', () {
      expect(
        () => tolerantJsonDecode('{"version":1,"data":[{"id":1'),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects structurally broken JSON cleanly', () {
      expect(
        () => tolerantJsonDecode('{"version":1,"data":[}]}'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => tolerantJsonDecode('   '),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => tolerantJsonDecode('not json at all'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('extractBookmarkPostId & normalizers', () {
    test('prefers sitePostId over postId, sourceUrl, and md5', () {
      final extracted = extractBookmarkPostId(
        sitePostId: 'SITE_ABC_123',
        postId: 999,
        sourceUrl: 'https://danbooru.donmai.us/posts/777',
        md5: 'deadbeef',
      );

      expect(extracted, isNotNull);
      expect(extracted!.postId, 'SITE_ABC_123');
      expect(extracted.source, PostIdSource.sitePostId);
    });

    test('uses explicit postId when sitePostId is null or empty', () {
      final extracted = extractBookmarkPostId(
        sitePostId: '  ',
        postId: 4242,
        sourceUrl: 'https://danbooru.donmai.us/posts/777',
        md5: 'deadbeef',
      );

      expect(extracted, isNotNull);
      expect(extracted!.postId, '4242');
      expect(extracted.source, PostIdSource.postIdField);
    });

    test('extracts postId from sourceUrl across all 8 verified site formats',
        () {
      final cases = <String, (String, PostIdSource)>{
        'https://gelbooru.com/index.php?page=post&s=view&id=1001': (
          '1001',
          PostIdSource.sourceUrlQuery,
        ),
        'https://rule34.xxx/index.php?page=post&s=view&id=2002': (
          '2002',
          PostIdSource.sourceUrlQuery,
        ),
        'https://danbooru.donmai.us/posts/3003': (
          '3003',
          PostIdSource.sourceUrlPath,
        ),
        'https://safebooru.donmai.us/posts/3004?q=fox': (
          '3004',
          PostIdSource.sourceUrlPath,
        ),
        'https://e621.net/posts/4005': (
          '4005',
          PostIdSource.sourceUrlPath,
        ),
        'https://yande.re/post/show/5006': (
          '5006',
          PostIdSource.sourceUrlPath,
        ),
        'https://chan.sankakucomplex.com/post/show/6007': (
          '6007',
          PostIdSource.sourceUrlPath,
        ),
        'https://sankaku.app/post/AbCdEf123': (
          'AbCdEf123',
          PostIdSource.sourceUrlPath,
        ),
        'https://sankaku.app/en/post/XyZ987654': (
          'XyZ987654',
          PostIdSource.sourceUrlPath,
        ),
        'https://www.zerochan.net/7008': (
          '7008',
          PostIdSource.sourceUrlPath,
        ),
        'https://rule34.paheal.net/post/view/8009': (
          '8009',
          PostIdSource.sourceUrlPath,
        ),
      };

      for (final entry in cases.entries) {
        final extracted = extractBookmarkPostId(
          sitePostId: null,
          postId: null,
          sourceUrl: entry.key,
          md5: 'fallback_md5',
        );
        expect(
          extracted,
          isNotNull,
          reason: 'Expected extraction for ${entry.key}',
        );
        expect(extracted!.postId, entry.value.$1, reason: entry.key);
        expect(extracted.source, entry.value.$2, reason: entry.key);
      }
    });

    test('falls back to md5 when postId is 0/null and sourceUrl lacks ID', () {
      final extracted = extractBookmarkPostId(
        sitePostId: '0',
        postId: 0,
        sourceUrl: 'https://gelbooru.com/',
        md5: '  ABCD1234EF  ',
      );

      expect(extracted, isNotNull);
      expect(extracted!.postId, 'md5:abcd1234ef');
      expect(extracted.source, PostIdSource.md5Fallback);
    });

    test('returns null when neither postId nor md5 exists', () {
      final extracted = extractBookmarkPostId(
        sitePostId: null,
        postId: null,
        sourceUrl: 'https://gelbooru.com/',
        md5: '',
      );

      expect(extracted, isNull);
    });

    test('normalizes media format, server base URL, and canonical host', () {
      expect(normalizeMediaFormat('.PNG'), 'png');
      expect(normalizeMediaFormat('.avif'), 'avif');
      expect(normalizeMediaFormat('  jpg '), 'jpg');
      expect(normalizeMediaFormat('...'), isNull);

      expect(
        normalizeServerBaseUrl('https://Gelbooru.com/'),
        'https://gelbooru.com',
      );
      expect(
        normalizeServerBaseUrl('https://danbooru.donmai.us:443/'),
        'https://danbooru.donmai.us',
      );
      expect(
        extractNormalizedHost('https://www.zerochan.net/123456'),
        'zerochan.net',
      );
    });
  });

  group('BoorusamaBackupParser', () {
    const parser = BoorusamaBackupParser();

    test(
        'parses full synthetic Boorusama 4.6.3 ZIP with trailing garbage, '
        'deferred DB files, unknown engine, and skipped invalid records', () {
      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes(
        profilesWithTrailingGarbage: true,
        includeDeferredDbFiles: true,
        includeInvalidRecords: true,
        includeUnknownEngine: true,
      );

      final bundle = parser.parseBytes(
        zipBytes,
        fileName: 'synthetic_boorusama_backup.zip',
      );

      expect(bundle.inputKind, ImportInputKind.zipArchive);
      expect(bundle.exportVersion, '4.6.3');
      expect(bundle.manifest, isNotNull);
      expect(bundle.manifest!.appVersion, '4.6.3');

      // 4 valid known profiles + 1 unknown engine profile; broken URL profile skipped.
      expect(bundle.profiles.length, 5);
      expect(
        bundle.skippedItems.any(
          (s) =>
              s.section == BackupSectionKind.profiles &&
              s.reason == ImportSkipReason.invalidUrl,
        ),
        isTrue,
      );

      // Trailing garbage recovery warning emitted for profiles.
      expect(
        bundle.warnings.any(
          (w) =>
              w.code == ImportWarningCode.trailingBytesRecovered &&
              w.section == BackupSectionKind.profiles &&
              (w.byteCount ?? 0) > 0,
        ),
        isTrue,
      );

      // Unknown engine warning emitted without failing import.
      expect(
        bundle.warnings.any(
          (w) =>
              w.code == ImportWarningCode.unknownBooruEngine &&
              w.booruId == 999,
        ),
        isTrue,
      );

      // Profile secrets redacted from toString() and stripped from customSettingsJson.
      final authProfile = bundle.profiles.firstWhere((p) => p.originalId == 2);
      expect(authProfile.hasAnyCredentials, isTrue);
      expect(authProfile.apiKey, SyntheticBoorusamaFixtures.fakeApiKey);
      expect(authProfile.passHash, SyntheticBoorusamaFixtures.fakePassHash);
      expect(
          authProfile.proxyUsername, SyntheticBoorusamaFixtures.fakeProxyUser);
      expect(
          authProfile.proxyPassword, SyntheticBoorusamaFixtures.fakeProxyPass);
      expect(authProfile.alwaysIncludeTags, <String>['score:>10', 'animated']);
      expect(authProfile.blacklistedTagsCombinationMode, 'replace');
      expect(authProfile.blacklistedTags, <String>['spoiler_tag', 'lowres']);

      final profileString = authProfile.toString();
      expect(profileString,
          isNot(contains(SyntheticBoorusamaFixtures.fakeApiKey)));
      expect(profileString,
          isNot(contains(SyntheticBoorusamaFixtures.fakePassHash)));
      expect(profileString,
          isNot(contains(SyntheticBoorusamaFixtures.fakeProxyPass)));

      final nonSecretJson = jsonEncode(authProfile.toNonSecretCustomSettings());
      expect(nonSecretJson, contains('proxy.example.invalid'));
      expect(nonSecretJson,
          isNot(contains(SyntheticBoorusamaFixtures.fakeApiKey)));
      expect(nonSecretJson,
          isNot(contains(SyntheticBoorusamaFixtures.fakePassHash)));
      expect(nonSecretJson,
          isNot(contains(SyntheticBoorusamaFixtures.fakeProxyUser)));
      expect(nonSecretJson,
          isNot(contains(SyntheticBoorusamaFixtures.fakeProxyPass)));
      expect(
          nonSecretJson, isNot(contains(SyntheticBoorusamaFixtures.fakeLogin)));

      // Bookmarks: 5 valid parsed, 2 invalid skipped cleanly.
      expect(bundle.bookmarks.length, 5);
      expect(bundle.bookmarks[0].postId, '1001');
      expect(bundle.bookmarks[0].mediaFormat, 'png');
      expect(bundle.bookmarks[1].postId, '3003');
      expect(bundle.bookmarks[1].mediaFormat, 'avif');
      expect(bundle.bookmarks[2].postId, 'AbCdEf98765');
      expect(bundle.bookmarks[2].host, 'sankaku.app');
      expect(bundle.bookmarks[3].postId, '4005');
      expect(bundle.bookmarks[3].host, 'e621.net');
      expect(bundle.bookmarks[4].postId, 'md5:deadbeef12345678');
      expect(bundle.bookmarks[4].mediaFormat, 'webp');

      expect(
        bundle.skippedItems.any(
          (s) =>
              s.section == BackupSectionKind.bookmarks &&
              s.reason == ImportSkipReason.missingPostIdentity,
        ),
        isTrue,
      );
      expect(
        bundle.skippedItems.any(
          (s) =>
              s.section == BackupSectionKind.bookmarks &&
              s.reason == ImportSkipReason.malformedRecord,
        ),
        isTrue,
      );

      // Global blacklist rules: 2 valid, 1 empty skipped.
      expect(bundle.globalBlacklistRules.length, 2);
      expect(bundle.globalBlacklistRules[0].expression, 'ai_generated');
      expect(bundle.globalBlacklistRules[0].isEnabled, isTrue);
      expect(bundle.globalBlacklistRules[1].expression, 'gore -medical');
      expect(bundle.globalBlacklistRules[1].isEnabled, isFalse);

      // Settings parsed and normalized.
      expect(bundle.settings, isNotNull);
      expect(bundle.settings!.themeMode, 'amoled');
      expect(bundle.settings!.language, 'ru');
      expect(bundle.settings!.currentBooruConfigId, 2);
      expect(bundle.settings!.booruConfigIdOrders, <int>[2, 1, 3, 4]);
      expect(bundle.settings!.postsPerPage, 60);

      // Deferred sections detected gracefully without error.
      expect(bundle.favoriteTags.length, 2);
      expect(
          bundle.deferredSections, contains(BackupSectionKind.searchHistories));
      expect(bundle.deferredSections, contains(BackupSectionKind.downloads));
      expect(bundle.deferredSections,
          isNot(contains(BackupSectionKind.favoriteTags)));
      expect(
          bundle.warnings.where((warning) =>
              warning.section == BackupSectionKind.favoriteTags &&
              warning.code == ImportWarningCode.deferredSectionSkipped),
          isEmpty);

      // Preview accurately summarizes the bundle.
      final preview = ImportPreview.fromBundle(bundle);
      expect(preview.profileCount, 5);
      expect(preview.profilesWithCredentialsCount, 2);
      expect(preview.bookmarkCount, 5);
      expect(preview.globalBlacklistRuleCount, 2);
      expect(preview.profileBlacklistRuleCount, 3);
      expect(preview.favoriteTagCount, 2);
      expect(preview.hasSettings, isTrue);
    });

    test(
        'retains explicit bookmark ratings and leaves missing legacy ratings unknown',
        () {
      final data =
          jsonDecode(SyntheticBoorusamaFixtures.buildBookmarksJsonString())
              as Map<String, dynamic>;
      final rows = data['data'] as List;
      (rows[0] as Map)['rating'] = 'q';
      (rows[1] as Map)['postRating'] = 'explicit';
      (rows[2] as Map)['rawMetadata'] = {
        'rating': 'safe',
        'cookie': 'synthetic-not-imported'
      };
      final bundle = parser.parseStandaloneJsonDocuments([
        NamedBackupBytes(
            fileName: 'boorusama_bookmarks_synthetic.json',
            bytes: Uint8List.fromList(utf8.encode(jsonEncode(data))))
      ]);
      expect(bundle.bookmarks[0].metadata, {'score': 42, 'rating': 'q'});
      expect(bundle.bookmarks[1].metadata?['postRating'], 'explicit');
      expect(bundle.bookmarks[2].metadata?['rawMetadata'], {'rating': 'safe'});
      expect(bundle.bookmarks[3].metadata?['rating'], isNull);
    });

    test('parses standalone JSON files including structure-only detection', () {
      final profilesBytes = Uint8List.fromList(
        utf8.encode(
          SyntheticBoorusamaFixtures.buildProfilesJsonString(
            withTrailingGarbage: true,
          ),
        ),
      );
      final bookmarksBytes = Uint8List.fromList(
        utf8.encode(SyntheticBoorusamaFixtures.buildBookmarksJsonString()),
      );

      // Renamed filenames force structure-based detection.
      final bundle = parser.parseStandaloneJsonDocuments(
        <NamedBackupBytes>[
          NamedBackupBytes(fileName: 'renamed_a.json', bytes: profilesBytes),
          NamedBackupBytes(fileName: 'renamed_b.json', bytes: bookmarksBytes),
        ],
      );

      expect(bundle.inputKind, ImportInputKind.standaloneJson);
      expect(bundle.sourceName, 'renamed_a.json, renamed_b.json');
      expect(bundle.profiles.length, 4);
      expect(bundle.bookmarks.length, 5);
      expect(
        bundle.warnings.any(
          (w) => w.code == ImportWarningCode.trailingBytesRecovered,
        ),
        isTrue,
      );
    });

    test('rejects invalid ZIP and truncated JSON with BackupParseException',
        () {
      final invalidZip =
          Uint8List.fromList(<int>[0x50, 0x4B, 0x03, 0x04, 1, 2]);
      expect(
        () => parser.parseBytes(invalidZip, fileName: 'corrupt.zip'),
        throwsA(
          isA<BackupParseException>().having(
            (e) => e.code,
            'code',
            BackupParseErrorCode.invalidZipArchive,
          ),
        ),
      );

      final truncatedJson = Uint8List.fromList(
        utf8.encode('{"version":1,"data":[{"id":1'),
      );
      expect(
        () => parser.parseBytes(truncatedJson,
            fileName: 'boorusama_profiles.json'),
        throwsA(
          isA<BackupParseException>().having(
            (e) => e.code,
            'code',
            BackupParseErrorCode.invalidJson,
          ),
        ),
      );
    });

    test(
        'parseFileInIsolate parses ZIP off-thread without modifying source file',
        () async {
      final tempDir =
          await Directory.systemTemp.createTemp('kitsu_import_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final zipBytes = SyntheticBoorusamaFixtures.buildFullZipBytes(
        profilesWithTrailingGarbage: true,
      );
      final zipFile = File('${tempDir.path}/synthetic_backup.zip');
      await zipFile.writeAsBytes(zipBytes, flush: true);

      final bundle = await parser.parseFileInIsolate(zipFile.path);
      expect(bundle.profiles.length, 4);
      expect(bundle.bookmarks.length, 5);

      // Verify original file on disk is completely untouched (read-only guarantee).
      final bytesAfter = await zipFile.readAsBytes();
      expect(bytesAfter, equals(zipBytes));
    });
  });
}
