import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network_exception.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/feed/controllers/feed_controller.dart';
import 'package:kitsu/features/feed/models/feed_models.dart';
import 'package:kitsu/features/feed/persistence/feed_session_codec.dart';
import 'package:kitsu/features/feed/providers/feed_providers.dart';
import 'package:kitsu/features/feed/cache/ram_budget_manager.dart';

class _FakeAdapter implements BooruAdapter {
  _FakeAdapter(this.apiType, this.fetch);

  @override
  final BooruApiType apiType;
  final Future<FeedPageResult> Function(FeedPageRequest request) fetch;
  final requests = <FeedPageRequest>[];

  @override
  BooruCapabilities get capabilities => BooruCapabilities(
        supportedAuthTypes: const {AuthType.anonymous},
        paginationMode: apiType == BooruApiType.sankaku
            ? BooruPaginationMode.tokenCursor
            : apiType == BooruApiType.danbooru || apiType == BooruApiType.e621
                ? BooruPaginationMode.idCursor
                : BooruPaginationMode.page,
        supportsIdCursorPagination: apiType == BooruApiType.danbooru ||
            apiType == BooruApiType.e621 ||
            apiType == BooruApiType.gelbooru ||
            apiType == BooruApiType.gelbooruV2,
        supportedSorts: PostSortOrder.values.toSet(),
        supportsTagAutocomplete: false,
        supportsTagCategories: false,
        supportsTagAliases: false,
        supportsMetatags: true,
        supportsServerFavorites: false,
        supportsBatchPostLookup: false,
        hasExpiringMediaUrls: false,
        maxPostsPerPage: 100,
        supportsAnonymousBrowsing: true,
      );

  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) {
    requests.add(request);
    return fetch(request);
  }

  @override
  Future<BooruPost?> fetchPostById(String postId,
          {CancelToken? cancelToken}) async =>
      null;

  @override
  Future<List<BooruPost>> fetchPostsByIds(List<String> postIds,
          {CancelToken? cancelToken}) async =>
      const [];

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(String prefix,
          {int limit = 20, CancelToken? cancelToken}) async =>
      const [];

  @override
  Future<RefreshedPostMedia> refreshPostMedia(String postId,
          {CancelToken? cancelToken}) async =>
      RefreshedPostMedia(postId: postId);

  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) async => true;

  @override
  String buildPostPageUrl(String postId) =>
      'https://example.test/posts/$postId';
}

BooruPost _post(int id) => BooruPost(
      postId: '$id',
      numericId: id,
      thumbnailUrl: 'https://cdn.example.test/$id.jpg',
      width: 100,
      height: 100,
      tags: const ['synthetic'],
    );

FeedPageResult _page(List<BooruPost> posts,
        {String? cursor, int? page, bool? more}) =>
    FeedPageResult(
      posts: posts,
      rawMinPostId: posts.isEmpty
          ? null
          : posts.map((p) => p.numericId!).reduce((a, b) => a < b ? a : b),
      rawPostCount: posts.length,
      nextCursor: cursor,
      nextPage: page,
      hasMore: more ?? cursor != null || page != null,
    );

