import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kitsu/app/router/app_router.dart';
import 'package:kitsu/app/router/stage4_labels.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/database.dart';
import 'package:kitsu/core/models/auth_type.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/pools/pools.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/features/viewer/presentation/viewer_info_sheet.dart';
import 'package:kitsu/features/viewer/viewer.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

final comic = BooruPool(
    id: '7',
    name: 'Synthetic_comic',
    postCount: 3,
    category: 'series',
    description: '[b]A synthetic comic[/b]\nwith ordered pages.',
    postIds: const ['30', '10', '20']);
final collection = BooruPool(
    id: '8',
    name: 'Synthetic_collection',
    postCount: 2,
    category: 'collection');
const orderedPosts = [
  BooruPost(postId: '30'),
  BooruPost(postId: '10'),
  BooruPost(postId: '20'),
];

class _PoolRequest {
  _PoolRequest(this.query, this.page, this.cancelToken);
  final String? query;
  final int page;
  final CancelToken? cancelToken;
}

class _PoolsAdapter extends Fake implements BooruAdapter, PoolCapableAdapter {
  final requests = <_PoolRequest>[];
  final opened = <BooruPool>[];
  Future<PoolPageResult> Function(_PoolRequest request)? fetch;
  Future<List<BooruPost>> Function()? open;
  CancelToken? openCancel;
  final postPoolRequests = <String>[];

  @override
  Future<List<BooruPool>> fetchPoolsForPost(String postId,
      {CancelToken? cancelToken}) async {
    postPoolRequests.add(postId);
    return [comic];
  }

  @override
  Future<PoolPageResult> fetchPools({
    String? query,
    int page = 1,
    int limit = 20,
    CancelToken? cancelToken,
  }) async {
    final request = _PoolRequest(query, page, cancelToken);
    requests.add(request);
    return fetch != null
        ? fetch!(request)
        : PoolPageResult(
            pools: [comic, collection], hasMore: false, page: page);
  }

  @override
  Future<List<BooruPost>> fetchPoolPosts(BooruPool pool,
      {int limit = 100, CancelToken? cancelToken}) async {
    opened.add(pool);
    openCancel = cancelToken;
    return open == null ? orderedPosts : open!();
  }
}

class _UnsupportedAdapter extends Fake implements BooruAdapter {}

class _SyntheticBookmarksDao extends Fake implements BookmarksDao {
  @override
  Future<Bookmark?> getBookmarkByProfileAndPostId(
          int profileId, String postId) async =>
      profileId == 1 && postId == '20'
          ? Bookmark(
              id: 1,
              profileId: 1,
              postId: '20',
              tagsJson: '[]',
              addedAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026))
          : null;
}

Future<GoRouter> _pumpPoolRouter(
    WidgetTester tester, _PoolsAdapter adapter) async {
  final profile = ProfileWithServer(
      profile: Profile(
          id: 1,
          serverId: 1,
          name: 'Synthetic profile',
          authType: AuthType.anonymous,
          sortOrder: 0,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026)),
      server: Server(
          id: 1,
          name: 'Synthetic site',
          apiType: BooruApiType.danbooru,
          baseUrl: 'https://synthetic.example.test',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026)),
      alwaysIncludeTags: const []);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const PoolsScreen(profileId: 1)),
    GoRoute(
        path: AppRoutes.viewer,
        builder: (context, state) => FullscreenViewerScreen(
              args: state.extra! as ViewerLaunchArgs,
              labels: viewerLabels(AppLocalizations.of(context)),
            )),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      booruAdapterForProfileProvider.overrideWith((ref, id) async => adapter),
      allProfilesWithServersProvider
          .overrideWith((ref) => Stream.value([profile])),
      bookmarksDaoProvider.overrideWithValue(_SyntheticBookmarksDao()),
      effectiveViewerSettingsProvider
          .overrideWith((ref, id) async => const ViewerSettings()),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  ));
  await tester.pumpAndSettle();
  return router;
}

Future<void> pumpPools(
  WidgetTester tester,
  BooruAdapter adapter, {
  FutureOr<void> Function(List<BooruPost>)? onOpen,
}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      booruAdapterForProfileProvider.overrideWith((ref, id) async => adapter),
      allProfilesWithServersProvider.overrideWith((ref) => Stream.value([])),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PoolsScreen(profileId: 1, onOpenPoolPosts: onOpen),
    ),
  ));
  await tester.pump();
}

