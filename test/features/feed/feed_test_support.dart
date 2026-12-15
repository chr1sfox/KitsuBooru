import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/app/app.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/booru_adapters/booru_adapters.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/search/search.dart';

List<String> recordClipboardWrites(WidgetTester tester) {
  final writes = <String>[];
  tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      writes.add((call.arguments as Map)['text'] as String);
    }
    return null;
  });
  return writes;
}

/// Synthetic, metadata-only posts: widget tests never request remote images.
List<BooruPost> syntheticPosts(int count, {int offset = 0}) => List.generate(
    count,
    (i) => BooruPost(
          postId: '${1000 - i - offset}',
          numericId: 1000 - i - offset,
          width: 120,
          height: i.isEven ? 160 : 120,
          rating: PostRating.general,
          tags: [i == 0 ? 'blocked_tag' : 'fox_ears', 'synthetic'],
          tagCategories: const {'fox_ears': TagCategory.character},
        ));

class WidgetTestAdapter implements BooruAdapter {
  WidgetTestAdapter(
      {List<BooruPost>? posts, this.apiType = BooruApiType.moebooru})
      : posts = posts ?? syntheticPosts(6);
  List<BooruPost> posts;
  final requests = <FeedPageRequest>[];
  final prefixes = <String>[];
  Future<FeedPageResult> Function(FeedPageRequest)? fetch;
  @override
  final BooruApiType apiType;
  @override
  BooruCapabilities get capabilities => const BooruCapabilities(
        supportedAuthTypes: {AuthType.anonymous},
        paginationMode: BooruPaginationMode.page,
        supportsIdCursorPagination: false,
        supportedSorts: {PostSortOrder.newest, PostSortOrder.score},
        supportsTagAutocomplete: true,
        supportsTagCategories: true,
        supportsTagAliases: true,
        supportsMetatags: true,
        supportsServerFavorites: false,
        supportsBatchPostLookup: false,
        hasExpiringMediaUrls: false,
        maxTagsPerQueryAnonymous: 2,
        maxPostsPerPage: 100,
        supportsAnonymousBrowsing: true,
      );
  @override
  Future<FeedPageResult> fetchPosts(FeedPageRequest request) async {
    requests.add(request);
    return fetch != null
        ? fetch!(request)
        : FeedPageResult(
            posts: posts, hasMore: false, rawPostCount: posts.length);
  }

  @override
  Future<List<BooruTagSuggestion>> autocompleteTags(String prefix,
      {int limit = 20, CancelToken? cancelToken}) async {
    prefixes.add(prefix);
    return const [
      BooruTagSuggestion(
          name: 'fox_ears',
          category: TagCategory.character,
          postCount: 123,
          antecedentName: 'fox_alias')
    ];
  }

  @override
  Future<BooruPost?> fetchPostById(String postId,
          {CancelToken? cancelToken}) async =>
      null;
  @override
  Future<List<BooruPost>> fetchPostsByIds(List<String> postIds,
          {CancelToken? cancelToken}) async =>
      [];
  @override
  Future<RefreshedPostMedia> refreshPostMedia(String postId,
          {CancelToken? cancelToken}) async =>
      RefreshedPostMedia(postId: postId);
  @override
  Future<bool> validateCredentials({CancelToken? cancelToken}) async => true;
  @override
  String buildPostPageUrl(String postId) =>
      'https://synthetic.example.test/posts/$postId';
}

class FeedTestApp {
  FeedTestApp(
      this.db, this.container, this.adapter, this.profileId, this.serverId);
  final KitsuDatabase db;
  final ProviderContainer container;
  final WidgetTestAdapter adapter;
  final int profileId;
  final int serverId;
  FeedController get controller =>
      container.read(feedControllerProvider(profileId).notifier);
  FeedState get state => container.read(feedControllerProvider(profileId));
  static Future<FeedTestApp> create(
      {WidgetTestAdapter? adapter,
      List<Override> overrides = const [],
      bool withProfile = true,
      bool waitForFeed = true,
      Future<BooruAdapter> Function(Ref)? adapterResolver,
      BooruApiType apiType = BooruApiType.moebooru,
      List<String> alwaysTags = const []}) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    var serverId = 0;
    var profileId = 0;
    if (withProfile) {
      serverId = await db.serversDao.insertServer(ServersCompanion.insert(
          name: 'Synthetic site',
          apiType: apiType,
          baseUrl: 'https://synthetic.example.test'));
      profileId = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
          serverId: serverId,
          name: 'Synthetic profile',
          alwaysIncludeTagsJson: alwaysTags.isEmpty
              ? const Value.absent()
              : Value('["${alwaysTags.join('","')}"]')));
    }
    final fake = adapter ?? WidgetTestAdapter();
    final container = ProviderContainer(overrides: [
      ...overrides,
      kitsuDatabaseProvider.overrideWithValue(db),
      booruAdapterForProfileProvider.overrideWith((ref, id) async =>
          adapterResolver == null ? fake : await adapterResolver(ref)),
    ]);
    await container.read(activeProfileProvider.future);
    if (withProfile && waitForFeed) {
      container.read(feedControllerProvider(profileId));
      await waitUntil(() =>
          container
              .read(feedControllerProvider(profileId))
              .rawPosts
              .isNotEmpty ||
          container.read(feedControllerProvider(profileId)).error != null);
    }
    return FeedTestApp(db, container, fake, profileId, serverId);
  }

  Future<void> close() async {
    container.dispose();
    await db.close();
  }
}

Future<void> waitUntil(bool Function() condition) async {
  for (var i = 0; i < 200; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  throw StateError('Synthetic state did not settle');
}

Future<void> pumpTestApp(WidgetTester tester, FeedTestApp app,
    {String language = 'en'}) async {
  await tester.pumpWidget(UncontrolledProviderScope(
      container: app.container, child: KitsuApp(locale: Locale(language))));
  await flushUi(tester);
}

Future<void> flushUi(WidgetTester tester) async {
  // Alternate SQLite I/O with frames that can schedule dependent stream reads.
  for (var i = 0; i < 8; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}
