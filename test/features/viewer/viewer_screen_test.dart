import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/models/auth_type.dart';
import 'package:kitsu/core/network/network.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/core/security/site_verification_service.dart';
import 'package:kitsu/core/security/site_web_session_store.dart';
import 'package:kitsu/features/booru_adapters/providers/booru_adapter_providers.dart';
import 'package:kitsu/features/booru_adapters/gelbooru/gelbooru_adapter.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_media_refresh_service.dart';
import 'package:kitsu/features/booru_adapters/sankaku/sankaku_url_utils.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/viewer/viewer.dart';
import 'package:kitsu/features/viewer/presentation/viewer_info_sheet.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:video_player/video_player.dart';

import '../feed/feed_test_support.dart';
import '../../media_cache_test_support.dart';

const first = BooruPost(
  postId: '101',
  sourceUrl: 'https://booru.example.test/posts/101',
  sampleUrl: 'https://cdn.example.test/sample-101.jpg',
  originalUrl: 'https://cdn.example.test/original-101.png',
  width: 1200,
  height: 900,
  rating: PostRating.general,
  tags: ['fox_ears', 'synthetic_artist'],
  tagCategories: {
    'fox_ears': TagCategory.character,
    'synthetic_artist': TagCategory.artist,
  },
  parentId: '100',
  hasChildren: true,
);
const second = BooruPost(
    postId: '102',
    sampleUrl: 'https://cdn.example.test/sample-102.gif',
    originalUrl: 'https://cdn.example.test/original-102.gif',
    mediaFormat: 'gif',
    isAnimated: true);
const movie = BooruPost(
    postId: '103',
    sampleUrl: 'https://cdn.example.test/sample-103.mp4',
    originalUrl: 'https://cdn.example.test/original-103.webm',
    mediaFormat: 'webm',
    isVideo: true);

class RecordingActions implements ViewerExternalActions {
  final opened = <String>[];
  final shared = <(String, String?)>[];
  bool fail = false;
  @override
  Future<void> openExternalUrl(String url) async {
    if (fail) throw StateError('synthetic private platform error');
    opened.add(url);
  }

  @override
  Future<void> sharePost({required String text, String? url}) async {
    if (fail) throw StateError('synthetic private platform error');
    shared.add((text, url));
  }
}

class FakeVideo extends ValueNotifier<VideoPlayerValue>
    implements ViewerVideoController {
  FakeVideo(this.url, this.owner)
      : super(const VideoPlayerValue.uninitialized());
  final Uri url;
  final VideoFactory owner;
  bool disposed = false;
  Completer<void>? initializeGate;
  Completer<void>? disposeGate;
  int callsAfterDispose = 0;
  int playCalls = 0;
  int pauseCalls = 0;
  void _check() {
    if (disposed) ++callsAfterDispose;
  }

  @override
  Future<void> initialize() async {
    await initializeGate?.future;
    if (disposed) return;
    value = value.copyWith(
        isInitialized: true,
        duration: const Duration(seconds: 60),
        size: const Size(640, 480));
  }

  @override
  Future<void> play() async {
    ++playCalls;
    _check();
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    ++pauseCalls;
    _check();
    value = value.copyWith(isPlaying: false);
  }

  @override
  Future<void> setVolume(double volume) async {
    _check();
    value = value.copyWith(volume: volume);
  }

  @override
  Future<void> setLooping(bool looping) async {
    _check();
    value = value.copyWith(isLooping: looping);
  }

  @override
  Future<void> seekTo(Duration position) async {
    _check();
    value = value.copyWith(position: position);
  }

  @override
  Future<void> dispose() async {
    if (disposed) throw StateError('double dispose');
    await disposeGate?.future;
    disposed = true;
    --owner.live;
    owner.events.add('dispose:${url.path}');
    super.dispose();
  }

  @override
  Widget buildView() => const SizedBox.expand(key: Key('fake-video-surface'));
}

class VideoFactory {
  final videos = <FakeVideo>[];
  final events = <String>[];
  int live = 0;
  int peak = 0;
  Completer<void>? initializeGate;
  final headers = <Map<String, String>>[];
  FakeVideo create(Uri url, Map<String, String> httpHeaders) {
    headers.add(httpHeaders);
    ++live;
    if (live > peak) peak = live;
    events.add('create:${url.path}');
    final controller = FakeVideo(url, this)..initializeGate = initializeGate;
    videos.add(controller);
    return controller;
  }
}

class RecordingRefresh extends Mock implements SankakuMediaRefreshService {
  final calls = <(int, String, MediaVariant, int?)>[];
  SankakuMediaResolutionStatus status = SankakuMediaResolutionStatus.refreshed;
  Completer<SankakuMediaResolution>? gate;
  CancelToken? lastCancel;
  String? sourceUrl;

  @override
  Future<SankakuMediaResolution> resolveBookmarkMedia({
    required int profileId,
    required String postId,
    MediaVariant preferredVariant = MediaVariant.thumbnail,
    Bookmark? bookmark,
    bool forceRefresh = false,
    CancelToken? cancelToken,
  }) async {
    calls.add((profileId, postId, preferredVariant, null));
    lastCancel = cancelToken;
    return gate != null
        ? gate!.future
        : SankakuMediaResolution(
            profileId: profileId,
            postId: postId,
            status: status,
            sourceUrl: sourceUrl,
            sampleUrl: 'https://cdn.example.test/fresh-$postId.jpg',
            originalUrl: 'https://cdn.example.test/fresh-$postId.png');
  }

  @override
  Future<SankakuMediaResolution> resolveAfterMediaLoadError({
    required int profileId,
    required String postId,
    int? httpStatusCode,
    MediaVariant preferredVariant = MediaVariant.thumbnail,
    Bookmark? bookmark,
    CancelToken? cancelToken,
  }) async {
    calls.add((profileId, postId, preferredVariant, httpStatusCode));
    lastCancel = cancelToken;
    return gate != null
        ? gate!.future
        : SankakuMediaResolution(
            profileId: profileId,
            postId: postId,
            status: status,
            sourceUrl: sourceUrl,
            sampleUrl: 'https://cdn.example.test/fresh-$postId.jpg',
            originalUrl: 'https://cdn.example.test/fresh-$postId.png');
  }
}

class _PostPageAdapter extends Mock implements BooruAdapter {
  _PostPageAdapter(this.onFetch);
  final Future<BooruPost?> Function(String) onFetch;
  final requestedIds = <String>[];
  CancelToken? lastCancel;

  @override
  Future<BooruPost?> fetchPostById(String postId, {CancelToken? cancelToken}) {
    requestedIds.add(postId);
    lastCancel = cancelToken;
    return onFetch(postId);
  }
}

class _SequentialSankakuAdapter implements BooruAdapter {
  int refreshCalls = 0;

  @override
  Future<RefreshedPostMedia> refreshPostMedia(String postId,
      {CancelToken? cancelToken}) async {
    ++refreshCalls;
    if (refreshCalls == 1) {
      throw const KitsuNetworkException(
        code: NetworkErrorCode.serverUnavailable,
        message: 'synthetic transient error',
        statusCode: 503,
      );
    }
    return RefreshedPostMedia(
      postId: postId,
      sampleUrl: 'https://cdn.example.test/recovered-$postId.jpg',
      originalUrl: 'https://cdn.example.test/recovered-$postId.png',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CategoryAdapter extends Mock
    implements BooruAdapter, TagCategoryResolver {
  final calls = <List<String>>[];
  final gate = Completer<Map<String, TagCategory>>();
  CancelToken? cancel;

  @override
  Future<Map<String, TagCategory>> fetchTagCategories(List<String> names,
      {CancelToken? cancelToken}) {
    calls.add(names);
    cancel = cancelToken;
    return gate.future;
  }
}

class _SettledCategoryAdapter extends Mock
    implements BooruAdapter, TagCategoryResolver {
  final calls = <List<String>>[];
  final tokens = <CancelToken?>[];
  KitsuNetworkException? failure;
  Completer<Map<String, TagCategory>>? gate;

  @override
  Future<Map<String, TagCategory>> fetchTagCategories(List<String> names,
      {CancelToken? cancelToken}) async {
    calls.add(List.of(names));
    tokens.add(cancelToken);
    if (failure != null) throw failure!;
    if (gate != null) return gate!.future;
    return {for (final name in names) name: TagCategory.artist};
  }
}

class _BackgroundCategoryAdapter extends Mock
    implements BooruAdapter, PostTagCategoryResolver {
  final calls = <({List<String> names, bool background})>[];
  final backgroundGate = Completer<Map<String, TagCategory>>();
  final foregroundGate = Completer<Map<String, TagCategory>>();

  @override
  Future<Map<String, TagCategory>> fetchPostTagCategories(
      String postId, List<String> tagNames,
      {bool background = false, CancelToken? cancelToken}) {
    calls.add((names: List.of(tagNames), background: background));
    return background ? backgroundGate.future : foregroundGate.future;
  }
}

class _VerificationService extends Mock implements SiteVerificationService {}

class _BuildContext extends Fake implements BuildContext {}

class _VerificationAdapter extends Mock
    implements
        BooruAdapter,
        PostTagCategoryResolver,
        SiteHtmlVerificationAware {
  bool verified = false;
  int loads = 0;
  int resets = 0;
  int ratingFetches = 0;
  final requestedNames = <List<String>>[];
  final ratingGate = Completer<BooruPost?>();
  Completer<Map<String, TagCategory>>? categoryGate;
  @override
  bool get needsHtmlVerification => !verified;
  @override
  bool get isMetadataRateLimited => false;
  @override
  String? get htmlVerificationBaseUrl => 'https://verification.example.test';
  @override
  void clearHtmlVerificationCooldown() {
    resets++;
    verified = true;
  }

  @override
  PostRating? htmlRatingForPost(String postId) =>
      verified ? PostRating.explicit : null;
  @override
  Future<Map<String, TagCategory>> fetchPostTagCategories(
      String id, List<String> names,
      {bool background = false, CancelToken? cancelToken}) async {
    loads++;
    requestedNames.add(List.of(names));
    if (categoryGate != null) return categoryGate!.future;
    return verified ? {for (final name in names) name: TagCategory.artist} : {};
  }

  @override
  Future<BooruPost?> fetchPostById(String id, {CancelToken? cancelToken}) {
    ratingFetches++;
    return ratingGate.future;
  }
}

class _LivePosts extends ValueNotifier<List<BooruPost>> {
  _LivePosts(super.value);

  bool get isObserved => hasListeners;
}

class Harness {
  Harness(
      {this.settings = const ViewerSettings(),
      this.pendingSettings,
      this.language = 'en',
      this.adapter,
      this.database,
      this.verification,
      this.renderImages = false,
      SankakuMediaRefreshService? refreshService,
      this.labels = const ViewerLabels(
          sample: "Sample",
          loadOriginal: "Load original",
          downloadOriginal: "Download original",
          openSource: "Open source page",
          share: "Share",
          copyLink: "Copy link",
          fullscreen: "Toggle fullscreen",
          play: "Play",
          pause: "Pause",
          mute: "Mute",
          unmute: "Unmute",
          seek: "Video position",
          parentPost: "Parent post",
          childPosts: "Child posts",
          mediaError: "Unable to load media.",
          actionError: "Unable to complete this action.",
          fileSize: "File size")})
      : _customRefreshService = refreshService;
  final ViewerSettings settings;
  final Future<ViewerSettings>? pendingSettings;
  final String language;
  final BooruAdapter? adapter;
  final KitsuDatabase? database;
  final SiteVerificationService? verification;
  final bool renderImages;
  final tickerEnabled = ValueNotifier(true);
  final ViewerLabels labels;
  final actions = RecordingActions();
  final videos = VideoFactory();
  final refresh = RecordingRefresh();
  final SankakuMediaRefreshService? _customRefreshService;
  final images = <String, CachedNetworkImage>{};
  final failures = <String, Object>{};
  final systemUi = <String>[];
  late ProviderContainer container;

  Future<void> boot(WidgetTester tester, ViewerLaunchArgs args,
      {bool settle = true}) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
        systemUi.add(call.arguments.toString());
      }
      return null;
    });
    container = ProviderContainer(overrides: [
      if (database != null) kitsuDatabaseProvider.overrideWithValue(database!),
      if (verification != null)
        siteVerificationServiceProvider.overrideWithValue(verification!),
      if (adapter != null)
        booruAdapterForProfileProvider
            .overrideWith((ref, id) async => adapter!),
      effectiveViewerSettingsProvider
          .overrideWith((ref, id) async => pendingSettings ?? settings),
      viewerExternalActionsProvider.overrideWithValue(actions),
      viewerVideoControllerFactoryProvider.overrideWithValue(videos.create),
      sankakuMediaRefreshServiceProvider
          .overrideWithValue(_customRefreshService ?? refresh),
      viewerImageBuilderProvider.overrideWithValue((context, image) {
        images[image.imageUrl] = image;
        final failure = failures[image.imageUrl];
        if (failure != null) {
          return image.errorWidget!(context, image.imageUrl, failure);
        }
        if (renderImages) return image;
        return ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest);
      }),
    ]);
    container.read(viewerSettingsProvider.notifier).update(settings);
    if (database != null) container.read(kitsuDatabaseProvider);
    addTearDown(container.dispose);
    addTearDown(tickerEnabled.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
            builder: (context) => Scaffold(
                  body: TextButton(
                      key: const Key('launch'),
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => ValueListenableBuilder<bool>(
                                  valueListenable: tickerEnabled,
                                  builder: (_, enabled, child) => TickerMode(
                                      enabled: enabled, child: child!),
                                  child: FullscreenViewerScreen(
                                      args: args, labels: labels)))),
                      child: const Text('Synthetic host')),
                )),
      ),
    ));
    await tester.tap(find.byKey(const Key('launch')));
    if (settle) {
      await frames(tester);
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }
}

ViewerLaunchArgs launch(
        {List<BooruPost> posts = const [first, second],
        int initialIndex = 0,
        BooruApiType apiType = BooruApiType.danbooru,
        String? baseUrl,
        ViewerPostAction? bookmark,
        ViewerPostAction? download,
        ViewerTagAction? search,
        ViewerTagAction? exclude,
        ViewerTagAction? blacklist,
        ViewerTagAction? related,
        ViewerTagCategoriesLoader? loadTagCategories,
        bool Function(BooruPost)? isBookmarked}) =>
    ViewerLaunchArgs(
        posts: posts,
        initialIndex: initialIndex,
        profileId: 7,
        apiType: apiType,
        baseUrl: baseUrl,
        onToggleBookmark: bookmark,
        onDownloadPost: download,
        onSearchTag: search,
        onExcludeTag: exclude,
        onAddTagToBlacklist: blacklist,
        onOpenRelatedPost: related,
        loadTagCategories: loadTagCategories,
        isBookmarked: isBookmarked);

Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 10; ++i) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> swipe(WidgetTester tester,
    {bool vertical = false, bool back = false}) async {
  final distance = vertical ? const Offset(0, -600) : const Offset(-700, 0);
  await tester.drag(
      find.byKey(const Key('viewer-pages')), back ? -distance : distance);
  await frames(tester);
}

Future<void> doubleTap(WidgetTester tester) async {
  final media = find.byKey(const Key('viewer-pages'));
  await tester.tapAt(tester.getCenter(media));
  await tester.pump(const Duration(milliseconds: 80));
  await tester.tapAt(tester.getCenter(media));
  await frames(tester);
}

