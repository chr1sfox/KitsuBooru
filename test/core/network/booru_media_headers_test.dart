import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/network/booru_media_headers.dart';
import 'package:kitsu/core/network/kitsu_http_client.dart';

void main() {
  test('Sankaku CDN uses app referer while same-host requests keep origin', () {
    expect(buildMediaRequestHeaders(apiType: BooruApiType.sankaku)['Referer'],
        'https://sankaku.app/');
    for (final host in [
      'chan.sankakucomplex.com',
      'beta.sankakucomplex.com',
      'sankakucomplex.com',
      'www.sankakucomplex.com',
      'sankakuapi.com',
      'capi-v2.sankakucomplex.com',
    ]) {
      for (final media in [
        'https://v.sankakucomplex.com/image.jpg',
        'https://s.sankakucomplex.com/image.jpg',
        null,
      ]) {
        expect(
            buildMediaRequestHeaders(
                apiType: BooruApiType.sankaku,
                baseUrl: 'https://$host',
                mediaUrl: media)['Referer'],
            'https://sankaku.app/');
      }
      expect(
          buildMediaRequestHeaders(
              apiType: BooruApiType.sankaku,
              baseUrl: 'https://$host',
              mediaUrl: 'https://$host/favicon.ico')['Referer'],
          'https://$host/');
    }
  });

  test('all engines emit only public headers, including foreign CDN media', () {
    for (final apiType in BooruApiType.values) {
      final headers = buildMediaRequestHeaders(
          apiType: apiType,
          baseUrl:
              'https://synthetic-user:SYNTHETIC_SECRET@site.example.test/private?api_key=SYNTHETIC_SECRET',
          mediaUrl:
              'https://foreign.example.test/media?token=SYNTHETIC_SECRET');
      expect(headers.keys.map((k) => k.toLowerCase()).toSet(),
          {'user-agent', 'referer'});
      expect(headers['Referer'], 'https://site.example.test/');
      expect(
          headers['User-Agent'],
          switch (apiType) {
            BooruApiType.zerochan => KitsuHttpClient.zerochanUserAgent,
            BooruApiType.e621 => KitsuHttpClient.e621UserAgent,
            _ => KitsuHttpClient.defaultUserAgent,
          });
      expect(headers['User-Agent'], isNot(contains('Mozilla/5.0')));
      expect(headers['User-Agent'], isNot(contains('Chrome/')));
      expect(headers.toString(), isNot(contains('SYNTHETIC_SECRET')));
    }
  });

  test('media headers use a clean origin and never forward URL secrets', () {
    final headers = buildMediaRequestHeaders(
        apiType: BooruApiType.gelbooru,
        baseUrl: 'https://user:secret@example.com/path?api_key=secret',
        mediaUrl: 'https://cdn.example/a?token=secret');
    expect(headers['Referer'], 'https://example.com/');
    expect(headers['User-Agent'], isNotEmpty);
    expect(headers.toString(), isNot(contains('secret')));
    expect(headers.keys, containsAll(['User-Agent', 'Referer']));
    expect(headers.length, 2);
  });

  test('Zerochan CDN headers use a public non-mobile identity and www origin',
      () {
    for (final host in ['s1', 's3', 's4', 'static']) {
      final headers = buildMediaRequestHeaders(
        apiType: BooruApiType.zerochan,
        baseUrl: 'https://zerochan.net',
        mediaUrl: 'https://$host.zerochan.net/synthetic.jpg',
      );
      expect(headers, {
        'User-Agent': 'Kitsu/1.0 - KitsuClient',
        'Referer': 'https://www.zerochan.net/',
      });
    }
  });

  test('e621 and e926 CDN headers retain the site origin without account data',
      () {
    for (final host in ['e621.net', 'e926.net']) {
      final headers = buildMediaRequestHeaders(
        apiType: BooruApiType.e621,
        baseUrl: 'https://$host/path?api_key=synthetic-secret',
        mediaUrl: 'https://static1.$host/data/synthetic.jpg',
      );
      expect(headers, {
        'User-Agent': 'Kitsu/1.0 (KitsuClient)',
        'Referer': 'https://$host/',
      });
    }
  });

  test('Gelbooru and Gelbooru V2 strip api. prefix from CDN Referer origin',
      () {
    for (final caseData in [
      (
        type: BooruApiType.gelbooru,
        base: 'https://api.gelbooru.com',
        media: 'https://img3.gelbooru.com/images/synthetic.jpg',
        expected: 'https://gelbooru.com/',
      ),
      (
        type: BooruApiType.gelbooruV2,
        base: 'https://api.rule34.xxx',
        media: 'https://wimg.rule34.xxx/images/synthetic.jpg',
        expected: 'https://rule34.xxx/',
      ),
    ]) {
      final headers = buildMediaRequestHeaders(
        apiType: caseData.type,
        baseUrl: caseData.base,
        mediaUrl: caseData.media,
      );
      expect(headers['Referer'], caseData.expected);
    }
  });
}