void main() {
  late KitsuDatabase db;
  late int profileId;

  setUp(() async {
    db = KitsuDatabase.forTesting(NativeDatabase.memory());
    final server = await db.serversDao.upsertByBaseUrl(ServersCompanion.insert(
      name: 'Synthetic server',
      apiType: BooruApiType.danbooru,
      baseUrl: 'https://example.test',
    ));
    profileId = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
      serverId: server.id,
      name: 'Synthetic profile',
      authType: const Value(AuthType.anonymous),
    ));
  });

  tearDown(() => db.close());

  FeedController createController(
    _FakeAdapter adapter, {
    FeedPostFilter? filter,
    int autoSkip = 5,
    RamBudgetConfig budget = const RamBudgetConfig(),
  }) =>
      FeedController(
        profileId: profileId,
        adapterResolver: () async => adapter,
        sessionsDao: db.feedSessionsDao,
        postFilter: filter,
        maxAutoSkipPages: autoSkip,
        ramBudget: budget,
      );

  test('loads initial page and Gelbooru cursors continue beyond 900 posts',
      () async {
    var offset = 0;
    final adapter = _FakeAdapter(BooruApiType.gelbooru, (request) async {
      if (offset >= 960) {
        return _page(const [], more: false);
      }
      final posts = List.generate(40, (_) => _post(1000 - offset++));
      final more = offset < 960;
      return _page(posts, cursor: more ? '${1000 - offset}' : null, more: more);
    });
    final controller = createController(adapter);
    await controller.loadInitial();
    expect(controller.state.rawPosts, hasLength(40));
    while (controller.state.hasMore) {
      await controller.loadMore();
    }
    expect(controller.state.rawPosts, hasLength(960));
    expect(adapter.requests.length, 25);
    expect(adapter.requests[1].cursor, '961');
    expect(controller.state.error, isNull);
    controller.dispose();
  });

  test('Danbooru, e621, and Sankaku send server cursors on the next request',
      () async {
    for (final type in [
      BooruApiType.danbooru,
      BooruApiType.e621,
      BooruApiType.sankaku
    ]) {
      final adapter = _FakeAdapter(type, (request) async {
        if (request.cursor == null) {
          return _page([_post(10)], cursor: 'next-token');
        }
        return _page([_post(9)], more: false);
      });
      final controller = createController(adapter);
      await controller.loadInitial();
      await controller.loadMore();
      expect(
        adapter.requests.map((request) => request.cursor),
        type == BooruApiType.sankaku ? [null, 'next-token'] : [null, '10'],
      );
      expect(controller.state.rawPosts, hasLength(2));
      controller.dispose();
    }
  });

  test('ignores duplicate in-flight loadMore calls', () async {
    final waiting = Completer<FeedPageResult>();
    final started = Completer<void>();
    final adapter = _FakeAdapter(BooruApiType.moebooru, (request) async {
      if (request.page == 1) {
        return _page([_post(1)], page: 2, more: true);
      }
      if (!started.isCompleted) {
        started.complete();
      }
      return waiting.future;
    });
    final controller = createController(adapter);
    await controller.loadInitial();
    final first = controller.loadMore();
    await started.future;
    final second = controller.loadMore();
    expect(adapter.requests, hasLength(2));
    waiting.complete(_page([_post(2)], more: false));
    await Future.wait([first, second]);
    expect(controller.state.rawPosts, hasLength(2));
    controller.dispose();
  });

  test('cancels stale request on query change and ignores its result',
      () async {
    final firstStarted = Completer<FeedPageRequest>();
    final firstResult = Completer<FeedPageResult>();
    final adapter = _FakeAdapter(BooruApiType.danbooru, (request) {
      if (request.tags.contains('old_query')) {
        firstStarted.complete(request);
        return firstResult.future;
      }
      return Future.value(_page([_post(2)], more: false));
    });
    final controller = createController(adapter);
    final oldSearch = controller.search(['old_query']);
    final request = await firstStarted.future;
    await controller.search(['new_query']);
    expect(request.cancelToken!.isCancelled, isTrue);
    firstResult.complete(_page([_post(1)], more: false));
    await oldSearch;
    expect(controller.state.queryTags, ['new_query']);
    expect(controller.state.rawPosts.map((post) => post.postId), ['2']);
    controller.dispose();
  });

  test('loadMore errors preserve posts and cursor and retry succeeds',
      () async {
    var fail = true;
    final adapter = _FakeAdapter(BooruApiType.danbooru, (request) async {
      if (request.cursor == null) {
        return _page([_post(10)], cursor: '10');
      }
      if (fail) {
        throw const KitsuNetworkException(code: NetworkErrorCode.offline);
      }
      return _page([_post(9)], more: false);
    });
    final controller = createController(adapter);
    await controller.loadInitial();
    await controller.loadMore();
    expect(controller.state.error?.isPaginationError, isTrue);
    expect(controller.state.rawPosts.map((post) => post.postId), ['10']);
    expect(controller.state.nextCursor, '10');
    fail = false;
    await controller.retryLoadMore();
    expect(controller.state.rawPosts.map((post) => post.postId), ['10', '9']);
    expect(controller.state.error, isNull);
    controller.dispose();
  });

  test('auto-advances filtered pages and stops at configured bound', () async {
    final adapter = _FakeAdapter(BooruApiType.moebooru, (request) async {
      return _page([_post(request.page)], page: request.page + 1, more: true);
    });
    final controller = createController(
      adapter,
      autoSkip: 2,
      filter: (posts) => FeedFilterResult(
          visiblePosts: const [],
          hiddenPosts: posts,
          uniqueHiddenCount: posts.length),
    );
    await controller.loadInitial();
    expect(adapter.requests, hasLength(3));
    expect(controller.state.autoSkipStoppedByLimit, isTrue);
    expect(controller.state.hasMore, isTrue);
    controller.dispose();
  });

  test(
      'pagination stays append-only without mid-scroll index shifts; explicit trimRetainedPosts trims anchor-aware',
      () async {
    final adapter = _FakeAdapter(BooruApiType.moebooru, (request) async {
      if (request.page == 1) {
        return _page(List.generate(4, (index) => _post(index + 1)),
            page: 2, more: true);
      }
      return _page([_post(5), _post(6)], more: false);
    });
    final controller = createController(
      adapter,
      budget: const RamBudgetConfig(maxRetainedFeedPosts: 3),
    );
    await controller.loadInitial();
    expect(controller.state.rawPosts.map((post) => post.postId),
        ['1', '2', '3', '4']);
    expect(controller.state.visiblePosts.map((post) => post.postId),
        ['1', '2', '3', '4']);
    expect(controller.trimmedFrontCount, 0);
    expect(controller.trimRevision, 0);

    await controller.loadMore();
    expect(controller.state.rawPosts.map((post) => post.postId),
        ['1', '2', '3', '4', '5', '6']);
    expect(controller.state.visiblePosts.map((post) => post.postId),
        ['1', '2', '3', '4', '5', '6']);
    expect(controller.trimmedFrontCount, 0);
    expect(controller.trimRevision, 0);

    controller.toggleSelection('1');
    controller.toggleSelection('5');
    controller.updateScrollAnchor(visiblePostId: '2', scrollOffset: 300);

    final removed = controller.trimRetainedPosts();
    expect(removed, 3);
    expect(controller.trimmedFrontCount, 3);
    expect(controller.trimRevision, 1);
    expect(
        controller.state.rawPosts.map((post) => post.postId), ['4', '5', '6']);
    expect(controller.state.visiblePosts.map((post) => post.postId),
        ['4', '5', '6']);
    expect(controller.state.selectedPostIds, {'1', '5'});
    expect(controller.state.selectedPosts['1']!.postId, '1');
    expect(controller.state.anchorPostId, '4');
    expect(controller.state.scrollOffset, 0);

    await controller.refresh();
    expect(controller.trimmedFrontCount, 0);
    controller.dispose();
  });

  test('refilters in place, supports multi-select and opt-in hide settings',
      () async {
    final adapter = _FakeAdapter(BooruApiType.danbooru,
        (_) async => _page([_post(1), _post(2)], more: false));
    final controller = createController(adapter);
    await controller.loadInitial();
    expect(controller.state.hideBookmarked, isFalse);
    expect(controller.state.hideViewed, isFalse);
    controller.setBookmarkedPostIds({'1'});
    controller.markPostViewed('2');
    controller.setHideBookmarked(true);
    expect(controller.state.visiblePosts.map((post) => post.postId), ['2']);
    controller.setHideViewed(true);
    expect(controller.state.visiblePosts, isEmpty);
    expect(controller.state.rawPosts, hasLength(2));
    controller.setHideBookmarked(false);
    controller.setHideViewed(false);
    controller.toggleSelection('1');
    controller.selectAllVisible();
    expect(controller.state.selectedPostIds, {'1', '2'});
    controller.clearSelection();
    expect(controller.state.selectedPostIds, isEmpty);

    final hiddenByRule = {'1'};
    await controller.updatePostFilter((posts) {
      final hidden =
          posts.where((post) => hiddenByRule.contains(post.postId)).toList();
      final visible =
          posts.where((post) => !hiddenByRule.contains(post.postId)).toList();
      return FeedFilterResult(
        visiblePosts: visible,
        hiddenPosts: hidden,
        uniqueHiddenCount: hidden.length,
        matchesByRuleId: const {'synthetic-rule': 1},
      );
    });
    expect(controller.state.visiblePosts.map((post) => post.postId), ['2']);
    expect(controller.state.rawPosts, hasLength(2));
    hiddenByRule.clear();
    await controller
        .updatePostFilter((posts) => FeedFilterResult.allVisible(posts));
    expect(controller.state.visiblePosts, hasLength(2));
    controller.dispose();
  });

  test('FeedSessionsDao save/restore round-trips bounded active state',
      () async {
    final controller = createController(_FakeAdapter(
        BooruApiType.danbooru, (_) async => _page([], more: false)));
    controller.state = FeedState(
      profileId: profileId,
      apiType: BooruApiType.danbooru,
      queryTags: const ['fox', 'rating:general'],
      sortOrder: PostSortOrder.score,
      rawPosts: [_post(8), _post(7)],
      nextCursor: '7',
      nextPage: 4,
      hasMore: true,
      anchorPostId: '7',
      scrollOffset: 32.5,
    );
    await controller.saveSession();
    final restored = createController(_FakeAdapter(
        BooruApiType.danbooru, (_) async => _page([], more: false)));
    expect(await restored.restoreSession(), isTrue);
    expect(restored.state.queryTags, ['fox', 'rating:general']);
    expect(restored.state.sortOrder, PostSortOrder.score);
    expect(restored.state.rawPosts.map((post) => post.postId), ['8', '7']);
    expect(restored.state.nextCursor, '7');
    expect(restored.state.nextPage, 4);
    expect(restored.state.anchorPostId, '7');
    expect(restored.state.scrollOffset, 32.5);
    controller.dispose();
    restored.dispose();
  });

  test('search-only sessions fetch their initial page with effective filters',
      () async {
    await db.feedSessionsDao.upsertSession(FeedSessionsCompanion.insert(
        profileId: profileId, searchQuery: const Value('fox')));
    final adapter = _FakeAdapter(
        BooruApiType.moebooru, (_) async => _page([_post(10)], more: false));
    final controller = createController(adapter);
    await controller.restoreOrLoadQuery(['fox', 'fixed'],
        sortOrder: PostSortOrder.score, ratingFilter: PostRating.general);
    expect(adapter.requests.single.tags, ['fox', 'fixed']);
    expect(adapter.requests.single.sortOrder, PostSortOrder.score);
    expect(adapter.requests.single.ratingFilter, PostRating.general);
    expect(controller.state.rawPosts.single.postId, '10');
    controller.dispose();
  });

  test(
      'cold restoreOrLoadQuery fetches fresh newest posts instead of replaying stale cached snapshots',
      () async {
    final source = createController(_FakeAdapter(
        BooruApiType.moebooru, (_) async => _page([_post(10)], more: false)));
    await source.search(['fox'],
        sortOrder: PostSortOrder.score, ratingFilter: PostRating.general);
    source.updateScrollAnchor(visiblePostId: '10', scrollOffset: 123);
    await source.saveSession();

    final adapter = _FakeAdapter(
        BooruApiType.moebooru, (_) async => _page([_post(99)], more: false));
    final controller = createController(adapter);
    await controller.restoreOrLoadQuery(['fox'],
        sortOrder: PostSortOrder.score, ratingFilter: PostRating.general);
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.tags, ['fox']);
    expect(adapter.requests.single.sortOrder, PostSortOrder.score);
    expect(adapter.requests.single.ratingFilter, PostRating.general);
    expect(controller.state.rawPosts.map((p) => p.postId), ['99']);
    expect(controller.state.scrollOffset, 0);

    // switchProfile also restores only saved query/sort/rating and loads fresh posts.
    final switchAdapter = _FakeAdapter(
        BooruApiType.moebooru, (_) async => _page([_post(100)], more: false));
    await controller.switchProfile(
        profileId: profileId, adapter: switchAdapter);
    expect(switchAdapter.requests, hasLength(1));
    expect(switchAdapter.requests.single.tags, ['fox']);
    expect(switchAdapter.requests.single.sortOrder, PostSortOrder.score);
    expect(switchAdapter.requests.single.ratingFilter, PostRating.general);
    expect(controller.state.rawPosts.map((p) => p.postId), ['100']);
    source.dispose();
    controller.dispose();
  });

  test(
      'session codec encodes trailing contiguous slice matching nextCursor and nextPage without gaps',
      () async {
    const codec = FeedSessionCodec(
      config: RamBudgetConfig(maxSessionSnapshotPosts: 3),
    );
    final state = FeedState(
      profileId: profileId,
      apiType: BooruApiType.danbooru,
      rawPosts: [_post(100), _post(99), _post(98), _post(97), _post(96)],
      nextCursor: '96',
      nextPage: 3,
      hasMore: true,
      anchorPostId: '100',
      scrollOffset: 240,
    );
    final row = await db.feedSessionsDao.upsertSession(
      codec.encode(profileId: profileId, state: state),
    );
    final decoded = codec.decode(row);
    expect(decoded, isNotNull);
    expect(decoded!.posts.map((p) => p.postId), ['98', '97', '96']);
    expect(decoded.nextCursor, '96');
    expect(decoded.nextPage, 3);
    expect(decoded.anchorPostId, isNull);
    expect(decoded.scrollOffset, 0);

    // Restoring and paginating continues directly at 95 with zero skipped gap.
    for (final apiType in [
      BooruApiType.danbooru,
      BooruApiType.gelbooru,
      BooruApiType.sankaku,
    ]) {
      final tokenCursor = apiType == BooruApiType.sankaku ? 'tok_after_96' : '96';
      await db.feedSessionsDao.upsertSession(
        codec.encode(
          profileId: profileId,
          state: state.copyWith(apiType: apiType, nextCursor: tokenCursor),
        ),
      );
      final adapter = _FakeAdapter(apiType, (request) async {
        return _page([_post(95), _post(94)], more: false);
      });
      final restored = createController(
        adapter,
        budget: const RamBudgetConfig(maxSessionSnapshotPosts: 3),
      );
      expect(await restored.restoreSession(), isTrue);
      expect(restored.state.rawPosts.map((p) => p.postId), ['98', '97', '96']);
      await restored.loadMore();
      expect(adapter.requests.single.cursor, tokenCursor);
      expect(restored.state.rawPosts.map((p) => p.postId),
          ['98', '97', '96', '95', '94']);
      restored.dispose();
    }
  });

  test(
      'replaceAdapter cancels in-flight stale requests and immediately uses the new adapter',
      () async {
    final firstStarted = Completer<FeedPageRequest>();
    final firstResult = Completer<FeedPageResult>();
    final oldAdapter = _FakeAdapter(BooruApiType.gelbooru, (request) {
      firstStarted.complete(request);
      return firstResult.future;
    });
    final newAdapter = _FakeAdapter(BooruApiType.gelbooru, (request) async {
      return _page([_post(500)], more: false);
    });

    final controller = createController(oldAdapter);
    final staleLoad = controller.loadInitial();
    final staleRequest = await firstStarted.future;

    controller.replaceAdapter(newAdapter);
    expect(staleRequest.cancelToken!.isCancelled, isTrue);
    expect(controller.state.isLoadingInitial, isFalse);

    firstResult.complete(_page([_post(1)], more: false));
    await staleLoad;
    expect(controller.state.rawPosts, isEmpty);

    await controller.refresh();
    expect(newAdapter.requests, hasLength(1));
    expect(oldAdapter.requests, hasLength(1));
    expect(controller.state.rawPosts.map((p) => p.postId), ['500']);
    controller.dispose();
  });

  test(
      'feedControllerProvider refreshes adapter immediately when booruAdapterForProfileProvider is invalidated',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final staleLoadMoreStarted = Completer<FeedPageRequest>();
    final staleLoadMoreResult = Completer<FeedPageResult>();
    var useUpdatedAdapter = false;
    final oldAdapter = _FakeAdapter(BooruApiType.gelbooru, (request) {
      if (request.cursor == null) {
        return Future.value(_page([_post(10)], cursor: '10', more: true));
      }
      staleLoadMoreStarted.complete(request);
      return staleLoadMoreResult.future;
    });
    final newAdapter = _FakeAdapter(BooruApiType.gelbooru, (request) async {
      return _page([_post(20)], more: false);
    });

    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider.overrideWithValue(db),
      booruAdapterForProfileProvider.overrideWith((ref, id) async =>
          useUpdatedAdapter ? newAdapter : oldAdapter),
    ]);
    addTearDown(container.dispose);

    container.read(feedControllerProvider(profileId));
    for (var i = 0; i < 100; i++) {
      if (container.read(feedControllerProvider(profileId)).rawPosts.isNotEmpty) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(container.read(feedControllerProvider(profileId)).rawPosts.single.postId, '10');

    final controller = container.read(feedControllerProvider(profileId).notifier);
    final inFlightLoadMore = controller.loadMore();
    final staleReq = await staleLoadMoreStarted.future;

    // Simulate editing profile credentials: provider invalidates and resolves newAdapter.
    useUpdatedAdapter = true;
    container.invalidate(booruAdapterForProfileProvider(profileId));
    await container.read(booruAdapterForProfileProvider(profileId).future);

    expect(staleReq.cancelToken!.isCancelled, isTrue);
    staleLoadMoreResult.complete(_page([_post(9)], more: false));
    await inFlightLoadMore;
    expect(container.read(feedControllerProvider(profileId)).rawPosts.map((p) => p.postId), ['10']);

    await controller.refresh();
    expect(newAdapter.requests, hasLength(1));
    expect(container.read(feedControllerProvider(profileId)).rawPosts.map((p) => p.postId), ['20']);
  });

  test('refresh errors preserve already-loaded posts and cursor until retry succeeds',
      () async {
    var failRefresh = false;
    final adapter = _FakeAdapter(BooruApiType.danbooru, (request) async {
      if (failRefresh) {
        throw const KitsuNetworkException(
          code: NetworkErrorCode.forbidden,
          statusCode: 403,
        );
      }
      if (request.cursor == null) {
        return _page([_post(20), _post(19)], cursor: '19', more: true);
      }
      return _page([_post(18)], more: false);
    });
    final controller = createController(adapter);
    await controller.loadInitial();
    expect(controller.state.visiblePosts.map((p) => p.postId), ['20', '19']);
    expect(controller.state.nextCursor, '19');

    failRefresh = true;
    await controller.refresh();
    expect(controller.state.visiblePosts.map((p) => p.postId), ['20', '19']);
    expect(controller.state.rawPosts.map((p) => p.postId), ['20', '19']);
    expect(controller.state.nextCursor, '19');
    expect(controller.state.error?.code, NetworkErrorCode.forbidden);
    expect(controller.state.error?.statusCode, 403);
    expect(controller.state.error?.isPaginationError, isFalse);

    failRefresh = false;
    await controller.refresh();
    expect(controller.state.error, isNull);
    expect(controller.state.visiblePosts.map((p) => p.postId), ['20', '19']);
    controller.dispose();
  });
}
