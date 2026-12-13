import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/app/router/stage4_labels.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/feed/feed.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/features/feed/presentation/post_info_sheet.dart';
import 'package:kitsu/features/feed/providers/feed_actions_provider.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/features/settings/settings.dart';
import 'package:kitsu/features/viewer/viewer.dart';
import 'package:kitsu/features/viewer/presentation/viewer_info_sheet.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

import 'feed_test_support.dart';

void main() {
  test('gesture preferences round-trip all values and preserve unrelated keys',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.settingsDao.updateSettings(const AppSettingsCompanion(
        cacheSettingsJson: Value('{"futureSetting":true}')));
    for (final feed in FeedLongPressAction.values) {
      for (final button in FeedBookmarkButtonMode.values) {
        for (final viewer in ViewerLongPressAction.values) {
          final preferences = const KitsuAppPreferences()
              .copyWith(
                feedLongPressAction: feed,
                feedBookmarkButtonMode: button,
                viewerLongPressAction: viewer,
              )
              .copyWith(reduceAnimations: true);
          final existing = await db.settingsDao.getSettings();
          final saved = await db.settingsDao
              .updateSettings(preferences.toCompanion(existing: existing));
          final restored = KitsuAppPreferences.fromAppSetting(saved);
          expect(restored.feedLongPressAction, feed);
          expect(restored.feedBookmarkButtonMode, button);
          expect(restored.viewerLongPressAction, viewer);
          expect(restored.reduceAnimations, isTrue);
          expect(jsonDecode(saved.cacheSettingsJson)['futureSetting'], isTrue);
        }
      }
    }
  });

  test('missing, malformed and unknown gesture values retain safe defaults',
      () async {
    final db = KitsuDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    for (final json in [
      '{}',
      '{broken',
      '{"feedLongPressAction":"future","feedBookmarkButtonMode":4,'
          '"viewerLongPressAction":false}',
    ]) {
      final saved = await db.settingsDao
          .updateSettings(AppSettingsCompanion(cacheSettingsJson: Value(json)));
      final restored = KitsuAppPreferences.fromAppSetting(saved);
      expect(restored.feedLongPressAction, FeedLongPressAction.menu);
      expect(restored.feedBookmarkButtonMode, FeedBookmarkButtonMode.always);
      expect(restored.viewerLongPressAction, ViewerLongPressAction.none);
    }
  });

  for (final mode in FeedBookmarkButtonMode.values) {
    for (final saved in [false, true]) {
      testWidgets('card bookmark visibility: ${mode.name}, saved=$saved',
          (tester) async {
        var tapped = false;
        await tester.pumpWidget(MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 200,
              height: 200,
              child: PostGridCard(
                post: const BooruPost(postId: 'synthetic'),
                profileId: 1,
                apiType: BooruApiType.moebooru,
                bookmarkButtonMode: mode,
                bookmarked: saved,
                selected: false,
                onTap: () {},
                onLongPress: () {},
                onBookmark: () => tapped = true,
              ),
            ),
          ),
        ));
        final visible = mode == FeedBookmarkButtonMode.always ||
            (mode == FeedBookmarkButtonMode.bookmarkedOnly && saved);
        final button = find.byType(IconButton);
        expect(button, visible ? findsOneWidget : findsNothing);
        if (visible) {
          expect(
              find.byIcon(saved
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded),
              findsOneWidget);
          await tester.tap(button);
          expect(tapped, isTrue);
        }
      });
    }
  }

  Future<FeedTestApp> boot(WidgetTester tester,
      {FeedLongPressAction action = FeedLongPressAction.bookmark,
      FeedBookmarkButtonMode buttonMode = FeedBookmarkButtonMode.always,
      List<String> alwaysTags = const []}) async {
    final app = (await tester.runAsync(() => FeedTestApp.create(
        adapter: WidgetTestAdapter(posts: syntheticPosts(30)),
        alwaysTags: alwaysTags)))!;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(app.close);
    });
    await tester.runAsync(() => app.container
        .read(kitsuSettingsControllerProvider.notifier)
        .updatePreferences((p) => p.copyWith(
              feedLongPressAction: action,
              feedBookmarkButtonMode: buttonMode,
            )));
    await pumpTestApp(tester, app);
    return app;
  }

  testWidgets('direct selection without post links leaves clipboard untouched',
      (tester) async {
    final app = await boot(tester, action: FeedLongPressAction.select);
    final writes = recordClipboardWrites(tester);
    await tester.longPress(find.byType(PostGridCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy links'));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    expect(find.text('Unable to complete this action.'), findsOneWidget);
    expect(app.state.selectedPostIds, isEmpty);
  });

  testWidgets('feed long press bookmarks and unbookmarks with floating toast',
      (tester) async {
    final app = await boot(tester, buttonMode: FeedBookmarkButtonMode.hidden);
    final post = app.state.visiblePosts.first;
    final card = find.byKey(ValueKey('post-${post.postId}'));
    expect(tester.widget<PostGridCard>(card).bookmarkButtonMode,
        FeedBookmarkButtonMode.hidden);
    await tester.longPress(card);
    await flushUi(tester);
    expect(app.state.selectedPostIds, isEmpty);
    expect(
        app.container.read(feedBookmarkIdsProvider(app.profileId)).requireValue,
        contains(post.postId));
    expect(find.text('Added to bookmarks'), findsOneWidget);
    final toast = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(toast.behavior, SnackBarBehavior.floating);
    expect(toast.duration, const Duration(milliseconds: 1400));

    await tester.longPress(card);
    await flushUi(tester);
    expect(app.state.selectedPostIds, isEmpty);
    expect(
        app.container.read(feedBookmarkIdsProvider(app.profileId)).requireValue,
        isNot(contains(post.postId)));
    expect(find.text('Removed from bookmarks'), findsOneWidget);
  });

  testWidgets('filter selection stays reachable and overrides bookmark gesture',
      (tester) async {
    final app = await boot(tester);
    await tester.tap(find.byKey(const Key('filter-display')));
    await tester.pumpAndSettle();
    final select = find.byKey(const Key('feed-start-select'));
    await tester.dragUntilVisible(
        select.hitTestable(),
        find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(Scrollable)),
        const Offset(0, -160));
    await tester.pumpAndSettle();
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(app.state.selectedPostIds, {app.state.visiblePosts.first.postId});
    final second = app.state.visiblePosts[1];
    await tester.longPress(find.byKey(ValueKey('post-${second.postId}')));
    await flushUi(tester);
    expect(app.state.selectedPostIds, contains(second.postId));
    expect(
        app.container.read(feedBookmarkIdsProvider(app.profileId)).requireValue,
        isEmpty);
    expect(find.text('Added to bookmarks'), findsNothing);
  });

  for (final action in [
    FeedLongPressAction.select,
    FeedLongPressAction.download
  ]) {
    testWidgets('explicit $action bypasses quick menu', (tester) async {
      final app = await boot(tester, action: action);
      await tester.longPress(find.byType(PostGridCard).hitTestable().first);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      if (action == FeedLongPressAction.select) {
        expect(app.state.selectedPostIds, hasLength(1));
      } else {
        expect(find.text('Added to downloads: 1'), findsOneWidget);
      }
    });
  }

  testWidgets('feed info gesture opens post information without selection',
      (tester) async {
    final app = await boot(tester, action: FeedLongPressAction.info);
    final first = app.state.visiblePosts.first;
    await tester.longPress(find.byKey(ValueKey('post-${first.postId}')));
    await flushUi(tester);
    expect(find.byType(PostInfoSheet), findsOneWidget);
    expect(
        tester.widget<PostInfoSheet>(find.byType(PostInfoSheet)).post, first);
    expect(app.state.selectedPostIds, isEmpty);
  });

  testWidgets('Home tap scrolls up and double tap clears and reloads search',
      (tester) async {
    final app = await boot(tester);
    await tester.tap(find.byKey(const Key('feed-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'synthetic_tag');
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await flushUi(tester);
    final search = profileSearchControllerProvider(app.profileId);
    expect(app.container.read(search).requireValue.tags, ['synthetic_tag']);
    final requests = app.adapter.requests.length;
    final scroll = tester
        .widget<CustomScrollView>(find.byKey(const Key('feed-scroll')))
        .controller!;
    scroll.jumpTo(500);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav-feed')));
    expect(app.container.read(feedNavCommandProvider)!.type,
        FeedNavCommandType.scrollToTop);
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    expect(app.container.read(search).requireValue.tags, ['synthetic_tag']);
    expect(app.adapter.requests.length, requests);

    // Dispatch the second tap immediately: the router uses real DateTime.
    await tester.tap(find.byKey(const Key('nav-feed')));
    expect(app.container.read(feedNavCommandProvider)!.type,
        FeedNavCommandType.resetSearch);
    await flushUi(tester);
    expect(app.container.read(search).requireValue.tags, isEmpty);
    expect(app.adapter.requests.length, requests + 1);
    expect(app.adapter.requests.last.tags, isEmpty);
    expect(app.state.queryTags, isEmpty);
    expect(scroll.offset, 0);
    expect(find.byKey(const Key('feed-search-clear')), findsNothing);
  });

  testWidgets('Home reset preserves profile always-include tags',
      (tester) async {
    final app = await boot(tester, alwaysTags: ['profile_tag']);
    await tester.tap(find.byKey(const Key('feed-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'user_tag');
    await tester.tap(find.byKey(const Key('tag-composer-search')));
    await flushUi(tester);
    await tester.tap(find.byKey(const Key('nav-feed')));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(const Key('nav-feed')));
    await flushUi(tester);
    expect(
        app.container
            .read(profileSearchControllerProvider(app.profileId))
            .requireValue
            .tags,
        isEmpty);
    expect(app.adapter.requests.last.tags, ['profile_tag']);
  });

  for (final action in ViewerLongPressAction.values) {
    testWidgets('viewer long press performs ${action.name}', (tester) async {
      final db = KitsuDatabase.forTesting(NativeDatabase.memory());
      final container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
        effectiveViewerSettingsProvider
            .overrideWith((ref, id) async => const ViewerSettings()),
      ]);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await tester.runAsync(db.close);
      });
      await tester.runAsync(() => container
          .read(kitsuSettingsControllerProvider.notifier)
          .setViewerLongPressAction(action));
      var bookmarks = 0;
      var downloads = 0;
      const post = BooruPost(postId: 'synthetic', tags: ['synthetic_tag']);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
              builder: (context) => FullscreenViewerScreen(
                    args: ViewerLaunchArgs(
                      posts: const [post],
                      initialIndex: 0,
                      profileId: 1,
                      apiType: BooruApiType.moebooru,
                      onToggleBookmark: (p) {
                        expect(p, post);
                        bookmarks++;
                      },
                      onDownloadPost: (p) {
                        expect(p, post);
                        downloads++;
                      },
                    ),
                    labels: viewerLabels(AppLocalizations.of(context)),
                  )),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const Key('viewer-pages')));
      await tester.pumpAndSettle();
      expect(bookmarks, action == ViewerLongPressAction.bookmark ? 1 : 0);
      expect(downloads, action == ViewerLongPressAction.download ? 1 : 0);
      expect(find.byType(ViewerInfoSheet),
          action == ViewerLongPressAction.info ? findsOneWidget : findsNothing);
      if (action == ViewerLongPressAction.bookmark) {
        expect(find.text('Added to bookmarks'), findsOneWidget);
        await tester.longPress(find.byKey(const Key('viewer-pages')));
        await tester.pumpAndSettle();
        expect(bookmarks, 2);
        expect(find.text('Removed from bookmarks'), findsOneWidget);
      }
    });
  }
}
