import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/models/booru_api_type.dart';
import '../../../core/network/kitsu_http_client.dart';

/// A locally recognized Booru site and the values useful when creating a
/// profile for it.
class DetectedBooruSite {
  const DetectedBooruSite({
    required this.apiType,
    required this.suggestedName,
    required this.suggestedApiUrl,
    required this.normalizedBaseUrl,
  });

  final BooruApiType apiType;
  final String suggestedName;
  final String? suggestedApiUrl;
  final String normalizedBaseUrl;
}

/// Matches known public Booru domains without making a network request.
DetectedBooruSite? detectBooruEngineLocally(String rawUrl) {
  final uri = _parseHttpsOrigin(rawUrl);
  if (uri == null) return null;

  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  final baseUrl = _origin(uri, host);

  ({BooruApiType type, String name, String? apiUrl})? match;
  bool domain(String root) => host == root || host.endsWith('.$root');

  if (domain('donmai.us')) {
    final subdomain = host == 'donmai.us' ? '' : host.split('.').first;
    final name = switch (subdomain) {
      'danbooru' => 'Danbooru',
      'safebooru' => 'Safebooru',
      'testbooru' => 'Testbooru',
      'hijiribe' => 'Hijiribe',
      'sonohara' => 'Sonohara',
      _ => 'Danbooru',
    };
    match = (type: BooruApiType.danbooru, name: name, apiUrl: null);
  } else if (domain('aibooru.online')) {
    match = (type: BooruApiType.danbooru, name: 'Aibooru', apiUrl: null);
  } else if (domain('aibooru.download')) {
    match = (type: BooruApiType.danbooru, name: 'Aibooru', apiUrl: null);
  } else if (domain('booru.allthefallen.moe')) {
    match = (type: BooruApiType.danbooru, name: 'AllTheFallen', apiUrl: null);
  } else if (domain('danbooru.me')) {
    match = (type: BooruApiType.danbooru, name: 'Danbooru', apiUrl: null);
  } else if (domain('gelbooru.com')) {
    match = (type: BooruApiType.gelbooru, name: 'Gelbooru', apiUrl: null);
  } else if (domain('rule34.xxx')) {
    match = (
      type: BooruApiType.gelbooruV2,
      name: 'Rule34',
      apiUrl: 'https://api.rule34.xxx'
    );
  } else if (domain('safebooru.org')) {
    match = (type: BooruApiType.gelbooruV2, name: 'Safebooru', apiUrl: null);
  } else if (domain('xbooru.com')) {
    match = (type: BooruApiType.gelbooruV2, name: 'Xbooru', apiUrl: null);
  } else if (domain('realbooru.com')) {
    match = (type: BooruApiType.gelbooruV2, name: 'Realbooru', apiUrl: null);
  } else if (domain('tbib.org')) {
    match = (type: BooruApiType.gelbooruV2, name: 'TBIB', apiUrl: null);
  } else if (domain('hypnohub.net')) {
    match = (type: BooruApiType.gelbooruV2, name: 'Hypnohub', apiUrl: null);
  } else if (domain('yande.re')) {
    match = (type: BooruApiType.moebooru, name: 'Yande.re', apiUrl: null);
  } else if (domain('konachan.com')) {
    match = (type: BooruApiType.moebooru, name: 'Konachan', apiUrl: null);
  } else if (domain('konachan.net')) {
    match = (type: BooruApiType.moebooru, name: 'Konachan', apiUrl: null);
  } else if (domain('sakugabooru.com')) {
    match = (type: BooruApiType.moebooru, name: 'Sakugabooru', apiUrl: null);
  } else if (domain('lolibooru.moe')) {
    match = (type: BooruApiType.moebooru, name: 'Lolibooru', apiUrl: null);
  } else if (domain('e621.net')) {
    match = (type: BooruApiType.e621, name: 'e621', apiUrl: null);
  } else if (domain('e926.net')) {
    match = (type: BooruApiType.e621, name: 'e926', apiUrl: null);
  } else if (domain('sankaku.app')) {
    match = (type: BooruApiType.sankaku, name: 'Sankaku', apiUrl: null);
  } else if (domain('sankakucomplex.com')) {
    match = (type: BooruApiType.sankaku, name: 'Sankaku Complex', apiUrl: null);
  } else if (domain('sankakuapi.com')) {
    match = (
      type: BooruApiType.sankaku,
      name: 'Sankaku API',
      apiUrl: 'https://sankakuapi.com'
    );
  } else if (domain('zerochan.net')) {
    match = (type: BooruApiType.zerochan, name: 'Zerochan', apiUrl: null);
  } else if (domain('rule34.paheal.net') || domain('paheal.net')) {
    match = (type: BooruApiType.shimmie2, name: 'Paheal', apiUrl: null);
  }

  if (match == null) return null;
  return DetectedBooruSite(
    apiType: match.type,
    suggestedName: match.name,
    suggestedApiUrl: match.apiUrl,
    normalizedBaseUrl: baseUrl,
  );
}

