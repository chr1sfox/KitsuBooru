import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/network/kitsu_http_client.dart';
import 'package:kitsu/features/profiles/utils/booru_engine_detector.dart';

class _ProbeAdapter implements HttpClientAdapter {
  _ProbeAdapter(this.bodyForPath);

  final Object? Function(String path) bodyForPath;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final body = bodyForPath(options.uri.path);
    if (body == null) {
      return ResponseBody.fromString('', 404);
    }
    final content = body is String ? body : jsonEncode(body);
    return ResponseBody.fromString(content, 200, headers: {
      Headers.contentTypeHeader: [
        body is String ? 'application/xml' : 'application/json'
      ]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('detectBooruEngineLocally', () {
    final cases = <BooruApiType, List<String>>{
      BooruApiType.danbooru: [
        'danbooru.donmai.us',
        'safebooru.donmai.us',
        'testbooru.donmai.us',
        'hijiribe.donmai.us',
        'sonohara.donmai.us',
        'aibooru.online',
        'aibooru.download',
        'booru.allthefallen.moe',
        'danbooru.me',
      ],
      BooruApiType.gelbooru: ['gelbooru.com'],
      BooruApiType.gelbooruV2: [
        'rule34.xxx',
        'safebooru.org',
        'xbooru.com',
        'realbooru.com',
        'tbib.org',
        'hypnohub.net',
      ],
      BooruApiType.moebooru: [
        'yande.re',
        'konachan.com',
        'konachan.net',
        'sakugabooru.com',
        'lolibooru.moe',
      ],
      BooruApiType.e621: ['e621.net', 'e926.net'],
      BooruApiType.sankaku: [
        'sankaku.app',
        'chan.sankakucomplex.com',
        'beta.sankakucomplex.com',
        'sankakuapi.com',
      ],
      BooruApiType.zerochan: ['zerochan.net', 'www.zerochan.net'],
      BooruApiType.shimmie2: ['rule34.paheal.net', 'paheal.net'],
    };

    for (final entry in cases.entries) {
      test('${entry.key.storageKey} matches all listed host families', () {
        for (final host in entry.value) {
          expect(detectBooruEngineLocally(host)?.apiType, entry.key,
              reason: host);
        }
      });
    }

    test('normalizes bare hosts and full HTTPS URLs', () {
      expect(detectBooruEngineLocally('danbooru.donmai.us')?.normalizedBaseUrl,
          'https://danbooru.donmai.us');
      final result = detectBooruEngineLocally(
          'HTTPS://WWW.ZEROCHAN.NET/posts?limit=1#top');
      expect(result?.apiType, BooruApiType.zerochan);
      expect(result?.normalizedBaseUrl, 'https://www.zerochan.net');
    });

    test('recognizes safe subdomains and rejects suffix lookalikes', () {
      expect(detectBooruEngineLocally('www.gelbooru.com')?.apiType,
          BooruApiType.gelbooru);
      expect(detectBooruEngineLocally('notgelbooru.com'), isNull);
      expect(detectBooruEngineLocally('http://gelbooru.com'), isNull);
      expect(detectBooruEngineLocally('https://user@gelbooru.com'), isNull);
    });

    test('includes dedicated API URL suggestions where known', () {
      expect(detectBooruEngineLocally('rule34.xxx')?.suggestedApiUrl,
          'https://api.rule34.xxx');
      expect(detectBooruEngineLocally('sankakuapi.com')?.suggestedApiUrl,
          'https://sankakuapi.com');
    });
  });

  group('probeBooruEngineForUrl', () {
    final cases = <String, ({BooruApiType type, String path, Object body})>{
      'danbooru': (
        type: BooruApiType.danbooru,
        path: '/posts.json',
        body: [
          {'tag_string': 'synthetic_tag'}
        ],
      ),
      'e621': (
        type: BooruApiType.e621,
        path: '/posts.json',
        body: {
          'posts': [
            {'id': 1}
          ]
        },
      ),
      'moebooru': (
        type: BooruApiType.moebooru,
        path: '/post.json',
        body: [
          {'file_url': 'https://cdn.example.test/synthetic.jpg'}
        ],
      ),
      'gelbooru': (
        type: BooruApiType.gelbooru,
        path: '/index.php',
        body: {
          'post': [
            {'id': 1}
          ]
        },
      ),
      'gelbooru v2': (
        type: BooruApiType.gelbooruV2,
        path: '/index.php',
        body: [
          {'id': 1}
        ],
      ),
      'shimmie2': (
        type: BooruApiType.shimmie2,
        path: '/api/danbooru/find_posts',
        body: '<posts count="1"></posts>',
      ),
    };

    for (final entry in cases.entries) {
      test('detects ${entry.key} response shape', () async {
        final fixture = entry.value;
        final adapter =
            _ProbeAdapter((path) => path == fixture.path ? fixture.body : null);
        final dio = Dio()..httpClientAdapter = adapter;
        final result =
            await probeBooruEngineForUrl('custom.example.test', dio: dio);
        expect(result, fixture.type);
        expect(adapter.requests, isNotEmpty);
        expect(
            adapter.requests.every((request) =>
                request.uri.scheme == 'https' &&
                request.headers['User-Agent'] ==
                    KitsuHttpClient.defaultUserAgent &&
                !request.headers.keys.any((key) =>
                    key.toLowerCase() == 'authorization' ||
                    key.toLowerCase() == 'cookie')),
            isTrue);
      });
    }

    test('returns null for an unknown site', () async {
      final adapter = _ProbeAdapter((_) => null);
      final dio = Dio()..httpClientAdapter = adapter;
      expect(await probeBooruEngineForUrl('custom.example.test', dio: dio),
          isNull);
      expect(adapter.requests, hasLength(4));
    });

    test('known sites return without using the injected network client',
        () async {
      final adapter = _ProbeAdapter((_) => null);
      final dio = Dio()..httpClientAdapter = adapter;
      expect(await probeBooruEngineForUrl('rule34.xxx', dio: dio),
          BooruApiType.gelbooruV2);
      expect(adapter.requests, isEmpty);
    });
  });
}
