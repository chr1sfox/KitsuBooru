import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/core/security/site_web_session_store.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/booru_adapters/gelbooru/gelbooru.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _WebSessions extends SiteWebSessionStore {
  final sessions = <String, SiteWebSession>{};
  @override
  Future<SiteWebSession?> readSession(String host) async => sessions[host];
}

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

ResponseBody _textResponse(String body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    body,
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>['text/plain; charset=utf-8'],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const webChannel = MethodChannel('com.kitsubooru.kitsu/site_verification');
  const rule34Site = BooruSiteContext(
      serverId: 1,
      profileId: 1,
      apiType: BooruApiType.gelbooruV2,
      baseUrl: 'https://rule34.xxx',
      authType: AuthType.anonymous);

  test(
      'verification retry re-reads secure session and accepts footer Turnstile',
      () async {
    final sessions = _WebSessions();
    final http = _RecordingAdapter((options) async {
      if (options.headers['Cookie'] != 'synthetic_clearance=fresh') {
        return _textResponse('<title>Just a moment</title>', statusCode: 403);
      }
      return _textResponse('<ul id="tag-sidebar">'
          '<li class="tag-type-artist"><a href="?tags=synthetic_artist">synthetic artist</a></li></ul>'
          '<div id="stats">Rating: Explicit</div>'
          '<footer><div class="cf-turnstile"></div>'
          '<iframe src="https://challenges.cloudflare.com/"></iframe></footer>');
    });
    final dio =
        KitsuHttpClient.createDio(httpClientAdapter: http, maxRetries: 0);
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
        siteContext: rule34Site, dio: dio, siteWebSessionStore: sessions);
    await adapter.fetchPostTagCategories('42', ['synthetic_artist'],
        background: true);
    expect(adapter.needsHtmlVerification, isTrue);
    sessions.sessions['rule34.xxx'] = const SiteWebSession(
        cookie: 'synthetic_clearance=fresh',
        userAgent: 'Synthetic exact WebView/42');
    adapter.clearHtmlVerificationCooldown();
    expect(await adapter.fetchPostTagCategories('42', ['synthetic_artist']),
        {'synthetic_artist': TagCategory.artist});
    expect(http.requests, hasLength(2));
    expect(
        http.requests.last.headers['User-Agent'], 'Synthetic exact WebView/42');
    expect(adapter.needsHtmlVerification, isFalse);
    expect(adapter.htmlRatingForPost('42'), PostRating.explicit);
  });

  test('public HTML uses cached OS WebView UA and browser accept headers',
      () async {
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(webChannel, (call) async {
      expect(call.method, 'getDefaultUserAgent');
      calls++;
      return 'Synthetic Android OS WebView/42';
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(webChannel, null));
    final http = _RecordingAdapter((options) async => _textResponse(
        '<ul id="tag-sidebar"><li class="tag-type-general tag"><a href="?page=wiki">?</a>'
        '<a href="?page=post&amp;s=list&amp;tags=tag_${options.queryParameters['id']}">tag</a>'
        '<span class="tag-count">123</span></li></ul>'));
    final dio =
        KitsuHttpClient.createDio(httpClientAdapter: http, maxRetries: 0);
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(siteContext: rule34Site, dio: dio);
    for (final id in ['42', '43']) {
      expect(await adapter.fetchPostTagCategories(id, ['tag_$id']),
          {'tag_$id': TagCategory.general});
      expect(http.requests.last.headers['User-Agent'],
          'Synthetic Android OS WebView/42');
      expect(http.requests.last.headers['Accept'],
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8');
      expect(http.requests.last.headers['Accept-Language'], 'en-US,en;q=0.9');
    }
    expect(calls, 1);
  });

  for (final redirect in [false, true]) {
    test('one HTML page parses 160 sidebar tags (bare/www redirect: $redirect)',
        () async {
      final sessions = _WebSessions();
      sessions.sessions['rule34.xxx'] = const SiteWebSession(
          cookie: 'synthetic_clearance=verified',
          userAgent: 'Synthetic stored WebView/42');
      const types = ['artist', 'character', 'copyright', 'general', 'metadata'];
      final http = _RecordingAdapter((options) async {
        if (redirect && options.uri.host == 'rule34.xxx') {
          return ResponseBody.fromString('', 302, headers: {
            'location': [
              'https://www.rule34.xxx/index.php?page=post&s=view&id=42'
            ]
          });
        }
        return _textResponse(
            '<ul id="tag-sidebar">${List.generate(160, (i) => '<li class="tag-type-${types[i % 5]} tag"><a href="?page=wiki&amp;s=show&amp;title=tag_$i">?</a>'
                '<a href="?page=post&amp;s=list&amp;tags=tag_$i">tag $i</a>'
                '<span class="tag-count">999</span></li>').join()}</ul>');
      });
      final dio =
          KitsuHttpClient.createDio(httpClientAdapter: http, maxRetries: 0);
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(
          siteContext: rule34Site, dio: dio, siteWebSessionStore: sessions);
      final result = await adapter.fetchPostTagCategories(
          '42', List.generate(160, (i) => 'tag_$i'));
      expect(result, hasLength(160));
      expect(result['tag_0'], TagCategory.artist);
      expect(result['tag_4'], TagCategory.meta);
      expect(result['tag_159'], TagCategory.meta);
      expect(http.requests, hasLength(redirect ? 2 : 1)); // Zero DAPI.
      for (final request in http.requests) {
        expect(request.headers['User-Agent'], 'Synthetic stored WebView/42');
        expect(request.headers['Cookie'], 'synthetic_clearance=verified');
      }
    });
  }

  for (final location in [
    'https://foreign.example.test/index.php?page=post&s=view&id=42',
    'https://rule34.xxx.evil.test/index.php?page=post&s=view&id=42',
    'https://cdn.rule34.xxx/index.php?page=post&s=view&id=42',
    'http://www.rule34.xxx/index.php?page=post&s=view&id=42',
    'https://user@www.rule34.xxx/index.php?page=post&s=view&id=42',
    'https://www.rule34.xxx:8443/index.php?page=post&s=view&id=42',
  ]) {
    test('HTML refuses unsafe redirect $location', () async {
      final http = _RecordingAdapter(
          (_) async => ResponseBody.fromString('', 302, headers: {
                'location': [location]
              }));
      final dio =
          KitsuHttpClient.createDio(httpClientAdapter: http, maxRetries: 0);
      addTearDown(dio.close);
      await GelbooruAdapter(siteContext: rule34Site, dio: dio)
          .fetchPostTagCategories('42', ['tag'], background: true);
      expect(http.requests, hasLength(1));
    });
  }

  test('HTML follows at most two same-site redirects', () async {
    final http = _RecordingAdapter(
        (options) async => ResponseBody.fromString('', 302, headers: {
              'location': [
                'https://${options.uri.host == 'rule34.xxx' ? 'www.rule34.xxx' : 'rule34.xxx'}/index.php?page=post&s=view&id=42'
              ]
            }));
    final dio =
        KitsuHttpClient.createDio(httpClientAdapter: http, maxRetries: 0);
    addTearDown(dio.close);
    await GelbooruAdapter(siteContext: rule34Site, dio: dio)
        .fetchPostTagCategories('42', ['tag'], background: true);
    expect(http.requests, hasLength(3));
  });

  test('UA-only session omits Cookie and HTML never receives profile API keys',
      () async {
    const site = BooruSiteContext(
        serverId: 1,
        profileId: 1,
        apiType: BooruApiType.gelbooruV2,
        baseUrl: 'https://rule34.xxx',
        authType: AuthType.apiKey);
    final sessions = _WebSessions();
    sessions.sessions['rule34.xxx'] =
        const SiteWebSession(cookie: '', userAgent: 'Synthetic UA-only/42');
    final http = _RecordingAdapter((options) async =>
        options.queryParameters['page'] == 'post'
            ? _textResponse(
                '<li class="tag-type-general"><a href="?tags=tag">tag</a></li>')
            : _jsonResponse([]));
    final dio = createScopedDioForSite(
        siteContext: site,
        credentials:
            const ProfileCredentials(apiKey: 'synthetic-api-key', login: '123'),
        httpClientAdapter: http);
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
        siteContext: site, dio: dio, siteWebSessionStore: sessions);
    await adapter.fetchPostTagCategories('42', ['tag']);
    final html = http.requests.single;
    expect(html.headers['User-Agent'], 'Synthetic UA-only/42');
    expect(html.headers.containsKey('Cookie'), isFalse);
    expect(html.uri.queryParameters.containsKey('api_key'), isFalse);
    expect(html.uri.queryParameters.containsKey('user_id'), isFalse);
    await dio.get<dynamic>('https://api.rule34.xxx/index.php',
        queryParameters: {'page': 'dapi', 's': 'post'});
    expect(
        http.requests.last.uri.queryParameters['api_key'], 'synthetic-api-key');
    expect(http.requests.last.uri.queryParameters['user_id'], '123');
  });

  test(
      'WebView cookie and exact UA augment only HTTPS HTML origin after scoped auth',
      () async {
    final sessions = _WebSessions();
    sessions.sessions['rule34.xxx'] = const SiteWebSession(
        cookie: 'synthetic_clearance=verified; duplicate=new',
        userAgent: 'Synthetic browser/42');
    final http = _RecordingAdapter((options) async {
      if (options.queryParameters['page'] == 'post') {
        return _textResponse(
            '<li class="tag-type-artist"><a href="?tags=artist">artist</a></li>');
      }
      return _jsonResponse([]);
    });
    const site = BooruSiteContext(
        serverId: 1,
        profileId: 1,
        apiType: BooruApiType.gelbooruV2,
        baseUrl: 'https://rule34.xxx',
        authType: AuthType.cookie);
    final dio = createScopedDioForSite(
        siteContext: site,
        credentials:
            const ProfileCredentials(cookie: 'existing=value; duplicate=old'),
        httpClientAdapter: http);
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
        siteContext: site, dio: dio, siteWebSessionStore: sessions);
    await adapter.fetchPostTagCategories('42', ['artist']);
    final html = http.requests.single;
    expect(html.headers['Cookie'],
        'existing=value; duplicate=new; synthetic_clearance=verified');
    expect(html.headers['User-Agent'], 'Synthetic browser/42');
    expect(html.followRedirects, isFalse);
    for (final url in [
      'https://api.rule34.xxx/index.php?page=dapi&s=post',
      'https://cdn.rule34.xxx/index.php?page=post&s=view&id=42',
      'https://rule34.xxx.evil.test/index.php?page=post&s=view&id=42',
      'https://rule34.xxx/autocomplete.php'
    ]) {
      await dio.get<dynamic>(url);
      final request = http.requests.last;
      expect(request.headers.values.join(' '),
          isNot(contains('synthetic_clearance')));
      expect(request.headers['User-Agent'], KitsuHttpClient.defaultUserAgent);
    }
    await expectLater(
        dio.get<dynamic>('http://rule34.xxx/index.php?page=post&s=view&id=42'),
        throwsA(isA<DioException>()));
  });

  test('HTML redirects never forward the verification session', () async {
    final sessions = _WebSessions();
    sessions.sessions['rule34.xxx'] = const SiteWebSession(
        cookie: 'synthetic_clearance=verified',
        userAgent: 'Synthetic browser/42');
    final http = _RecordingAdapter(
        (options) async => ResponseBody.fromString('', 302, headers: {
              'location': ['https://foreign.example.test/steal']
            }));
    final dio =
        KitsuHttpClient.createDio(httpClientAdapter: http, maxRetries: 0);
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
        siteContext: rule34Site, dio: dio, siteWebSessionStore: sessions);
    await adapter.fetchPostTagCategories('42', ['artist'], background: true);
    expect(http.requests, hasLength(1));
    expect(http.requests.single.uri.host, 'rule34.xxx');
  });

  for (final block in ['403', '503', 'cf-header', 'challenge']) {
    test(
        '$block requires manual verification; reset retries one HTML request with rating',
        () async {
      var verified = false;
      final http = _RecordingAdapter((options) async {
        if (options.queryParameters['page'] != 'post') {
          return _textResponse('limited', statusCode: 429);
        }
        if (!verified) {
          return ResponseBody.fromString(
              '<html>Just a moment <div id="cf-chl-test"></div></html>',
              int.tryParse(block) ?? 200,
              headers: {
                if (block == 'cf-header') 'cf-mitigated': ['challenge']
              });
        }
        return _textResponse(
            '<li class="tag-type-artist"><a href="?tags=artist">artist</a></li>'
            '<h5>Statistics</h5><ul><li>Rating: <span>Explicit</span></li></ul>');
      });
      final dio =
          KitsuHttpClient.createDio(httpClientAdapter: http, maxRetries: 0);
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(siteContext: rule34Site, dio: dio);
      await expectLater(adapter.fetchPostTagCategories('42', ['artist']),
          throwsA(isA<KitsuNetworkException>()));
      expect(adapter.needsHtmlVerification, isTrue);
      expect(adapter.isMetadataRateLimited, isTrue);
      expect(adapter.htmlVerificationBaseUrl, 'https://rule34.xxx');
      final count = http.requests.length;
      await adapter.fetchPostTagCategories('43', ['artist'], background: true);
      expect(http.requests, hasLength(count));
      verified = true;
      adapter.clearHtmlVerificationCooldown();
      expect(adapter.isMetadataRateLimited, isFalse);
      expect(await adapter.fetchPostTagCategories('42', ['artist']),
          {'artist': TagCategory.artist});
      expect(http.requests, hasLength(count + 1));
      expect(adapter.needsHtmlVerification, isFalse);
      expect(adapter.htmlRatingForPost('42'), PostRating.explicit);
    });
  }

  for (final name in [
    'Safe',
    'General',
    'Sensitive',
    'Questionable',
    'Explicit'
  ]) {
    test('HTML Statistics rating $name is parsed without trusting user text',
        () async {
      final http = _RecordingAdapter((options) async =>
          _textResponse('<div>Rating: Explicit</div><h5>Statistics</h5>'
              '<ul><li>Rating: $name</li></ul>'
              '<li class="tag-type-general"><a href="?tags=tag">tag</a></li>'));
      final dio = Dio()..httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(siteContext: rule34Site, dio: dio);
      await adapter.fetchPostTagCategories('42', ['tag']);
      expect(adapter.htmlRatingForPost('42'),
          PostRating.fromName(name.toLowerCase()));
    });
  }

  for (final partial in [false, true]) {
    test('single-tag 429 preserves partial=$partial and cools down for 60s',
        () async {
      var now = DateTime.utc(2026, 12, 11);
      var limited = true;
      final tags = List.generate(15, (i) => 'tag_$i');
      final http = _RecordingAdapter((options) async {
        final name = options.queryParameters['name'] as String;
        if (limited && (!partial || name == 'tag_7')) {
          return _textResponse('limited', statusCode: 429);
        }
        return _textResponse('<tags><tag name="$name" type="1"/></tags>');
      });
      final dio = Dio()..httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(
          siteContext: rule34Site,
          dio: dio,
          now: () => now,
          singleTagBatchDelay: Duration.zero);
      if (partial) {
        final result = await adapter.fetchTagCategories(tags);
        expect(result, {
          for (final tag in tags.take(9))
            if (tag != 'tag_7') tag: TagCategory.artist
        });
      } else {
        await expectLater(
            adapter.fetchTagCategories(tags),
            throwsA(isA<KitsuNetworkException>()
                .having((e) => e.code, 'code', NetworkErrorCode.rateLimited)));
      }
      final requests = http.requests.length;
      expect(requests, partial ? 9 : 3);
      limited = false;
      now = now.add(const Duration(seconds: 59));
      final warm = await adapter.fetchTagCategories(tags);
      expect(warm, hasLength(partial ? 8 : 0));
      expect(http.requests, hasLength(requests));
      now = now.add(const Duration(seconds: 1));
      expect(await adapter.fetchTagCategories(tags), hasLength(15));
      expect(http.requests, hasLength(requests + (partial ? 7 : 15)));
    });
  }

  test('single-tag batches wait 80ms between batches', () async {
    final delays = <Duration>[];
    final http = _RecordingAdapter((options) async => _textResponse(
        '<tags><tag name="${options.queryParameters['name']}" type="0"/></tags>'));
    final dio = Dio()..httpClientAdapter = http;
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
        siteContext: rule34Site,
        dio: dio,
        delay: (duration) async {
          expect(http.requests.length % 3, 0);
          delays.add(duration);
        });
    expect(await adapter.fetchTagCategories(List.generate(8, (i) => 'tag_$i')),
        hasLength(8));
    expect(delays, List.filled(2, const Duration(milliseconds: 80)));
  });

  for (final firstResponse in [
    '<response success="false" reason="synthetic auth error"/>',
    '<tags/>',
    '<tags><tag name="retry_tag"/></tags>',
    '<tags><tag name="retry_tag" type="99"/></tags>',
    '',
    'Missing authentication',
    '{"success":false}',
  ]) {
    test('single-tag misses remain retryable after $firstResponse', () async {
      var first = true;
      final http = _RecordingAdapter((_) async {
        final response = first
            ? firstResponse
            : "<tags><tag name='retry_tag' type='4'/></tags>";
        first = false;
        return _textResponse(response);
      });
      final dio = Dio()..httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(siteContext: rule34Site, dio: dio);
      expect(await adapter.fetchTagCategories(['retry_tag']), isEmpty);
      expect(await adapter.fetchTagCategories(['retry_tag']),
          {'retry_tag': TagCategory.character});
      expect(http.requests, hasLength(2));
    });
  }

  for (final body in <Object>[
    [
      {'name': 'ARTIST&amp;NAME', 'type': 1}
    ],
    {
      'tag': {'name': 'ARTIST&amp;NAME', 'type': '1'}
    },
    {
      'tag': [
        {'name': 'ARTIST&amp;NAME', 'type': 1}
      ]
    },
  ]) {
    for (final plain in [false, true]) {
      test('single-tag JSON fallback parses $body (plain: $plain)', () async {
        final http = _RecordingAdapter((_) async =>
            plain ? _textResponse(jsonEncode(body)) : _jsonResponse(body));
        final dio = Dio()..httpClientAdapter = http;
        addTearDown(dio.close);
        final adapter = GelbooruAdapter(siteContext: rule34Site, dio: dio);
        expect(await adapter.fetchTagCategories(['Artist&Name']),
            {'Artist&Name': TagCategory.artist});
        await adapter.fetchTagCategories(['artist&name']);
        expect(http.requests, hasLength(1));
      });
    }
  }

  for (final background in [false, true]) {
    test(
        'partial HTML resolves remaining requested tags (background: $background)',
        () async {
      final http = _RecordingAdapter((options) async => _textResponse(
          options.queryParameters['page'] == 'post'
              ? '<li class="tag-type-artist"><a>known_artist</a></li>'
              : '<tags><tag name="missing_character" type="4"/></tags>'));
      final dio = Dio()..httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(siteContext: rule34Site, dio: dio);
      expect(
          await adapter.fetchPostTagCategories(
              '42', ['known_artist', 'missing_character'],
              background: background),
          {
            'known_artist': TagCategory.artist,
            if (!background) 'missing_character': TagCategory.character,
          });
      expect(http.requests, hasLength(background ? 1 : 2));
    });
  }

  test('XML batch auth failure stays retryable', () async {
    var failed = true;
    final http = _RecordingAdapter((_) async => _textResponse(failed
        ? '<response success="false" reason="synthetic auth error"/>'
        : "<tags><tag name='artist' type='1'/></tags>"));
    final dio = Dio()..httpClientAdapter = http;
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
        siteContext: const BooruSiteContext(
            serverId: 1,
            profileId: 1,
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://custom.example.test',
            authType: AuthType.anonymous),
        dio: dio);
    expect(await adapter.fetchTagCategories(['artist']), isEmpty);
    failed = false;
    expect(await adapter.fetchTagCategories(['artist']),
        {'artist': TagCategory.artist});
    expect(http.requests, hasLength(2));
  });

  for (final background in [false, true]) {
    test(
        'ignored XML names probe retains matched tags (background: $background)',
        () async {
      final http = _RecordingAdapter((options) async => _textResponse(options
              .queryParameters
              .containsKey('names')
          ? '<tags><tag name="artist" type="1"/>'
              '${List.generate(25, (i) => '<tag name="unrelated_$i" type="0"/>').join()}'
              '</tags>'
          : '<tags><tag name="character" type="4"/></tags>'));
      final dio = Dio()..httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(
          siteContext: const BooruSiteContext(
              serverId: 1,
              profileId: 1,
              apiType: BooruApiType.gelbooruV2,
              baseUrl: 'https://custom.example.test',
              authType: AuthType.anonymous),
          dio: dio);
      expect(
          await adapter.fetchTagCategories(['artist', 'character'],
              background: background),
          {
            'artist': TagCategory.artist,
            if (!background) 'character': TagCategory.character,
          });
      expect(http.requests, hasLength(background ? 1 : 2));
      expect(await adapter.fetchTagCategories(['artist']),
          {'artist': TagCategory.artist});
      expect(http.requests, hasLength(background ? 1 : 2));
    });
  }

  for (final host in ['rule34.xxx', 'www.rule34.xxx', 'api.rule34.xxx']) {
    test('Rule34 $host uses canonical web/API hosts and exact scoped auth',
        () async {
      final site = BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: BooruApiType.gelbooruV2,
          baseUrl: 'https://$host',
          authType: AuthType.apiKey);
      final config = GelbooruAdapter.buildAuthConfig(site,
          const ProfileCredentials(login: '123', apiKey: 'synthetic-key'));
      final http = _RecordingAdapter((options) async {
        expect(
            options.uri.host,
            options.queryParameters['page'] == 'post'
                ? 'rule34.xxx'
                : 'api.rule34.xxx');
        if (options.queryParameters['page'] == 'post') {
          expect(options.headers['Referer'], 'https://rule34.xxx/');
          return _textResponse('<html>synthetic challenge</html>');
        }
        expect(options.queryParameters['api_key'], 'synthetic-key');
        expect(options.queryParameters['user_id'], '123');
        expect(options.headers['Cookie'], isNull);
        return _textResponse("<tags><tag name='artist' type='1'/></tags>");
      });
      final dio = KitsuHttpClient.createDio(
          authConfig: config, httpClientAdapter: http);
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(siteContext: site, dio: dio);
      expect(adapter.buildPostPageUrl('42'),
          'https://rule34.xxx/index.php?page=post&s=view&id=42');
      expect(await adapter.fetchPostTagCategories('42', ['artist']),
          {'artist': TagCategory.artist});
      expect(config.isHostAllowed('ac.rule34.xxx'), isFalse);
      expect(config.isHostAllowed('foreign.example.test'), isFalse);
      expect(http.requests, hasLength(2));
    });
  }

  const sidebar = '''
  <ul id="tag-sidebar">
    <li class="tag-type-artist tag"><a href="index.php?page=wiki&amp;s=list&amp;search=artist">?</a>
      <a href="index.php?page=post&amp;s=list&amp;tags=Artist%27s_Name">Artist&#39;s Name</a> <span>12</span></li>
    <li class='tag tag-type-character'><a href='index.php?page=post&amp;s=list&amp;tags=Fox%26Friend'>Fox&amp;Friend</a></li>
    <li class="tag-type-copyright"><a>Test Series</a></li>
    <li class="tag-type-general"><a href="index.php?page=post&amp;s=list&amp;tags=blue_eyes">blue eyes</a></li>
    <li class="tag-type-metadata"><a>High Resolution</a></li>
    <li class="tag-type-meta"><a>PNG</a></li>
    <li class="tag-type-artist"><a>Extra&#95;Artist</a></li>
    <li class="tag-type-unrecognized"><a>unrelated</a></li>
  </ul>''';
  const sidebarCategories = {
    "artist's_name": TagCategory.artist,
    'fox&friend': TagCategory.character,
    'test_series': TagCategory.copyright,
    'blue_eyes': TagCategory.general,
    'high_resolution': TagCategory.meta,
    'png': TagCategory.meta,
    'extra_artist': TagCategory.artist,
  };

  test(
      'https://safebooru.org extracts all sidebar categories in one HTML request',
      () async {
    const site = BooruSiteContext(
        serverId: 1,
        profileId: 1,
        apiType: BooruApiType.gelbooru,
        baseUrl: 'https://safebooru.org',
        authType: AuthType.anonymous);
    final http = _RecordingAdapter((options) async {
      expect(options.uri.host, 'safebooru.org');
      expect(options.path, 'https://safebooru.org/index.php');
      expect(
          options.queryParameters, {'page': 'post', 's': 'view', 'id': '42'});
      expect(options.headers['Accept'],
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8');
      expect(options.headers['Referer'], 'https://safebooru.org/');
      return _textResponse(sidebar);
    });
    final dio = Dio()..httpClientAdapter = http;
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(siteContext: site, dio: dio);
    expect(await adapter.fetchPostTagCategories('42', ["artist's_name"]),
        sidebarCategories);
    expect(http.requests, hasLength(1));
    // Tags not requested originally were cached from the same sidebar.
    expect(await adapter.fetchTagCategories(sidebarCategories.keys.toList()),
        sidebarCategories);
    expect(http.requests, hasLength(1));
  });

  for (final background in [false, true]) {
    test('Rule34 uses one post HTML request first (background: $background)',
        () async {
      const site = BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: BooruApiType.gelbooruV2,
          baseUrl: 'https://rule34.xxx',
          authType: AuthType.apiKey);
      final http = _RecordingAdapter((options) async {
        expect(options.uri.host, 'rule34.xxx');
        expect(
            options.queryParameters, {'page': 'post', 's': 'view', 'id': '42'});
        expect(options.headers['Referer'], 'https://rule34.xxx/');
        return _textResponse(sidebar);
      });
      final dio = Dio()..httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(siteContext: site, dio: dio);
      final result = await adapter.fetchPostTagCategories(
          '42', sidebarCategories.keys.toList(),
          background: background);
      expect(http.requests, hasLength(1));
      expect(result, sidebarCategories);
    });
  }

  for (final status in [403, 503, 200]) {
    test(
        'Rule34 HTML $status cooldown skips HTML and resolves 100 tags at three concurrent requests',
        () async {
      var now = DateTime.utc(2026, 12, 11);
      var active = 0;
      var peak = 0;
      final http = _RecordingAdapter((options) async {
        if (options.queryParameters['page'] == 'post') {
          expect(options.uri.host, 'rule34.xxx');
          return _textResponse('<html>Synthetic challenge</html>',
              statusCode: status);
        }
        expect(options.uri.host, 'api.rule34.xxx');
        expect(options.queryParameters.containsKey('names'), isFalse);
        expect(options.headers.containsKey('Referer'), isFalse);
        active++;
        if (active > peak) peak = active;
        await Future<void>.delayed(const Duration(milliseconds: 1));
        active--;
        final name = options.queryParameters['name'];
        return _textResponse('<tags><tag name="$name" type="1"/></tags>');
      });
      final dio = Dio()..httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(
          siteContext: const BooruSiteContext(
              serverId: 1,
              profileId: 1,
              apiType: BooruApiType.gelbooruV2,
              baseUrl: 'https://rule34.xxx',
              authType: AuthType.anonymous),
          dio: dio,
          singleTagBatchDelay: Duration.zero,
          now: () => now);
      final tags = List.generate(100, (i) => 'synthetic_tag_$i');
      expect(await adapter.fetchPostTagCategories('42', tags),
          {for (final tag in tags) tag: TagCategory.artist});
      expect(peak, 3);
      expect(http.requests, hasLength(101));
      expect(await adapter.fetchPostTagCategories('43', ['next_tag']),
          {'next_tag': TagCategory.artist});
      expect(http.requests, hasLength(102));
      expect(http.requests.last.uri.host, 'api.rule34.xxx');

      // Swiping during the cooldown never starts a single-tag DAPI burst.
      expect(
          await adapter.fetchPostTagCategories('44', ['background_tag'],
              background: true),
          isEmpty);
      expect(
          await adapter.fetchTagCategories(['no_post_tag'], background: true),
          isEmpty);
      expect(http.requests, hasLength(102));
      // Categories resolved on earlier posts are available without requests.
      expect(await adapter.fetchPostTagCategories('45', tags, background: true),
          hasLength(100));
      expect(http.requests, hasLength(102));

      now = now.add(const Duration(minutes: 5));
      await adapter.fetchPostTagCategories('46', ['retry_html'],
          background: true);
      expect(http.requests, hasLength(103));
      expect(http.requests.last.queryParameters['page'], 'post');
    });
  }

  for (final cancel in [false, true]) {
    test(
        'single-tag ${cancel ? 'cancellation' : '429'} stops further batches and preserves resolved cache',
        () async {
      final token = CancelToken();
      final http = _RecordingAdapter((options) async {
        final name = options.queryParameters['name'] as String;
        await Future<void>.delayed(const Duration(milliseconds: 1));
        if (name == 'tag_7') {
          if (cancel) {
            token.cancel();
          } else {
            return _textResponse('limited', statusCode: 429);
          }
        }
        return _textResponse('<tags><tag name="$name" type="0"/></tags>');
      });
      final dio = Dio()..httpClientAdapter = http;
      addTearDown(dio.close);
      final adapter = GelbooruAdapter(
          siteContext: const BooruSiteContext(
              serverId: 1,
              profileId: 1,
              apiType: BooruApiType.gelbooruV2,
              baseUrl: 'https://rule34.xxx',
              authType: AuthType.anonymous),
          dio: dio);
      final load = adapter.fetchTagCategories(
          List.generate(40, (i) => 'tag_$i'),
          cancelToken: token);
      final result = await load;
      expect(result.keys, containsAll(List.generate(6, (i) => 'tag_$i')));
      expect(http.requests, hasLength(9));
      expect(
          await adapter.fetchTagCategories(List.generate(5, (i) => 'tag_$i'),
              background: true),
          {for (var i = 0; i < 5; i++) 'tag_$i': TagCategory.general});
      expect(http.requests, hasLength(9));
    });
  }

  test('HTML falls back to clean tag text with malformed or absent tags query',
      () async {
    final http = _RecordingAdapter((_) async => _textResponse('''
      <li class="tag-type-artist">
        <a href="index.php?page=wiki&amp;search=decoy">Wiki title</a>
        <a href="/account/profile">Account</a>
        <a href="/wiki/title">Another wiki title</a>
        <a href="index.php?tags=+ignored">+</a><a>-</a><a>?</a><a>12345</a>
        <a href="http://[invalid">Artist&#039;s <span>Name</span></a>
      </li>
      <li class="tag-type-character"><a href="index.php?tags=%FF">Hero&#x27;s Name</a></li>
      <li class="tag-type-copyright"><a href="/search">Series&#39;s Name</a></li>
      <li class="tag-type-general"><a href="index.php?page=post&amp;s=list&amp;tags=unencoded name">unencoded name</a></li>
      <li class="tag-type-general"><a href="index.php?page=post&amp;s=list&amp;tags=wiki">wiki</a></li>
      '''));
    final dio = Dio()..httpClientAdapter = http;
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
        siteContext: const BooruSiteContext(
            serverId: 1,
            profileId: 1,
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://rule34.xxx',
            authType: AuthType.anonymous),
        dio: dio);
    expect(await adapter.fetchPostTagCategories('42', ["artist's_name"]), {
      "artist's_name": TagCategory.artist,
      "hero's_name": TagCategory.character,
      "series's_name": TagCategory.copyright,
      'unencoded_name': TagCategory.general,
      'wiki': TagCategory.general,
    });
    expect(http.requests, hasLength(1));
  });

  test('single-tag XML decodes decimal and hex apostrophes', () async {
    final entities = {
      "decimal's": '&#039;',
      "short's": '&#39;',
      "hex's": '&#x27;'
    };
    final http = _RecordingAdapter((options) async {
      final name = options.queryParameters['name'] as String;
      final encoded = name.replaceAll("'", entities[name]!);
      return _textResponse('<tags><tag name="$encoded" type="4"/></tags>');
    });
    final dio = Dio()..httpClientAdapter = http;
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
        siteContext: const BooruSiteContext(
            serverId: 1,
            profileId: 1,
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://rule34.xxx',
            authType: AuthType.anonymous),
        dio: dio);
    expect(await adapter.fetchTagCategories(entities.keys.toList()),
        {for (final name in entities.keys) name: TagCategory.character});
    expect(http.requests, hasLength(3));
  });

  test('unknown classic server probes JSON once then learns HTML post lookup',
      () async {
    final http = _RecordingAdapter((options) async {
      return _textResponse(options.queryParameters['page'] == 'dapi'
          ? '<tags><tag name="unrelated" type="0"/></tags>'
          : sidebar);
    });
    final adapter = GelbooruAdapter(
        siteContext: const BooruSiteContext(
            serverId: 1,
            profileId: 1,
            apiType: BooruApiType.gelbooru,
            baseUrl: 'https://classic.example.test',
            authType: AuthType.anonymous),
        dio: Dio()..httpClientAdapter = http);
    expect(await adapter.fetchPostTagCategories('42', ['blue_eyes']),
        sidebarCategories);
    expect(http.requests, hasLength(2));
    expect(http.requests.first.queryParameters['names'], 'blue_eyes');
    expect(http.requests.last.queryParameters['page'], 'post');
    await adapter.fetchPostTagCategories('43', ['uncached'], background: true);
    expect(http.requests, hasLength(3));
    expect(http.requests.last.queryParameters['id'], '43');
  });

  test(
      'background XML probe never launches HTML or single-tag fallback requests',
      () async {
    final http = _RecordingAdapter((options) async => _textResponse(
        options.queryParameters['page'] == 'dapi'
            ? '<tags><tag name="unrelated" type="0"/></tags>'
            : sidebar));
    final adapter = GelbooruAdapter(
        siteContext: const BooruSiteContext(
            serverId: 1,
            profileId: 1,
            apiType: BooruApiType.gelbooru,
            baseUrl: 'https://classic.example.test',
            authType: AuthType.anonymous),
        dio: Dio()..httpClientAdapter = http);
    expect(
        await adapter.fetchPostTagCategories('42', ['blue_eyes'],
            background: true),
        isEmpty);
    expect(http.requests, hasLength(1));
    expect(await adapter.fetchPostTagCategories('42', ['blue_eyes']),
        sidebarCategories);
    expect(http.requests, hasLength(2));
    expect(http.requests.last.queryParameters['page'], 'post');
  });

  for (final background in [true, false]) {
    test('empty/challenge HTML limits XML fallback (background: $background)',
        () async {
      final http = _RecordingAdapter((options) async {
        final name = options.queryParameters['name'];
        return _textResponse(name == null
            ? '<html><body>Synthetic challenge</body></html>'
            : '<tags><tag name="$name" type="0"/></tags>');
      });
      final adapter = GelbooruAdapter(
          siteContext: const BooruSiteContext(
              serverId: 1,
              profileId: 1,
              apiType: BooruApiType.gelbooru,
              baseUrl: 'https://safebooru.org',
              authType: AuthType.anonymous),
          dio: Dio()..httpClientAdapter = http);
      final result = await adapter.fetchPostTagCategories(
          '42', List.generate(30, (i) => 'tag_$i'),
          background: background);
      expect(result, hasLength(background ? 0 : 30));
      expect(http.requests, hasLength(background ? 1 : 31));
      expect(http.requests.where((r) => r.queryParameters.containsKey('names')),
          isEmpty);
    });
  }

  test('background JSON categories use at most one batch for a large post',
      () async {
    final http = _RecordingAdapter((options) async => _jsonResponse([
          for (final name
              in (options.queryParameters['names'] as String).split(' '))
            {'name': name, 'type': 0},
        ]));
    final adapter = GelbooruAdapter(
        siteContext: const BooruSiteContext(
            serverId: 1,
            profileId: 1,
            apiType: BooruApiType.gelbooru,
            baseUrl: 'https://json.example.test',
            authType: AuthType.anonymous),
        dio: Dio()..httpClientAdapter = http);
    final result = await adapter.fetchPostTagCategories(
        '42', List.generate(250, (i) => 'tag_$i'),
        background: true);
    expect(result, hasLength(100));
    expect(http.requests, hasLength(1));
  });

  for (final apiType in [BooruApiType.gelbooru, BooruApiType.gelbooruV2]) {
    test('category 429 propagates for host cooldown ($apiType)', () async {
      final http = _RecordingAdapter(
          (_) async => _textResponse('limited', statusCode: 429));
      final adapter = GelbooruAdapter(
          siteContext: BooruSiteContext(
              serverId: 1,
              profileId: 1,
              apiType: apiType,
              baseUrl: 'https://rate-limit.example.test',
              authType: AuthType.anonymous),
          dio: Dio()..httpClientAdapter = http);
      await expectLater(
          adapter.fetchPostTagCategories('42', ['tag'], background: true),
          throwsA(isA<KitsuNetworkException>().having(
              (error) => error.code, 'code', NetworkErrorCode.rateLimited)));
      expect(http.requests, hasLength(1));
    });
  }

  for (final message in [
    'Missing authentication. Go to api.rule34.xxx for more information',
    'An API key is required',
    'user_id is required',
  ]) {
    for (final jsonString in [true, false]) {
      test(
          'HTTP 200 auth message maps to unauthorized (JSON: $jsonString, $message)',
          () async {
        final http = _RecordingAdapter((_) async =>
            jsonString ? _jsonResponse(message) : _textResponse(message));
        final dio = KitsuHttpClient.createDio(httpClientAdapter: http);
        addTearDown(dio.close);
        final adapter = GelbooruAdapter(
          siteContext: const BooruSiteContext(
            serverId: 1,
            profileId: 1,
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://rule34.xxx',
            authType: AuthType.anonymous,
          ),
          dio: dio,
        );
        await expectLater(
            adapter.fetchPosts(const FeedPageRequest()),
            throwsA(isA<KitsuNetworkException>()
                .having((e) => e.code, 'code', NetworkErrorCode.unauthorized)
                .having((e) => e.toString(), 'safe error',
                    isNot(contains(message)))));
        expect(await adapter.validateCredentials(), isFalse);
      });
    }
  }

  test('unrecognized JSON string remains an invalid response', () async {
    final dio = KitsuHttpClient.createDio(
      httpClientAdapter: _RecordingAdapter(
          (_) async => _jsonResponse('unrelated server message')),
    );
    addTearDown(dio.close);
    final adapter = GelbooruAdapter(
      siteContext: const BooruSiteContext(
        serverId: 1,
        profileId: 1,
        apiType: BooruApiType.gelbooruV2,
        baseUrl: 'https://rule34.xxx',
        authType: AuthType.anonymous,
      ),
      dio: dio,
    );
    await expectLater(
        adapter.fetchPosts(const FeedPageRequest()),
        throwsA(isA<KitsuNetworkException>()
            .having((e) => e.code, 'code', NetworkErrorCode.invalidResponse)));
  });

  test('cookie authentication excludes leftover API credentials', () async {
    const site = BooruSiteContext(
      serverId: 1,
      profileId: 1,
      apiType: BooruApiType.gelbooru,
      baseUrl: 'https://gelbooru.example.test',
      authType: AuthType.cookie,
    );
    const credentials = ProfileCredentials(
      login: '123',
      apiKey: 'synthetic_key',
      cookie: 'session=synthetic',
    );
    final http = _RecordingAdapter((_) async => _jsonResponse([]));
    final dio = KitsuHttpClient.createDio(
      authConfig: GelbooruAdapter.buildAuthConfig(site, credentials),
      httpClientAdapter: http,
    );
    await dio.get<dynamic>('https://gelbooru.example.test/index.php');
    expect(
        http.requests.single.uri.queryParameters, isNot(contains('api_key')));
    expect(
        http.requests.single.uri.queryParameters, isNot(contains('user_id')));
    expect(http.requests.single.headers['Cookie'], 'session=synthetic');
  });

  for (final apiType in [BooruApiType.gelbooru, BooruApiType.gelbooruV2]) {
    group('$apiType tag categories', () {
      final context = BooruSiteContext(
        serverId: 1,
        profileId: 1,
        apiType: apiType,
        baseUrl: apiType == BooruApiType.gelbooru
            ? 'https://gelbooru.example.test'
            : 'https://gelbooru-v2.example.test',
        authType: AuthType.anonymous,
      );

      test('parses every tag, unescapes once and deduplicates without a cap',
          () async {
        final names = List.generate(260, (i) => 'synthetic_tag_$i');
        final http = _RecordingAdapter((_) async => _jsonResponse([
              {
                'id': 42,
                'tags': ' \t${names.join('  \n')} &amp;tag '
                    'artist&#039;s artist&#39;s &#x1F98A; &amp;lt; ${names.first}  '
              }
            ]));
        final adapter = GelbooruAdapter(
            siteContext: context, dio: Dio()..httpClientAdapter = http);
        final post = (await adapter.fetchPostById('42'))!;
        expect(post.tags, [...names, '&tag', "artist's", '🦊', '&lt;']);
      });

      test('maps DAPI types and caches hits and absent tags', () async {
        final types = [0, 1, 3, 4, 5, 6];
        final names = [
          'general',
          'artist',
          'copyright',
          'character',
          'meta',
          "old's"
        ];
        final http = _RecordingAdapter((options) async {
          expect(options.method, 'GET');
          expect(options.uri.scheme, 'https');
          expect(
              options.uri.host,
              apiType == BooruApiType.gelbooru
                  ? 'gelbooru.example.test'
                  : 'gelbooru-v2.example.test');
          expect(options.queryParameters, {
            'page': 'dapi',
            's': 'tag',
            'q': 'index',
            'json': '1',
            'limit': 100,
            'names': [...names, 'absent'].join(' '),
          });
          final tags = [
            for (var i = 0; i < names.length; ++i)
              {
                'name': i == 5 ? 'old&#039;s' : names[i],
                'type': i.isEven ? types[i] : '${types[i]}'
              },
            {'name': 'unrequested', 'type': 1},
          ];
          return _jsonResponse(apiType == BooruApiType.gelbooru
              ? {
                  '@attributes': {'count': tags.length},
                  'tag': tags
                }
              : tags);
        });
        final adapter = GelbooruAdapter(
            siteContext: context, dio: Dio()..httpClientAdapter = http);
        final expected = <String, TagCategory>{
          'general': TagCategory.general,
          'artist': TagCategory.artist,
          'copyright': TagCategory.copyright,
          'character': TagCategory.character,
          'meta': TagCategory.meta,
          "old's": TagCategory.unknown,
        };
        expect(await adapter.fetchTagCategories([...names, 'absent', 'artist']),
            expected);
        expect(await adapter.fetchTagCategories([...names.reversed, 'absent']),
            expected);
        expect(await adapter.fetchTagCategories([]), isEmpty);
        expect(http.requests, hasLength(1));
        expect(adapter.capabilities.supportsTagCategories, isTrue);
      });

      test('chunks at 100 and returns partial results after a failed chunk',
          () async {
        final names = List.generate(205, (i) => 'tag_$i');
        var fail = true;
        final http = _RecordingAdapter((options) async {
          final chunk = (options.queryParameters['names'] as String).split(' ');
          expect(chunk.length, lessThanOrEqualTo(100));
          if (chunk.first == 'tag_100' && fail) {
            return _jsonResponse({}, statusCode: 403);
          }
          return _jsonResponse({
            'tag': [
              for (final name in chunk) {'name': name, 'type': 0}
            ]
          });
        });
        final adapter = GelbooruAdapter(
            siteContext: context, dio: Dio()..httpClientAdapter = http);
        final partial = await adapter.fetchTagCategories(names);
        expect(partial.length, 105);
        expect(partial['tag_204'], TagCategory.general);
        expect(http.requests, hasLength(3));
        fail = false;
        expect(await adapter.fetchTagCategories(names), hasLength(205));
        expect(http.requests, hasLength(4));
        await adapter.fetchTagCategories(names);
        expect(http.requests, hasLength(4));
      });

      test('LRU cache stays bounded and retains recently viewed tags',
          () async {
        final http = _RecordingAdapter((options) async => _jsonResponse([
              for (final name
                  in (options.queryParameters['names'] as String).split(' '))
                {'name': name, 'type': 0}
            ]));
        final adapter = GelbooruAdapter(
            siteContext: context, dio: Dio()..httpClientAdapter = http);
        final names = List.generate(
            GelbooruAdapter.tagCategoryCacheLimit, (i) => 'tag_$i');
        await adapter.fetchTagCategories(names);
        await adapter.fetchTagCategories([names.first]);
        await adapter.fetchTagCategories(['new_tag']);
        final before = http.requests.length;
        await adapter.fetchTagCategories([names.first, 'new_tag']);
        expect(http.requests.length, before);
        await adapter.fetchTagCategories([names[1]]);
        expect(http.requests.length, before + 1);
      });

      test('auth, unavailable, malformed and network errors are optional',
          () async {
        for (final status in [401, 403, 404, 503, 200]) {
          final http = _RecordingAdapter((_) async =>
              _textResponse('synthetic unavailable', statusCode: status));
          final adapter = GelbooruAdapter(
              siteContext: context, dio: Dio()..httpClientAdapter = http);
          expect(await adapter.fetchTagCategories(['tag']), isEmpty);
          expect(await adapter.fetchTagCategories(['tag']), isEmpty);
          expect(http.requests, hasLength(2)); // Failures remain retryable.
        }
        final http = _RecordingAdapter((options) async => throw DioException(
            requestOptions: options, type: DioExceptionType.connectionError));
        final adapter = GelbooruAdapter(
            siteContext: context, dio: Dio()..httpClientAdapter = http);
        expect(await adapter.fetchTagCategories(['tag']), isEmpty);
        final cancelled = CancelToken()..cancel();
        expect(
            await adapter.fetchTagCategories(['tag'], cancelToken: cancelled),
            isEmpty);
        expect(http.requests, hasLength(1));
      });

      test(
          'falls back to single-tag XML lookups when Gelbooru V2 server ignores names=',
          () async {
        final http = _RecordingAdapter((options) async {
          final singleName = options.queryParameters['name']?.toString();
          if (singleName == 'artist_one') {
            return _textResponse(
              '<?xml version="1.0" encoding="UTF-8"?><tags type="array">'
              '<tag type="1" count="5" name="artist_one" id="10"/>'
              '</tags>',
            );
          }
          if (singleName == 'a&b') {
            return _textResponse(
              '<?xml version="1.0" encoding="UTF-8"?><tags type="array">'
              '<tag type="4" count="12" name="a&amp;b" id="11"/>'
              '</tags>',
            );
          }
          // Simulates Safebooru ignoring `names=` and returning unrelated XML tags.
          return _textResponse(
            '<?xml version="1.0" encoding="UTF-8"?><tags type="array">'
            '<tag type="0" count="1" name="unrelated_tag" id="1"/>'
            '</tags>',
          );
        });

        final adapter = GelbooruAdapter(
          siteContext: context,
          dio: Dio()..httpClientAdapter = http,
        );

        final first = await adapter.fetchTagCategories(['artist_one', 'a&b']);
        expect(first, <String, TagCategory>{
          'artist_one': TagCategory.artist,
          'a&b': TagCategory.character,
        });
        // 1 batch probe + 2 single-tag XML lookups.
        expect(http.requests, hasLength(3));

        // Second lookup is served completely from LRU cache.
        final second = await adapter.fetchTagCategories(['artist_one', 'a&b']);
        expect(second, first);
        expect(http.requests, hasLength(3));
      });
    });
  }

  group('GelbooruAdapter — Gelbooru 0.2.5', () {
    const gelbooruContext = BooruSiteContext(
      serverId: 10,
      profileId: 100,
      apiType: BooruApiType.gelbooru,
      baseUrl: 'https://gelbooru.com/',
      authType: AuthType.apiKey,
      secureStorageKey: 'kitsu.profile.gb.creds',
    );

    const creds = ProfileCredentials(
      login: '987654',
      apiKey: 'synthetic-gelbooru-key-abc',
    );

    test(
        'parses 0.2.5 envelope, ratings, HTML entity tags, and attaches domain-scoped auth query params',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<String, dynamic>{
          '@attributes': <String, dynamic>{
            'limit': 2,
            'offset': 0,
            'count': 500,
          },
          'post': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 90010,
              'md5': 'a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4',
              'tags': 'fox_girl &amp;tag_test animated_gif',
              'file_url': 'https://img3.gelbooru.com/images/a1/b2/90010.gif',
              'sample_url': '',
              'preview_url':
                  'https://img3.gelbooru.com/thumbnails/a1/b2/thumbnail_90010.jpg',
              'width': 1920,
              'height': 1080,
              'rating': 'sensitive',
              'score': 42,
              'source': 'https://pixiv.example/artworks/123',
              'parent_id': 90001,
              'has_children': 'true',
              'created_at': 'Mon Nov 10 14:23:11 +0000 2025',
            },
            <String, dynamic>{
              'id': 90005,
              'directory': '00/01',
              'image': 'fallback_image.png',
              'tags': 'scenery',
              'file_url': '',
              'sample_url':
                  'https://img3.gelbooru.com/samples/00/01/sample_90005.jpg',
              'preview_url':
                  'https://img3.gelbooru.com/thumbnails/00/01/thumbnail_90005.jpg',
              'width': 800,
              'height': 600,
              'rating': 'g',
              'score': 5,
              'parent_id': 0,
              'has_children': false,
              'change': 1731248591,
            },
          ],
        });
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: GelbooruAdapter.buildAuthConfig(gelbooruContext, creds),
        httpClientAdapter: mockHttp,
      );
      final adapter = GelbooruAdapter.fromDependencies(
        BooruAdapterDependencies(
          siteContext: gelbooruContext,
          dio: dio,
          credentials: creds,
        ),
      );

      final result = await adapter.fetchPosts(
        const FeedPageRequest(
          tags: <String>['fox_girl'],
          limit: 2,
        ),
      );

      final sent = mockHttp.requests.single;
      expect(sent.uri.host, 'gelbooru.com');
      expect(sent.uri.queryParameters['page'], 'dapi');
      expect(sent.uri.queryParameters['s'], 'post');
      expect(sent.uri.queryParameters['q'], 'index');
      expect(sent.uri.queryParameters['json'], '1');
      expect(sent.uri.queryParameters['pid'], '0');
      expect(sent.uri.queryParameters['api_key'], 'synthetic-gelbooru-key-abc');
      expect(sent.uri.queryParameters['user_id'], '987654');

      expect(result.rawPostCount, 2);
      expect(result.rawMinPostId, 90005);
      expect(result.nextCursor, '90005');
      expect(result.hasMore, isTrue);
      expect(result.posts, hasLength(2));

      final first = result.posts[0];
      expect(first.postId, '90010');
      expect(first.rating, PostRating.sensitive);
      expect(first.mediaFormat, 'gif');
      expect(first.isAnimated, isTrue);
      expect(first.isVideo, isFalse);
      expect(first.sampleUrl, isNull); // empty string normalized to null
      expect(first.parentId, '90001');
      expect(first.hasChildren, isTrue);
      expect(first.tags, <String>['fox_girl', '&tag_test', 'animated_gif']);
      expect(first.createdAt, DateTime.utc(2025, 11, 10, 14, 23, 11));
      expect(
        first.sourceUrl,
        'https://gelbooru.com/index.php?page=post&s=view&id=90010',
      );

      final second = result.posts[1];
      expect(second.rating, PostRating.general);
      expect(
        second.originalUrl,
        'https://gelbooru.com/images/00/01/fallback_image.png',
      );
      expect(second.parentId, isNull);
    });

    test('handles empty Gelbooru 0.2.5 envelope (no post key)', () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<String, dynamic>{
          '@attributes': <String, dynamic>{
            'limit': 40,
            'offset': 0,
            'count': 0,
          },
        });
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = GelbooruAdapter(siteContext: gelbooruContext, dio: dio);

      final result = await adapter.fetchPosts(const FeedPageRequest(limit: 40));
      expect(result.posts, isEmpty);
      expect(result.rawPostCount, 0);
      expect(result.hasMore, isFalse);
      expect(result.nextCursor, isNull);
    });

    test('parses Gelbooru 0.2.5 autocomplete2 suggestions', () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'tag',
            'label': 'blue_hair',
            'value': 'blue_hair',
            'post_count': '154320',
            'category': 0,
          },
          <String, dynamic>{
            'type': 'tag',
            'label': 'blue_archive',
            'value': 'blue&#32;archive',
            'post_count': 42000,
            'category': 'copyright',
          },
        ]);
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = GelbooruAdapter(siteContext: gelbooruContext, dio: dio);

      final suggestions = await adapter.autocompleteTags('blue', limit: 10);
      expect(mockHttp.requests.single.uri.queryParameters['page'],
          'autocomplete2');
      expect(mockHttp.requests.single.uri.queryParameters['term'], 'blue');
      expect(suggestions, hasLength(2));
      expect(suggestions[0].name, 'blue_hair');
      expect(suggestions[0].postCount, 154320);
      expect(suggestions[0].category, TagCategory.general);
      expect(suggestions[1].name, 'blue_archive');
      expect(suggestions[1].category, TagCategory.copyright);
    });

    test('fetchPostById, fetchPostsByIds, and validateCredentials work cleanly',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        final idParam = options.queryParameters['id']?.toString();
        if (idParam == '42') {
          return _jsonResponse(<String, dynamic>{
            '@attributes': <String, dynamic>{
              'limit': 1,
              'offset': 0,
              'count': 1
            },
            'post': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 42,
                'tags': 'solo',
                'file_url': 'https://img.example.test/42.jpg',
                'rating': 'general',
              },
            ],
          });
        }
        return _jsonResponse(<String, dynamic>{
          '@attributes': <String, dynamic>{'limit': 1, 'offset': 0, 'count': 0},
        });
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = GelbooruAdapter(siteContext: gelbooruContext, dio: dio);

      final single = await adapter.fetchPostById('42');
      expect(single?.postId, '42');
      expect(await adapter.fetchPostById('not-a-number'), isNull);

      final batch = await adapter.fetchPostsByIds(<String>['42', '999', '42']);
      expect(batch.map((p) => p.postId), <String>['42']);

      expect(await adapter.validateCredentials(), isTrue);
    });

    test(
        'ignores corrupt id: 0 items when computing rawMinPostId so pagination never halts early',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _jsonResponse(<String, dynamic>{
          '@attributes': <String, dynamic>{
            'limit': 2,
            'offset': 0,
            'count': 100,
          },
          'post': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 5000,
              'tags': 'scenery',
              'file_url': 'https://img3.gelbooru.com/images/00/5000.jpg',
              'rating': 'general',
            },
            <String, dynamic>{
              'id': 0,
              'tags': 'corrupt',
              'file_url': '',
              'rating': 'general',
            },
          ],
        });
      });

      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = GelbooruAdapter(siteContext: gelbooruContext, dio: dio);

      final result = await adapter.fetchPosts(const FeedPageRequest(limit: 2));
      expect(result.rawPostCount, 2);
      expect(result.rawMinPostId, 5000);
      expect(result.nextCursor, '5000');
      expect(result.hasMore, isTrue);
      expect(result.posts, hasLength(1));
    });

    test(
        'validateCredentials returns false on auth rejection text without leaking secrets',
        () async {
      final mockHttp = _RecordingAdapter((options) async {
        return _textResponse(
          'Missing authentication. Go to api.gelbooru.test for more information',
        );
      });

      final dio = KitsuHttpClient.createDio(
        authConfig: GelbooruAdapter.buildAuthConfig(gelbooruContext, creds),
        httpClientAdapter: mockHttp,
      );
      final adapter = GelbooruAdapter(siteContext: gelbooruContext, dio: dio);

      expect(await adapter.validateCredentials(), isFalse);
    });
  });

  group('GelbooruAdapter — Gelbooru V2 / Rule34', () {
    const r34Context = BooruSiteContext(
      serverId: 11,
      profileId: 101,
      apiType: BooruApiType.gelbooruV2,
      baseUrl: 'https://rule34.xxx',
      authType: AuthType.apiKey,
      secureStorageKey: 'kitsu.profile.r34.creds',
    );

    const r34Creds = ProfileCredentials(
      login: '555111',
      apiKey: 'synthetic-r34-secret-xyz',
    );

    test(
      'routes DAPI to api.rule34.xxx with scoped auth, parses top-level array & empty string, and NEVER leaks auth to ac.rule34.xxx autocomplete',
      () async {
        final mockHttp = _RecordingAdapter((options) async {
          if (options.uri.host == 'ac.rule34.xxx') {
            return _jsonResponse(<Map<String, dynamic>>[
              <String, dynamic>{
                'label': 'fox_ears (12345)',
                'value': 'fox ears',
                'type': 'tag',
              },
            ]);
          }
          if (options.uri.queryParameters['tags'] == 'empty_query') {
            return _textResponse('');
          }
          return _jsonResponse(<Map<String, dynamic>>[
            <String, dynamic>{
              'id': 77002,
              'hash': 'deadbeefdeadbeefdeadbeefdeadbeef',
              'tags': 'fox_ears video',
              'file_url': 'https://api-cdn.rule34.xxx/images/1/77002.mp4',
              'sample_url':
                  'https://api-cdn.rule34.xxx/samples/1/sample_77002.jpg',
              'preview_url':
                  'https://api-cdn.rule34.xxx/thumbnails/1/thumb_77002.jpg',
              'width': 1280,
              'height': 720,
              'rating': 's',
              'score': 15,
              'parent_id': 0,
              'has_children': false,
              'change': 1731248591,
            },
          ]);
        });

        final dio = KitsuHttpClient.createDio(
          authConfig: GelbooruAdapter.buildAuthConfig(r34Context, r34Creds),
          httpClientAdapter: mockHttp,
        );
        final adapter = GelbooruAdapter(siteContext: r34Context, dio: dio);

        // 1. Feed request hits api.rule34.xxx WITH scoped api_key/user_id
        final page = await adapter.fetchPosts(
          const FeedPageRequest(tags: <String>['fox_ears'], limit: 1),
        );
        final feedReq = mockHttp.requests[0];
        expect(feedReq.uri.host, 'api.rule34.xxx');
        expect(
            feedReq.uri.queryParameters['api_key'], 'synthetic-r34-secret-xyz');
        expect(feedReq.uri.queryParameters['user_id'], '555111');
        expect(page.posts, hasLength(1));
        expect(page.posts.single.rating,
            PostRating.general); // 's' -> general on V2
        expect(page.posts.single.isVideo, isTrue);
        expect(page.posts.single.isAnimated, isTrue);
        expect(
          page.posts.single.sourceUrl,
          'https://rule34.xxx/index.php?page=post&s=view&id=77002',
        );

        // 2. Empty string response from Rule34 returns clean empty page
        final emptyPage = await adapter.fetchPosts(
          const FeedPageRequest(tags: <String>['empty_query'], limit: 20),
        );
        expect(emptyPage.posts, isEmpty);
        expect(emptyPage.hasMore, isFalse);

        // 3. Autocomplete hits ac.rule34.xxx WITHOUT leaking credentials!
        final suggestions = await adapter.autocompleteTags('fox');
        final acReq = mockHttp.requests[2];
        expect(acReq.uri.host, 'ac.rule34.xxx');
        expect(acReq.uri.queryParameters.containsKey('api_key'), isFalse);
        expect(acReq.uri.queryParameters.containsKey('user_id'), isFalse);
        expect(suggestions, hasLength(1));
        expect(suggestions.single.name, 'fox_ears');
        expect(suggestions.single.postCount, 12345);
      },
    );
  });
}