/// Probes public, read-only HTTPS endpoints for a site's Booru engine.
/// Known sites are resolved locally and cause no network requests.
Future<BooruApiType?> probeBooruEngineForUrl(String rawUrl, {Dio? dio}) async {
  final local = detectBooruEngineLocally(rawUrl);
  if (local != null) return local.apiType;

  final uri = _parseHttpsOrigin(rawUrl);
  if (uri == null) return null;

  // Reuse an injected transport only; never inherit its headers or
  // interceptors, which could attach credentials to this public probe.
  late final Dio client;
  try {
    client = KitsuHttpClient.createDio(
      baseUrl: _origin(uri, uri.host),
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 4),
      sendTimeout: const Duration(seconds: 4),
      maxRetries: 0,
      httpClientAdapter: dio?.httpClientAdapter,
    );
  } catch (_) {
    return null;
  }
  final origin = _origin(uri, uri.host);
  final options = Options(
    headers: const {
      'User-Agent': KitsuHttpClient.defaultUserAgent,
      'Accept': 'application/json, application/xml, text/xml;q=0.9, */*;q=0.8',
    },
    connectTimeout: const Duration(seconds: 4),
    receiveTimeout: const Duration(seconds: 4),
    sendTimeout: const Duration(seconds: 4),
    responseType: ResponseType.plain,
  );

  Future<Object?> get(String path, [Map<String, dynamic>? query]) async {
    try {
      final response = await client.get<Object?>(
        '$origin$path',
        queryParameters: query,
        options: options,
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }

  Object? decodeJson(Object? value) {
    if (value is Map || value is List) return value;
    if (value is! String) return null;
    try {
      return jsonDecode(value);
    } catch (_) {
      return null;
    }
  }

  try {
    final postsJson = decodeJson(await get('/posts.json', {'limit': 1}));
    if (postsJson is List &&
        postsJson
            .any((post) => post is Map && post.containsKey('tag_string'))) {
      return BooruApiType.danbooru;
    }
    if (postsJson is Map && postsJson['posts'] is List) {
      return BooruApiType.e621;
    }

    final postJson = decodeJson(await get('/post.json', {'limit': 1}));
    if (postJson is List &&
        postJson.any((post) =>
            post is Map &&
            (post.containsKey('file_url') ||
                post.containsKey('preview_url')))) {
      return BooruApiType.moebooru;
    }

    final gelbooruJson = decodeJson(await get('/index.php', {
      'page': 'dapi',
      's': 'post',
      'q': 'index',
      'json': 1,
      'limit': 1,
    }));
    if (gelbooruJson is Map && gelbooruJson['post'] is List) {
      return BooruApiType.gelbooru;
    }
    if (gelbooruJson is List) return BooruApiType.gelbooruV2;

    final shimmieXml = await get('/api/danbooru/find_posts', {'limit': 1});
    if (shimmieXml is String &&
        RegExp(r'<posts(?:\s|>)', caseSensitive: false).hasMatch(shimmieXml)) {
      return BooruApiType.shimmie2;
    }
    return null;
  } finally {
    try {
      client.close();
    } catch (_) {}
  }
}

Uri? _parseHttpsOrigin(String rawUrl) {
  final input = rawUrl.trim();
  if (input.isEmpty || input.contains(RegExp(r'\s'))) return null;
  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(input);
  final uri = Uri.tryParse(hasScheme ? input : 'https://$input');
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
    return null;
  }
  return uri;
}

String _origin(Uri uri, String host) =>
    'https://$host${uri.hasPort ? ':${uri.port}' : ''}';