Future<void> submitQuery(WidgetTester tester, String query) async {
  await tester.enterText(find.byKey(const Key('pools-search-field')), query);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
}

Future<void> pumpInfoSheet(WidgetTester tester, ViewerLaunchArgs args,
    {Future<void> Function(FutureOr<void> Function())? run}) async {
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
          builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => ViewerInfoSheet(
                    post: orderedPosts.first,
                    args: args,
                    labels: viewerLabels(AppLocalizations.of(context)),
                    run: run ??
                        (action) async {
                          await action();
                        },
                    loadRelatedPosts: (_) async => [],
                    onOpenExternal: (_) async {},
                  ),
                ),
                child: const Text('Open synthetic sheet'),
              )),
    ),
  ));
  await tester.tap(find.text('Open synthetic sheet'));
  await tester.pumpAndSettle();
}

ViewerLaunchArgs poolArgs({
  required ViewerPostPoolsLoader loader,
  ViewerOpenPoolAction? onOpen,
}) =>
    ViewerLaunchArgs(
      posts: orderedPosts,
      initialIndex: 0,
      profileId: 1,
      apiType: BooruApiType.danbooru,
      loadPostPools: loader,
      onOpenPool: onOpen,
    );

void main() {
  testWidgets('renders localized pool metadata and clean descriptions',
      (tester) async {
    final adapter = _PoolsAdapter();
    await pumpPools(tester, adapter);
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(PoolsScreen)));
    expect(find.text(l.poolsTitle), findsOneWidget);
    expect(find.text(l.poolsCategorySeries), findsOneWidget);
    expect(find.text(l.poolsCategoryCollection), findsOneWidget);
    expect(find.text(l.poolsPostCount(3)), findsOneWidget);
    expect(find.text('Synthetic comic'), findsOneWidget);
    expect(find.text('A synthetic comic with ordered pages.'), findsOneWidget);
    expect(find.byKey(const Key('pool-card-7')), findsOneWidget);
    expect(adapter.requests.single.page, 1);
    expect(adapter.requests.single.query, isNull);
  });

  testWidgets('submits trimmed searches and clears back to the first page',
      (tester) async {
    final adapter = _PoolsAdapter();
    adapter.fetch = (request) async => PoolPageResult(
          pools: request.query == null ? [comic, collection] : [comic],
          hasMore: false,
          page: request.page,
        );
    await pumpPools(tester, adapter);
    await tester.pumpAndSettle();
    await submitQuery(tester, '  synthetic_comic  ');
    await tester.pumpAndSettle();
    expect(adapter.requests.last.query, 'synthetic_comic');
    expect(adapter.requests.last.page, 1);
    expect(find.byKey(const Key('pool-card-8')), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(adapter.requests.last.query, isNull);
    expect(find.byKey(const Key('pool-card-8')), findsOneWidget);
  });

  testWidgets('scrolling paginates without duplicating pools', (tester) async {
    final adapter = _PoolsAdapter();
    adapter.fetch = (request) async => PoolPageResult(
          pools: request.page == 1
              ? List.generate(18, (i) => BooruPool(id: '$i', name: 'Pool_$i'))
              : [BooruPool(id: '17', name: 'Duplicate'), collection],
          hasMore: request.page == 1,
          page: request.page,
        );
    await pumpPools(tester, adapter);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(adapter.requests.map((request) => request.page), [1, 2]);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(PoolsScreen)));
    final state = container.read(poolsControllerProvider(1));
    expect(state.pools.where((pool) => pool.id == '17'), hasLength(1));
    expect(state.hasMore, isFalse);
  });

  testWidgets('unsupported adapters show the localized unsupported state',
      (tester) async {
    await pumpPools(tester, _UnsupportedAdapter());
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(PoolsScreen)));
    expect(find.text(l.poolsNotSupported), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets(
      'default route opens the reader at page one with bookmarks and supports a pool round trip',
      (tester) async {
    final adapter = _PoolsAdapter();
    await _pumpPoolRouter(tester, adapter);
    expect(find.text('Synthetic profile'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pool-card-7')));
    await tester.pumpAndSettle();
    final firstViewer = tester
        .widget<FullscreenViewerScreen>(find.byType(FullscreenViewerScreen));
    expect(firstViewer.args.initialIndex, 0);
    expect(
        firstViewer.args.posts.map((post) => post.postId), ['30', '10', '20']);
    expect(firstViewer.args.isBookmarked!(orderedPosts.last), isTrue);
    expect(firstViewer.args.isBookmarked!(orderedPosts.first), isFalse);
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.tap(find.byKey(const Key('viewer-info')));
    await tester.pumpAndSettle();
    expect(adapter.postPoolRequests, ['30']);
    await tester.tap(find.byKey(const Key('viewer-pool-7')));
    await tester.pumpAndSettle();
    expect(find.byType(ViewerInfoSheet), findsNothing);
    expect(adapter.opened, [comic, comic]);
    final poolViewer = tester
        .widget<FullscreenViewerScreen>(find.byType(FullscreenViewerScreen));
    expect(poolViewer.args.initialIndex, 0);
    expect(poolViewer.args.isBookmarked!(orderedPosts.last), isTrue);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await tester.pumpAndSettle();
    expect(find.byType(PoolsScreen), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'viewer pool failures show the pool error and keep the current reader',
      (tester) async {
    final adapter = _PoolsAdapter();
    await _pumpPoolRouter(tester, adapter);
    await tester.tap(find.byKey(const Key('pool-card-7')));
    await tester.pumpAndSettle();
    final pending = Completer<List<BooruPost>>();
    adapter.open = () => pending.future;
    await tester.tap(find.byKey(const Key('viewer-info')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('viewer-pool-7')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final reader = find.byType(FullscreenViewerScreen);
    final l = AppLocalizations.of(
        tester.element(reader));
    final snack = find.descendant(of: reader, matching: find.byType(SnackBar));
    expect(find.descendant(of: snack, matching: find.text(l.poolsLoadingPages)),
        findsOneWidget);
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(find.descendant(of: snack, matching: find.text(l.poolsOpenError)),
        findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.byType(ViewerInfoSheet), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opens ordered pages and only marks the tapped card as loading',
      (tester) async {
    final pending = Completer<List<BooruPost>>();
    final adapter = _PoolsAdapter()..open = () => pending.future;
    List<BooruPost>? opened;
    await pumpPools(tester, adapter, onOpen: (posts) => opened = posts);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pool-card-7')));
    await tester.pump();
    expect(opened, isNull);
    expect(
        find.descendant(
          of: find.byKey(const Key('pool-card-7')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget);
    expect(
        find.descendant(
          of: find.byKey(const Key('pool-card-8')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing);
    pending.complete(orderedPosts);
    await tester.pumpAndSettle();
    expect(adapter.opened, [comic]);
    expect(opened?.map((post) => post.postId), ['30', '10', '20']);
  });

  for (final fail in [false, true]) {
    testWidgets(
        'empty or failed ordered pages show a localized error (fail=$fail)',
        (tester) async {
      final adapter = _PoolsAdapter()
        ..open = () async {
          if (fail) throw StateError('Synthetic failure');
          return [];
        };
      var opened = false;
      await pumpPools(tester, adapter, onOpen: (_) {
        opened = true;
      });
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pool-card-7')));
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(PoolsScreen)));
      expect(find.text(l.poolsOpenError), findsOneWidget);
      expect(opened, isFalse);
    });
  }

  testWidgets('retries a failed initial request and supports pull to refresh',
      (tester) async {
    final adapter = _PoolsAdapter();
    adapter.fetch = (request) async {
      if (adapter.requests.length == 1) throw StateError('Synthetic failure');
      return PoolPageResult(pools: [comic], hasMore: false, page: request.page);
    };
    await pumpPools(tester, adapter);
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(PoolsScreen)));
    expect(find.text(l.poolsLoadError), findsOneWidget);
    await tester.tap(find.text(l.actionRetry));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pool-card-7')), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(adapter.requests.map((request) => request.page), [1, 1, 1]);
  });

  testWidgets('empty results display the localized empty state',
      (tester) async {
    final adapter = _PoolsAdapter()
      ..fetch = (request) async =>
          PoolPageResult(pools: const [], hasMore: false, page: request.page);
    await pumpPools(tester, adapter);
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(PoolsScreen)));
    expect(find.text(l.poolsEmpty), findsOneWidget);
  });

  testWidgets(
      'old successful and failed searches cannot overwrite newer results',
      (tester) async {
    final old = Completer<PoolPageResult>();
    final failed = Completer<PoolPageResult>();
    final adapter = _PoolsAdapter();
    adapter.fetch = (request) async {
      if (request.query == 'old') return old.future;
      if (request.query == 'failed') return failed.future;
      return PoolPageResult(pools: [collection], hasMore: false, page: 1);
    };
    await pumpPools(tester, adapter);
    await tester.pumpAndSettle();
    await submitQuery(tester, 'old');
    final oldCancel = adapter.requests.last.cancelToken!;
    await submitQuery(tester, 'failed');
    final failedCancel = adapter.requests.last.cancelToken!;
    await submitQuery(tester, 'new');
    await tester.pumpAndSettle();
    old.complete(PoolPageResult(pools: [comic], hasMore: true, page: 5));
    failed.completeError(StateError('Synthetic stale failure'));
    await tester.pumpAndSettle();
    expect(oldCancel.isCancelled, isTrue);
    expect(failedCancel.isCancelled, isTrue);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(PoolsScreen)));
    final state = container.read(poolsControllerProvider(1));
    expect(state.query, 'new');
    expect(state.page, 1);
    expect(state.hasError, isFalse);
    expect(state.pools, [collection]);
  });

  testWidgets('disposal cancels listing and ordered-page requests',
      (tester) async {
    final pending = Completer<List<BooruPost>>();
    final adapter = _PoolsAdapter()..open = () => pending.future;
    await pumpPools(tester, adapter);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pool-card-7')));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(adapter.openCancel!.isCancelled, isTrue);
    expect(adapter.requests.single.cancelToken!.isCancelled, isTrue);
    pending.complete(orderedPosts);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'info sheet lazily loads pool cards and pops before opening a pool',
      (tester) async {
    BooruPool? opened;
    var calls = 0;
    var runs = 0;
    await pumpInfoSheet(
        tester,
        poolArgs(
          loader: (post, {cancelToken}) async {
            calls++;
            expect(post.postId, '30');
            expect(cancelToken, isNotNull);
            return [comic];
          },
          onOpen: (pool) {
            opened = pool;
          },
        ), run: (action) async {
      runs++;
      await action();
    });
    final l = AppLocalizations.of(tester.element(find.byType(ViewerInfoSheet)));
    expect(calls, 1);
    expect(find.text(l.viewerPoolsSection), findsOneWidget);
    expect(find.text('Synthetic comic'), findsOneWidget);
    expect(find.text(l.poolsPostCount(3)), findsOneWidget);
    await tester.tap(find.byKey(const Key('viewer-pool-7')));
    await tester.pumpAndSettle();
    expect(opened, same(comic));
    expect(runs, 1);
    expect(find.byType(ViewerInfoSheet), findsNothing);
  });

  testWidgets(
      'optional pool loading stays silent and cancels when sheet closes',
      (tester) async {
    final pending = Completer<List<BooruPool>>();
    CancelToken? token;
    await pumpInfoSheet(tester, poolArgs(loader: (post, {cancelToken}) {
      token = cancelToken;
      return pending.future;
    }));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final sheet = tester.element(find.byType(ViewerInfoSheet));
    expect(
        find.text(AppLocalizations.of(sheet).viewerPoolsSection), findsNothing);
    Navigator.pop(sheet);
    await tester.pumpAndSettle();
    expect(token!.isCancelled, isTrue);
    pending.complete([comic]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed optional pool metadata leaves the info sheet usable',
      (tester) async {
    await pumpInfoSheet(tester, poolArgs(loader: (post, {cancelToken}) async {
      throw StateError('Synthetic failure');
    }));
    final l = AppLocalizations.of(tester.element(find.byType(ViewerInfoSheet)));
    expect(find.text(l.postInfo), findsOneWidget);
    expect(find.text(l.viewerPoolsSection), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
