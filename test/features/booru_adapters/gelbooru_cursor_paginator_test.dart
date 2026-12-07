import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/features/booru_adapters/gelbooru/gelbooru.dart';

class _MockHttpAdapter implements HttpClientAdapter {
  _MockHttpAdapter(this._handler);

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

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

Map<String, dynamic> _syntheticGelbooruPost(
  int id, {
  String tags = 'scenery blue_sky',
}) {
  return <String, dynamic>{
    'id': id,
    'md5': '000000000000000000000000${id.toString().padLeft(8, '0')}',
    'tags': tags,
    'file_url': 'https://img.example.test/images/00/$id.jpg',
    'sample_url': 'https://img.example.test/samples/00/sample_$id.jpg',
    'preview_url': 'https://img.example.test/thumbnails/00/thumbnail_$id.jpg',
    'width': 1200,
    'height': 800,
    'rating': 'general',
    'score': 10,
    'parent_id': 0,
    'has_children': 'false',
    'created_at': 'Mon Nov 10 14:23:11 +0000 2025',
  };
}

void main() {
  group('GelbooruCursorPaginator — Gelbooru pagination ceiling fix', () {
    test(
      'paginates cleanly past 1,200+ posts (>900 ceiling) keeping pid=0 constant and advancing id:<rawMinPostId',
      () async {
        // Synthetic dataset: IDs 10000 down to 8751 (1,250 posts).
        const totalPosts = 1250;
        const pageSize = 100;
        final allPosts = List<Map<String, dynamic>>.generate(
          totalPosts,
          (i) => _syntheticGelbooruPost(10000 - i),
        );

        final mockHttp = _MockHttpAdapter((options) async {
          final tagsParam = options.queryParameters['tags']?.toString() ?? '';
          final limit =
              int.parse(options.queryParameters['limit']?.toString() ?? '100');
          final pid =
              int.parse(options.queryParameters['pid']?.toString() ?? '0');

          // Simulate Gelbooru's ~900-post pid ceiling if pid ever exceeded 8!
          expect(pid, 0, reason: 'Cursor pagination MUST keep pid=0 constant');

          int? maxExclusiveId;
          for (final token in tagsParam.split(' ')) {
            if (token.startsWith('id:<')) {
              maxExclusiveId = int.parse(token.substring(4));
            }
          }

          final matching = allPosts.where((p) {
            final id = p['id'] as int;
            return maxExclusiveId == null || id < maxExclusiveId;
          }).take(limit).toList();

          return _jsonResponse(<String, dynamic>{
            '@attributes': <String, dynamic>{
              'limit': limit,
              'offset': 0,
              'count': totalPosts,
            },
            if (matching.isNotEmpty) 'post': matching,
          });
        });

        const context = BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: BooruApiType.gelbooru,
          baseUrl: 'https://gelbooru.com',
        );
        final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
        final adapter = GelbooruAdapter(siteContext: context, dio: dio);
        final paginator = adapter.createPaginator(
          tags: const <String>['scenery'],
          limit: pageSize,
        );

        final collectedIds = <int>[];
        var pagesFetched = 0;
        while (paginator.hasMore) {
          final outcome = await paginator.fetchNextPage(adapter);
          pagesFetched++;
          collectedIds.addAll(outcome.visiblePosts.map((p) => p.numericId!));
          if (pagesFetched > 20) {
            fail('Unexpected infinite loop in cursor paginator');
          }
        }

        // 12 full pages + 1 short of 50 + an empty page confirming exhaustion.
        expect(pagesFetched, 14);
        expect(collectedIds.length, totalPosts);
        expect(collectedIds.toSet().length, totalPosts);
        expect(collectedIds.first, 10000);
        expect(collectedIds.last, 8751);
        expect(paginator.hasMore, isFalse);

        // Verify page 1 had no id:< cursor, and subsequent pages used strict descending cursors.
        expect(mockHttp.requests[0].queryParameters['tags'], 'scenery');
        expect(mockHttp.requests[0].queryParameters['pid'], 0);
        expect(mockHttp.requests[1].queryParameters['tags'], 'scenery id:<9901');
        expect(mockHttp.requests[1].queryParameters['pid'], 0);
        expect(mockHttp.requests[12].queryParameters['tags'], 'scenery id:<8801');
        expect(mockHttp.requests[12].queryParameters['pid'], 0);
        expect(
            mockHttp.requests[13].queryParameters['tags'], 'scenery id:<8751');
      },
    );

    test('38 of 40 raw posts advances cursor until an empty response',
        () async {
      final mockHttp = _MockHttpAdapter((options) async {
        final tags = options.queryParameters['tags'];
        final start = tags == 'id:<963' ? 962 : 1000;
        final posts = tags == 'id:<925'
            ? <Map<String, dynamic>>[]
            : List.generate(38, (i) => _syntheticGelbooruPost(start - i));
        return _jsonResponse(<String, dynamic>{
          '@attributes': <String, dynamic>{
            'limit': 40,
            'offset': 0,
            'count': 5000
          },
          'post': posts,
        });
      });
      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      addTearDown(() => dio.close());
      final adapter = GelbooruAdapter(
        siteContext: const BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: BooruApiType.gelbooru,
          baseUrl: 'https://gelbooru.com',
        ),
        dio: dio,
      );
      final paginator = adapter.createPaginator(limit: 40);

      for (final minId in <int>[963, 925]) {
        final page = await paginator.fetchNextPage(adapter);
        expect(page.rawPostCount, 38);
        expect(page.rawMinPostId, minId);
        expect(page.nextCursor, minId);
        expect(page.hasMore, isTrue);
        expect(page.reachedEnd, isFalse);
      }
      final empty = await paginator.fetchNextPage(adapter);
      expect(empty.rawPostCount, 0);
      expect(empty.hasMore, isFalse);
      expect(empty.reachedEnd, isTrue);
      expect(mockHttp.requests.map((r) => r.queryParameters['tags']),
          <String?>[null, 'id:<963', 'id:<925']);
      expect(mockHttp.requests.every((r) => r.queryParameters['pid'] == 0),
          isTrue);
    });

    test(
      'computes rawMinPostId BEFORE local blacklist filtering so 100%-blacklisted pages still advance',
      () async {
        // Page 1: IDs 500..497 (all tagged `blocked_tag`)
        // Page 2: IDs 496..493 (tagged `clean_tag`)
        // Page 3: empty
        final pages = <List<Map<String, dynamic>>>[
          <Map<String, dynamic>>[
            _syntheticGelbooruPost(500, tags: 'blocked_tag'),
            _syntheticGelbooruPost(499, tags: 'blocked_tag'),
            _syntheticGelbooruPost(498, tags: 'blocked_tag'),
            _syntheticGelbooruPost(497, tags: 'blocked_tag'),
          ],
          <Map<String, dynamic>>[
            _syntheticGelbooruPost(496, tags: 'clean_tag'),
            _syntheticGelbooruPost(495, tags: 'clean_tag'),
            _syntheticGelbooruPost(494, tags: 'clean_tag'),
            _syntheticGelbooruPost(493, tags: 'clean_tag'),
          ],
          <Map<String, dynamic>>[],
        ];
        var callIndex = 0;

        final mockHttp = _MockHttpAdapter((options) async {
          final current = pages[callIndex++];
          return _jsonResponse(<String, dynamic>{
            '@attributes': <String, dynamic>{
              'limit': 4,
              'offset': 0,
              'count': 8,
            },
            if (current.isNotEmpty) 'post': current,
          });
        });

        const context = BooruSiteContext(
          serverId: 1,
          profileId: 1,
          apiType: BooruApiType.gelbooru,
          baseUrl: 'https://gelbooru.com',
        );
        final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
        final adapter = GelbooruAdapter(siteContext: context, dio: dio);
        final paginator = adapter.createPaginator(limit: 4);

        bool blacklistFilter(BooruPost p) => !p.tags.contains('blocked_tag');

        // Page 1 is 100% locally blacklisted, yet cursor MUST advance to 497!
        final outcome1 = await paginator.fetchNextPage(
          adapter,
          filter: blacklistFilter,
        );
        expect(outcome1.visiblePosts, isEmpty);
        expect(outcome1.hiddenCount, 4);
        expect(outcome1.rawPostCount, 4);
        expect(outcome1.rawMinPostId, 497);
        expect(outcome1.nextCursor, 497);
        expect(outcome1.hasMore, isTrue);
        expect(paginator.consecutiveEmptyFilteredPages, 1);

        // Page 2 must query `id:<497` with `pid=0` and recover visible posts.
        final outcome2 = await paginator.fetchNextPage(
          adapter,
          filter: blacklistFilter,
        );
        expect(mockHttp.requests[1].queryParameters['tags'], 'id:<497');
        expect(mockHttp.requests[1].queryParameters['pid'], 0);
        expect(outcome2.visiblePosts.map((p) => p.numericId), <int>[496, 495, 494, 493]);
        expect(outcome2.hiddenCount, 0);
        expect(outcome2.nextCursor, 493);
        expect(outcome2.hasMore, isTrue);
        expect(paginator.consecutiveEmptyFilteredPages, 0);

        // Page 3 is empty -> true end of feed.
        final outcome3 = await paginator.fetchNextPage(
          adapter,
          filter: blacklistFilter,
        );
        expect(outcome3.visiblePosts, isEmpty);
        expect(outcome3.rawPostCount, 0);
        expect(outcome3.hasMore, isFalse);
        expect(outcome3.reachedEnd, isTrue);
      },
    );

    test(
      'stops cleanly after maxConsecutiveEmptyFilteredPages to prevent runaway rate-limit loops',
      () {
        final paginator = GelbooruCursorPaginator(
          limit: 2,
          maxConsecutiveEmptyFilteredPages: 2,
        );

        final p1 = paginator.consumePage(
          const FeedPageResult(
            posts: <BooruPost>[
              BooruPost(postId: '200', numericId: 200, tags: <String>['nope']),
              BooruPost(postId: '199', numericId: 199, tags: <String>['nope']),
            ],
            hasMore: true,
            rawMinPostId: 199,
            rawPostCount: 2,
          ),
          filter: (p) => !p.tags.contains('nope'),
        );
        expect(p1.hasMore, isTrue);
        expect(p1.stoppedByEmptyPageLimit, isFalse);

        final p2 = paginator.consumePage(
          const FeedPageResult(
            posts: <BooruPost>[
              BooruPost(postId: '198', numericId: 198, tags: <String>['nope']),
              BooruPost(postId: '197', numericId: 197, tags: <String>['nope']),
            ],
            hasMore: true,
            rawMinPostId: 197,
            rawPostCount: 2,
          ),
          filter: (p) => !p.tags.contains('nope'),
        );
        expect(p2.hasMore, isFalse);
        expect(p2.stoppedByEmptyPageLimit, isTrue);
        expect(paginator.hasMore, isFalse);
      },
    );

    group('Pre-existing id: constraints handling', () {
      test('tightens pre-existing id:<N without emitting duplicate id:< tags', () {
        final plan = GelbooruCursorPaginator.planRequest(
          const FeedPageRequest(
            tags: <String>['1girl', 'id:<1000', 'blue_hair'],
            cursor: '850',
            limit: 40,
          ),
        );
        expect(plan.usesCursorMode, isTrue);
        expect(plan.pid, 0);
        expect(plan.tags, <String>['1girl', 'id:<850', 'blue_hair']);
        expect(plan.tags.where((t) => t.startsWith('id:')).length, 1);
      });

      test('tightens pre-existing id:<=N without emitting duplicate tags', () {
        final plan = GelbooruCursorPaginator.planRequest(
          const FeedPageRequest(
            tags: <String>['scenery', 'id:<=1000'],
            cursor: '900',
            limit: 40,
          ),
        );
        expect(plan.usesCursorMode, isTrue);
        expect(plan.pid, 0);
        expect(plan.tags, <String>['scenery', 'id:<900']);
        expect(plan.tags.where((t) => t.startsWith('id:')).length, 1);
      });

      test('preserves tighter user upper bound when cursor is larger', () {
        final plan = GelbooruCursorPaginator.planRequest(
          const FeedPageRequest(
            tags: <String>['scenery', 'id:<700'],
            cursor: '850',
            limit: 40,
          ),
        );
        expect(plan.tags, <String>['scenery', 'id:<700']);
        expect(plan.appliedCursor, 700);
      });

      test('stops at user lower bound id:>M without requesting impossible range', () {
        final paginator = GelbooruCursorPaginator(
          baseTags: const <String>['scenery', 'id:>500'],
          limit: 2,
        );

        // First page returns 505, 502 -> cursor 502 can still reach 501 (>500).
        final o1 = paginator.consumePage(
          const FeedPageResult(
            posts: <BooruPost>[
              BooruPost(postId: '505', numericId: 505),
              BooruPost(postId: '502', numericId: 502),
            ],
            hasMore: true,
            rawMinPostId: 502,
            rawPostCount: 2,
          ),
        );
        expect(o1.hasMore, isTrue);
        expect(o1.nextCursor, 502);

        final nextPlan =
            GelbooruCursorPaginator.planRequest(paginator.nextRequest());
        expect(nextPlan.tags, <String>['scenery', 'id:>500', 'id:<502']);
        expect(nextPlan.skipNetworkFetch, isFalse);

        // Next page reaches 501 -> since id:>500 means >=501, id:<501 is empty!
        final o2 = paginator.consumePage(
          const FeedPageResult(
            posts: <BooruPost>[
              BooruPost(postId: '501', numericId: 501),
              BooruPost(postId: '501', numericId: 501),
            ],
            hasMore: true,
            rawMinPostId: 501,
            rawPostCount: 2,
          ),
        );
        expect(o2.hasMore, isFalse);
        expect(o2.reachedEnd, isTrue);
        expect(o2.nextCursor, isNull);
      });

      test('rewrites id:M..N range cleanly and stops when lower bound reached', () {
        final plan = GelbooruCursorPaginator.planRequest(
          const FeedPageRequest(
            tags: <String>['scenery', 'id:500..1000'],
            cursor: '850',
            limit: 40,
          ),
        );
        expect(plan.skipNetworkFetch, isFalse);
        expect(plan.tags, <String>['scenery', 'id:500..849']);

        // When cursor hits 500, no IDs < 500 satisfy >= 500 -> skip fetch!
        final exhaustedPlan = GelbooruCursorPaginator.planRequest(
          const FeedPageRequest(
            tags: <String>['scenery', 'id:500..1000'],
            cursor: '500',
            limit: 40,
          ),
        );
        expect(exhaustedPlan.skipNetworkFetch, isTrue);
      });

      test('preserves lower bound when id:<N appears before id:M..N', () {
        final plan = GelbooruCursorPaginator.planRequest(
          const FeedPageRequest(
            tags: <String>['scenery', 'id:<5000', 'id:1000..6000'],
            cursor: '4000',
            limit: 40,
          ),
        );
        expect(plan.skipNetworkFetch, isFalse);
        expect(plan.tags, <String>['scenery', 'id:1000..3999']);
      });

      test('preserves tighter lower bound across multiple overlapping id:M..N and id:>M tags', () {
        final dualRangePlan = GelbooruCursorPaginator.planRequest(
          const FeedPageRequest(
            tags: <String>['id:1000..6000', 'id:2000..5000'],
            cursor: '4000',
            limit: 40,
          ),
        );
        expect(dualRangePlan.skipNetworkFetch, isFalse);
        expect(dualRangePlan.tags, <String>['id:2000..3999']);

        final mixedLowerPlan = GelbooruCursorPaginator.planRequest(
          const FeedPageRequest(
            tags: <String>['scenery', 'id:>1500', 'id:1000..6000'],
            cursor: '4000',
            limit: 40,
          ),
        );
        expect(mixedLowerPlan.skipNetworkFetch, isFalse);
        expect(mixedLowerPlan.tags, <String>['scenery', 'id:1501..3999']);
      });

      test('never paginates further for exact id:X constraint', () {
        final paginator = GelbooruCursorPaginator(
          baseTags: const <String>['id:12345'],
          limit: 1,
        );
        final outcome = paginator.consumePage(
          const FeedPageResult(
            posts: <BooruPost>[BooruPost(postId: '12345', numericId: 12345)],
            hasMore: true,
            rawMinPostId: 12345,
            rawPostCount: 1,
          ),
        );
        expect(outcome.visiblePosts, hasLength(1));
        expect(outcome.hasMore, isFalse);
        expect(outcome.reachedEnd, isTrue);
        expect(outcome.nextCursor, isNull);
      });
    });

    test(
      'deduplicates overlapping IDs and triggers loop guard on non-decreasing cursor',
      () {
        final paginator = GelbooruCursorPaginator(limit: 2);

        final p1 = paginator.consumePage(
          const FeedPageResult(
            posts: <BooruPost>[
              BooruPost(postId: '300', numericId: 300),
              BooruPost(postId: '299', numericId: 299),
            ],
            hasMore: true,
            rawMinPostId: 299,
            rawPostCount: 2,
          ),
        );
        expect(p1.hasMore, isTrue);
        expect(p1.nextCursor, 299);

        // Misbehaving server ignores `id:<299` and returns 300, 299 again!
        final p2 = paginator.consumePage(
          const FeedPageResult(
            posts: <BooruPost>[
              BooruPost(postId: '300', numericId: 300),
              BooruPost(postId: '299', numericId: 299),
            ],
            hasMore: true,
            rawMinPostId: 299,
            rawPostCount: 2,
          ),
        );
        expect(p2.visiblePosts, isEmpty);
        expect(p2.duplicateCount, 2);
        expect(p2.hasMore, isFalse);
        expect(p2.stoppedByLoopGuard, isTrue);
        expect(paginator.hasMore, isFalse);
      },
    );

    test('falls back to standard pid pagination for PostSortOrder.score and explicit order:score', () async {
      final mockHttp = _MockHttpAdapter((options) async {
        final pid = int.parse(options.queryParameters['pid'].toString());
        if (pid == 0) {
          return _jsonResponse(<String, dynamic>{
            '@attributes': <String, dynamic>{'limit': 2, 'offset': 0, 'count': 3},
            'post': <Map<String, dynamic>>[
              _syntheticGelbooruPost(10),
              _syntheticGelbooruPost(900),
            ],
          });
        }
        return _jsonResponse(<String, dynamic>{
          '@attributes': <String, dynamic>{'limit': 2, 'offset': 2, 'count': 3},
          'post': <Map<String, dynamic>>[
            _syntheticGelbooruPost(500),
          ],
        });
      });

      const context = BooruSiteContext(
        serverId: 1,
        profileId: 1,
        apiType: BooruApiType.gelbooru,
        baseUrl: 'https://gelbooru.com',
      );
      final dio = KitsuHttpClient.createDio(httpClientAdapter: mockHttp);
      final adapter = GelbooruAdapter(siteContext: context, dio: dio);

      // 1) Explicit PostSortOrder.score
      final scorePaginator = adapter.createPaginator(
        tags: const <String>['scenery'],
        limit: 2,
        sortOrder: PostSortOrder.score,
      );
      expect(scorePaginator.usesCursorMode, isFalse);

      final o1 = await scorePaginator.fetchNextPage(adapter);
      expect(o1.hasMore, isTrue);
      expect(o1.nextCursor, isNull);
      expect(mockHttp.requests[0].queryParameters['pid'], 0);
      expect(
        mockHttp.requests[0].queryParameters['tags'],
        'scenery sort:score:desc',
      );

      final o2 = await scorePaginator.fetchNextPage(adapter);
      expect(o2.hasMore, isFalse);
      expect(o2.reachedEnd, isTrue);
      expect(mockHttp.requests[1].queryParameters['pid'], 1);

      // 2) Explicit `order:score` metatag inside user tags also disables cursor mode
      final explicitTagPaginator = adapter.createPaginator(
        tags: const <String>['scenery', 'order:score'],
        limit: 2,
        sortOrder: PostSortOrder.newest,
      );
      expect(explicitTagPaginator.usesCursorMode, isFalse);
    });
  });
}
