import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/booru/booru.dart';
import '../../../core/models/models.dart';
import '../../../core/network/network.dart';
import '../space_delimited_tag.dart';
import '../../../core/security/site_web_session_store.dart';
import '../../../core/security/site_web_session_interceptor.dart';
import '../../../core/security/site_verification_service.dart';
import 'gelbooru_cursor_paginator.dart';

/// Verified API adapter for **Gelbooru 0.2.5** ([BooruApiType.gelbooru], e.g.
/// `gelbooru.com`) and **Gelbooru V2 / 0.2** ([BooruApiType.gelbooruV2], e.g.
/// `rule34.xxx`).
///
/// Implements the mandatory Gelbooru ID-cursor pagination fix
/// (`id:<rawMinPostId` with constant `pid=0`) via [GelbooruCursorPaginator],
/// while falling back to 0-based `pid` pagination for non-newest sort orders.
///
/// Credentials (`api_key`, `user_id`, or `cookie`) are NEVER attached manually
/// in adapter requests — callers must configure [Dio] using [buildAuthConfig]
/// and [DomainScopedAuthInterceptor].
class GelbooruAdapter
    implements
        BooruAdapter,
        PostTagCategoryResolver,
        SiteHtmlVerificationAware {
  GelbooruAdapter({
    required this.siteContext,
    required this.dio,
    SiteWebSessionStore? siteWebSessionStore,
    DateTime Function()? now,
    this.singleTagBatchDelay = const Duration(milliseconds: 80),
    Future<void> Function(Duration)? delay,
  })  : _webSessions = siteWebSessionStore ?? SiteWebSessionStore(),
        _now = now ?? DateTime.now,
        _delay = delay ?? Future<void>.delayed,
        assert(
          siteContext.apiType == BooruApiType.gelbooru ||
              siteContext.apiType == BooruApiType.gelbooruV2,
          'GelbooruAdapter only supports gelbooru and gelbooruV2 API types',
        ) {
    if (siteWebSessionStore != null) {
      dio.interceptors.add(SiteWebSessionInterceptor(
          siteWebSessionStore, Uri.parse(_webBaseUrl)));
    }
  }

  /// Registry-compatible factory constructor matching [BooruAdapterFactory].
  factory GelbooruAdapter.fromDependencies(BooruAdapterDependencies deps) {
    return GelbooruAdapter(
      siteContext: deps.siteContext,
      dio: deps.dio,
      siteWebSessionStore: deps.siteWebSessionStore,
    );
  }

  static const int maxPostsPerPageLimit = 100;
  static const int tagCategoryCacheLimit = 4096;
  static const int _maxSingleXmlTagLookupsPerCall = 120;
  static const int _singleXmlTagLookupConcurrency = 3;
  static const _htmlFailureCooldown = Duration(minutes: 5);
  static const _singleTagRateLimitCooldown = Duration(seconds: 60);
  static const _rule34Hosts = {
    'rule34.xxx',
    'www.rule34.xxx',
    'api.rule34.xxx',
  };

  final DateTime Function() _now;
  final SiteWebSessionStore _webSessions;
  final Future<void> Function(Duration) _delay;
  final Duration singleTagBatchDelay;
  DateTime? _htmlRetryAfter;
  DateTime? _singleXmlRetryAfter;
  final _tagCategoryCache = <String, TagCategory?>{};
  bool _singleTagXmlLookupOnly = false;
  bool _needsHtmlVerification = false;
  bool _forceHtmlReload = false;
  final _htmlRatings = <String, PostRating>{};

  @override
  bool get needsHtmlVerification => _needsHtmlVerification;
  @override
  String? get htmlVerificationBaseUrl => _webBaseUrl;
  @override
  bool get isMetadataRateLimited =>
      _singleXmlRetryAfter != null && _now().isBefore(_singleXmlRetryAfter!);
  @override
  PostRating? htmlRatingForPost(String postId) => _htmlRatings[postId];
  @override
  void clearHtmlVerificationCooldown() {
    _htmlRetryAfter = null;
    _singleXmlRetryAfter = null;
    _forceHtmlReload = true;
    // Keep the banner until a clean page actually confirms verification.
  }

  bool get _htmlCoolingDown =>
      _htmlRetryAfter != null && _now().isBefore(_htmlRetryAfter!);

  bool get _usesSingleTagXml =>
      _singleTagXmlLookupOnly ||
      const {'safebooru.org', ..._rule34Hosts}
          .contains(siteContext.baseUri?.host.toLowerCase());

  static const BooruCapabilities _gelbooru025Capabilities = BooruCapabilities(
    supportedAuthTypes: <AuthType>{
      AuthType.anonymous,
      AuthType.apiKey,
      AuthType.cookie,
    },
    paginationMode: BooruPaginationMode.idCursor,
    supportsIdCursorPagination: true,
    supportedSorts: <PostSortOrder>{
      PostSortOrder.newest,
      PostSortOrder.oldest,
      PostSortOrder.score,
      PostSortOrder.random,
    },
    supportsTagAutocomplete: true,
    supportsTagCategories: true,
    supportsTagAliases: false,
    supportsMetatags: true,
    supportsServerFavorites: false,
    supportsBatchPostLookup: false,
    hasExpiringMediaUrls: false,
    maxTagsPerQueryAnonymous: null,
    maxTagsPerQueryAuthenticated: null,
    maxPostsPerPage: maxPostsPerPageLimit,
    supportsAnonymousBrowsing: true,
  );

  static const BooruCapabilities _gelbooruV2Capabilities = BooruCapabilities(
    supportedAuthTypes: <AuthType>{
      AuthType.anonymous,
      AuthType.apiKey,
      AuthType.cookie,
    },
    paginationMode: BooruPaginationMode.idCursor,
    supportsIdCursorPagination: true,
    supportedSorts: <PostSortOrder>{
      PostSortOrder.newest,
      PostSortOrder.oldest,
      PostSortOrder.score,
      PostSortOrder.random,
    },
    supportsTagAutocomplete: true,
    supportsTagCategories: true,
    supportsTagAliases: false,
    supportsMetatags: true,
    supportsServerFavorites: false,
    supportsBatchPostLookup: false,
    hasExpiringMediaUrls: false,
    maxTagsPerQueryAnonymous: null,
    maxTagsPerQueryAuthenticated: null,
    maxPostsPerPage: maxPostsPerPageLimit,
    supportsAnonymousBrowsing: true,
  );

  final BooruSiteContext siteContext;
  final Dio dio;

  @override
  Future<Map<String, TagCategory>> fetchPostTagCategories(
    String postId,
    List<String> tagNames, {
    bool background = false,
    CancelToken? cancelToken,
  }) =>
      fetchTagCategories(tagNames,
          postId: postId, background: background, cancelToken: cancelToken);

  /// DAPI tag lookup shared by Gelbooru and Rule34. Successful misses are
  /// cached too; failed requests remain retryable. The cache is adapter-scoped
  /// so categories and credentials never cross sites or profiles.
  @override
  Future<Map<String, TagCategory>> fetchTagCategories(
    List<String> tagNames, {
    CancelToken? cancelToken,
    String? postId,
    bool background = false,
  }) async {
    final result = <String, TagCategory>{};
    final lookupToOriginals = <String, List<String>>{};
    final missing = <String>[];
    for (final raw in tagNames) {
      final original = raw.trim();
      if (original.isEmpty) continue;
      final lookup = original.replaceAll(' ', '_').toLowerCase();
      lookupToOriginals.putIfAbsent(lookup, () => <String>[]).add(original);
      if (_tagCategoryCache.containsKey(lookup)) {
        final category = _tagCategoryCache.remove(lookup);
        _tagCategoryCache[lookup] = category; // Touch the LRU entry.
        if (category != null) result[original] = category;
      } else if (!missing.contains(lookup)) {
        missing.add(lookup);
      }
    }
    if (cancelToken?.isCancelled ?? false) return result;
    // An empty request can explicitly enrich a bookmark's missing rating even
    // when all tag categories are warm.
    if (missing.isEmpty && tagNames.isNotEmpty && !_forceHtmlReload) {
      return result;
    }
    // Classic 0.2.0 hosts ignore `names=`. One post sidebar request resolves
    // all categories; blocked HTML falls back to bounded foreground DAPI only.
    if (postId != null && _usesSingleTagXml) {
      await _fetchPostPageOrSingleXml(
          postId, missing, lookupToOriginals, result,
          background: background, cancelToken: cancelToken);
      return result;
    }
    if (_usesSingleTagXml) {
      if (!background) {
        await _fetchSingleXmlTagCategories(missing, lookupToOriginals, result,
            cancelToken: cancelToken);
      }
      return result;
    }

    for (var start = 0;
        start < missing.length && (!background || start == 0);
        start += 100) {
      if (cancelToken?.isCancelled ?? false) break;
      final chunk =
          missing.sublist(start, (start + 100).clamp(0, missing.length));
      final chunkSet = chunk.toSet();
      try {
        final response = await KitsuHttpClient.guard(() => dio.get<dynamic>(
              '$_apiBaseUrl/index.php',
              queryParameters: <String, dynamic>{
                'page': 'dapi',
                's': 'tag',
                'q': 'index',
                'json': '1',
                'limit': 100,
                'names': chunk.join(' '),
              },
              cancelToken: cancelToken,
            ));

        if (response.data is String &&
            (response.data as String).trimLeft().startsWith('<')) {
          final parsedXml = _parseXmlTagElements(response.data as String);
          final matched = <String, TagCategory>{};
          for (final entry in parsedXml.entries) {
            final lookup = entry.key.toLowerCase();
            if (chunkSet.contains(lookup)) {
              matched[lookup] = entry.value;
            }
          }
          for (final entry in matched.entries) {
            for (final original in lookupToOriginals[entry.key] ?? const []) {
              result[original] = entry.value;
            }
          }
          // Unrecognized/error XML must not permanently cache missing tags.
          _cacheTagCategoryChunk(matched.keys, matched);
          final ignoredNamesParam = parsedXml.isNotEmpty &&
              (matched.isEmpty ||
                  (parsedXml.length >= 25 &&
                      matched.length * 4 < parsedXml.length));
          if (ignoredNamesParam) {
            // Classic Gelbooru 0.2.0 servers (e.g. safebooru.org) ignore
            // `names=` and return XML tags by ID unless queried via HTML or `name=`.
            _singleTagXmlLookupOnly = true;
            final unresolved = missing
                .sublist(start)
                .where((tag) => !matched.containsKey(tag))
                .toList();
            if (!background) {
              if (postId != null) {
                await _fetchPostPageOrSingleXml(
                    postId, unresolved, lookupToOriginals, result,
                    cancelToken: cancelToken);
              } else {
                await _fetchSingleXmlTagCategories(
                    unresolved, lookupToOriginals, result,
                    cancelToken: cancelToken);
              }
            }
            break;
          }
          continue;
        }

        final decoded = _decodeJsonIfString(response.data);
        if (decoded is Map && decoded['success'] == false) continue;
        final dynamic field = decoded is Map ? decoded['tag'] : decoded;
        final List<dynamic> items;
        if (field is List) {
          items = field;
        } else if (field is Map) {
          items = [field];
        } else if (decoded == null ||
            (decoded is Map && decoded.containsKey('@attributes'))) {
          items = [];
        } else {
          continue;
        }
        final categories = <String, TagCategory>{};
        for (final item in items) {
          if (item is! Map || item['name'] is! String) continue;
          final name =
              _decodeHtmlEntities(item['name'] as String).toLowerCase();
          final type = _parseInt(item['type']);
          if (type != null && chunkSet.contains(name)) {
            categories[name] = _categoryFromCode(type);
          }
        }
        for (final entry in categories.entries) {
          for (final original in lookupToOriginals[entry.key] ?? const []) {
            result[original] = entry.value;
          }
        }
        _cacheTagCategoryChunk(chunk, categories);
      } catch (error) {
        if (error is KitsuNetworkException &&
            error.code == NetworkErrorCode.rateLimited) {
          if (result.isEmpty) rethrow;
          break;
        }
        // Optional enrichment must not prevent viewing tags. Never log the
        // response or exception: auth query parameters may contain credentials.
      }
    }
    return result;
  }

  Future<void> _fetchPostPageOrSingleXml(
    String postId,
    List<String> missing,
    Map<String, List<String>> lookupToOriginals,
    Map<String, TagCategory> result, {
    bool background = false,
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) return;
    if (!_htmlCoolingDown) {
      _forceHtmlReload = false;
      try {
        final response = await _fetchPublicPostPage(postId, cancelToken);
        final html = response.data ?? '';
        final categories = _parsePostPageTagCategories(html);
        final blocked = response.statusCode == 403 ||
            response.statusCode == 503 ||
            response.headers.value('cf-mitigated') != null ||
            (categories.isEmpty &&
                RegExp(r'cf-chl-|challenge-platform|cf-turnstile|just a moment|checking your browser',
                        caseSensitive: false)
                    .hasMatch(html));
        if (blocked) {
          _needsHtmlVerification = true;
          _htmlRetryAfter = _now().add(_htmlFailureCooldown);
        } else if (response.statusCode == 200) {
          final rating = _parsePostPageRating(html);
          if (rating != PostRating.unknown) {
            _htmlRatings.remove(postId);
            _htmlRatings[postId] = rating;
            while (_htmlRatings.length > 256) {
              _htmlRatings.remove(_htmlRatings.keys.first);
            }
          }
          if (categories.isNotEmpty) _needsHtmlVerification = false;
        }
        if (!blocked && categories.isNotEmpty) {
          // Cache every sidebar tag, including those not requested by this call.
          _cacheTagCategoryChunk(categories.keys, categories);
          result.addAll(categories);
          for (final entry in categories.entries) {
            for (final original in lookupToOriginals[entry.key] ?? const []) {
              result[original] = entry.value;
            }
          }
          missing =
              missing.where((tag) => !categories.containsKey(tag)).toList();
          if (missing.isEmpty || background) return;
        } else {
          _htmlRetryAfter = _now().add(_htmlFailureCooldown);
        }
      } catch (error) {
        if (!(cancelToken?.isCancelled ?? false)) {
          _htmlRetryAfter = _now().add(_htmlFailureCooldown);
        }
        if (error is KitsuNetworkException &&
            error.code == NetworkErrorCode.rateLimited) {
          if (result.isEmpty) rethrow;
          return;
        }
        // Never retry a blocked/challenge page for every post, or log it.
      }
    }
    if (!background) {
      await _fetchSingleXmlTagCategories(missing, lookupToOriginals, result,
          cancelToken: cancelToken);
    }
  }

  Future<Response<String>> _fetchPublicPostPage(
      String postId, CancelToken? cancelToken) async {
    final origin = Uri.parse(_webBaseUrl);
    final rootHost = origin.host.replaceFirst(RegExp(r'^www\.'), '');
    final agent =
        await SiteVerificationService(_webSessions).getDefaultUserAgent();
    var target = Uri.parse('$_webBaseUrl/index.php')
        .replace(queryParameters: {'page': 'post', 's': 'view', 'id': postId});
    for (var hop = 0;; hop++) {
      final response = await KitsuHttpClient.guard(() => dio.get<String>(
            target.replace(query: '').toString().split('?').first,
            queryParameters: target.queryParameters,
            options: Options(
                responseType: ResponseType.plain,
                followRedirects: false,
                extra: {
                  DomainScopedAuthInterceptor.omitAuthQueryExtraKey: true
                },
                validateStatus: (status) =>
                    status != null &&
                    (status < 400 || status == 403 || status == 503),
                headers: {
                  if (agent != null) 'User-Agent': agent,
                  'Accept':
                      'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
                  'Accept-Language': 'en-US,en;q=0.9',
                  'Referer': '$_webBaseUrl/',
                }),
            cancelToken: cancelToken,
          ));
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        return response;
      }
      final location = response.headers.value('location');
      final next = location == null ? null : target.resolve(location);
      if (hop >= 2 ||
          next == null ||
          next.scheme != 'https' ||
          next.userInfo.isNotEmpty ||
          next.port != origin.port ||
          !{rootHost, 'www.$rootHost'}.contains(next.host) ||
          next.path != target.path ||
          next.queryParameters['page'] != 'post' ||
          next.queryParameters['s'] != 'view' ||
          next.queryParameters['id'] != postId) {
        throw StateError('Blocked public page redirect');
      }
      // Reconstruct only public query fields; no credentials from Location.
      target = next.replace(
          queryParameters: {'page': 'post', 's': 'view', 'id': postId});
    }
  }

  static final _htmlListItem =
      RegExp(r'<li\b([^>]*)>([\s\S]*?)</li\s*>', caseSensitive: false);

  static PostRating _parsePostPageRating(String html) {
    // Bound the match to the Statistics section, excluding scripts and unrelated
    // user content which can also contain the word "Rating".
    final clean = html.replaceAll(
        RegExp(r'<(script|style)\b[^>]*>[\s\S]*?</\1\s*>',
            caseSensitive: false),
        '');
    final section = RegExp(
            r'(?:<h[1-6]\b[^>]*>\s*Statistics\s*</h[1-6]>|id=["\x27]stats["\x27])([\s\S]*?)(?=<h[1-6]\b|$)',
            caseSensitive: false)
        .firstMatch(clean)
        ?.group(1);
    if (section == null) return PostRating.unknown;
    final text =
        _decodeHtmlEntities(section.replaceAll(RegExp(r'<[^>]*>'), ' '));
    final name = RegExp(
            r'\bRating\s*:\s*(Safe|General|Sensitive|Questionable|Explicit)\b',
            caseSensitive: false)
        .firstMatch(text)
        ?.group(1);
    return PostRating.fromName(name?.toLowerCase() ?? '');
  }

  static final _htmlAnchor =
      RegExp(r'<a\b([^>]*)>([\s\S]*?)</a\s*>', caseSensitive: false);
  static final _htmlAttribute =
      RegExp(r'''([\w-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
  static final _tagTypeClass = RegExp(
      r'(?:^|\s)tag-type-(artist|character|copyright|general|metadata|meta)(?:\s|$)',
      caseSensitive: false);

  static Map<String, TagCategory> _parsePostPageTagCategories(String html) {
    Map<String, String> attributes(String raw) => {
          for (final attr in _htmlAttribute.allMatches(raw))
            attr.group(1)!.toLowerCase(): attr.group(2) ?? attr.group(3)!,
        };
    final categories = <String, TagCategory>{};
    for (final li in _htmlListItem.allMatches(html)) {
      final type = _tagTypeClass
          .firstMatch(attributes(li.group(1)!)['class'] ?? '')
          ?.group(1);
      if (type == null) continue;
      for (final anchor in _htmlAnchor.allMatches(li.group(2)!)) {
        final attrs = attributes(anchor.group(1)!);
        final href = _decodeHtmlEntities(attrs['href'] ?? '');
        final uri = Uri.tryParse(href);
        final text = _decodeHtmlEntities(
                anchor.group(2)!.replaceAll(RegExp(r'<[^>]*>'), ''))
            .trim();
        if (const ['?', '+', '-'].contains(text) ||
            RegExp(r'^\d+$').hasMatch(text)) continue;
        String? name;
        Map<String, String> query = const {};
        try {
          query = uri?.queryParameters ?? const {};
          name = query['tags'];
        } on FormatException {
          // Malformed/unencoded hrefs still have usable visible tag text.
        }
        if (const {'wiki', 'account', 'user'}
                .contains(query['page']?.toLowerCase()) ||
            RegExp(r'(?:^|/)(wiki|account|user)(?:/|$)', caseSensitive: false)
                .hasMatch(uri?.path ?? href.split('?').first)) continue;
        name ??= text;
        if (name.isEmpty || const ['?', '+', '-'].contains(name)) {
          continue;
        }
        categories[name.trim().replaceAll(' ', '_').toLowerCase()] =
            _parseAutocompleteCategory(type.toLowerCase());
        break;
      }
    }
    return categories;
  }

  void _cacheTagCategoryChunk(
    Iterable<String> names,
    Map<String, TagCategory> categories,
  ) {
    for (final name in names) {
      _tagCategoryCache.remove(name);
      _tagCategoryCache[name] = categories[name];
      while (_tagCategoryCache.length > tagCategoryCacheLimit) {
        _tagCategoryCache.remove(_tagCategoryCache.keys.first);
      }
    }
  }

  Future<void> _fetchSingleXmlTagCategories(
    List<String> tagNames,
    Map<String, List<String>> lookupToOriginals,
    Map<String, TagCategory> result, {
    CancelToken? cancelToken,
  }) async {
    if (_singleXmlRetryAfter != null &&
        _now().isBefore(_singleXmlRetryAfter!)) {
      return;
    }
    final toFetch = tagNames.take(_maxSingleXmlTagLookupsPerCall).toList();
    for (var i = 0; i < toFetch.length; i += _singleXmlTagLookupConcurrency) {
      if (i > 0 && singleTagBatchDelay > Duration.zero) {
        await _delay(singleTagBatchDelay);
      }
      if (cancelToken?.isCancelled ?? false) break;
      if (_singleXmlRetryAfter != null &&
          _now().isBefore(_singleXmlRetryAfter!)) break;
      final batch = toFetch.sublist(
        i,
        (i + _singleXmlTagLookupConcurrency).clamp(0, toFetch.length),
      );
      // Let successful peers finish, then stop on 429 without losing results.
      KitsuNetworkException? rateLimit;
      await Future.wait<void>(
        batch.map((lookup) async {
          if (cancelToken?.isCancelled ?? false) return;
          try {
            final response = await KitsuHttpClient.guard(
              () => dio.get<dynamic>(
                '$_apiBaseUrl/index.php',
                queryParameters: <String, dynamic>{
                  'page': 'dapi',
                  's': 'tag',
                  'q': 'index',
                  'name': lookup,
                },
                cancelToken: cancelToken,
              ),
            );
            final data = response.data;
            final Map<String, TagCategory> parsed;
            if (data is String && data.trimLeft().startsWith('<')) {
              parsed = _parseXmlTagElements(data);
            } else {
              final decoded = _decodeJsonIfString(data);
              if (decoded is Map && decoded['success'] == false) return;
              final field = decoded is Map ? decoded['tag'] : decoded;
              final items = field is List ? field : [field];
              parsed = {};
              for (final item in items) {
                if (item is! Map || item['name'] is! String) continue;
                final type = _parseInt(item['type']);
                if (type == null) continue;
                parsed[_decodeHtmlEntities(item['name'] as String)] =
                    _categoryFromCode(type);
              }
            }
            TagCategory? category;
            for (final entry in parsed.entries) {
              if (entry.key.trim().replaceAll(' ', '_').toLowerCase() ==
                  lookup) {
                category = entry.value;
                break;
              }
            }
            if (category != null && category != TagCategory.unknown) {
              for (final original in lookupToOriginals[lookup] ?? const []) {
                result[original] = category;
              }
              _cacheTagCategoryChunk([lookup], {lookup: category});
            }
            // Single-tag misses are retryable, including HTTP-200 auth errors,
            // empty responses and formats that we cannot parse.
          } catch (error) {
            if (error is KitsuNetworkException &&
                error.code == NetworkErrorCode.rateLimited) {
              _singleXmlRetryAfter = _now().add(_singleTagRateLimitCooldown);
              rateLimit = error;
            }
            // Optional single-tag enrichment must not block viewing tags.
          }
        }),
      );
      if (rateLimit != null) {
        if (result.isEmpty) throw rateLimit!;
        break;
      }
    }
  }

  static final RegExp _xmlTagElementPattern = RegExp(
    r'<tag\b([^>]*)/?>',
    caseSensitive: false,
  );
  static final RegExp _xmlAttrPattern = RegExp(
    r'''([a-zA-Z_][a-zA-Z0-9_-]*)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  );

  static Map<String, TagCategory> _parseXmlTagElements(String xml) {
    final categories = <String, TagCategory>{};
    for (final match in _xmlTagElementPattern.allMatches(xml)) {
      final attrsRaw = match.group(1);
      if (attrsRaw == null || attrsRaw.isEmpty) continue;
      String? name;
      int? type;
      for (final attr in _xmlAttrPattern.allMatches(attrsRaw)) {
        final key = attr.group(1)?.toLowerCase();
        final value = attr.group(2) ?? attr.group(3);
        if (key == 'name' && value != null) {
          name = _decodeHtmlEntities(value).trim();
        } else if (key == 'type' && value != null) {
          type = int.tryParse(value.trim());
        }
      }
      if (name != null && name.isNotEmpty && type != null) {
        categories[name] = _categoryFromCode(type);
      }
    }
    return categories;
  }

  bool get _isGelbooruV2 => siteContext.apiType == BooruApiType.gelbooruV2;

  String get _normalizedBaseUrl => _stripTrailingSlash(siteContext.baseUrl);

  String get _webBaseUrl =>
      _rule34Hosts.contains(siteContext.baseUri?.host.toLowerCase())
          ? 'https://rule34.xxx'
          : _normalizedBaseUrl;

  String get _apiBaseUrl => resolveApiBaseUrl(siteContext);

  @override
  BooruApiType get apiType => siteContext.apiType;

  @override
  BooruCapabilities get capabilities =>
      _isGelbooruV2 ? _gelbooruV2Capabilities : _gelbooru025Capabilities;

  /// Resolves the canonical DAPI base URL for [siteContext].
  ///
  /// For Rule34 (`rule34.xxx`) without an explicit [BooruSiteContext.apiUrl],
  /// routes DAPI requests to `https://api.rule34.xxx` as required by Rule34.
  static String resolveApiBaseUrl(BooruSiteContext siteContext) {
    final explicitApi = siteContext.apiUrl?.trim();
    if (explicitApi != null && explicitApi.isNotEmpty) {
      return _stripTrailingSlash(explicitApi);
    }
    final baseUri = siteContext.baseUri;
    final host = baseUri?.host.trim().toLowerCase();
    if (siteContext.apiType == BooruApiType.gelbooruV2 &&
        _rule34Hosts.contains(host)) {
      return 'https://api.rule34.xxx';
    }
    return _stripTrailingSlash(siteContext.baseUrl);
  }

  /// Builds a domain-scoped [ScopedAuthConfig] for Gelbooru / Gelbooru V2.
  ///
  /// Attaches `api_key` and `user_id` strictly via
  /// [ScopedAuthConfig.authQueryParams] (never on foreign hosts or autocomplete
  /// subdomains like `ac.rule34.xxx`).
  static ScopedAuthConfig buildAuthConfig(
    BooruSiteContext siteContext,
    ProfileCredentials? credentials,
  ) {
    if (siteContext.authType == AuthType.anonymous ||
        credentials == null ||
        credentials.isEmpty) {
      return const ScopedAuthConfig.anonymous();
    }

    final allowedHosts = <String>{...siteContext.allowedAuthHosts};
    final apiHost =
        Uri.tryParse(resolveApiBaseUrl(siteContext))?.host.trim().toLowerCase();
    if (apiHost != null && apiHost.isNotEmpty) {
      allowedHosts.add(apiHost);
    }

    final authQueryParams = <String, String>{};
    final apiKey = credentials.apiKey?.trim();
    final userId = credentials.login?.trim();
    if (siteContext.authType == AuthType.apiKey &&
        apiKey != null &&
        apiKey.isNotEmpty &&
        userId != null &&
        userId.isNotEmpty) {
      authQueryParams['api_key'] = apiKey;
      authQueryParams['user_id'] = userId;
    }

    final cookieHeader = siteContext.authType == AuthType.cookie &&
            credentials.cookie != null &&
            credentials.cookie!.isNotEmpty
        ? credentials.cookie
        : null;

    if (authQueryParams.isEmpty && cookieHeader == null) {
      return const ScopedAuthConfig.anonymous();
    }

    return ScopedAuthConfig(
      allowedHosts: allowedHosts,
      authQueryParams: authQueryParams,
      cookieHeader: cookieHeader,
    );
  }

  /// Creates a [GelbooruCursorPaginator] pre-configured for this adapter.
  GelbooruCursorPaginator createPaginator({
    List<String> tags = const <String>[],
    int limit = 40,
    PostSortOrder sortOrder = PostSortOrder.newest,
    PostRating? ratingFilter,
    int maxConsecutiveEmptyFilteredPages = 10,
  }) {
    return GelbooruCursorPaginator(
      baseTags: tags,
      limit: limit.clamp(1, maxPostsPerPageLimit),
      sortOrder: sortOrder,
      ratingFilter: ratingFilter,
      maxConsecutiveEmptyFilteredPages: maxConsecutiveEmptyFilteredPages,
    );
  }

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) {
    return KitsuHttpClient.guard(() async {
      final effectiveLimit = request.limit.clamp(1, maxPostsPerPageLimit);
      final augmentedTags = _augmentTags(
        request.tags,
        sortOrder: request.sortOrder,
        ratingFilter: request.ratingFilter,
      );

      final plan = GelbooruCursorPaginator.planRequest(
        request.copyWith(
          tags: augmentedTags,
          limit: effectiveLimit,
        ),
      );

      if (plan.skipNetworkFetch) {
        return const FeedPageResult(
          posts: <BooruPost>[],
          nextCursor: null,
          nextPage: null,
          hasMore: false,
          rawMinPostId: null,
          rawPostCount: 0,
        );
      }

      final queryParams = <String, dynamic>{
        'page': 'dapi',
        's': 'post',
        'q': 'index',
        'json': '1',
        'limit': effectiveLimit,
        'pid': plan.pid,
      };
      if (plan.tags.isNotEmpty) {
        queryParams['tags'] = plan.tags.join(' ');
      }

      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/index.php',
        queryParameters: queryParams,
        cancelToken: request.cancelToken,
      );

      final rawItems = _extractRawPostList(response.data);
      final rawPostCount = rawItems.length;

      int? rawMinPostId;
      final parsedPosts = <BooruPost>[];

      for (final item in rawItems) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final id = _parseInt(map['id']);
        if (id != null && id > 0) {
          if (rawMinPostId == null || id < rawMinPostId) {
            rawMinPostId = id;
          }
        }
        final post = _parsePost(map);
        if (post != null) {
          parsedPosts.add(post);
        }
      }

      if (plan.usesCursorMode) {
        final nonAdvancing = plan.appliedCursor != null &&
            rawMinPostId != null &&
            rawMinPostId >= plan.appliedCursor!;

        final hasMore = !nonAdvancing &&
            rawPostCount >= effectiveLimit &&
            rawMinPostId != null &&
            !plan.constraints.preventsFurtherPagination &&
            plan.constraints.canCursorAdvanceTo(rawMinPostId);

        return FeedPageResult(
          posts: parsedPosts,
          nextCursor: hasMore ? rawMinPostId.toString() : null,
          nextPage: null,
          hasMore: hasMore,
          rawMinPostId: rawMinPostId,
          rawPostCount: rawPostCount,
        );
      }

      final hasMore = rawPostCount >= effectiveLimit;
      return FeedPageResult(
        posts: parsedPosts,
        nextCursor: null,
        nextPage: hasMore ? request.page + 1 : null,
        hasMore: hasMore,
        rawMinPostId: rawMinPostId,
        rawPostCount: rawPostCount,
      );
    });
  }

  @override
  Future<BooruPost?> fetchPostById(
    String postId, {
    CancelToken? cancelToken,
  }) {
    return KitsuHttpClient.guard(() async {
      final trimmedId = postId.trim();
      final numericId = int.tryParse(trimmedId);
      if (numericId == null || numericId <= 0) {
        return null;
      }

      final response = await dio.get<dynamic>(
        '$_apiBaseUrl/index.php',
        queryParameters: <String, dynamic>{
          'page': 'dapi',
          's': 'post',
          'q': 'index',
          'json': '1',
          'id': numericId,
        },
        cancelToken: cancelToken,
      );

      final rawItems = _extractRawPostList(response.data);
      for (final item in rawItems) {
        if (item is! Map) continue;
        final post = _parsePost(Map<String, dynamic>.from(item));
        if (post != null) {
          return post;
        }
      }
      return null;
    });
  }

  @override
  Future<List<BooruPost>> fetchPostsByIds(
    List<String> postIds, {
    CancelToken? cancelToken,
  }) async {
    if (postIds.isEmpty) {
      return const <BooruPost>[];
    }

    final seen = <String>{};
    final results = <BooruPost>[];
    for (final rawId in postIds) {
      final trimmed = rawId.trim();
      if (trimmed.isEmpty || !seen.add(trimmed)) continue;
      final post = await fetchPostById(trimmed, cancelToken: cancelToken);
      if (post != null) {
        results.add(post);
      }
    }
    return results;
  }

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(
    String prefix, {
    int limit = 20,
    CancelToken? cancelToken,
  }) {
    return KitsuHttpClient.guard(() async {
      final trimmed = prefix.trim();
      if (trimmed.isEmpty) {
        return const <BooruTagSuggestion>[];
      }
      final clampedLimit = limit.clamp(1, 50);

      final Response<dynamic> response;
      if (_isGelbooruV2) {
        final autocompleteUrl = _resolveV2AutocompleteUrl();
        response = await dio.get<dynamic>(
          autocompleteUrl,
          queryParameters: <String, dynamic>{'q': trimmed},
          cancelToken: cancelToken,
        );
      } else {
        response = await dio.get<dynamic>(
          '$_apiBaseUrl/index.php',
          queryParameters: <String, dynamic>{
            'page': 'autocomplete2',
            'term': trimmed,
            'type': 'tag_query',
            'limit': clampedLimit,
          },
          cancelToken: cancelToken,
        );
      }

      final decoded = _decodeJsonIfString(response.data);
      if (decoded == null) {
        return const <BooruTagSuggestion>[];
      }
      if (decoded is! List) {
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl)),
          message: 'Unexpected Gelbooru autocomplete payload',
        );
      }

      final suggestions = <BooruTagSuggestion>[];
      for (final item in decoded) {
        if (suggestions.length >= clampedLimit) break;
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final rawValue =
            _nonEmptyString(map['value']) ?? _nonEmptyString(map['name']);
        if (rawValue == null) continue;

        final label = _nonEmptyString(map['label']);
        final postCount = _parseInt(map['post_count']) ??
            _parseInt(map['count']) ??
            _extractTrailingCountFromLabel(label);

        final category = _parseAutocompleteCategory(
          map['category'] ?? map['type'],
        );

        suggestions.add(
          BooruTagSuggestion(
            name: normalizeSpaceDelimitedTag(_decodeHtmlEntities(rawValue)),
            postCount: postCount,
            category: category,
            antecedentName: _nonEmptyString(map['antecedent']),
          ),
        );
      }
      return suggestions;
    });
  }

  @override
  Future<RefreshedPostMedia> refreshPostMedia(
    String postId, {
    CancelToken? cancelToken,
  }) async {
    final post = await fetchPostById(postId, cancelToken: cancelToken);
    if (post == null) {
      return RefreshedPostMedia(
        postId: postId,
        isDeleted: true,
      );
    }
    return RefreshedPostMedia(
      postId: post.postId,
      thumbnailUrl: post.thumbnailUrl,
      sampleUrl: post.sampleUrl,
      originalUrl: post.originalUrl,
    );
  }

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) async {
    try {
      final response = await KitsuHttpClient.guard(
        () => dio.get<dynamic>(
          '$_apiBaseUrl/index.php',
          queryParameters: <String, dynamic>{
            'page': 'dapi',
            's': 'post',
            'q': 'index',
            'json': '1',
            'limit': 1,
          },
          cancelToken: cancelToken,
        ),
      );
      _extractRawPostList(response.data);
      return true;
    } on KitsuNetworkException catch (e) {
      if (e.isAuthError) {
        return false;
      }
      rethrow;
    }
  }

  @override
  String buildPostPageUrl(String postId) {
    final encoded = Uri.encodeQueryComponent(postId.trim());
    return '$_webBaseUrl/index.php?page=post&s=view&id=$encoded';
  }

  String _resolveV2AutocompleteUrl() {
    final configured = siteContext.extraConfig['autocompleteUrl'];
    if (configured is String && configured.trim().isNotEmpty) {
      return configured.trim();
    }
    final host = siteContext.baseUri?.host.trim().toLowerCase();
    if (host == 'rule34.xxx') {
      return 'https://ac.rule34.xxx/autocomplete.php';
    }
    return '$_normalizedBaseUrl/autocomplete.php';
  }

  List<String> _augmentTags(
    List<String> rawTags, {
    required PostSortOrder sortOrder,
    required PostRating? ratingFilter,
  }) {
    final tags =
        rawTags.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();

    final hasRatingTag = tags.any(
      (t) =>
          t.toLowerCase().startsWith('rating:') ||
          t.toLowerCase().startsWith('-rating:'),
    );
    if (ratingFilter != null && !hasRatingTag) {
      final ratingToken = _ratingToMetatag(ratingFilter);
      if (ratingToken != null) {
        tags.add(ratingToken);
      }
    }

    final hasSortTag = tags.any((t) {
      final lower = t.toLowerCase();
      return lower.startsWith('sort:') ||
          lower.startsWith('order:') ||
          lower.startsWith('-sort:') ||
          lower.startsWith('-order:');
    });
    if (!hasSortTag && sortOrder != PostSortOrder.newest) {
      switch (sortOrder) {
        case PostSortOrder.oldest:
          tags.add('sort:id:asc');
          break;
        case PostSortOrder.score:
          tags.add('sort:score:desc');
          break;
        case PostSortOrder.random:
          tags.add('sort:random');
          break;
        case PostSortOrder.newest:
        case PostSortOrder.favorites:
          break;
      }
    }

    return tags;
  }

  String? _ratingToMetatag(PostRating rating) {
    if (_isGelbooruV2) {
      switch (rating) {
        case PostRating.general:
        case PostRating.sensitive:
          return 'rating:safe';
        case PostRating.questionable:
          return 'rating:questionable';
        case PostRating.explicit:
          return 'rating:explicit';
        case PostRating.unknown:
          return null;
      }
    }
    switch (rating) {
      case PostRating.general:
        return 'rating:general';
      case PostRating.sensitive:
        return 'rating:sensitive';
      case PostRating.questionable:
        return 'rating:questionable';
      case PostRating.explicit:
        return 'rating:explicit';
      case PostRating.unknown:
        return null;
    }
  }

  List<dynamic> _extractRawPostList(dynamic data) {
    final host = SafeLogSanitizer.safeHost(Uri.tryParse(_apiBaseUrl));
    if (data == null) {
      return const <dynamic>[];
    }

    dynamic decoded = data;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) {
        return const <dynamic>[];
      }
      try {
        decoded = jsonDecode(trimmed);
      } on FormatException {
        if (_looksLikeAuthFailureText(trimmed)) {
          throw KitsuNetworkException(
            code: NetworkErrorCode.unauthorized,
            host: host.isEmpty ? null : host,
            message: 'Gelbooru API authentication required or rejected',
          );
        }
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: host.isEmpty ? null : host,
          message: 'Gelbooru API returned non-JSON payload',
        );
      }
    }

    // Dio may already have decoded a JSON string; jsonDecode above can also
    // produce one. Rule34 returns HTTP 200 with this authentication error.
    if (decoded is String && _looksLikeAuthFailureText(decoded)) {
      throw KitsuNetworkException(
        code: NetworkErrorCode.unauthorized,
        host: host.isEmpty ? null : host,
        message: 'Gelbooru API authentication required or rejected',
      );
    }

    if (decoded is List) {
      return decoded;
    }

    if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      if (map['success'] == false) {
        final msg = map['message']?.toString() ?? '';
        throw KitsuNetworkException(
          code: _looksLikeAuthFailureText(msg)
              ? NetworkErrorCode.unauthorized
              : NetworkErrorCode.invalidResponse,
          host: host.isEmpty ? null : host,
          message: _looksLikeAuthFailureText(msg)
              ? 'Gelbooru API authentication rejected'
              : 'Gelbooru API returned an error response',
        );
      }

      if (!map.containsKey('post')) {
        // Gelbooru 0.2.5 omits the `post` key when a query matches 0 posts:
        // `{"@attributes": {"limit": 100, "offset": 0, "count": 0}}`.
        if (map.containsKey('@attributes')) {
          return const <dynamic>[];
        }
        final msg = map['message']?.toString() ?? '';
        if (_looksLikeAuthFailureText(msg)) {
          throw KitsuNetworkException(
            code: NetworkErrorCode.unauthorized,
            host: host.isEmpty ? null : host,
            message: 'Gelbooru API authentication required or rejected',
          );
        }
        throw KitsuNetworkException(
          code: NetworkErrorCode.invalidResponse,
          host: host.isEmpty ? null : host,
          message: 'Unexpected Gelbooru post envelope',
        );
      }

      final postField = map['post'];
      if (postField == null) {
        return const <dynamic>[];
      }
      if (postField is List) {
        return postField;
      }
      if (postField is Map) {
        return <dynamic>[postField];
      }
    }

    throw KitsuNetworkException(
      code: NetworkErrorCode.invalidResponse,
      host: host.isEmpty ? null : host,
      message: 'Unexpected Gelbooru post payload type',
    );
  }

  BooruPost? _parsePost(Map<String, dynamic> map) {
    final numericId = _parseInt(map['id']);
    if (numericId == null || numericId <= 0) {
      return null;
    }
    final postId = numericId.toString();

    final status = map['status']?.toString().trim().toLowerCase();
    if (status == 'deleted') {
      return null;
    }

    final rawFileUrl = _normalizeUrl(_nonEmptyString(map['file_url']));
    final directory = _nonEmptyString(map['directory']);
    final image = _nonEmptyString(map['image']);
    final fallbackOriginal =
        (rawFileUrl == null && directory != null && image != null)
            ? '$_normalizedBaseUrl/images/$directory/$image'
            : null;
    final originalUrl = rawFileUrl ?? fallbackOriginal;

    final sampleUrl = _normalizeUrl(_nonEmptyString(map['sample_url']));
    final previewUrl = _normalizeUrl(_nonEmptyString(map['preview_url']));

    final rawTagsString = map['tags']?.toString() ?? '';
    final tags = rawTagsString
        .split(RegExp(r'\s+'))
        .map((t) => _decodeHtmlEntities(t.trim()))
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();

    final mediaFormat = _extractExtension(originalUrl ?? image);
    final isVideo = _isVideoFormat(mediaFormat);
    final isAnimated = isVideo ||
        mediaFormat == 'gif' ||
        mediaFormat == 'apng' ||
        tags.contains('animated') ||
        tags.contains('animated_gif');

    final parentIdNum = _parseInt(map['parent_id']);
    final parentId =
        parentIdNum != null && parentIdNum > 0 ? parentIdNum.toString() : null;

    final hasChildren = _parseBool(map['has_children']);
    final createdAt = _parseGelbooruTimestamp(map['created_at']) ??
        _parseEpochSeconds(map['change']);

    return BooruPost(
      postId: postId,
      numericId: numericId,
      md5: _nonEmptyString(map['md5']) ?? _nonEmptyString(map['hash']),
      sourceUrl: buildPostPageUrl(postId),
      realSourceUrl: _nonEmptyString(map['source']),
      thumbnailUrl: previewUrl,
      sampleUrl: sampleUrl,
      originalUrl: originalUrl,
      mediaFormat: mediaFormat,
      width: _parseDouble(map['width']),
      height: _parseDouble(map['height']),
      rating: _parseRating(map['rating']?.toString()),
      score: _parseInt(map['score']),
      tags: tags,
      createdAt: createdAt,
      isAnimated: isAnimated,
      isVideo: isVideo,
      parentId: parentId,
      hasChildren: hasChildren,
    );
  }

  PostRating _parseRating(String? raw) {
    if (raw == null) return PostRating.unknown;
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) return PostRating.unknown;

    final fullName = PostRating.fromName(normalized);
    if (fullName != PostRating.unknown) {
      return fullName;
    }

    switch (normalized) {
      case 'g':
        return PostRating.general;
      case 's':
        return _isGelbooruV2 ? PostRating.general : PostRating.sensitive;
      case 'q':
        return PostRating.questionable;
      case 'e':
        return PostRating.explicit;
      default:
        return PostRating.unknown;
    }
  }

  String? _normalizeUrl(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('//')) {
      return 'https:$trimmed';
    }
    if (trimmed.toLowerCase().startsWith('http://')) {
      return 'https://${trimmed.substring(7)}';
    }
    if (trimmed.startsWith('/')) {
      final base = siteContext.baseUri;
      if (base != null) {
        return base.resolve(trimmed).toString();
      }
    }
    return trimmed;
  }

  static dynamic _decodeJsonIfString(dynamic data) {
    if (data == null) return null;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      return jsonDecode(trimmed);
    }
    return data;
  }

  static bool _looksLikeAuthFailureText(String text) {
    final lower = text.toLowerCase();
    return lower.contains('missing authentication') ||
        lower.contains('api key') ||
        lower.contains('user_id') ||
        lower.contains('unauthorized') ||
        lower.contains('access denied') ||
        lower.contains('api_key');
  }

  static TagCategory _parseAutocompleteCategory(dynamic raw) {
    if (raw == null) return TagCategory.unknown;
    if (raw is int) {
      return _categoryFromCode(raw);
    }
    final str = raw.toString().trim().toLowerCase();
    final asInt = int.tryParse(str);
    if (asInt != null) {
      return _categoryFromCode(asInt);
    }
    switch (str) {
      case 'general':
      case 'tag':
        return TagCategory.general;
      case 'artist':
        return TagCategory.artist;
      case 'copyright':
        return TagCategory.copyright;
      case 'character':
        return TagCategory.character;
      case 'meta':
      case 'metadata':
        return TagCategory.meta;
      default:
        return TagCategory.unknown;
    }
  }

  static TagCategory _categoryFromCode(int code) {
    switch (code) {
      case 0:
        return TagCategory.general;
      case 1:
        return TagCategory.artist;
      case 3:
        return TagCategory.copyright;
      case 4:
        return TagCategory.character;
      case 5:
        return TagCategory.meta;
      default:
        return TagCategory.unknown;
    }
  }

  static final RegExp _trailingCountPattern = RegExp(r'\((\d+)\)\s*$');

  static int? _extractTrailingCountFromLabel(String? label) {
    if (label == null) return null;
    final match = _trailingCountPattern.firstMatch(label);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  static final RegExp _gelbooruDatePattern = RegExp(
    r'^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{2}):(\d{2}):(\d{2})\s+([+-]\d{4})\s+(\d{4})$',
  );

  static const Map<String, int> _months = <String, int>{
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  static DateTime? _parseGelbooruTimestamp(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return _parseEpochSeconds(raw);
    final str = raw.toString().trim();
    if (str.isEmpty) return null;

    final iso = DateTime.tryParse(str);
    if (iso != null) return iso.toUtc();

    final match = _gelbooruDatePattern.firstMatch(str);
    if (match == null) return null;

    final month = _months[match.group(1)!.toLowerCase()];
    final day = int.tryParse(match.group(2)!);
    final hour = int.tryParse(match.group(3)!);
    final minute = int.tryParse(match.group(4)!);
    final second = int.tryParse(match.group(5)!);
    final tz = match.group(6)!;
    final year = int.tryParse(match.group(7)!);

    if (month == null ||
        day == null ||
        hour == null ||
        minute == null ||
        second == null ||
        year == null) {
      return null;
    }

    final sign = tz.startsWith('-') ? -1 : 1;
    final tzHours = int.tryParse(tz.substring(1, 3)) ?? 0;
    final tzMinutes = int.tryParse(tz.substring(3, 5)) ?? 0;
    final offset = Duration(hours: tzHours, minutes: tzMinutes) * sign;

    final utc = DateTime.utc(year, month, day, hour, minute, second);
    return utc.subtract(offset);
  }

  static DateTime? _parseEpochSeconds(dynamic raw) {
    final seconds = _parseInt(raw);
    if (seconds == null || seconds <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }

  static String _decodeHtmlEntities(String input) {
    if (!input.contains('&')) return input;
    // Decode once, preserving literal entity-like text such as &amp;lt;.
    return input.replaceAllMapped(
        RegExp(r'&(?:amp|lt|gt|quot|apos|nbsp|#\d+|#[xX][0-9a-fA-F]+);'),
        (match) {
      final entity = match.group(0)!;
      const named = {
        '&amp;': '&',
        '&lt;': '<',
        '&gt;': '>',
        '&quot;': '"',
        '&apos;': "'",
        '&nbsp;': '\u00a0',
      };
      if (named.containsKey(entity)) return named[entity]!;
      final hex = entity[2].toLowerCase() == 'x';
      final code = int.tryParse(
          entity.substring(hex ? 3 : 2, entity.length - 1),
          radix: hex ? 16 : 10);
      if (code == null ||
          code <= 0 ||
          code > 0x10ffff ||
          (code >= 0xd800 && code <= 0xdfff)) return entity;
      return String.fromCharCode(code);
    });
  }

  static String? _nonEmptyString(dynamic raw) {
    if (raw == null) return null;
    final str = raw.toString().trim();
    return str.isEmpty ? null : str;
  }

  static int? _parseInt(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString().trim());
  }

  static double? _parseDouble(dynamic raw) {
    if (raw == null) return null;
    if (raw is double) return raw;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim());
  }

  static bool _parseBool(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    final str = raw?.toString().trim().toLowerCase();
    return str == 'true' || str == '1';
  }

  static String? _extractExtension(String? urlOrFilename) {
    if (urlOrFilename == null || urlOrFilename.isEmpty) return null;
    final path = Uri.tryParse(urlOrFilename)?.path ?? urlOrFilename;
    final dotIndex = path.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex == path.length - 1) return null;
    final ext = path.substring(dotIndex + 1).trim().toLowerCase();
    if (ext.isEmpty || ext.contains('/') || ext.length > 8) return null;
    return ext;
  }

  static bool _isVideoFormat(String? ext) {
    return ext == 'mp4' || ext == 'webm' || ext == 'mov' || ext == 'mkv';
  }

  static String _stripTrailingSlash(String url) {
    var trimmed = url.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }
}