class RecordingMediaCache extends Mock
    implements BaseCacheManager, ImageCacheManager {
  final requests =
      <({String url, String? key, Map<String, String>? headers})>[];

  @override
  Stream<FileResponse> getImageFile(String url,
      {String? key,
      Map<String, String>? headers,
      bool withProgress = false,
      int? maxHeight,
      int? maxWidth}) {
    requests.add((url: url, key: key, headers: headers));
    return const Stream.empty();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => registerFallbackValue(_BuildContext()));
  setUp(useNoIoMediaCache);
  const webChannel = MethodChannel('com.kitsubooru.kitsu/site_verification');
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            webChannel,
            (call) async => call.method == 'getDefaultUserAgent'
                ? 'Synthetic OS WebView/42'
                : null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(webChannel, null);
  });

  testWidgets(
      'paints the cached Sankaku thumbnail while sample or original loads',
      (tester) async {
    const thumbnailUrl = 'https://cdn.example.test/thumb-101.jpg';
    const baseUrl = 'https://booru.example.test';
    final post = first.copyWith(thumbnailUrl: thumbnailUrl);
    final cacheKey = buildStableMediaCacheKey(
        profileId: 7, postId: post.postId, variant: MediaVariant.thumbnail);
    final cache = RecordingMediaCache();
    CachedNetworkImageProvider.defaultCacheManager = cache;
    final provider = ResizeImage(
        CachedNetworkImageProvider(thumbnailUrl, cacheKey: cacheKey),
        width: 720);
    final key = await provider.obtainKey(ImageConfiguration.empty);
    final thumbnail =
        (await tester.runAsync(() => createTestImage(width: 8, height: 6)))!;
    final images = PaintingBinding.instance.imageCache;
    images.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(
            Future.value(ImageInfo(image: thumbnail))));
    addTearDown(() => images.evict(key));

    final h = Harness(renderImages: true);
    await h.boot(tester,
        launch(posts: [post], apiType: BooruApiType.sankaku, baseUrl: baseUrl));
    final preview = find.byKey(const Key('viewer-thumbnail-preview'));
    void expectPreview() {
      final image = tester.widget<CachedNetworkImage>(preview);
      expect(image.httpHeaders!['Referer'], '$baseUrl/');
      expect(image.cacheKey, cacheKey);
      expect(image.imageUrl, thumbnailUrl);
      expect(image.fadeInDuration, Duration.zero);
      expect(
          tester
              .widget<RawImage>(
                  find.descendant(of: preview, matching: find.byType(RawImage)))
              .image,
          isNotNull);
    }

    expectPreview();
    expect(cache.requests.map((request) => request.url), [post.sampleUrl]);
    await tester.tap(find.byKey(const Key('viewer-quality')));
    await frames(tester);
    expectPreview();
    expect(cache.requests.map((request) => request.url),
        [post.sampleUrl, post.originalUrl]);
  });

  testWidgets(
      'precache waits for settle and uses the next page image cache key',
      (tester) async {
    const baseUrl = 'https://booru.example.test';
    final third = first.copyWith(
        postId: '104', sampleUrl: 'https://cdn.example.test/sample-104.jpg');
    final cache = RecordingMediaCache();
    CachedNetworkImageProvider.defaultCacheManager = cache;
    final h = Harness();
    await h.boot(
        tester,
        launch(
            posts: [first, second, third],
            apiType: BooruApiType.sankaku,
            baseUrl: baseUrl),
        settle: false);
    await tester.pump(const Duration(milliseconds: 249));
    expect(cache.requests, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(cache.requests.map((request) => request.url), [second.sampleUrl]);

    final request = cache.requests.single;
    expect(
        request.key,
        buildStableMediaCacheKey(
            profileId: 7, postId: second.postId, variant: MediaVariant.sample));
    expect(request.headers!['Referer'], '$baseUrl/');
    await swipe(tester);
    final visible = h.images[second.sampleUrl]!;
    expect(visible.cacheKey, request.key);
    expect(visible.httpHeaders, request.headers);
    final provider = ResizeImage(
        CachedNetworkImageProvider(visible.imageUrl,
            headers: visible.httpHeaders, cacheKey: visible.cacheKey),
        width: visible.memCacheWidth);
    final status = await provider.obtainCacheStatus(
        configuration: ImageConfiguration.empty);
    expect(status!.pending, isTrue);
  });

  for (final (label, next) in [
    ('video', movie),
    (
      'expired Sankaku image',
      first.copyWith(
          postId: '104', sampleUrl: 'https://cdn.example.test/expired.jpg?e=1')
    ),
  ]) {
    testWidgets('next-image precache skips a $label', (tester) async {
      final cache = RecordingMediaCache();
      CachedNetworkImageProvider.defaultCacheManager = cache;
      final h = Harness();
      await h.boot(tester,
          launch(posts: [first, next, second], apiType: BooruApiType.sankaku));
      expect(cache.requests, isEmpty);
      expect(h.refresh.calls, isEmpty);
      expect(h.videos.videos, isEmpty);
    });
  }

  testWidgets('swiping or closing cancels pending next-image precache',
      (tester) async {
    final third = first.copyWith(
        postId: '104', sampleUrl: 'https://cdn.example.test/sample-104.jpg');
    final cache = RecordingMediaCache();
    CachedNetworkImageProvider.defaultCacheManager = cache;
    final h = Harness();
    await h.boot(tester, launch(posts: [first, second, third]), settle: false);
    final controller = tester
        .widget<PageView>(find.byKey(const Key('viewer-pages')))
        .controller!;
    unawaited(controller.animateToPage(1,
        duration: const Duration(milliseconds: 400), curve: Curves.linear));
    expect(controller.position.isScrollingNotifier.value, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(cache.requests, isEmpty);
    await tester.pump(const Duration(milliseconds: 125));
    expect(controller.page, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
    expect(cache.requests, isEmpty);
  });

  for (final (label, size, prefetch) in [
    ('oversized', 8000.0, false),
    ('unknown-size', null, false),
    ('small', 1200.0, true),
  ]) {
    testWidgets('original precache with a $label image', (tester) async {
      final next = BooruPost(
          postId: 'original',
          originalUrl: 'https://cdn.example.test/original.jpg',
          width: size,
          height: size);
      final cache = RecordingMediaCache();
      CachedNetworkImageProvider.defaultCacheManager = cache;
      final h = Harness(
          settings: const ViewerSettings(defaultQuality: ViewerQuality.original));
      await h.boot(tester, launch(posts: [first, next]));
      expect(cache.requests.map((request) => request.url),
          prefetch ? [next.originalUrl] : isEmpty);
      await swipe(tester);
      expect(h.images[next.originalUrl], isNotNull);
      expect(h.images[next.originalUrl]!.memCacheWidth, isNull);
    });
  }

  for (final language in ['en', 'ru']) {
    testWidgets('sorting state on frame zero and Show unsorted ($language)',
        (tester) async {
      final gate = Completer<Map<String, TagCategory>>();
      final h = Harness(language: language);
      await h.boot(
          tester,
          launch(posts: const [
            BooruPost(postId: '42', tags: ['synthetic_artist', 'fox_ears'])
          ], loadTagCategories: (_, {cancelToken}) => gate.future));
      await tester.tap(find.byKey(const Key('viewer-info')));
      await tester.pump();
      expect(find.byKey(const Key('viewer-sorting-tags')), findsOneWidget);
      expect(
          find.byKey(const Key('viewer-tag-synthetic_artist')), findsNothing);
      await frames(tester);
      final l =
          AppLocalizations.of(tester.element(find.byType(ViewerInfoSheet)));
      expect(find.text(l.viewerSortingTags), findsOneWidget);
      await tester.tap(find.text(l.viewerShowUnsorted));
      await tester.pump();
      expect(find.byKey(const Key('viewer-sorting-tags')), findsNothing);
      expect(
          find.byKey(const Key('viewer-tag-synthetic_artist')), findsOneWidget);
      gate.complete({
        'synthetic_artist': TagCategory.artist,
        'fox_ears': TagCategory.character
      });
      await frames(tester);
      expect(find.text(l.categoryArtist), findsOneWidget);
      expect(find.text(l.categoryCharacter), findsOneWidget);
      expect(find.text(l.categoryUnknown), findsNothing);
    });
  }

  for (final fail in [false, true]) {
    testWidgets('sorting finishes automatically with fallback=$fail',
        (tester) async {
      final gate = Completer<Map<String, TagCategory>>();
      final h = Harness();
      await h.boot(
          tester,
          launch(posts: const [
            BooruPost(postId: '42', tags: ['synthetic_artist'])
          ], loadTagCategories: (_, {cancelToken}) => gate.future));
      await tester.tap(find.byKey(const Key('viewer-info')));
      await frames(tester);
      expect(find.byKey(const Key('viewer-sorting-tags')), findsOneWidget);
      if (fail) {
        gate.completeError(StateError('synthetic unavailable'));
      } else {
        gate.complete({'synthetic_artist': TagCategory.artist});
      }
      await frames(tester);
      expect(find.byKey(const Key('viewer-sorting-tags')), findsNothing);
      expect(
          find.byKey(const Key('viewer-tag-synthetic_artist')), findsOneWidget);
      expect(find.text(fail ? 'Uncategorized' : 'Artist'), findsOneWidget);
    });
  }

  testWidgets(
      'partial cached categories keep sorting card until loading completes',
      (tester) async {
    final gate = Completer<Map<String, TagCategory>>();
    final h = Harness();
    await h.boot(
        tester,
        launch(posts: const [
          BooruPost(
              postId: '42',
              tags: ['known', 'missing'],
              tagCategories: {'known': TagCategory.artist})
        ], loadTagCategories: (_, {cancelToken}) => gate.future));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await tester.pump();
    expect(find.byKey(const Key('viewer-sorting-tags')), findsOneWidget);
    expect(find.text('Show unsorted'), findsOneWidget);
    expect(find.byKey(const Key('viewer-tag-missing')), findsNothing);
    gate.complete({'missing': TagCategory.general});
    await frames(tester);
    expect(find.byKey(const Key('viewer-sorting-tags')), findsNothing);
    expect(find.byKey(const Key('viewer-tag-known')), findsOneWidget);
    expect(find.byKey(const Key('viewer-tag-missing')), findsOneWidget);
  });

  testWidgets('manual verification banner retries sorting only after user taps',
      (tester) async {
    final adapter = _VerificationAdapter();
    final service = _VerificationService();
    var launches = 0;
    when(() => service.verifySite(any(), any(),
        expectedHost: any(named: 'expectedHost'))).thenAnswer((call) async {
      launches++;
      expect(call.positionalArguments[1],
          'https://verification.example.test/index.php?page=post&s=view&id=42');
      return const SiteVerificationResult();
    });
    final h = Harness(adapter: adapter, verification: service);
    await h.boot(
        tester,
        launch(baseUrl: 'https://verification.example.test', posts: const [
          BooruPost(postId: '42', tags: ['synthetic_artist'])
        ]));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(find.byKey(const Key('viewer-site-verification')), findsOneWidget);
    expect(launches, 0);
    final before = adapter.loads;
    await tester.tap(find.text('Verify site'));
    await frames(tester);
    expect(launches, 1);
    expect(adapter.resets, 1);
    expect(adapter.loads, before + 1);
    expect(find.byKey(const Key('viewer-site-verification')), findsNothing);
    expect(find.text('Artist'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final verified in [false, true]) {
    testWidgets('injected sheet outcome $verified retries only unresolved tags',
        (tester) async {
      final adapter = _VerificationAdapter();
      var presentations = 0;
      final service = SiteVerificationService(SiteWebSessionStore(), presenter:
          (context,
              {required targetUrl,
              required expectedHost,
              required store,
              required channel}) async {
        presentations++;
        expect(context.mounted, isTrue);
        expect(expectedHost, 'verification.example.test');
        return SiteVerificationOutcome(
            verified: verified,
            pageTagCategories: const {
              'synthetic_artist': TagCategory.copyright
            },
            pageRating: PostRating.explicit);
      });
      final h = Harness(adapter: adapter, verification: service);
      await h.boot(
          tester,
          launch(baseUrl: 'https://verification.example.test', posts: const [
            BooruPost(
                postId: '42', tags: ['synthetic_artist', 'unresolved_tag'])
          ]));
      await tester.tap(find.byKey(const Key('viewer-info')));
      await frames(tester);
      final before = adapter.loads;
      await tester.tap(find.text('Verify site'));
      await frames(tester);
      expect(presentations, 1);
      expect(adapter.resets, verified ? 1 : 0);
      expect(adapter.loads, verified ? before + 1 : before);
      if (verified) {
        expect(adapter.requestedNames.last, ['unresolved_tag']);
        expect(find.text('Copyright'), findsOneWidget);
        expect(find.text('Artist'), findsOneWidget);
        expect(find.textContaining('Explicit'), findsOneWidget);
        expect(find.byKey(const Key('viewer-site-verification')), findsNothing);
      } else {
        expect(
            find.byKey(const Key('viewer-site-verification')), findsOneWidget);
        expect(find.text('Copyright'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final allKnown in [false, true]) {
    testWidgets(
        'verification banner hidden while loading or all known: $allKnown',
        (tester) async {
      final adapter = _VerificationAdapter();
      final gate = Completer<Map<String, TagCategory>>();
      adapter.categoryGate = gate;
      final h = Harness(adapter: adapter);
      await h.boot(
          tester,
          launch(baseUrl: 'https://verification.example.test', posts: [
            BooruPost(postId: '42', tags: const [
              'known',
              'missing'
            ], tagCategories: {
              'known': TagCategory.artist,
              if (allKnown) 'missing': TagCategory.general,
            }),
          ]));
      await tester.tap(find.byKey(const Key('viewer-info')));
      await tester.pump();
      expect(find.byKey(const Key('viewer-site-verification')), findsNothing);
      expect(find.byKey(const Key('viewer-sorting-tags')),
          allKnown ? findsNothing : findsOneWidget);
      if (allKnown) {
        expect(find.byKey(const Key('viewer-tag-known')), findsOneWidget);
        expect(find.byKey(const Key('viewer-tag-missing')), findsOneWidget);
        expect(adapter.loads, 0);
      } else {
        await frames(tester);
        expect(adapter.loads, 1);
        expect(find.byKey(const Key('viewer-site-verification')), findsNothing);
        await tester.tap(find.text('Show unsorted'));
        await tester.pump();
        expect(find.byKey(const Key('viewer-tag-missing')), findsOneWidget);
        expect(find.byKey(const Key('viewer-site-verification')), findsNothing);
      }
      gate.complete({});
      await frames(tester);
      expect(find.byKey(const Key('viewer-site-verification')),
          allKnown ? findsNothing : findsOneWidget);
    });
  }

  testWidgets(
      'verification immediately seeds 160 tags, rating, cache and bookmark',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final server = await db.serversDao.insertServer(ServersCompanion.insert(
          name: 'Synthetic',
          apiType: BooruApiType.gelbooruV2,
          baseUrl: 'https://verification.example.test'));
      await db.profilesDao.insertProfile(ProfilesCompanion.insert(
          id: const Value(7), serverId: server, name: 'Synthetic'));
      await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
          profileId: 7,
          postId: '42',
          metadataJson: const Value('{"score":12}')));
    });
    final tags = List.generate(160, (i) => 'synthetic_tag_$i');
    final categories = {for (final tag in tags) tag: TagCategory.general};
    final adapter = _VerificationAdapter();
    final service = _VerificationService();
    when(() => service.verifySite(any(), any(),
            expectedHost: any(named: 'expectedHost')))
        .thenAnswer((_) async => SiteVerificationResult(
            pageTagCategories: categories, pageRating: PostRating.explicit));
    final h = Harness(adapter: adapter, verification: service, database: db);
    await h.boot(
        tester,
        launch(
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://verification.example.test',
            posts: [
              BooruPost(postId: '42', tags: tags, rating: PostRating.general)
            ],
            isBookmarked: (_) => true));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(find.byKey(const Key('viewer-site-verification')), findsOneWidget);
    final before = adapter.loads;
    await tester.tap(find.text('Verify site'));
    await frames(tester);
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    await frames(tester);
    expect(
        adapter.loads, before); // Native metadata needs no second HTTP lookup.
    expect(find.byKey(const Key('viewer-site-verification')), findsNothing);
    expect(find.byKey(const Key('viewer-sorting-tags')), findsNothing);
    expect(find.text('Uncategorized'), findsNothing);
    expect(
        find.byWidgetPredicate((w) =>
            w.key is Key &&
            w.key.toString().contains('viewer-tag-synthetic_tag_')),
        findsNWidgets(160));
    final serverKey = PersistentTagCategoryCache.serverKeyFor(
        apiType: BooruApiType.gelbooruV2,
        baseUrl: 'https://verification.example.test');
    final cache = h.container.read(tagCategoryCacheProvider);
    expect(cache.lookupSync(serverKey, tags), categories);
    expect(
        cache.lookupSync(
            PersistentTagCategoryCache.serverKeyFor(
                apiType: BooruApiType.gelbooruV2,
                baseUrl: 'https://foreign.example.test'),
            tags),
        isEmpty);
    final player = tester
        .widget<ViewerMediaPage>(find.byKey(const ValueKey('viewer-page-0')));
    expect(player.post.tagCategories, categories);
    expect(player.post.rating, PostRating.explicit);
    final bookmark = (await tester.runAsync(
        () => db.bookmarksDao.getBookmarkByProfileAndPostId(7, '42')))!;
    final metadata = jsonDecode(bookmark.metadataJson!) as Map;
    expect(metadata['tagCategories'], hasLength(160));
    expect(metadata['rating'], 'explicit');
    expect(metadata['score'], 12);
    Navigator.of(tester.element(find.byType(ViewerInfoSheet))).pop();
    await frames(tester);
    await tester.tap(find.byKey(const Key('viewer-info')));
    await tester.pump();
    expect(find.byKey(const Key('viewer-sorting-tags')), findsNothing);
    expect(find.text('Uncategorized'), findsNothing);
    expect(adapter.loads, before);
  });

  testWidgets(
      'warm bookmark categories still resolve and permanently store missing rating',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final server = await db.serversDao.insertServer(ServersCompanion.insert(
          name: 'Synthetic',
          apiType: BooruApiType.gelbooruV2,
          baseUrl: 'https://warm-rating.example.test'));
      await db.profilesDao.insertProfile(ProfilesCompanion.insert(
          id: const Value(7), serverId: server, name: 'Synthetic'));
      await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
          profileId: 7,
          postId: '42',
          metadataJson: const Value('{"score":12}')));
    });
    final adapter = _VerificationAdapter();
    final h = Harness(adapter: adapter, database: db);
    await h.boot(
        tester,
        launch(
            baseUrl: 'https://warm-rating.example.test',
            posts: const [
              BooruPost(
                  postId: '42',
                  tags: ['artist'],
                  tagCategories: {'artist': TagCategory.artist})
            ],
            isBookmarked: (_) => true));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(adapter.loads, 0);
    expect(adapter.ratingFetches, 1);
    expect(find.byKey(const Key('viewer-sorting-tags')), findsNothing);
    adapter.ratingGate.complete(
        const BooruPost(postId: '42', rating: PostRating.questionable));
    await frames(tester);
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    await frames(tester);
    final infoText = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((item) => item.data ?? '')
        .join(' ');
    expect(infoText, contains('Questionable'));
    final saved = (await tester.runAsync(
        () => db.bookmarksDao.getBookmarkByProfileAndPostId(7, '42')))!;
    expect(jsonDecode(saved.metadataJson!),
        containsPair('rating', 'questionable'));
    expect(jsonDecode(saved.metadataJson!), containsPair('score', 12));
  });

  for (final code in [
    NetworkErrorCode.rateLimited,
    NetworkErrorCode.cancelled
  ]) {
    testWidgets('foreground recovers from in-flight background $code',
        (tester) async {
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final adapter = _BackgroundCategoryAdapter();
      final h = Harness(adapter: adapter, database: db);
      await h.boot(
          tester,
          launch(
              baseUrl: 'https://${code.name}-background.example.test',
              posts: const [
                BooruPost(postId: '42', tags: ['artist_demo'])
              ]));
      expect(adapter.calls.single.background, isTrue);
      await tester.tap(find.byKey(const Key('viewer-info')));
      await frames(tester);
      expect(adapter.calls, hasLength(1));
      adapter.backgroundGate.completeError(KitsuNetworkException(
          code: code, message: 'synthetic background failure'));
      await frames(tester);
      expect(adapter.calls, hasLength(2));
      expect(adapter.calls.last.background, isFalse);
      adapter.foregroundGate.complete({'artist_demo': TagCategory.artist});
      await frames(tester);
      expect(find.text('Artist'), findsOneWidget);
      expect(find.text('Uncategorized'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'Rule34 partial 429 results render and persist to cache and bookmark',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final tags = List.generate(12, (i) => 'tag_$i');
    await tester.runAsync(() async {
      final server = await db.serversDao.insertServer(ServersCompanion.insert(
          name: 'Synthetic server',
          apiType: BooruApiType.gelbooruV2,
          baseUrl: 'https://rule34.xxx'));
      await db.profilesDao.insertProfile(ProfilesCompanion.insert(
          id: const Value(7),
          serverId: server,
          name: 'Synthetic bookmark profile'));
      await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
          profileId: 7,
          postId: '42',
          tagsJson: Value(jsonEncode(tags)),
          metadataJson: const Value('{"score":12}')));
    });
    var requests = 0;
    var now = DateTime.utc(2026, 12, 11);
    var limited = true;
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      requests++;
      final name = options.queryParameters['name'];
      final response = Response<String>(
          requestOptions: options,
          statusCode: name == 'tag_7' && limited ? 429 : 200,
          data: name == null
              ? '<html>Synthetic challenge</html>'
              : '<tags><tag name="$name" type="1"/></tags>');
      if (response.statusCode == 429) {
        handler.reject(DioException.badResponse(
            statusCode: 429, requestOptions: options, response: response));
      } else {
        handler.resolve(response);
      }
    }));
    final adapter = GelbooruAdapter(
        siteContext: const BooruSiteContext(
            serverId: 1,
            profileId: 7,
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://rule34.xxx',
            authType: AuthType.anonymous),
        dio: dio,
        now: () => now,
        singleTagBatchDelay: Duration.zero);
    final h = Harness(adapter: adapter, database: db);
    await h.boot(
        tester,
        launch(
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://rule34.xxx',
            posts: [BooruPost(postId: '42', tags: tags)],
            isBookmarked: (_) => true));
    expect(requests, 1); // Background HTML only.
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(requests, 10); // HTML + three batches; the last contains a 429.
    expect(find.text('Artist'), findsOneWidget);
    expect(find.text('Uncategorized'), findsOneWidget);
    final cache = h.container.read(tagCategoryCacheProvider);
    final serverKey = PersistentTagCategoryCache.serverKeyFor(
        apiType: BooruApiType.gelbooruV2, baseUrl: 'https://rule34.xxx');
    expect(cache.lookupSync(serverKey, tags), hasLength(8));
    final player = tester
        .widget<ViewerMediaPage>(find.byKey(const ValueKey('viewer-page-0')));
    expect(player.post.tagCategories, hasLength(8));
    final saved = (await tester.runAsync(
        () => db.bookmarksDao.getBookmarkByProfileAndPostId(7, '42')))!;
    final metadata = jsonDecode(saved.metadataJson!) as Map;
    expect(metadata['tagCategories'], hasLength(8));
    expect(metadata['score'], 12);

    Navigator.of(tester.element(find.byType(ViewerInfoSheet))).pop();
    await frames(tester);
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(requests, 10); // Foreground also respects the adapter cooldown.
    expect(find.text('Artist'), findsOneWidget);
    Navigator.of(tester.element(find.byType(ViewerInfoSheet))).pop();
    await frames(tester);
    limited = false;
    now = now.add(const Duration(seconds: 60));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(requests, 15); // Four missing tags plus one bookmark rating lookup.
    expect(find.text('Uncategorized'), findsNothing);
    expect(cache.lookupSync(serverKey, tags), hasLength(12));
    final completed = (await tester.runAsync(
        () => db.bookmarksDao.getBookmarkByProfileAndPostId(7, '42')))!;
    expect((jsonDecode(completed.metadataJson!) as Map)['tagCategories'],
        hasLength(12));
  });

  testWidgets(
      'case/space-normalized bookmark categories need no network lookup',
      (tester) async {
    final adapter = _SettledCategoryAdapter();
    final h = Harness(adapter: adapter);
    await h.boot(
        tester,
        launch(posts: const [
          BooruPost(
              postId: '42',
              tags: [' ARTIST_DEMO '],
              tagCategories: {'artist demo': TagCategory.artist})
        ]));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(find.text('Artist'), findsOneWidget);
    expect(find.text('Uncategorized'), findsNothing);
    expect(adapter.calls, isEmpty);
  });

  testWidgets(
      'info and tag sheets preserve video and category updates do not restart it',
      (tester) async {
    final adapter = _SettledCategoryAdapter()
      ..gate = Completer<Map<String, TagCategory>>();
    final h = Harness(adapter: adapter);
    await h.boot(
        tester,
        launch(posts: [
          movie.copyWith(tags: ['artist_demo'])
        ]));
    final video = h.videos.videos.single;
    await video.seekTo(const Duration(seconds: 23));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(h.videos.videos, [video]);
    expect(video.disposed, isFalse);
    expect(video.value.isPlaying, isTrue);
    expect(video.pauseCalls, 0);

    adapter.gate!.complete({'artist_demo': TagCategory.artist});
    await frames(tester);
    final player = tester
        .widget<ViewerMediaPage>(find.byKey(const ValueKey('viewer-page-0')));
    expect(player.post.tagCategories['artist_demo'], TagCategory.artist);
    await tester.longPress(find.byKey(const Key('viewer-tag-artist_demo')));
    await frames(tester);
    expect(video.value.isPlaying, isTrue);
    Navigator.of(tester.element(find.byKey(const Key('tag-action-copy'))))
        .pop();
    await frames(tester);
    Navigator.of(tester.element(find.byType(ViewerInfoSheet))).pop();
    await frames(tester);
    expect(h.videos.videos, [video]);
    expect(video.disposed, isFalse);
    expect(video.value.position, const Duration(seconds: 23));
    expect(video.playCalls, 1);
    expect(video.pauseCalls, 0);
  });

  testWidgets('TickerMode route coverage pauses and resumes the same timestamp',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch(posts: [movie]));
    final video = h.videos.videos.single;
    await video.seekTo(const Duration(seconds: 29));
    h.tickerEnabled.value = false;
    await frames(tester);
    expect(video.value.isPlaying, isFalse);
    expect(video.disposed, isFalse);
    expect(h.videos.videos, [video]);
    expect(video.value.position, const Duration(seconds: 29));
    h.tickerEnabled.value = true;
    await frames(tester);
    expect(video.value.isPlaying, isTrue);
    expect(video.value.position, const Duration(seconds: 29));
    expect(h.videos.videos, [video]);

    await video.pause();
    h.tickerEnabled.value = false;
    await frames(tester);
    h.tickerEnabled.value = true;
    await frames(tester);
    expect(video.value.isPlaying, isFalse); // Respect a manual pause.
    expect(h.videos.videos, [video]);
  });

  testWidgets(
      'an opaque pushed route pauses video without releasing its controller',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch(posts: [movie]));
    final video = h.videos.videos.single;
    await video.seekTo(const Duration(seconds: 17));
    final navigator =
        Navigator.of(tester.element(find.byType(FullscreenViewerScreen)));
    unawaited(navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Synthetic tag feed')))));
    await frames(tester);
    expect(video.value.isPlaying, isFalse);
    expect(video.disposed, isFalse);
    expect(h.videos.videos, [video]);
    navigator.pop();
    await frames(tester);
    expect(video.value.isPlaying, isTrue);
    expect(video.value.position, const Duration(seconds: 17));
    expect(h.videos.videos, [video]);
  });

  testWidgets(
      'rapid page changes make no requests; only the settled current post loads',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _SettledCategoryAdapter();
    final h = Harness(adapter: adapter, database: db);
    final posts = List.generate(
        5, (i) => BooruPost(postId: '$i', tags: ['synthetic_tag_$i']));
    await h.boot(tester, launch(posts: posts), settle: false);
    final pages =
        tester.widget<PageView>(find.byKey(const Key('viewer-pages')));
    for (final index in [1, 2, 3]) {
      pages.controller!.jumpToPage(index);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(adapter.calls, isEmpty);
    }
    await tester.pump(const Duration(milliseconds: 349));
    expect(adapter.calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(adapter.calls, [
      ['synthetic_tag_3']
    ]);
    await frames(tester);
    expect(adapter.calls, hasLength(1));

    await tester.tap(find.byKey(const Key('viewer-info')));
    await tester.pump();
    final sheet = tester.widget<ViewerInfoSheet>(find.byType(ViewerInfoSheet));
    expect(sheet.post.tagCategories['synthetic_tag_3'], TagCategory.artist);
    expect(find.text('Uncategorized'), findsNothing);
    expect(adapter.calls, hasLength(1));
  });

  for (final partial in [false, true]) {
    testWidgets(
        'foreground completes an in-flight ${partial ? 'partial' : 'empty'} background category load and caches shared tags',
        (tester) async {
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final adapter = _BackgroundCategoryAdapter();
      final h = Harness(adapter: adapter, database: db);
      const tags = ['synthetic_artist', 'synthetic_character'];
      const baseUrl = 'https://partial-background.example.test';
      await h.boot(
          tester,
          launch(
              apiType: BooruApiType.gelbooruV2,
              baseUrl: baseUrl,
              posts: const [
                BooruPost(postId: 'one', tags: tags),
                BooruPost(postId: 'two', tags: tags),
              ]));
      expect(adapter.calls, hasLength(1));
      expect(adapter.calls.single.names, tags);
      expect(adapter.calls.single.background, isTrue);
      await tester.tap(find.byKey(const Key('viewer-info')));
      await frames(tester);
      expect(
          adapter.calls, hasLength(1)); // Await the existing background load.

      adapter.backgroundGate
          .complete(partial ? {'synthetic_artist': TagCategory.artist} : {});
      await frames(tester);
      expect(adapter.calls, hasLength(2));
      expect(
          adapter.calls.last.names, partial ? ['synthetic_character'] : tags);
      expect(adapter.calls.last.background, isFalse);

      final cache = h.container.read(tagCategoryCacheProvider);
      final serverKey = PersistentTagCategoryCache.serverKeyFor(
          apiType: BooruApiType.gelbooruV2, baseUrl: baseUrl);
      // Partial background results reach the shared cache before foreground ends.
      expect(cache.lookupSync(serverKey, tags),
          partial ? {'synthetic_artist': TagCategory.artist} : isEmpty);
      final foreground = {
        if (!partial) 'synthetic_artist': TagCategory.artist,
        'synthetic_character': TagCategory.character,
      };
      adapter.foregroundGate.complete(foreground);
      await frames(tester);
      expect(find.text('Uncategorized'), findsNothing);
      expect(cache.lookupSync(serverKey, tags), {
        'synthetic_artist': TagCategory.artist,
        'synthetic_character': TagCategory.character,
      });
      final player = tester
          .widget<ViewerMediaPage>(find.byKey(const ValueKey('viewer-page-0')));
      expect(player.post.tagCategories, hasLength(2));

      Navigator.of(tester.element(find.byType(ViewerInfoSheet))).pop();
      await frames(tester);
      await tester.tap(find.byKey(const Key('viewer-info')));
      await frames(tester);
      expect(find.text('Uncategorized'), findsNothing);
      expect(adapter.calls, hasLength(2));
      Navigator.of(tester.element(find.byType(ViewerInfoSheet))).pop();
      await frames(tester);
      await swipe(tester);
      await tester.tap(find.byKey(const Key('viewer-info')));
      await frames(tester);
      expect(find.text('Uncategorized'), findsNothing);
      expect(
          adapter.calls, hasLength(2)); // Shared tags require zero new calls.
    });
  }

  testWidgets(
      'swiping and disposing cancel pending category requests and debounce',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _SettledCategoryAdapter()
      ..gate = Completer<Map<String, TagCategory>>();
    final h = Harness(adapter: adapter, database: db);
    await h.boot(
        tester,
        launch(posts: const [
          BooruPost(postId: 'one', tags: ['one']),
          BooruPost(postId: 'two', tags: ['two']),
        ]));
    expect(adapter.calls, [
      ['one']
    ]);
    tester
        .widget<PageView>(find.byKey(const Key('viewer-pages')))
        .controller!
        .jumpToPage(1);
    await tester.pump();
    expect(adapter.tokens.single!.isCancelled, isTrue);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await frames(tester);
    adapter.gate!.complete({'one': TagCategory.artist});
    await frames(tester);
    expect(adapter.calls, hasLength(1));
    final serverKey = PersistentTagCategoryCache.serverKeyFor(
        apiType: BooruApiType.danbooru, baseUrl: BooruApiType.danbooru.name);
    expect(
        h.container
            .read(tagCategoryCacheProvider)
            .lookupSync(serverKey, ['one']),
        {'one': TagCategory.artist});
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'category 429 cools down the host across swipes and viewer instances',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _SettledCategoryAdapter()
      ..failure = const KitsuNetworkException(
          code: NetworkErrorCode.rateLimited, message: 'synthetic rate limit');
    final h = Harness(adapter: adapter, database: db);
    final args = launch(baseUrl: 'https://cooldown.example.test', posts: const [
      BooruPost(postId: 'one', tags: ['one']),
      BooruPost(postId: 'two', tags: ['two']),
    ]);
    await h.boot(tester, args);
    expect(adapter.calls, [
      ['one']
    ]);
    await swipe(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(adapter.calls, hasLength(1));
    await tester.tap(find.byKey(const Key('viewer-close')));
    await frames(tester);
    await tester.tap(find.byKey(const Key('launch')));
    await frames(tester);
    expect(adapter.calls, hasLength(1));

    // Explicit user actions can still fetch categories during background cooldown.
    adapter.failure = null;
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(adapter.calls, [
      ['one'],
      ['one']
    ]);
  });

  testWidgets(
      'non-resolver adapters only fetch post categories when info opens',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _PostPageAdapter((id) async => BooruPost(
        postId: id, tagCategories: const {'artist': TagCategory.artist}));
    final h = Harness(adapter: adapter, database: db);
    await h.boot(
        tester,
        launch(apiType: BooruApiType.sankaku, posts: const [
          BooruPost(
              postId: 'hash',
              sourceUrl: 'https://sankaku.example.test/posts/hash',
              tags: ['artist']),
        ]));
    expect(adapter.requestedIds, isEmpty);
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(adapter.requestedIds, ['hash']);
  });

  test('video candidates exclude still previews and respect quality', () {
    for (final extension in ['mp4', 'webm', 'm4v', 'mov', 'mkv', 'avi']) {
      final post = BooruPost(
        postId: 'video',
        originalUrl:
            'https://cdn.example.test/original.${extension.toUpperCase()}?e=1',
        sampleUrl: 'https://cdn.example.test/sample.jpg',
        thumbnailUrl: 'https://cdn.example.test/thumb.webp',
      );
      for (final quality in ViewerQuality.values) {
        final chain = ViewerMediaSource.chainForPost(post, quality);
        expect(chain.map((source) => source.url), [post.originalUrl]);
        expect(chain.single.isVideo, isTrue);
        expect(chain.single.variant, MediaVariant.original);
      }
    }
    expect(
        ViewerMediaSource.chainForPost(movie, ViewerQuality.sample)
            .map((source) => source.url),
        [movie.sampleUrl, movie.originalUrl]);
    expect(
        ViewerMediaSource.chainForPost(movie, ViewerQuality.original)
            .map((source) => source.url),
        [movie.originalUrl, movie.sampleUrl]);
  });

  test('video poster prefers image sample then thumbnail over AVIF', () {
    const avif = 'https://cdn.example.test/sample.avif?size=large';
    const jpg = 'https://cdn.example.test/thumb.jpg';
    expect(ViewerMediaSource.posterUrlForPost(movie), isNull);
    expect(
        ViewerMediaSource.posterUrlForPost(
            movie.copyWith(sampleUrl: avif, thumbnailUrl: jpg)),
        jpg);
    expect(ViewerMediaSource.posterUrlForPost(movie.copyWith(sampleUrl: avif)),
        avif);
    expect(
        ViewerMediaSource.posterUrlForPost(
            movie.copyWith(sampleUrl: jpg, thumbnailUrl: avif)),
        jpg);
    expect(
        ViewerMediaSource.posterUrlForPost(
            movie.copyWith(sampleUrl: 'file:///sample.jpg', thumbnailUrl: jpg)),
        jpg);
  });

  testWidgets(
      'default sample quality immediately plays video behind JPG sample',
      (tester) async {
    final post = movie.copyWith(
        sampleUrl: 'https://cdn.example.test/poster.jpg',
        originalUrl: 'https://cdn.example.test/movie.mp4');
    final h = Harness();
    await h.boot(tester, launch(posts: [post]));
    final player =
        tester.widget<ViewerVideoPlayer>(find.byType(ViewerVideoPlayer));
    expect(player.url, post.originalUrl);
    expect(player.posterUrl, post.sampleUrl);
    expect(h.videos.videos.single.url.toString(), post.originalUrl);
    expect(h.videos.videos.single.value.isPlaying, isTrue);
    expect(h.images, isEmpty);
    expect(
        ViewerMediaSource.chainForPost(post, ViewerQuality.sample)
            .map((source) => source.url),
        [post.originalUrl]);
  });

  testWidgets(
      'default sample quality immediately selects animated GIF original',
      (tester) async {
    final post =
        second.copyWith(sampleUrl: 'https://cdn.example.test/poster.jpg');
    final h = Harness();
    await h.boot(tester, launch(posts: [post]));
    expect(ViewerMediaSource.forPost(post, ViewerQuality.sample).url,
        post.originalUrl);
    expect(h.images.keys, [post.originalUrl]);
    expect(h.images[post.originalUrl]!.fadeInDuration,
        const Duration(milliseconds: 120));
    expect(h.images[post.originalUrl]!.fadeOutDuration, Duration.zero);
    expect(find.byType(ViewerVideoPlayer), findsNothing);
  });

  for (final language in ['en', 'ru']) {
    testWidgets(
        'video loading pill covers poster and buffering frame ($language)',
        (tester) async {
      final h = Harness(language: language);
      final gate = Completer<void>();
      h.videos.initializeGate = gate;
      final post =
          movie.copyWith(sampleUrl: 'https://cdn.example.test/poster.jpg');
      await h.boot(
          tester, launch(posts: [post], baseUrl: 'https://booru.example.test'));
      final loading = find.byKey(const Key('viewer-video-loading'));
      expect(loading, findsOneWidget);
      expect(
          find.text(language == 'en' ? 'Loading video...' : 'Загрузка видео…'),
          findsOneWidget);
      final poster =
          tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
      expect(poster.imageUrl, post.sampleUrl);
      expect(poster.fit, BoxFit.contain);
      expect(poster.fadeInDuration, Duration.zero);
      expect(poster.fadeOutDuration, Duration.zero);
      expect(poster.httpHeaders!['Referer'], 'https://booru.example.test/');
      final spinner = tester.widget<CircularProgressIndicator>(find.descendant(
          of: loading, matching: find.byType(CircularProgressIndicator)));
      expect(spinner.strokeWidth, 2.2);
      expect(tester.getSize(find.byWidget(spinner)), const Size(18, 18));
      gate.complete();
      await frames(tester);
      expect(loading, findsNothing);
      final video = h.videos.videos.single;
      video.value = video.value.copyWith(isBuffering: true);
      await tester.pump();
      expect(loading, findsOneWidget);
      expect(find.byKey(const Key('fake-video-surface')), findsOneWidget);
      video.value = video.value.copyWith(isBuffering: false);
      await tester.pump();
      expect(loading, findsNothing);
    });
  }

  testWidgets(
      'video failure keeps dim poster and Retry instead of still fallback',
      (tester) async {
    final h = Harness();
    final post =
        movie.copyWith(sampleUrl: 'https://cdn.example.test/poster.jpg');
    await h.boot(tester, launch(posts: [post]));
    h.videos.videos.single.value =
        const VideoPlayerValue.erroneous('private error');
    await frames(tester);
    expect(find.byType(ViewerVideoPlayer), findsOneWidget);
    expect(find.text('Unable to load media.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('private'), findsNothing);
    expect(h.images, isEmpty);
    final poster = find.byType(CachedNetworkImage);
    expect(tester.widget<CachedNetworkImage>(poster).imageUrl, post.sampleUrl);
    expect(
        tester
            .widget<Opacity>(
                find.ancestor(of: poster, matching: find.byType(Opacity)).first)
            .opacity,
        0.3);
    await tester.tap(find.text('Retry'));
    await frames(tester);
    expect(h.videos.videos, hasLength(2));
    expect(h.videos.videos.first.disposed, isTrue);
    expect(h.videos.videos.last.value.isPlaying, isTrue);
    expect(find.text('Unable to load media.'), findsNothing);
  });

  for (final video in [false, true]) {
    testWidgets(
        'expired Sankaku ${video ? 'video' : 'image'} refreshes before media request',
        (tester) async {
      final h = Harness();
      h.refresh.gate = Completer<SankakuMediaResolution>();
      final post = BooruPost(
        postId: 'expired',
        sampleUrl: 'https://cdn.example.test/expired.jpg?e=1',
        originalUrl:
            'https://cdn.example.test/expired.${video ? 'mp4' : 'png'}?e=1',
        thumbnailUrl: 'https://cdn.example.test/expired-thumb.jpg?e=1',
        isVideo: video,
      );
      await h.boot(
          tester, launch(posts: [post], apiType: BooruApiType.sankaku));
      expect(h.refresh.calls, [
        (
          7,
          'expired',
          video ? MediaVariant.original : MediaVariant.sample,
          null
        )
      ]);
      expect(h.images, isEmpty);
      expect(h.videos.videos, isEmpty);
      expect(find.byType(CachedNetworkImage), findsNothing);
      expect(find.byType(ViewerVideoPlayer), findsNothing);
      expect(find.text('Unable to load media.'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      if (video) {
        expect(find.byKey(const Key('viewer-video-loading')), findsOneWidget);
      }
      h.refresh.gate!.complete(SankakuMediaResolution(
        profileId: 7,
        postId: 'expired',
        status: SankakuMediaResolutionStatus.refreshed,
        sampleUrl: 'https://cdn.example.test/fresh.jpg',
        originalUrl: 'https://cdn.example.test/fresh.${video ? 'mp4' : 'png'}',
      ));
      await frames(tester);
      expect(h.refresh.calls, hasLength(1));
      if (video) {
        expect(h.videos.videos.single.url.toString(),
            'https://cdn.example.test/fresh.mp4');
      } else {
        expect(h.images.keys, ['https://cdn.example.test/fresh.jpg']);
      }
      expect(h.images.keys.any((url) => url.contains('e=1')), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('related previews show concise IDs and replace duplicate links',
      (tester) async {
    useNoIoMediaCache();
    final opened = <String>[];
    final args = launch(related: opened.add, search: (_) {});
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ViewerInfoSheet(
          post: first,
          args: args,
          labels: Harness().labels,
          run: (action) async => await action(),
          onOpenExternal: (_) async {},
          loadRelatedPosts: (_) async => const [
            BooruPost(
                postId: '100',
                thumbnailUrl: 'https://cdn.example.test/parent.jpg'),
            BooruPost(
                postId: '104',
                thumbnailUrl: 'https://cdn.example.test/child.jpg'),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('viewer-parent')), findsNothing);
    expect(find.byKey(const Key('viewer-children')), findsNothing);
    for (final id in ['100', '104']) {
      final caption = tester.widget<Text>(find.text('#$id'));
      expect(caption.maxLines, 1);
      expect(caption.overflow, TextOverflow.ellipsis);
      final card = find.byKey(Key('viewer-related-$id'));
      final scrim = tester.widget<DecoratedBox>(
          find.descendant(of: card, matching: find.byType(DecoratedBox)));
      expect(
          (scrim.decoration as BoxDecoration).gradient, isA<LinearGradient>());
      await tester.tap(card);
      await tester.pump();
    }
    expect(opened, ['100', '104']);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  for (final fails in [false, true]) {
    testWidgets(
        'related links remain available when previews are ${fails ? 'failed' : 'empty'}',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ViewerInfoSheet(
            post: first,
            args: launch(related: (_) {}, search: (_) {}),
            labels: Harness().labels,
            run: (action) async => await action(),
            onOpenExternal: (_) async {},
            loadRelatedPosts: (_) async {
              if (fails) throw StateError('Synthetic lookup failure');
              return [];
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();
      for (final key in ['viewer-parent', 'viewer-children']) {
        expect(tester.widget(find.byKey(Key(key))), isA<OutlinedButton>());
      }
    });
  }

  testWidgets('viewer action dock floats within safe area with a glass capsule',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch());
    final dock = find.byKey(const Key('viewer-bottom-overlay'));
    final rect = tester.getRect(dock);
    final screen = tester.getSize(find.byType(FullscreenViewerScreen));
    expect(rect.width, lessThan(screen.width));
    expect(rect.bottom, lessThan(screen.height));
    final material = tester.widget<Material>(dock);
    expect(material.color!.alpha, lessThan(255));
    final shape = material.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(28));
    expect(shape.side.width, 1);
    expect(find.ancestor(of: dock, matching: find.byType(BackdropFilter)),
        findsOneWidget);
    for (final key in [
      'viewer-bookmark',
      'viewer-download',
      'viewer-open-source',
      'viewer-share',
      'viewer-info'
    ]) {
      final button = tester.widget<IconButton>(find.byKey(Key(key)));
      expect(button.tooltip, isNotEmpty);
    }
  });

  testWidgets('info pills open exact URLs and long press copies each link',
      (tester) async {
    final h = Harness();
    const post = BooruPost(
        postId: '42',
        sourceUrl:
            'https://booru.example.test/index.php?page=post&s=view&id=42',
        originalUrl: 'https://media.example.test/original.png',
        realSourceUrl: 'https://artist.example.test/artworks/123?view=full');
    await h.boot(tester, launch(posts: [post]));
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(find.text('booru.example.test'), findsOneWidget);
    expect(find.text('artist.example.test'), findsOneWidget);
    expect(find.text(post.sourceUrl!), findsNothing);
    expect(find.text(post.realSourceUrl!), findsNothing);
    expect(find.byKey(const Key('viewer-original-link')), findsNothing);
    expect(find.text('Copy link'), findsNothing);
    final actions = tester.widget<Wrap>(find.ancestor(
        of: find.text('Copy all tags'), matching: find.byType(Wrap)));
    expect(actions.spacing, 8);
    expect(actions.runSpacing, 8);
    expect(actions.children, hasLength(3));
    final pills = tester.widgetList<OutlinedButton>(find.descendant(
        of: find.byWidget(actions),
        matching: find.byWidgetPredicate((w) => w is OutlinedButton)));
    expect(pills, hasLength(3));
    for (final pill in pills) {
      final style = pill.style!;
      expect(style.minimumSize?.resolve({}), const Size(48, 40));
      expect(style.padding?.resolve({}),
          const EdgeInsets.symmetric(horizontal: 14));
      expect(style.shape?.resolve({}), isA<StadiumBorder>());
      expect(style.tapTargetSize, MaterialTapTargetSize.padded);
    }
    await tester.tap(find.byKey(const Key('viewer-post-link')));
    await tester.tap(find.byKey(const Key('viewer-source-link')));
    await frames(tester);
    expect(h.actions.opened, [post.sourceUrl, post.realSourceUrl]);
    await tester.longPress(find.byKey(const Key('viewer-source-link')));
    await frames(tester);
    expect(copied, [post.realSourceUrl]);
    expect(h.actions.opened, hasLength(2));
    expect(find.text('Link copied'), findsOneWidget);
    await tester.longPress(find.byKey(const Key('viewer-post-link')));
    await frames(tester);
    expect(copied, [post.realSourceUrl, post.sourceUrl]);
    expect(h.actions.opened, hasLength(2));
  });

  testWidgets('info links omit invalid or duplicate sources and upgrade HTTP',
      (tester) async {
    for (final source in [
      'javascript:alert(1)',
      'file:///synthetic',
      '/relative',
      'https://user@artist.example.test/work',
      'http://booru.example.test/posts/42',
    ]) {
      final h = Harness();
      await h.boot(
          tester,
          launch(posts: [
            BooruPost(
              postId: '42',
              sourceUrl: 'http://booru.example.test/posts/42',
              originalUrl: source,
              realSourceUrl: source,
            )
          ]));
      await tester.tap(find.byKey(const Key('viewer-info')));
      await frames(tester);
      expect(find.byKey(const Key('viewer-original-link')), findsNothing);
      expect(find.byKey(const Key('viewer-source-link')), findsNothing);
      await tester.tap(find.byKey(const Key('viewer-post-link')));
      await frames(tester);
      expect(h.actions.opened, ['https://booru.example.test/posts/42']);
      Navigator.of(tester.element(find.byKey(const Key('viewer-post-link'))))
          .pop();
      await frames(tester);
      await tester.tap(find.byKey(const Key('viewer-close')));
      await frames(tester);
    }
  });

  for (final apiType in [BooruApiType.gelbooru, BooruApiType.gelbooruV2]) {
    testWidgets(
        '$apiType lazily resolves and regroups all tags without blocking',
        (tester) async {
      final adapter = _CategoryAdapter();
      final h = Harness(adapter: adapter);
      const post = BooruPost(postId: '42', tags: [
        'artist',
        'character',
        'copyright',
        'general',
        'meta',
        'unresolved'
      ], tagCategories: {
        'general': TagCategory.general
      });
      await h.boot(tester, launch(posts: [post], apiType: apiType));
      expect(adapter.calls, isEmpty);
      await tester.tap(find.byKey(const Key('viewer-info')));
      await frames(tester);
      expect(find.text('Post info & tags'), findsOneWidget);
      expect(adapter.calls.single,
          ['artist', 'character', 'copyright', 'meta', 'unresolved']);
      expect(find.byKey(const Key('viewer-sorting-tags')), findsOneWidget);
      expect(find.text('Uncategorized'), findsNothing);
      adapter.gate.complete({
        'artist': TagCategory.artist,
        'character': TagCategory.character,
        'copyright': TagCategory.copyright,
        'meta': TagCategory.meta,
      });
      await frames(tester);
      for (final tag in post.tags) {
        expect(find.byKey(Key('viewer-tag-$tag')), findsOneWidget);
      }
      for (final label in [
        'Artist',
        'Character',
        'Copyright',
        'General',
        'Meta'
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      final artistChip = tester.widget<ActionChip>(find.descendant(
          of: find.byKey(const Key('viewer-tag-artist')),
          matching: find.byType(ActionChip)));
      final colors =
          Theme.of(tester.element(find.byType(ViewerInfoSheet))).colorScheme;
      expect(artistChip.backgroundColor, colors.primary.withOpacity(.14));
      expect(adapter.calls, hasLength(1));
    });
  }

  testWidgets(
      'optional loader handles failure and cancellation without losing tags',
      (tester) async {
    final gate = Completer<Map<String, TagCategory>>();
    CancelToken? cancel;
    final h = Harness();
    await h.boot(
        tester,
        launch(
            posts: [
              const BooruPost(
                postId: '42',
                tags: ['raw_tag'],
              )
            ],
            loadTagCategories: (names, {cancelToken}) {
              cancel = cancelToken;
              return gate.future;
            }));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(find.byKey(const Key('viewer-sorting-tags')), findsOneWidget);
    await tester.tap(find.text('Show unsorted'));
    await tester.pump();
    expect(find.byKey(const Key('viewer-tag-raw_tag')), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const Key('viewer-tag-raw_tag'))))
        .pop();
    await frames(tester);
    expect(cancel!.isCancelled, isTrue);
    gate.completeError(StateError('synthetic unavailable'));
    await frames(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(find.byKey(const Key('viewer-tag-raw_tag')), findsOneWidget);
    expect(find.text('Uncategorized'), findsOneWidget);
    expect(find.textContaining('synthetic unavailable'), findsNothing);
  });

  testWidgets('info sheet renders every unique tag and wraps long raw names',
      (tester) async {
    final tags = List.generate(160, (i) => 'synthetic_tag_$i');
    final longTag = List.filled(30, 'long_raw_tag').join('_');
    final h = Harness();
    var calls = 0;
    await h.boot(
        tester,
        launch(
            posts: [
              BooruPost(
                postId: '42',
                tags: [...tags, longTag, tags.first],
                tagCategories: {
                  for (final tag in [...tags, longTag]) tag: TagCategory.general
                },
              )
            ],
            loadTagCategories: (names, {cancelToken}) async {
              calls++;
              return {};
            }));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    await tester.ensureVisible(find.byKey(Key('viewer-tag-$longTag')));
    await frames(tester);
    for (final tag in [...tags, longTag]) {
      expect(find.byKey(Key('viewer-tag-$tag')), findsOneWidget);
    }
    final text = tester.widget<Text>(find.text(longTag));
    expect(text.maxLines, isNull);
    expect(calls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'viewer images and video receive public headers for the configured site',
      (tester) async {
    final h = Harness();
    await h.boot(
        tester,
        launch(
            posts: [first, movie],
            apiType: BooruApiType.gelbooruV2,
            baseUrl: 'https://booru.example.test/private?api_key=SYNTHETIC'));
    final image = h.images[first.sampleUrl]!;
    expect(image.httpHeaders!['Referer'], 'https://booru.example.test/');
    expect(image.httpHeaders!['User-Agent'], isNotEmpty);
    expect(image.httpHeaders!.keys.map((k) => k.toLowerCase()),
        isNot(contains(anyOf('authorization', 'cookie'))));
    await swipe(tester);
    expect(h.videos.headers.single, image.httpHeaders);
    expect(h.videos.headers.single.toString(), isNot(contains('SYNTHETIC')));
  });

  test('external URL adapter rejects unsupported schemes before platform calls',
      () async {
    const actions = PlatformViewerExternalActions();
    for (final url in [
      'file:///synthetic',
      'javascript:void(0)',
      'https://synthetic-user@booru.example.test/post',
      '/posts/101'
    ]) {
      await expectLater(actions.openExternalUrl(url), throwsFormatException);
    }
  });

  testWidgets(
      'rapid swipes skip a queued video while previous native disposal is pending',
      (tester) async {
    final h = Harness();
    await h.boot(
        tester, launch(posts: [movie, movie.copyWith(postId: '104'), first]));
    final initial = h.videos.videos.single;
    final gate = Completer<void>();
    initial.disposeGate = gate;
    await swipe(tester);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(h.videos.videos.length, 1);
    await swipe(tester);
    expect(find.text('3 / 3'), findsOneWidget);
    gate.complete();
    await frames(tester);
    expect(initial.disposed, isTrue);
    expect(h.videos.live, 0);
    expect(h.videos.videos.length, 1);
    expect(h.videos.peak, 1);
    await swipe(tester, back: true);
    expect(h.videos.videos.length, 2);
    expect(h.videos.peak, 1);
  });

  testWidgets('late error from a replaced video cannot fail the new player',
      (tester) async {
    final factory = VideoFactory();
    final lifecycle = ViewerVideoControllerLifecycle(factory.create);
    Widget app(String url) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ViewerVideoPlayer(
            apiType: BooruApiType.moebooru,
            labels: const ViewerLabels(
                sample: "Sample",
                loadOriginal: "Load original",
                downloadOriginal: "Download original",
                openSource: "Open source page",
                share: "Share",
                copyLink: "Copy link",
                fullscreen: "Toggle fullscreen",
                play: "Play",
                pause: "Pause",
                mute: "Mute",
                unmute: "Unmute",
                seek: "Video position",
                parentPost: "Parent post",
                childPosts: "Child posts",
                mediaError: "Unable to load media.",
                actionError: "Unable to complete this action.",
                fileSize: "File size"),
            url: url,
            lifecycle: lifecycle,
            settings: const ViewerSettings()));
    await tester.pumpWidget(app(movie.sampleUrl!));
    await frames(tester);
    factory.videos.single.value =
        const VideoPlayerValue.erroneous('private native error');
    await tester.pumpWidget(app(movie.originalUrl!));
    await frames(tester);
    expect(find.text('Unable to load media.'), findsNothing);
    expect(factory.videos.length, 2);
    expect(factory.videos.first.disposed, isTrue);
    expect(find.byKey(const Key('fake-video-surface')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await lifecycle.close();
    expect(factory.live, 0);
  });

  testWidgets(
      'Sankaku video decoder errors trigger refresh and release the failed decoder',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch(posts: [movie], apiType: BooruApiType.sankaku));
    final video = h.videos.videos.single;
    video.value = const VideoPlayerValue.erroneous('private native error');
    await frames(tester);
    expect(h.refresh.calls, [(7, '103', MediaVariant.sample, null)]);
    expect(video.disposed, isTrue);
    expect(
        h.images.containsKey('https://cdn.example.test/fresh-103.jpg'), isTrue);
    expect(find.textContaining('private'), findsNothing);
  });

  test('settings defaults and immutable launch snapshot validate index', () {
    const settings = ViewerSettings();
    expect(settings.defaultQuality, ViewerQuality.sample);
    expect(settings.swipeDirection, ViewerSwipeDirection.horizontal);
    expect(
        settings.autoplayVideo &&
            settings.muteVideoByDefault &&
            settings.showOverlayInitially,
        isTrue);
    final posts = [first];
    final args = launch(posts: posts);
    posts.clear();
    expect(args.posts, [first]);
    expect(() => args.posts.add(second), throwsUnsupportedError);
    expect(() => launch(posts: []), throwsArgumentError);
    expect(() => launch(initialIndex: -1), throwsArgumentError);
    expect(() => launch(initialIndex: 2), throwsArgumentError);
  });

  test('settings controller updates each option independently', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(viewerSettingsProvider.notifier);
    controller.setQuality(ViewerQuality.original);
    controller.setSwipeDirection(ViewerSwipeDirection.vertical);
    controller.setAutoplayVideo(false);
    controller.setMuteVideoByDefault(false);
    controller.setShowOverlayInitially(false);
    final settings = container.read(viewerSettingsProvider);
    expect(settings.defaultQuality, ViewerQuality.original);
    expect(settings.swipeDirection, ViewerSwipeDirection.vertical);
    expect(settings.autoplayVideo, isFalse);
    expect(settings.muteVideoByDefault, isFalse);
    expect(settings.showOverlayInitially, isFalse);
  });

  test('media source chooses correct fallback variant and detects video/GIF',
      () {
    expect(ViewerMediaSource.forPost(first, ViewerQuality.sample).variant,
        MediaVariant.sample);
    expect(ViewerMediaSource.forPost(first, ViewerQuality.original).url,
        first.originalUrl);
    expect(
        ViewerMediaSource.forPost(
                const BooruPost(
                    postId: '1',
                    originalUrl: 'https://cdn.example.test/a.webm'),
                ViewerQuality.sample)
            .isVideo,
        isTrue);
    expect(ViewerMediaSource.forPost(second, ViewerQuality.sample).isVideo,
        isFalse);
    expect(
        ViewerMediaSource.forPost(movie.copyWith(sampleUrl: first.sampleUrl),
                ViewerQuality.sample)
            .isVideo,
        isTrue);
    expect(
        ViewerMediaSource.forPost(
                const BooruPost(
                    postId: '1',
                    thumbnailUrl: 'https://cdn.example.test/a.jpg'),
                ViewerQuality.original)
            .variant,
        MediaVariant.thumbnail);
    expect(
        ViewerMediaSource.forPost(
                const BooruPost(postId: '1'), ViewerQuality.sample)
            .url,
        isNull);
  });

  test('decoder lifecycle awaits native disposal before creating replacement',
      () async {
    final factory = VideoFactory();
    final lifecycle = ViewerVideoControllerLifecycle(factory.create);
    final one = (await lifecycle.acquire(
        Uri.parse(movie.sampleUrl!), () => true))! as FakeVideo;
    final gate = Completer<void>();
    one.disposeGate = gate;
    final next = lifecycle.acquire(Uri.parse(movie.originalUrl!), () => true);
    await Future<void>.delayed(Duration.zero);
    expect(factory.videos.length, 1);
    expect(factory.live, 1);
    gate.complete();
    final two = await next;
    expect(one.disposed, isTrue);
    expect(two, isNotNull);
    expect(factory.peak, 1);
    await lifecycle.release(one);
    expect(factory.live, 1);
    await lifecycle.close();
    expect(factory.live, 0);
  });

  test('decoder lifecycle skips stale requests and requests after close',
      () async {
    final factory = VideoFactory();
    final lifecycle = ViewerVideoControllerLifecycle(factory.create);
    expect(await lifecycle.acquire(Uri.parse(movie.sampleUrl!), () => false),
        isNull);
    await lifecycle.close();
    expect(await lifecycle.acquire(Uri.parse(movie.sampleUrl!), () => true),
        isNull);
    expect(factory.videos, isEmpty);
  });

  testWidgets('horizontal swipe navigates forward/back from initial index',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch(initialIndex: 1));
    expect(find.text('2 / 2'), findsOneWidget);
    await swipe(tester, back: true);
    expect(find.text('1 / 2'), findsOneWidget);
    await swipe(tester);
    expect(find.text('2 / 2'), findsOneWidget);
  });

  testWidgets('vertical direction navigates and ignores horizontal drag',
      (tester) async {
    final h = Harness(
        settings: const ViewerSettings(
            swipeDirection: ViewerSwipeDirection.vertical));
    await h.boot(tester, launch());
    await swipe(tester);
    expect(find.text('1 / 2'), findsOneWidget);
    await swipe(tester, vertical: true);
    expect(find.text('2 / 2'), findsOneWidget);
  });

  testWidgets('double tap zoom locks pages, enables pan, and resets to 1x',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch());
    await doubleTap(tester);
    var zoom = tester
        .widget<InteractiveViewer>(find.byKey(const Key('viewer-zoom-101')));
    expect(zoom.transformationController!.value.getMaxScaleOnAxis(), 2.5);
    expect(zoom.panEnabled, isTrue);
    expect(tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>());
    await swipe(tester);
    expect(find.text('1 / 2'), findsOneWidget);
    await doubleTap(tester);
    zoom = tester
        .widget<InteractiveViewer>(find.byKey(const Key('viewer-zoom-101')));
    expect(zoom.transformationController!.value.getMaxScaleOnAxis(), 1);
    expect(zoom.panEnabled, isFalse);
    await swipe(tester);
    expect(find.text('2 / 2'), findsOneWidget);
  });

  testWidgets('pinch scale changes the page scroll lock at 1.05 threshold',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch());
    final center = tester.getCenter(find.byType(PageView));
    final left =
        await tester.startGesture(center - const Offset(50, 0), pointer: 1);
    final right =
        await tester.startGesture(center + const Offset(50, 0), pointer: 2);
    await tester.pump();
    await left.moveTo(center - const Offset(120, 0));
    await right.moveTo(center + const Offset(120, 0));
    await tester.pump();
    await left.up();
    await right.up();
    await frames(tester);
    final zoom = tester
        .widget<InteractiveViewer>(find.byKey(const Key('viewer-zoom-101')));
    expect(zoom.transformationController!.value.getMaxScaleOnAxis(),
        greaterThan(1.05));
    expect(tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>());
    zoom.transformationController!.value = Matrix4.identity()..scale(1.04);
    await tester.pump();
    expect(tester.widget<PageView>(find.byType(PageView)).physics,
        isA<PageScrollPhysics>());
  });

  testWidgets('single tap toggles both overlays without changing zoom',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch());
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await frames(tester);
    expect(find.byKey(const Key('viewer-top-overlay')), findsNothing);
    expect(find.byKey(const Key('viewer-bottom-overlay')), findsNothing);
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await frames(tester);
    expect(find.byKey(const Key('viewer-top-overlay')), findsOneWidget);
    expect(
        tester
            .widget<InteractiveViewer>(find.byKey(const Key('viewer-zoom-101')))
            .transformationController!
            .value
            .getMaxScaleOnAxis(),
        1);
  });

  testWidgets('overlay initially hidden obeys settings', (tester) async {
    final h =
        Harness(settings: const ViewerSettings(showOverlayInitially: false));
    await h.boot(tester, launch());
    expect(find.byKey(const Key('viewer-top-overlay')), findsNothing);
    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await frames(tester);
    expect(find.byKey(const Key('viewer-top-overlay')), findsOneWidget);
  });

  testWidgets('quality loads original only on demand; GIF uses cached image',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch());
    expect(h.images.containsKey(first.sampleUrl), isTrue);
    expect(h.images.containsKey(first.originalUrl), isFalse);
    expect(h.images[first.sampleUrl]!.memCacheWidth, isNotNull);
    await tester.tap(find.byKey(const Key('viewer-quality')));
    await frames(tester);
    expect(h.images.containsKey(first.originalUrl), isTrue);
    expect(h.images[first.originalUrl]!.memCacheWidth, isNull);
    expect(find.text('Sample'), findsOneWidget);
    await tester.tap(find.byKey(const Key('viewer-quality')));
    await swipe(tester);
    expect(h.images.containsKey(second.sampleUrl), isTrue);
    expect(h.videos.videos, isEmpty);
  });

  testWidgets('default original quality is respected on launch',
      (tester) async {
    final h = Harness(
        settings: const ViewerSettings(defaultQuality: ViewerQuality.original));
    await h.boot(tester, launch(posts: [first]));
    expect(h.images.containsKey(first.originalUrl), isTrue);
    expect(h.images.containsKey(first.sampleUrl), isFalse);
  });

  testWidgets(
      'only active video creates a controller, autoplay muted; disposed on swipe/exit',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch(posts: [first, movie, second]));
    expect(h.videos.videos, isEmpty);
    await swipe(tester);
    expect(h.videos.videos.length, 1);
    final video = h.videos.videos.single;
    expect(video.value.isPlaying, isTrue);
    expect(video.value.volume, 0);
    expect(video.value.isLooping, isTrue);
    await swipe(tester);
    expect(video.disposed, isTrue);
    expect(h.videos.live, 0);
    await swipe(tester, back: true);
    expect(h.videos.videos.length, 2);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await frames(tester);
    expect(h.videos.videos.last.disposed, isTrue);
    expect(h.videos.live, 0);
    expect(h.videos.peak, 1);
  });

  testWidgets(
      'video play/pause, mute and seek controls use injected controller',
      (tester) async {
    final h = Harness(
        settings: const ViewerSettings(
            autoplayVideo: false, muteVideoByDefault: false));
    await h.boot(tester, launch(posts: [movie]));
    final video = h.videos.videos.single;
    expect(video.value.isPlaying, isFalse);
    expect(video.value.volume, 1);
    await tester.tap(find.byKey(const Key('viewer-video-play')));
    await frames(tester);
    expect(video.value.isPlaying, isTrue);
    await tester.tap(find.byKey(const Key('viewer-video-play')));
    await tester.tap(find.byKey(const Key('viewer-video-mute')));
    await frames(tester);
    expect(video.value.isPlaying, isFalse);
    expect(video.value.volume, 0);
    await tester.tap(find.byKey(const Key('viewer-video-mute')));
    await tester.tap(find.byKey(const Key('viewer-video-seek')));
    await frames(tester);
    expect(video.value.volume, 1);
    expect(video.value.position.inSeconds, greaterThan(0));
  });

  testWidgets('video controls stay aligned above the dock with a bottom inset',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    tester.view.viewPadding = const FakeViewPadding(bottom: 28);
    tester.view.padding = const FakeViewPadding(bottom: 28);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);

    final h = Harness();
    await h.boot(tester, launch(posts: [movie]));
    final video = h.videos.videos.single;
    video.value = video.value.copyWith(
      position: const Duration(seconds: 12),
      duration: const Duration(seconds: 65),
    );
    await tester.pump();

    final position = find.byKey(const Key('viewer-video-position'));
    final seek = find.byKey(const Key('viewer-video-seek'));
    final duration = find.byKey(const Key('viewer-video-duration'));
    final bar = find.ancestor(of: seek, matching: find.byType(Material)).first;
    final dock = find.byKey(const Key('viewer-bottom-overlay'));
    expect(find.text('0:12'), findsOneWidget);
    expect(find.text('1:05'), findsOneWidget);
    expect(
        tester.getCenter(position).dy, closeTo(tester.getCenter(seek).dy, 2));
    expect(
        tester.getCenter(duration).dy, closeTo(tester.getCenter(seek).dy, 2));
    expect(tester.getRect(bar).bottom, lessThan(tester.getRect(dock).top));
    expect(tester.getRect(bar).bottom, closeTo(780 - 28 - 84, 0.1));
    expect(tester.getRect(position).right,
        lessThanOrEqualTo(tester.getRect(seek).left));
    expect(tester.getRect(seek).right,
        lessThanOrEqualTo(tester.getRect(duration).left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching MP4 to WebM awaits disposal and allocates once',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch(posts: [movie]));
    final old = h.videos.videos.single;
    old.disposeGate = Completer<void>();
    await tester.tap(find.byKey(const Key('viewer-quality')));
    await frames(tester);
    expect(h.videos.videos.length, 1);
    old.disposeGate!.complete();
    await frames(tester);
    expect(h.videos.videos.length, 2);
    expect(h.videos.videos.last.url.toString(), movie.originalUrl);
    expect(h.videos.peak, 1);
  });

  testWidgets(
      'closing during video initialization releases decoder and stops setup',
      (tester) async {
    final h = Harness();
    final gate = Completer<void>();
    h.videos.initializeGate = gate;
    await h.boot(tester, launch(posts: [movie]));
    final video = h.videos.videos.single;
    await tester.tap(find.byKey(const Key('viewer-close')));
    await frames(tester);
    expect(video.disposed, isTrue);
    gate.complete();
    await frames(tester);
    expect(video.callsAfterDispose, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('video pauses when application enters background',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch(posts: [movie]));
    expect(h.videos.videos.single.value.isPlaying, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await frames(tester);
    expect(h.videos.videos.single.value.isPlaying, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  for (final action in ['open', 'share', 'copy']) {
    for (final fails in [false, true]) {
      testWidgets(
          'Sankaku legacy page $action ${fails ? 'falls back offline' : 'uses canonical hash'}',
          (tester) async {
        const legacy = 'https://chan.sankakucomplex.com/post/show/123456';
        const canonical = 'https://chan.sankakucomplex.com/posts/TestHash0a1';
        const post = BooruPost(
            postId: '123456',
            sourceUrl: legacy,
            sampleUrl: 'https://cdn.example.test/synthetic.jpg');
        final adapter = _PostPageAdapter((id) async {
          if (fails) throw StateError('synthetic offline failure');
          return const BooruPost(postId: 'TestHash0a1', sourceUrl: canonical);
        });
        final h = Harness(adapter: adapter);
        await h.boot(
            tester, launch(posts: [post], apiType: BooruApiType.sankaku));
        String? copied;
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
        final expected = fails ? legacy : canonical;
        if (action == 'copy') {
          await tester.tap(find.byKey(const Key('viewer-info')));
          await frames(tester);
          expect(
              tester
                  .widget<ViewerInfoSheet>(find.byType(ViewerInfoSheet))
                  .post
                  .sourceUrl,
              expected);
          final link = find.byKey(const Key('viewer-post-link'));
          await tester.ensureVisible(link);
          await tester.longPress(link);
          await frames(tester);
          expect(copied, expected);
          await tester.tap(find.byKey(const Key('viewer-post-link')));
          await frames(tester);
          expect(h.actions.opened, [expected]);
        } else {
          await tester.tap(find.byKey(
              Key(action == 'open' ? 'viewer-open-source' : 'viewer-share')));
          await frames(tester);
          if (action == 'open') {
            expect(h.actions.opened, [expected]);
          } else {
            expect(h.actions.shared, [(post.postId, expected)]);
          }
        }
        expect(adapter.requestedIds, ['123456']);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Sankaku missing page URL is resolved before opening',
      (tester) async {
    const canonical = 'https://sankaku.app/posts/TestHash0a1';
    final adapter = _PostPageAdapter((_) async =>
        const BooruPost(postId: 'TestHash0a1', sourceUrl: canonical));
    final h = Harness(adapter: adapter);
    await h.boot(
        tester, launch(posts: [second], apiType: BooruApiType.sankaku));
    await tester.tap(find.byKey(const Key('viewer-open-source')));
    await frames(tester);
    expect(h.actions.opened, [canonical]);
  });

  testWidgets('Sankaku info lookup times out and retains legacy copy link',
      (tester) async {
    const legacy = 'https://sankaku.app/posts/123456';
    final gate = Completer<BooruPost?>();
    final adapter = _PostPageAdapter((_) => gate.future);
    final h = Harness(adapter: adapter);
    await h.boot(
        tester,
        launch(posts: const [
          BooruPost(postId: '123456', sourceUrl: legacy),
        ], apiType: BooruApiType.sankaku));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await frames(tester);
    expect(adapter.lastCancel!.isCancelled, isTrue);
    expect(
        tester
            .widget<ViewerInfoSheet>(find.byType(ViewerInfoSheet))
            .post
            .sourceUrl,
        legacy);
    gate.complete(const BooruPost(
        postId: 'TestHash0a1',
        sourceUrl: 'https://sankaku.app/posts/TestHash0a1'));
    await frames(tester);
    expect(
        tester
            .widget<ViewerInfoSheet>(find.byType(ViewerInfoSheet))
            .post
            .sourceUrl,
        legacy);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sankaku page lookup updates the requested post after a swipe',
      (tester) async {
    const legacy = 'https://sankaku.app/posts/123456';
    const canonical = 'https://sankaku.app/posts/TestHash0a1';
    const other = BooruPost(
        postId: '654321', sourceUrl: 'https://sankaku.app/posts/TestHash0a2');
    final gate = Completer<BooruPost?>();
    final adapter = _PostPageAdapter((_) => gate.future);
    final h = Harness(adapter: adapter);
    await h.boot(
        tester,
        launch(posts: const [
          BooruPost(postId: '123456', sourceUrl: legacy),
          other,
        ], apiType: BooruApiType.sankaku));
    await tester.tap(find.byKey(const Key('viewer-open-source')));
    await tester.pump();
    await swipe(tester);
    gate.complete(const BooruPost(postId: 'TestHash0a1', sourceUrl: canonical));
    await frames(tester);
    await tester.tap(find.byKey(const Key('viewer-share')));
    await frames(tester);
    expect(h.actions.shared, [(other.postId, other.sourceUrl)]);
    await swipe(tester, back: true);
    await tester.tap(find.byKey(const Key('viewer-share')));
    await frames(tester);
    expect(h.actions.shared.last, ('123456', canonical));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'bookmark reflects completion; download always receives original; share/open URL',
      (tester) async {
    final h = Harness();
    final bookmarks = <BooruPost>[];
    final downloads = <BooruPost>[];
    await h.boot(
        tester, launch(bookmark: bookmarks.add, download: downloads.add));
    await tester.tap(find.byKey(const Key('viewer-bookmark')));
    await frames(tester);
    expect(bookmarks, [first]);
    expect(
        tester
            .widget<IconButton>(find.byKey(const Key('viewer-bookmark')))
            .icon,
        isA<Icon>()
            .having((icon) => icon.icon, 'bookmark', Icons.bookmark_rounded));
    await tester.tap(find.byKey(const Key('viewer-download')));
    await tester.tap(find.byKey(const Key('viewer-open-source')));
    await tester.tap(find.byKey(const Key('viewer-share')));
    await frames(tester);
    expect(downloads.single.originalUrl, first.originalUrl);
    expect(h.actions.opened, [first.sourceUrl]);
    expect(h.actions.shared, [(first.postId, first.sourceUrl)]);
    await tester.tap(find.byKey(const Key('viewer-bookmark')));
    await frames(tester);
    expect(bookmarks.length, 2);
    expect(
        tester
            .widget<IconButton>(find.byKey(const Key('viewer-bookmark')))
            .icon,
        isA<Icon>().having(
            (icon) => icon.icon, 'bookmark', Icons.bookmark_border_rounded));
  });

  testWidgets(
      'bookmark state initializes from callback and pending action cannot duplicate',
      (tester) async {
    final gate = Completer<void>();
    var calls = 0;
    final h = Harness();
    await h.boot(
        tester,
        launch(
            isBookmarked: (_) => true,
            bookmark: (_) {
              ++calls;
              return gate.future;
            }));
    expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
    await tester.tap(find.byKey(const Key('viewer-bookmark')));
    await tester.pump();
    expect(
        tester
            .widget<IconButton>(find.byKey(const Key('viewer-bookmark')))
            .onPressed,
        isNull);
    expect(calls, 1);
    gate.complete();
    await frames(tester);
    expect(find.byIcon(Icons.bookmark_border_rounded), findsOneWidget);
  });

  testWidgets('live pagination deduplicates loads and anchors by post ID',
      (tester) async {
    final initial = List.generate(12, (i) => BooruPost(postId: 'live-$i'));
    final nextPage = List.generate(8, (i) => BooruPost(postId: 'next-$i'));
    final live = _LivePosts(initial);
    addTearDown(live.dispose);
    final gate = Completer<void>();
    final viewed = <String>[];
    final exited = <String>[];
    var loads = 0;
    var hasMore = true;
    await Harness().boot(
        tester,
        ViewerLaunchArgs(
            posts: initial,
            initialIndex: 6,
            profileId: 7,
            apiType: BooruApiType.moebooru,
            livePosts: live,
            hasMorePosts: () => hasMore,
            onLoadMorePosts: () async {
              loads++;
              await gate.future;
              hasMore = false;
              live.value = [...initial, ...nextPage];
            },
            onViewed: viewed.add,
            onExitToPostId: exited.add));
    expect(loads, 0);
    final pages = find.byKey(const Key('viewer-pages'));
    await tester.fling(pages, const Offset(-550, 0), 1200);
    await frames(tester);
    expect(loads, 1);
    expect(find.text('8 / 12'), findsOneWidget);
    await tester.fling(pages, const Offset(-550, 0), 1200);
    await frames(tester);
    expect(loads, 1);
    expect(find.text('9 / 12'), findsOneWidget);

    gate.complete();
    await frames(tester);
    expect(find.text('9 / 20'), findsOneWidget);
    final anchor = find.byKey(const ValueKey('live-8'));
    final before = tester.getCenter(anchor);
    final anchorState = tester.state(anchor);
    live.value = [...initial.skip(4), ...nextPage];
    await frames(tester);
    expect(find.text('5 / 16'), findsOneWidget);
    expect(tester.getCenter(anchor), before);
    expect(tester.state(anchor), same(anchorState));
    expect(tester.widget<ViewerMediaPage>(anchor).active, isTrue);
    expect(viewed, ['live-7', 'live-8']);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await frames(tester);
    expect(exited, ['live-8']);
    expect(live.isObserved, isFalse);
  });

  testWidgets('viewer download feedback is local and disappears on pop',
      (tester) async {
    await Harness().boot(
        tester,
        ViewerLaunchArgs(
            posts: const [second],
            initialIndex: 0,
            profileId: 7,
            apiType: BooruApiType.moebooru,
            enqueueDownloadPost: (_) => 1));
    await tester.tap(find.byKey(const Key('viewer-download')));
    await frames(tester);
    final snack = find.descendant(
        of: find.byType(FullscreenViewerScreen),
        matching: find.byType(SnackBar));
    expect(snack, findsOneWidget);
    expect(tester.widget<SnackBar>(snack).margin,
        const EdgeInsets.fromLTRB(16, 0, 16, 80));
    await tester.tap(find.byKey(const Key('viewer-close')));
    await frames(tester);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Synthetic host'), findsOneWidget);
  });

  testWidgets('a replacement window preserves the unread posts in order',
      (tester) async {
    final oldPage = List.generate(40, (i) => BooruPost(postId: '${i + 1}'));
    final newPage = List.generate(40, (i) => BooruPost(postId: '${i + 41}'));
    final live = _LivePosts(oldPage);
    addTearDown(live.dispose);
    final loaded = Completer<void>();
    final viewed = <String>[];
    var hasMore = true;
    await Harness().boot(
        tester,
        ViewerLaunchArgs(
          posts: oldPage,
          initialIndex: 34,
          profileId: 7,
          apiType: BooruApiType.moebooru,
          livePosts: live,
          onViewed: viewed.add,
          hasMorePosts: () => hasMore,
          onLoadMorePosts: () async {
            await loaded.future;
            hasMore = false;
            live.value = [newPage.first, ...newPage];
          },
        ));
    await swipe(tester);
    expect(viewed, ['36']);
    loaded.complete();
    await frames(tester);
    expect(find.text('1 / 45'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await swipe(tester);
    }
    expect(viewed, ['36', '37', '38', '39', '40', '41', '42']);
  });

  testWidgets('trim before settings load keeps artwork and actions aligned',
      (tester) async {
    final posts = List.generate(10, (i) => BooruPost(postId: 'pending-$i'));
    final live = _LivePosts(posts);
    addTearDown(live.dispose);
    final settings = Completer<ViewerSettings>();
    final actionIds = <String>[];
    await Harness(pendingSettings: settings.future).boot(
        tester,
        ViewerLaunchArgs(
          posts: posts,
          initialIndex: 5,
          profileId: 7,
          apiType: BooruApiType.moebooru,
          livePosts: live,
          onToggleBookmark: (post) => actionIds.add(post.postId),
          onDownloadPost: (post) => actionIds.add(post.postId),
        ),
        settle: false);
    final pages = find.byKey(const Key('viewer-pages'));
    expect(pages, findsNothing);
    live.value = posts.skip(3).toList();
    await tester.pump();
    settings.complete(const ViewerSettings());
    await frames(tester);
    expect(tester.widget<PageView>(pages).controller!.page, 2);
    final artwork = find.byKey(const ValueKey('pending-5'));
    expect(artwork.hitTestable(), findsOneWidget);
    expect(tester.widget<ViewerMediaPage>(artwork).active, isTrue);
    await tester.tap(find.byKey(const Key('viewer-bookmark')));
    await tester.tap(find.byKey(const Key('viewer-download')));
    await frames(tester);
    expect(actionIds, ['pending-5', 'pending-5']);
  });

  testWidgets('missing callbacks and source disable unavailable actions',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch(posts: [second]));
    for (final action in [
      'viewer-bookmark',
      'viewer-download',
      'viewer-open-source'
    ]) {
      expect(
          tester.widget<IconButton>(find.byKey(Key(action))).onPressed, isNull);
    }
  });

  testWidgets(
      'failed actions display safe injected label, preserve bookmark state',
      (tester) async {
    final h = Harness(
        labels: const ViewerLabels(
            sample: "Sample",
            loadOriginal: "Load original",
            downloadOriginal: "Download original",
            openSource: "Open source page",
            share: "Share",
            copyLink: "Copy link",
            fullscreen: "Toggle fullscreen",
            play: "Play",
            pause: "Pause",
            mute: "Mute",
            unmute: "Unmute",
            seek: "Video position",
            parentPost: "Parent post",
            childPosts: "Child posts",
            mediaError: "Unable to load media.",
            actionError: "Localized action failure",
            fileSize: "File size"));
    h.actions.fail = true;
    await h.boot(
        tester, launch(bookmark: (_) => throw StateError('private details')));
    await tester.tap(find.byKey(const Key('viewer-bookmark')));
    await frames(tester);
    expect(find.text('Localized action failure'), findsOneWidget);
    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.behavior, SnackBarBehavior.floating);
    expect(snackBar.duration, const Duration(milliseconds: 2200));
    expect(snackBar.margin, const EdgeInsets.fromLTRB(24, 0, 24, 88));
    expect(
        tester.getBottomLeft(find.text('Localized action failure')).dy,
        lessThanOrEqualTo(
            tester.getTopLeft(find.byKey(const Key('viewer-bookmark'))).dy));
    expect(find.byIcon(Icons.bookmark_border_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await frames(tester);
    await tester.tap(find.byKey(const Key('viewer-open-source')));
    await frames(tester);
    expect(find.text('Localized action failure'), findsOneWidget);
    expect(find.textContaining('private'), findsNothing);
  });

  testWidgets('info sheet groups raw tags, localizes categories, opens parent',
      (tester) async {
    final related = <String>[];
    final h = Harness(
        language: 'ru',
        labels: const ViewerLabels(
            parentPost: 'Родитель',
            childPosts: 'Дочерние',
            sample: "Sample",
            loadOriginal: "Load original",
            downloadOriginal: "Download original",
            openSource: "Open source page",
            share: "Share",
            copyLink: "Copy link",
            fullscreen: "Toggle fullscreen",
            play: "Play",
            pause: "Pause",
            mute: "Mute",
            unmute: "Unmute",
            seek: "Video position",
            mediaError: "Unable to load media.",
            actionError: "Unable to complete this action.",
            fileSize: "File size"));
    await h.boot(tester, launch(related: related.add));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(find.text('fox_ears'), findsOneWidget);
    expect(find.text('synthetic_artist'), findsOneWidget);
    expect(find.text('Персонаж'), findsOneWidget);
    expect(find.text('Родитель 100'), findsOneWidget);
    await tester.tap(find.byKey(const Key('viewer-parent')));
    await frames(tester);
    expect(related, ['100']);
  });

  testWidgets('child links and raw tag searches delegate to caller',
      (tester) async {
    final searches = <String>[];
    final h = Harness();
    await h.boot(tester, launch(search: searches.add));
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    await tester.tap(find.byKey(const Key('viewer-children')));
    await frames(tester);
    expect(searches, ['parent:101']);
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    await tester.ensureVisible(find.text('synthetic_artist'));
    await tester.tap(find.text('synthetic_artist'));
    await frames(tester);
    expect(searches.last, 'synthetic_artist');
  });

  testWidgets('tag action sheet labels and actions preserve exact tag text',
      (tester) async {
    final searches = <String>[];
    final excludes = <String>[];
    final blacklists = <String>[];
    final copied = <String>[];
    final h = Harness();
    await h.boot(
        tester,
        launch(
            search: searches.add,
            exclude: excludes.add,
            blacklist: blacklists.add));
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    Future<void> menu(String choice) async {
      final tag = find.byKey(const Key('viewer-tag-synthetic_artist'));
      await tester.ensureVisible(tag);
      await tester.longPress(tag);
      await frames(tester);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is Text &&
              widget.data == 'synthetic_artist' &&
              widget.maxLines == 2 &&
              widget.overflow == TextOverflow.ellipsis),
          findsOneWidget);
      expect(find.text('Search tag'), findsOneWidget);
      expect(find.text('Search rules'), findsNothing);
      for (final action in ['search', 'copy', 'exclude', 'blacklist']) {
        expect(find.byKey(Key('tag-action-$action')), findsOneWidget);
      }
      await tester.tap(find.byKey(Key('tag-action-$choice')));
      await frames(tester);
    }

    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    await menu('copy');
    expect(copied, ['synthetic_artist']);
    await menu('blacklist');
    expect(blacklists, ['synthetic_artist']);
    await menu('exclude');
    expect(excludes, ['synthetic_artist']);
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    await menu('search');
    expect(searches, ['synthetic_artist']);
  });

  testWidgets(
      'Sankaku image error refreshes once with stable cache key and profile identity',
      (tester) async {
    final h = Harness();
    h.refresh.sourceUrl = 'https://sankaku.app/posts/TestHash0a1';
    h.failures[first.sampleUrl!] = NetworkImageLoadException(
        statusCode: 403, uri: Uri.parse(first.sampleUrl!));
    await h.boot(tester, launch(posts: [first], apiType: BooruApiType.sankaku));
    expect(h.refresh.calls, [(7, '101', MediaVariant.sample, 403)]);
    final stable = SankakuMediaRefreshService.buildStableMediaCacheKey(
        profileId: 7, postId: '101', variant: MediaVariant.sample);
    expect(h.images[first.sampleUrl]!.cacheKey, stable);
    final fresh = h.images['https://cdn.example.test/fresh-101.jpg'];
    expect(fresh, isNotNull);
    expect(fresh!.cacheKey, stable);
    await tester.tap(find.byKey(const Key('viewer-quality')));
    await frames(tester);
    expect(
        h.images['https://cdn.example.test/fresh-101.png']!.cacheKey,
        SankakuMediaRefreshService.buildStableMediaCacheKey(
            profileId: 7, postId: '101', variant: MediaVariant.original));
    expect(h.refresh.calls.length, 1);
    await tester.tap(find.byKey(const Key('viewer-open-source')));
    await frames(tester);
    expect(h.actions.opened, [h.refresh.sourceUrl]);
  });

  testWidgets(
      'non-Sankaku load errors never invoke refresh service; retry is available',
      (tester) async {
    final h = Harness();
    h.failures[first.sampleUrl!] = StateError('private CDN URL');
    h.failures[first.originalUrl!] = StateError('private original URL');
    await h.boot(tester, launch(posts: [first]));
    expect(h.refresh.calls, isEmpty);
    expect(find.text('Unable to load media.'), findsOneWidget);
    h.failures.clear();
    await tester.tap(find.byKey(const Key('viewer-media-retry')));
    await frames(tester);
    expect(find.text('Unable to load media.'), findsNothing);
    expect(find.textContaining('private'), findsNothing);
  });

  testWidgets(
      'Sankaku auth/rate-limit failures localize and never loop automatically',
      (tester) async {
    final h = Harness();
    h.refresh.status = SankakuMediaResolutionStatus.authRequired;
    h.failures[first.sampleUrl!] = StateError('synthetic failure');
    h.failures[first.originalUrl!] = StateError('synthetic original failure');
    await h.boot(tester, launch(posts: [first], apiType: BooruApiType.sankaku));
    expect(find.textContaining('Authentication required'), findsOneWidget);
    expect(h.refresh.calls.length, 1);
    h.refresh.status = SankakuMediaResolutionStatus.rateLimited;
    await tester.tap(find.byKey(const Key('viewer-media-retry')));
    await frames(tester);
    expect(find.textContaining('Server rate limit reached'), findsOneWidget);
    expect(h.refresh.calls.length, 2);
    await frames(tester);
    expect(h.refresh.calls.length, 2);
  });

  testWidgets('closing cancels in-flight refresh and ignores its late result',
      (tester) async {
    final h = Harness();
    h.refresh.gate = Completer<SankakuMediaResolution>();
    h.failures[first.sampleUrl!] = StateError('synthetic failure');
    await h.boot(tester, launch(posts: [first], apiType: BooruApiType.sankaku));
    expect(h.refresh.calls.length, 1);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await frames(tester);
    expect(h.refresh.lastCancel!.isCancelled, isTrue);
    h.refresh.gate!.complete(const SankakuMediaResolution(
        profileId: 7,
        postId: '101',
        status: SankakuMediaResolutionStatus.networkError));
    await frames(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('immersive mode toggles and restores on route exit',
      (tester) async {
    final h = Harness();
    await h.boot(tester, launch());
    expect(h.systemUi.first, contains('immersiveSticky'));
    await tester.tap(find.byKey(const Key('viewer-fullscreen')));
    await frames(tester);
    expect(h.systemUi.last, contains('edgeToEdge'));
    await tester.tap(find.byKey(const Key('viewer-fullscreen')));
    await frames(tester);
    expect(h.systemUi.last, contains('immersiveSticky'));
    await tester.tap(find.byKey(const Key('viewer-close')));
    await frames(tester);
    expect(h.systemUi.last, contains('edgeToEdge'));
    expect(find.byKey(const Key('launch')), findsOneWidget);
  });

  testWidgets('returning to caller preserves existing FeedController state',
      (tester) async {
    final app = (await tester.runAsync(() => FeedTestApp.create()))!;
    addTearDown(app.close);
    final stateBefore =
        app.container.read(feedControllerProvider(app.profileId));
    final controllerBefore = app.controller;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: app.container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => FullscreenViewerScreen(
                            labels: const ViewerLabels(
                                sample: "sample",
                                loadOriginal: "loadOriginal",
                                downloadOriginal: "downloadOriginal",
                                openSource: "openSource",
                                share: "share",
                                copyLink: "copyLink",
                                fullscreen: "fullscreen",
                                play: "play",
                                pause: "pause",
                                mute: "mute",
                                unmute: "unmute",
                                seek: "seek",
                                parentPost: "parentPost",
                                childPosts: "childPosts",
                                mediaError: "mediaError",
                                actionError: "actionError",
                                fileSize: "fileSize"),
                            args: launch(posts: [
                              const BooruPost(postId: 'synthetic')
                            ])))),
                child: const Text('Open viewer'))),
      ),
    ));
    await tester.tap(find.text('Open viewer'));
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await flushUi(tester);
    await tester.pump(const Duration(milliseconds: 1));
    expect(identical(app.controller, controllerBefore), isTrue);
    expect(
        identical(app.container.read(feedControllerProvider(app.profileId)),
            stateBefore),
        isTrue);
  });

  testWidgets(
      'manual Retry resets exhausted Sankaku error retry window and triggers fresh refresh',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _SequentialSankakuAdapter();
    final service = SankakuMediaRefreshService(
      bookmarksDao: db.bookmarksDao,
      adapterResolver: (_) async => adapter,
      maxRefreshesPerErrorWindow: 1,
    );
    final h = Harness(refreshService: service);
    h.failures[first.sampleUrl!] = NetworkImageLoadException(
        statusCode: 403, uri: Uri.parse(first.sampleUrl!));
    h.failures[first.originalUrl!] = StateError('synthetic original failure');

    await h.boot(tester, launch(posts: [first], apiType: BooruApiType.sankaku));

    // Automatic refresh ran once and exhausted the retry window budget.
    expect(adapter.refreshCalls, 1);
    expect(find.byKey(const Key('viewer-media-retry')), findsOneWidget);

    // Confirm the retry window is indeed exhausted prior to manual Retry.
    final blocked = await tester.runAsync(
      () => service.resolveAfterMediaLoadError(
        profileId: 7,
        postId: first.postId,
        preferredVariant: MediaVariant.sample,
        httpStatusCode: 403,
      ),
    );
    expect(blocked!.status, SankakuMediaResolutionStatus.retryLimitReached);
    expect(adapter.refreshCalls, 1);

    // Explicit manual Retry resets the retry window and performs a fresh refresh.
    await tester.tap(find.byKey(const Key('viewer-media-retry')));
    await frames(tester);

    expect(adapter.refreshCalls, 2);
    expect(
      h.images.containsKey('https://cdn.example.test/recovered-101.jpg'),
      isTrue,
    );
    expect(find.byKey(const Key('viewer-media-retry')), findsNothing);
  });

  testWidgets(
      'info sheet categorizes uncategorized Danbooru/e621/Sankaku bookmark tags via fetchPostById and caches result',
      (tester) async {
    final adapter = _PostPageAdapter((postId) async => BooruPost(
          postId: postId,
          tags: const ['artist_demo', 'char_demo', 'series_demo', '1girl'],
          tagCategories: const {
            'artist_demo': TagCategory.artist,
            'char_demo': TagCategory.character,
            'series_demo': TagCategory.copyright,
            '1girl': TagCategory.general,
          },
        ));
    final h = Harness(adapter: adapter);
    const bookmarkPost = BooruPost(
      postId: '555',
      sourceUrl: 'https://danbooru.donmai.us/posts/555',
      sampleUrl: 'https://cdn.example.test/sample-555.jpg',
      tags: ['artist_demo', 'char_demo', 'series_demo', '1girl'],
    );
    await h.boot(
        tester,
        launch(
          posts: [bookmarkPost],
          apiType: BooruApiType.danbooru,
        ));

    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(adapter.requestedIds, ['555']);
    expect(find.text('Artist'), findsOneWidget);
    expect(find.text('Character'), findsOneWidget);
    expect(find.text('Copyright'), findsOneWidget);
    expect(find.text('General'), findsOneWidget);
    expect(find.text('Uncategorized'), findsNothing);

    // Close and re-open info sheet -> uses cached categories with 0 extra calls.
    Navigator.of(
            tester.element(find.byKey(const Key('viewer-tag-artist_demo'))))
        .pop();
    await frames(tester);
    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);
    expect(adapter.requestedIds, ['555']);
    expect(find.text('Artist'), findsOneWidget);
  });

  testWidgets('info sheet formats raw file_size bytes into human-readable units',
      (tester) async {
    final h = Harness();
    const sizedPost = BooruPost(
      postId: 'Jbag3D5JpaQ',
      sourceUrl: 'https://chan.sankakucomplex.com/posts/Jbag3D5JpaQ',
      sampleUrl: 'https://cdn.example.test/sample-777.jpg',
      mediaFormat: 'jpg',
      rawMetadata: {'file_size': 4836485},
      tags: ['1girl'],
      tagCategories: {'1girl': TagCategory.general},
    );
    await h.boot(
      tester,
      launch(
        posts: [sizedPost],
        apiType: BooruApiType.sankaku,
      ),
    );

    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);

    expect(find.text('File size: 4.61 MB'), findsOneWidget);
    expect(find.textContaining('4836485 B'), findsNothing);
  });

  testWidgets('info sheet localizes file_size units in Russian',
      (tester) async {
    final h = Harness(
      language: 'ru',
      labels: const ViewerLabels(
        sample: 'Превью',
        loadOriginal: 'Загрузить оригинал',
        downloadOriginal: 'Скачать оригинал',
        openSource: 'Открыть источник',
        share: 'Поделиться',
        copyLink: 'Скопировать ссылку',
        fullscreen: 'Полный экран',
        play: 'Воспроизвести',
        pause: 'Пауза',
        mute: 'Без звука',
        unmute: 'Со звуком',
        seek: 'Позиция видео',
        parentPost: 'Родительский пост',
        childPosts: 'Дочерние посты',
        mediaError: 'Не удалось загрузить медиа.',
        actionError: 'Не удалось выполнить действие.',
        fileSize: 'Размер файла',
      ),
    );
    const sizedPost = BooruPost(
      postId: 'Jbag3D5JpaQ',
      sourceUrl: 'https://chan.sankakucomplex.com/posts/Jbag3D5JpaQ',
      sampleUrl: 'https://cdn.example.test/sample-777.jpg',
      mediaFormat: 'jpg',
      rawMetadata: {'file_size': 4836485},
      tags: ['1girl'],
      tagCategories: {'1girl': TagCategory.general},
    );
    await h.boot(
      tester,
      launch(
        posts: [sizedPost],
        apiType: BooruApiType.sankaku,
      ),
    );

    await tester.tap(find.byKey(const Key('viewer-info')));
    await frames(tester);

    expect(find.text('Размер файла: 4.61 МБ'), findsOneWidget);
    expect(find.textContaining('4836485 B'), findsNothing);
  });

  testWidgets(
      'video controls move down when overlay hides and shrink in landscape',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    tester.view.viewPadding = const FakeViewPadding(bottom: 28);
    tester.view.padding = const FakeViewPadding(bottom: 28);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);

    final h = Harness();
    await h.boot(tester, launch(posts: [movie]));
    final video = h.videos.videos.single;
    video.value = video.value.copyWith(
      position: const Duration(seconds: 12),
      duration: const Duration(seconds: 65),
    );
    await tester.pump();

    final seek = find.byKey(const Key('viewer-video-seek'));
    final bar = find.ancestor(of: seek, matching: find.byType(Material)).first;
    expect(tester.getRect(bar).bottom, closeTo(780 - 28 - 84, 0.1));

    // Toggle overlay off -> video controls slide down near the bottom inset.
    await tester.tapAt(const Offset(180, 300));
    await frames(tester);
    expect(find.byKey(const Key('viewer-bottom-overlay')), findsNothing);
    expect(tester.getRect(bar).bottom, closeTo(780 - 28 - 12, 0.1));

    // Switch to landscape with overlay visible -> compact bar stays above dock.
    tester.view.physicalSize = const Size(800, 360);
    tester.view.viewPadding = const FakeViewPadding(left: 24, right: 24, bottom: 16);
    tester.view.padding = const FakeViewPadding(left: 24, right: 24, bottom: 16);
    await tester.pump();
    await tester.tapAt(const Offset(400, 150));
    await frames(tester);

    final dock = find.byKey(const Key('viewer-bottom-overlay'));
    expect(dock, findsOneWidget);
    final barRect = tester.getRect(bar);
    final dockRect = tester.getRect(dock);
    expect(barRect.height, lessThanOrEqualTo(44));
    expect(barRect.bottom, closeTo(360 - 16 - 56, 0.1));
    expect(barRect.bottom, lessThanOrEqualTo(dockRect.top));
    expect(barRect.left, greaterThanOrEqualTo(24 + 12));
    expect(barRect.right, lessThanOrEqualTo(800 - 24 - 12));

    // Hide overlay in landscape -> slides down to padding.bottom + 8.
    await tester.tapAt(const Offset(400, 150));
    await frames(tester);
    expect(tester.getRect(bar).bottom, closeTo(360 - 16 - 8, 0.1));
  });

  testWidgets(
      'non-Sankaku bookmark media error refreshes URLs via adapter and updates SQLite without Sankaku service',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final serverId = await db.serversDao.insertServer(ServersCompanion.insert(
      name: 'Danbooru',
      baseUrl: 'https://danbooru.donmai.us',
      apiType: BooruApiType.danbooru,
    ));
    final profileId = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
      serverId: serverId,
      name: 'Default',
    ));
    await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
      profileId: profileId,
      postId: '101',
      tagsJson: const Value('["1girl"]'),
      cachedThumbnailUrl:
          const Value('https://cdn.example.test/dead-thumb-101.jpg'),
      cachedSampleUrl:
          const Value('https://cdn.example.test/dead-sample-101.jpg'),
      cachedOriginalUrl:
          const Value('https://cdn.example.test/dead-orig-101.jpg'),
    ));
    final adapter = _PostPageAdapter((_) async => null);
    when(() => adapter.refreshPostMedia('101',
            cancelToken: any(named: 'cancelToken')))
        .thenAnswer((_) async => const RefreshedPostMedia(
              postId: '101',
              thumbnailUrl: 'https://cdn.example.test/fresh-thumb-101.jpg',
              sampleUrl: 'https://cdn.example.test/fresh-sample-101.jpg',
              originalUrl: 'https://cdn.example.test/fresh-orig-101.png',
            ));
    final h = Harness(adapter: adapter, database: db);
    h.failures['https://cdn.example.test/dead-sample-101.jpg'] =
        NetworkImageLoadException(
            statusCode: 404,
            uri: Uri.parse('https://cdn.example.test/dead-sample-101.jpg'));
    h.failures['https://cdn.example.test/dead-orig-101.jpg'] =
        NetworkImageLoadException(
            statusCode: 404,
            uri: Uri.parse('https://cdn.example.test/dead-orig-101.jpg'));
    h.failures['https://cdn.example.test/dead-thumb-101.jpg'] =
        NetworkImageLoadException(
            statusCode: 404,
            uri: Uri.parse('https://cdn.example.test/dead-thumb-101.jpg'));

    const deadBookmarkPost = BooruPost(
      postId: '101',
      sourceUrl: 'https://danbooru.donmai.us/posts/101',
      thumbnailUrl: 'https://cdn.example.test/dead-thumb-101.jpg',
      sampleUrl: 'https://cdn.example.test/dead-sample-101.jpg',
      originalUrl: 'https://cdn.example.test/dead-orig-101.jpg',
    );
    await h.boot(
      tester,
      ViewerLaunchArgs(
        posts: const [deadBookmarkPost],
        initialIndex: 0,
        profileId: profileId,
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://danbooru.donmai.us',
        isBookmarked: (_) => true,
      ),
    );
    await frames(tester);

    expect(h.refresh.calls, isEmpty);
    verify(() => adapter.refreshPostMedia('101',
        cancelToken: any(named: 'cancelToken'))).called(1);
    expect(h.images.containsKey('https://cdn.example.test/fresh-sample-101.jpg'),
        isTrue);
    final updated = await tester.runAsync(
        () => db.bookmarksDao.getBookmarkByProfileAndPostId(profileId, '101'));
    expect(updated!.cachedSampleUrl,
        'https://cdn.example.test/fresh-sample-101.jpg');
    expect(updated.cachedOriginalUrl,
        'https://cdn.example.test/fresh-orig-101.png');
  });

  testWidgets(
      'Sankaku proactive expired open uses cached SQLite URL with 0 API calls even after error retry budget is spent',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = _SequentialSankakuAdapter();
    final futureEpoch =
        DateTime.now().toUtc().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/
            1000;
    final serverId = await db.serversDao.insertServer(ServersCompanion.insert(
      name: 'Sankaku',
      baseUrl: 'https://sankaku.app',
      apiType: BooruApiType.sankaku,
    ));
    await db.profilesDao.insertProfile(ProfilesCompanion.insert(
      id: const Value(7),
      serverId: serverId,
      name: 'Default',
    ));
    await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
      profileId: 7,
      postId: '101',
      tagsJson: const Value('["1girl"]'),
      cachedSampleUrl:
          Value('https://cdn.example.test/cached-101.jpg?e=$futureEpoch'),
      cachedOriginalUrl:
          Value('https://cdn.example.test/cached-101.png?e=$futureEpoch'),
    ));
    final service = SankakuMediaRefreshService(
      bookmarksDao: db.bookmarksDao,
      adapterResolver: (_) async => adapter,
      maxRefreshesPerErrorWindow: 1,
    );
    // Exhaust the error-retry window first.
    await tester.runAsync(() => service.resolveAfterMediaLoadError(
          profileId: 7,
          postId: '101',
          httpStatusCode: 403,
        ));
    // Re-seed valid future URLs in SQLite (simulating prior grid refresh).
    await db.bookmarksDao.updateCachedUrls(
      profileId: 7,
      postId: '101',
      sampleUrl: 'https://cdn.example.test/cached-101.jpg?e=$futureEpoch',
      originalUrl: 'https://cdn.example.test/cached-101.png?e=$futureEpoch',
    );

    final h = Harness(refreshService: service);
    const expiredOpenPost = BooruPost(
      postId: '101',
      sampleUrl: 'https://cdn.example.test/expired-101.jpg?e=1',
      originalUrl: 'https://cdn.example.test/expired-101.png?e=1',
    );
    await h.boot(
      tester,
      launch(posts: const [expiredOpenPost], apiType: BooruApiType.sankaku),
    );
    await frames(tester);

    expect(adapter.refreshCalls, 1);
    expect(
        h.images.containsKey(
            'https://cdn.example.test/cached-101.jpg?e=$futureEpoch'),
        isTrue);
    expect(find.text('Unable to load media.'), findsNothing);
  });

  testWidgets(
      'non-Sankaku bookmark video error refreshes via adapter, updates SQLite, and swaps to fresh video URL',
      (tester) async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final serverId = await db.serversDao.insertServer(ServersCompanion.insert(
      name: 'Danbooru',
      baseUrl: 'https://danbooru.donmai.us',
      apiType: BooruApiType.danbooru,
    ));
    final profileId = await db.profilesDao.insertProfile(ProfilesCompanion.insert(
      serverId: serverId,
      name: 'Default',
    ));
    await db.bookmarksDao.insertBookmark(BookmarksCompanion.insert(
      profileId: profileId,
      postId: '202',
      tagsJson: const Value('["1girl"]'),
      cachedThumbnailUrl:
          const Value('https://cdn.example.test/dead-thumb-202.jpg'),
      cachedSampleUrl:
          const Value('https://cdn.example.test/dead-sample-202.mp4'),
      cachedOriginalUrl:
          const Value('https://cdn.example.test/dead-orig-202.webm'),
    ));
    final adapter = _PostPageAdapter((_) async => null);
    when(() => adapter.refreshPostMedia('202',
            cancelToken: any(named: 'cancelToken')))
        .thenAnswer((_) async => const RefreshedPostMedia(
              postId: '202',
              thumbnailUrl: 'https://cdn.example.test/fresh-thumb-202.jpg',
              sampleUrl: 'https://cdn.example.test/fresh-sample-202.mp4',
              originalUrl: 'https://cdn.example.test/fresh-orig-202.mp4',
            ));
    final h = Harness(adapter: adapter, database: db);
    const deadBookmarkVideo = BooruPost(
      postId: '202',
      sourceUrl: 'https://danbooru.donmai.us/posts/202',
      thumbnailUrl: 'https://cdn.example.test/dead-thumb-202.jpg',
      sampleUrl: 'https://cdn.example.test/dead-sample-202.mp4',
      originalUrl: 'https://cdn.example.test/dead-orig-202.webm',
      mediaFormat: 'mp4',
      isVideo: true,
    );
    await h.boot(
      tester,
      ViewerLaunchArgs(
        posts: const [deadBookmarkVideo],
        initialIndex: 0,
        profileId: profileId,
        apiType: BooruApiType.danbooru,
        baseUrl: 'https://danbooru.donmai.us',
        isBookmarked: (_) => true,
      ),
    );
    // Fallback chain has dead-sample-202.mp4 and dead-orig-202.webm -> fail both
    // so ViewerMediaPage reaches _refreshFromAdapter(isVideo: true).
    h.videos.videos.last.value =
        const VideoPlayerValue.erroneous('synthetic video 403');
    await frames(tester);
    h.videos.videos.last.value =
        const VideoPlayerValue.erroneous('synthetic video 403');
    await frames(tester);

    expect(h.refresh.calls, isEmpty);
    verify(() => adapter.refreshPostMedia('202',
        cancelToken: any(named: 'cancelToken'))).called(1);
    expect(h.videos.videos.last.url.toString(),
        'https://cdn.example.test/fresh-sample-202.mp4');
    final updated = await tester.runAsync(
        () => db.bookmarksDao.getBookmarkByProfileAndPostId(profileId, '202'));
    expect(updated!.cachedSampleUrl,
        'https://cdn.example.test/fresh-sample-202.mp4');
    expect(updated.cachedOriginalUrl,
        'https://cdn.example.test/fresh-orig-202.mp4');
  });
}
