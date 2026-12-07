import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/core/providers/core_providers.dart';
import 'package:kitsu/features/search/presentation/tag_search_composer.dart';
import 'package:kitsu/features/search/providers/favorite_tags_provider.dart';
import 'package:kitsu/features/search/providers/recent_search_tags_provider.dart';
import 'package:kitsu/features/viewer/models/viewer_models.dart';
import 'package:kitsu/features/viewer/presentation/viewer_info_sheet.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

void main() {
  group('favorite tag persistence', () {
    late KitsuDatabase db;
    late ProviderContainer container;

    setUp(() {
      db = KitsuDatabase.forTesting(NativeDatabase.memory());
      container = ProviderContainer(overrides: [
        kitsuDatabaseProvider.overrideWithValue(db),
      ]);
    });
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<void> seed(Map<String, dynamic> json) =>
        db.settingsDao.updateSettings(
            AppSettingsCompanion(searchSettingsJson: Value(jsonEncode(json))));
    Future<Map<String, dynamic>> persisted() async =>
        jsonDecode((await db.settingsDao.getSettings()).searchSettingsJson)
            as Map<String, dynamic>;

    test('normalizes, compares and merges ordered case-insensitive queries',
        () {
      expect(FavoriteTagsController.normalizeTagQuery('  Cat\t -lowres\n'),
          'Cat -lowres');
      expect(
          FavoriteTagsController.containsTag(['Cat -lowres'], ' cat\t-LOWRES '),
          isTrue);
      expect(FavoriteTagsController.containsTag([''], ' '), isFalse);
      expect(
          FavoriteTagsController.mergeFavoriteTags(
              [' Cat ', 'cat', 'rating:general'],
              ['CAT', '', 'new_tag\t-lowres', 'NEW_TAG -lowres']),
          ['Cat', 'rating:general', 'new_tag -lowres']);
      expect(
          FavoriteTagsController.mergeFavoriteTags(['a'], ['b'], maxCount: 1),
          ['a']);
      expect(
          FavoriteTagsController.mergeFavoriteTags(['a'], ['b'], maxCount: 0),
          isEmpty);
    });

    test('persists mutations, promotes adds, and preserves latest recentTags',
        () async {
      await seed({
        'favoriteTags': ['Old', 'Cat -lowres'],
        'recentTags': ['first']
      });
      expect(await container.read(favoriteTagsProvider.future),
          ['Old', 'Cat -lowres']);
      await seed({
        'favoriteTags': ['Old', 'Cat -lowres'],
        'recentTags': ['latest'],
        'options': {'keep': true},
      });
      final controller = container.read(favoriteTagsProvider.notifier);
      await controller.addTag(' cat\t-lowres ');
      expect(container.read(favoriteTagsProvider).requireValue,
          ['Cat -lowres', 'Old']);
      await controller.addAll(['OLD', 'New_Tag', 'new_tag', ' ']);
      await controller.toggleTag(' NEW_TAG ');
      await controller.toggleTag('rating:general');
      await controller.removeTag(' OLD ');
      expect(await persisted(), {
        'favoriteTags': ['rating:general', 'Cat -lowres'],
        'recentTags': ['latest'],
        'options': {'keep': true},
      });
      final reopened = ProviderContainer(
          overrides: [kitsuDatabaseProvider.overrideWithValue(db)]);
      try {
        expect(await reopened.read(favoriteTagsProvider.future),
            ['rating:general', 'Cat -lowres']);
      } finally {
        reopened.dispose();
      }
      await container
          .read(recentSearchTagsProvider.notifier)
          .recordTags(['new_recent']);
      await controller.clearAll();
      expect(await persisted(), {
        'favoriteTags': [],
        'recentTags': ['new_recent', 'latest'],
        'options': {'keep': true},
      });
    });

    test('serializes rapid edits before initial load and caps at 200',
        () async {
      final controller = container.read(favoriteTagsProvider.notifier);
      await Future.wait([
        controller.addAll(List.generate(205, (i) => 'synthetic_$i')),
        controller.addTag('synthetic_201'),
        controller.removeTag('SYNTHETIC_0'),
        controller.toggleTag('SYNTHETIC_1'),
      ]);
      final tags = container.read(favoriteTagsProvider).requireValue;
      expect(tags.length, 198);
      expect(tags.first, 'synthetic_201');
      expect(tags, isNot(contains('synthetic_199')));
      expect((await persisted())['favoriteTags'], tags);
    });

    test('initial read is read-only and malformed values recover', () async {
      final before = await db.select(db.appSettings).get();
      expect(await container.read(favoriteTagsProvider.future), isEmpty);
      expect(await db.select(db.appSettings).get(), before);
      for (final raw in ['{invalid', '[]', '{"favoriteTags":42}']) {
        await db.settingsDao.updateSettings(
            AppSettingsCompanion(searchSettingsJson: Value(raw)));
        container.invalidate(favoriteTagsProvider);
        expect(await container.read(favoriteTagsProvider.future), isEmpty);
        await container.read(favoriteTagsProvider.notifier).addTag('synthetic');
        expect((await persisted())['favoriteTags'], ['synthetic']);
      }
      await seed({
        'favoriteTags': [null, 42, ' Cat ', 'cat', '', 'new\tquery']
      });
      container.invalidate(favoriteTagsProvider);
      expect(await container.read(favoriteTagsProvider.future),
          ['Cat', 'new query']);
    });
  });

  test('unavailable storage supports session favorites', () async {
    final container = ProviderContainer(overrides: [
      kitsuDatabaseProvider
          .overrideWith((ref) => throw StateError('unavailable')),
    ]);
    addTearDown(container.dispose);
    expect(await container.read(favoriteTagsProvider.future), isEmpty);
    final controller = container.read(favoriteTagsProvider.notifier);
    await controller.addTag('Cat');
    await controller.addAll(['cat', '-lowres']);
    expect(
        container.read(favoriteTagsProvider).requireValue, ['Cat', '-lowres']);
    await controller.toggleTag('CAT');
    await controller.clearAll();
    expect(container.read(favoriteTagsProvider).requireValue, isEmpty);
  });

  testWidgets(
      'composer orders favorites above recents and expands multi-token queries',
      (tester) async {
    final (db, container) = await _storage(tester, {
      'favoriteTags': ['cat_ears -lowres', 'rating:general'],
      'recentTags': ['recent_tag'],
    });
    final prefixes = <String>[];
    List<String>? result;
    await _composer(tester, container,
        prefixes: prefixes, onResult: (value) => result = value);
    expect(tester.getTopLeft(find.text('Favorite tags')).dy,
        lessThan(tester.getTopLeft(find.text('Recent tags')).dy));
    expect(find.byKey(const Key('tag-composer-favorite')), findsNothing);
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'pending');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('favorite-tags-wrap')), findsNothing);
    await tester.tap(find.byKey(const Key('tag-composer-clear-input')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('favorite-tag-cat_ears -lowres')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tag-chip-cat_ears')), findsOneWidget);
    expect(find.byKey(const ValueKey('tag-chip--lowres')), findsOneWidget);
    final input =
        tester.widget<TextField>(find.byKey(const Key('tag-composer-input')));
    expect(input.controller!.text, isEmpty);
    expect(input.focusNode!.hasFocus, isTrue);
    expect(prefixes.last, '');
    expect(find.byTooltip('Remove from favorite tags'), findsWidgets);
    await tester.runAsync(() => tester.tap(find.descendant(
        of: find.byKey(const ValueKey('favorite-tag-rating:general')),
        matching: find.byIcon(Icons.close_rounded))));
    await _flush(tester, container);
    expect(find.byKey(const ValueKey('favorite-tag-rating:general')),
        findsNothing);
    await tester.runAsync(() async {
      final json =
          jsonDecode((await db.settingsDao.getSettings()).searchSettingsJson);
      expect(json['favoriteTags'], ['cat_ears -lowres']);
      expect(json['recentTags'], ['recent_tag']);
    });
    await tester.runAsync(
        () => tester.tap(find.byKey(const Key('tag-composer-search'))));
    await _flush(tester, container);
    expect(result, ['cat_ears', '-lowres']);
  });

  testWidgets(
      'composer stars and unstars joined current query including pending input',
      (tester) async {
    final (_, container) = await _storage(tester, {
      'recentTags': ['keep']
    });
    await _composer(tester, container, initialTags: ['cat_ears']);
    await tester.enterText(
        find.byKey(const Key('tag-composer-input')), 'rating:general -lowres');
    await tester.pumpAndSettle();
    final star = find.byKey(const Key('tag-composer-favorite'));
    expect(tester.widget<IconButton>(star).tooltip, 'Add to favorite tags');
    await tester.runAsync(() => tester.tap(star));
    await _flush(tester, container);
    expect(container.read(favoriteTagsProvider).requireValue,
        ['cat_ears rating:general -lowres']);
    expect(
        tester.widget<IconButton>(star).tooltip, 'Remove from favorite tags');
    final icon = tester
        .widget<Icon>(find.descendant(of: star, matching: find.byType(Icon)));
    expect(icon.icon, Icons.star_rounded);
    expect(icon.color, Theme.of(tester.element(star)).colorScheme.primary);
    await tester.runAsync(() => tester.tap(star));
    await _flush(tester, container);
    expect(container.read(favoriteTagsProvider).requireValue, isEmpty);
    expect(tester.widget<IconButton>(star).tooltip, 'Add to favorite tags');
  });

  for (final scoped in [true, false]) {
    testWidgets('viewer tag menu is safe with ProviderScope=$scoped',
        (tester) async {
      ProviderContainer? container;
      if (scoped) {
        final storage = await _storage(tester, {
          'favoriteTags': ['SYNTHETIC_TAG']
        });
        container = storage.$2;
      }
      const post = BooruPost(postId: '1', tags: ['synthetic_tag']);
      Future<void> actionDone = Future.value();
      final app = MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
            builder: (context) => Scaffold(
                    body: ViewerInfoSheet(
                  post: post,
                  args: ViewerLaunchArgs(
                      posts: const [post],
                      initialIndex: 0,
                      profileId: 1,
                      apiType: BooruApiType.danbooru),
                  labels: _viewerLabels(AppLocalizations.of(context)),
                  run: (action) => actionDone =
                      tester.runAsync(() async => await action()).then((_) {}),
                  loadRelatedPosts: (_) async => [],
                  onOpenExternal: (_) async {},
                ))),
      );
      // Use a real ProviderScope in the scoped case, sharing the seeded DB.
      await tester.pumpWidget(scoped
          ? UncontrolledProviderScope(
              container: container!, child: ProviderScope(child: app))
          : app);
      await tester.pumpAndSettle();
      Future<void> openMenu() async {
        await tester
            .longPress(find.byKey(const Key('viewer-tag-synthetic_tag')));
        await tester.pumpAndSettle();
      }

      await openMenu();
      final action = find.byKey(const Key('tag-action-favorite'));
      if (scoped) {
        expect(find.text('Remove from favorite tags'), findsOneWidget);
        expect(
            find.descendant(
                of: action, matching: find.byIcon(Icons.star_rounded)),
            findsOneWidget);
        await tester.tap(action);
        await tester.pumpAndSettle();
        await actionDone;
        await tester.pumpAndSettle();
        expect(container!.read(favoriteTagsProvider).requireValue, isEmpty);
        await openMenu();
        expect(find.text('Add to favorite tags'), findsOneWidget);
        expect(
            find.descendant(
                of: action, matching: find.byIcon(Icons.star_outline_rounded)),
            findsOneWidget);
        await tester.tap(action);
        await tester.pumpAndSettle();
        await actionDone;
        await tester.pumpAndSettle();
        expect(container.read(favoriteTagsProvider).requireValue,
            ['synthetic_tag']);
      } else {
        expect(action, findsNothing);
        expect(find.byKey(const Key('tag-action-copy')), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}

ViewerLabels _viewerLabels(AppLocalizations l) => ViewerLabels(
      sample: l.viewerSample,
      loadOriginal: l.viewerLoadOriginal,
      downloadOriginal: l.viewerDownloadOriginal,
      openSource: l.viewerOpenSource,
      share: l.viewerShare,
      copyLink: l.viewerCopyLink,
      fullscreen: l.viewerFullscreen,
      play: l.viewerPlay,
      pause: l.viewerPause,
      mute: l.viewerMute,
      unmute: l.viewerUnmute,
      seek: l.viewerSeek,
      parentPost: l.viewerParentPost,
      childPosts: l.viewerChildPosts,
      mediaError: l.viewerMediaError,
      actionError: l.viewerActionError,
      fileSize: l.viewerFileSize,
    );

Future<(KitsuDatabase, ProviderContainer)> _storage(
    WidgetTester tester, Map<String, dynamic> json) async {
  final db = KitsuDatabase.forTesting(NativeDatabase.memory());
  final container = ProviderContainer(
      overrides: [kitsuDatabaseProvider.overrideWithValue(db)]);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.runAsync(db.close);
  });
  await tester.runAsync(() async {
    await db.settingsDao.updateSettings(
        AppSettingsCompanion(searchSettingsJson: Value(jsonEncode(json))));
    await container.read(favoriteTagsProvider.future);
    await container.read(recentSearchTagsProvider.future);
  });
  return (db, container);
}

Future<void> _flush(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    await container.read(favoriteTagsProvider.notifier).addAll([]);
    await container.read(recentSearchTagsProvider.notifier).recordTags([]);
  });
  await tester.pumpAndSettle();
}

Future<void> _composer(
  WidgetTester tester,
  ProviderContainer container, {
  List<String> initialTags = const [],
  List<String>? prefixes,
  ValueChanged<List<String>?>? onResult,
}) async {
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
          builder: (context) => Scaffold(
                  body: TextButton(
                key: const Key('open-composer'),
                onPressed: () async {
                  final result = await showTagSearchComposer(context,
                      initialTags: initialTags, onPrefixChanged: prefixes?.add);
                  onResult?.call(result);
                },
                child: const Text('Open'),
              ))),
    ),
  ));
  await tester.tap(find.byKey(const Key('open-composer')));
  await tester.pumpAndSettle();
}
