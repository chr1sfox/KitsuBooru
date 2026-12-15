import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kitsu/app/router/app_router.dart';
import 'package:kitsu/app/router/stage4_actions.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/database/kitsu_database.dart';
import 'package:kitsu/core/models/models.dart';
import 'package:kitsu/features/feed/providers/tag_search_feed_providers.dart';
import 'package:kitsu/features/search/search.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

void main() {
  for (final (apiType, tag, token) in [
    (BooruApiType.sankaku, 'Example Artist (Studio)', 'Example_Artist_(Studio)'),
    (BooruApiType.danbooru, 'Multi\t Word', 'Multi_Word'),
    (BooruApiType.zerochan, 'Fantasy World', 'Fantasy World'),
  ]) {
    testWidgets('viewer searches and excludes one ${apiType.name} tag',
        (tester) async {
      final now = DateTime.utc(2025);
      final profile = ProfileWithServer(
        profile: Profile(
          id: 1,
          serverId: 1,
          name: 'Example profile',
          authType: AuthType.anonymous,
          sortOrder: 0,
          createdAt: now,
          updatedAt: now,
        ),
        server: Server(
          id: 1,
          name: 'Example server',
          apiType: apiType,
          baseUrl: 'https://example.test',
          createdAt: now,
          updatedAt: now,
        ),
        alwaysIncludeTags: const [],
      );
      final launches = <TagFeedLaunchArgs>[];
      final router = GoRouter(routes: [
        GoRoute(
          path: AppRoutes.home,
          builder: (_, __) => Consumer(builder: (context, ref, _) {
            final args = collectionViewerArgs(
              context: context,
              ref: ref,
              profile: profile,
              posts: const [BooruPost(postId: '42')],
              index: 0,
              bookmarkedIds: const {},
            );
            return Scaffold(
              body: Column(children: [
                TextButton(
                  onPressed: () => args.onSearchTag!(tag),
                  child: const Text('Include'),
                ),
                TextButton(
                  onPressed: () => args.onExcludeTag!(tag),
                  child: const Text('Exclude'),
                ),
              ]),
            );
          }),
        ),
        GoRoute(
          path: AppRoutes.tagFeed,
          builder: (_, state) {
            launches.add(state.extra! as TagFeedLaunchArgs);
            return const Scaffold();
          },
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ));

      await tester.tap(find.text('Include'));
      await tester.pumpAndSettle();
      expect(launches.last.initialQuery, token);
      router.pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Exclude'));
      await tester.pumpAndSettle();
      expect(launches.last.initialQuery, '-$token');
      expect(
        tokenizeSearchQuery(launches.last.initialQuery, apiType: apiType),
        ['-$token'],
      );
    });
  }
}
