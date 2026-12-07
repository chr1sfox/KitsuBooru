import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';

class _StubBooruAdapter implements BooruAdapter {
  _StubBooruAdapter(this.deps);

  final BooruAdapterDependencies deps;

  @override
  BooruApiType get apiType => deps.siteContext.apiType;

  @override
  BooruCapabilities get capabilities => const BooruCapabilities(
        supportedAuthTypes: <AuthType>{AuthType.anonymous, AuthType.apiKey},
        paginationMode: BooruPaginationMode.page,
        supportsIdCursorPagination: false,
        supportedSorts: <PostSortOrder>{
          PostSortOrder.newest,
          PostSortOrder.score,
        },
        supportsTagAutocomplete: true,
        supportsTagCategories: true,
        supportsTagAliases: true,
        supportsMetatags: true,
        supportsServerFavorites: true,
        supportsBatchPostLookup: true,
        hasExpiringMediaUrls: false,
        maxTagsPerQueryAnonymous: 2,
        maxTagsPerQueryAuthenticated: 6,
        maxPostsPerPage: 200,
        supportsAnonymousBrowsing: true,
      );

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(
    String prefix, {
    int limit = 20,
    CancelToken? cancelToken,
  }) async {
    return const <BooruTagSuggestion>[];
  }

  @override
  String buildPostPageUrl(String postId) =>
      '${deps.siteContext.baseUrl}/posts/$postId';

  @override
  Future<BooruPost?> fetchPostById(
    String postId, {
    CancelToken? cancelToken,
  }) async {
    return null;
  }

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) async {
    return const FeedPageResult(
      posts: <BooruPost>[],
      hasMore: false,
      rawPostCount: 0,
    );
  }

  @override
  Future<List<BooruPost>> fetchPostsByIds(
    List<String> postIds, {
    CancelToken? cancelToken,
  }) async {
    return const <BooruPost>[];
  }

  @override
  Future<RefreshedPostMedia> refreshPostMedia(
    String postId, {
    CancelToken? cancelToken,
  }) async {
    return RefreshedPostMedia(postId: postId);
  }

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) async => true;
}

void main() {
  group('BooruAdapterRegistry', () {
    test('registers, looks up, creates, and unregisters adapters cleanly', () {
      final registry = BooruAdapterRegistry(
        factories: <BooruApiType, BooruAdapterFactory>{
          BooruApiType.danbooru: _StubBooruAdapter.new,
        },
      );

      expect(registry.supports(BooruApiType.danbooru), isTrue);
      expect(registry.supports(BooruApiType.gelbooru), isFalse);
      expect(registry.registeredTypes, <BooruApiType>{BooruApiType.danbooru});
      expect(registry.factoryFor(BooruApiType.danbooru), isNotNull);

      final deps = BooruAdapterDependencies(
        siteContext: const BooruSiteContext(
          serverId: 1,
          profileId: 2,
          apiType: BooruApiType.danbooru,
          baseUrl: 'https://danbooru.donmai.us',
        ),
        dio: Dio(),
      );

      final adapter = registry.create(deps);
      expect(adapter, isA<_StubBooruAdapter>());
      expect(adapter.apiType, BooruApiType.danbooru);
      expect(
        adapter.buildPostPageUrl('12345'),
        'https://danbooru.donmai.us/posts/12345',
      );

      expect(registry.unregister(BooruApiType.danbooru), isTrue);
      expect(registry.supports(BooruApiType.danbooru), isFalse);
      expect(registry.tryCreate(deps), isNull);
    });

    test('throws UnsupportedBooruApiException for unregistered and unknown types',
        () {
      final registry = BooruAdapterRegistry();

      final gelbooruDeps = BooruAdapterDependencies(
        siteContext: const BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: BooruApiType.gelbooru,
          baseUrl: 'https://gelbooru.com',
        ),
        dio: Dio(),
      );

      expect(
        () => registry.create(gelbooruDeps),
        throwsA(
          isA<UnsupportedBooruApiException>()
              .having((e) => e.apiType, 'apiType', BooruApiType.gelbooru),
        ),
      );
      expect(registry.tryCreate(gelbooruDeps), isNull);

      final unknownDeps = BooruAdapterDependencies(
        siteContext: const BooruSiteContext(
          serverId: 2,
          profileId: 2,
          apiType: BooruApiType.unknown,
          baseUrl: 'https://unknown.example.com',
        ),
        dio: Dio(),
      );

      expect(
        () => registry.create(unknownDeps),
        throwsA(
          isA<UnsupportedBooruApiException>()
              .having((e) => e.apiType, 'apiType', BooruApiType.unknown),
        ),
      );
    });

    test('disallows registering BooruApiType.unknown', () {
      final registry = BooruAdapterRegistry();
      expect(
        () => registry.register(BooruApiType.unknown, _StubBooruAdapter.new),
        throwsArgumentError,
      );
    });
  });

  group('Booru domain models', () {
    test('BooruSiteContext computes allowedAuthHosts from baseUrl and apiUrl',
        () {
      const context = BooruSiteContext(
        serverId: 10,
        profileId: 20,
        apiType: BooruApiType.sankaku,
        baseUrl: 'https://chan.sankakucomplex.com',
        apiUrl: 'https://capi-v2.sankakucomplex.com',
        authType: AuthType.oauth,
        secureStorageKey: 'kitsu.profile.test-uuid.creds',
      );

      expect(
        context.effectiveApiBaseUrl,
        'https://capi-v2.sankakucomplex.com',
      );
      expect(
        context.allowedAuthHosts,
        <String>{
          'chan.sankakucomplex.com',
          'capi-v2.sankakucomplex.com',
        },
      );
      expect(
        context.allowedAuthHosts.contains('s.sankakucomplex.com'),
        isFalse,
      );
    });

    test('BooruPost computes aspectRatio and preview/display URLs cleanly', () {
      const post = BooruPost(
        postId: '42',
        numericId: 42,
        thumbnailUrl: 'https://cdn.example.com/thumb.jpg',
        sampleUrl: 'https://cdn.example.com/sample.jpg',
        originalUrl: 'https://cdn.example.com/orig.png',
        width: 1920,
        height: 1080,
        rating: PostRating.general,
        tags: <String>['fox', 'landscape'],
      );

      expect(post.aspectRatio, closeTo(16 / 9, 0.0001));
      expect(post.bestPreviewUrl, 'https://cdn.example.com/thumb.jpg');
      expect(post.bestDisplayUrl, 'https://cdn.example.com/sample.jpg');
      expect(post, equals(post.copyWith()));
    });

    test('PostRating.fromName parses full names and does not guess ambiguous "s"',
        () {
      expect(PostRating.fromName('general'), PostRating.general);
      expect(PostRating.fromName('safe'), PostRating.general);
      expect(PostRating.fromName('sensitive'), PostRating.sensitive);
      expect(PostRating.fromName('questionable'), PostRating.questionable);
      expect(PostRating.fromName('explicit'), PostRating.explicit);
      expect(PostRating.fromName('s'), PostRating.unknown);
      expect(PostRating.fromName(null), PostRating.unknown);
    });

    test('BooruAdapterDependencies.toString never leaks credentials', () {
      final deps = BooruAdapterDependencies(
        siteContext: const BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: BooruApiType.danbooru,
          baseUrl: 'https://danbooru.donmai.us',
        ),
        dio: Dio(),
        credentials: const ProfileCredentials(
          login: 'synthetic_login',
          apiKey: 'synthetic_super_secret_key',
        ),
      );

      final text = deps.toString();
      expect(text, contains('hasCredentials: true'));
      expect(text, isNot(contains('synthetic_login')));
      expect(text, isNot(contains('synthetic_super_secret_key')));
    });
  });
}
