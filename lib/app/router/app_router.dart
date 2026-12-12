import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../features/bookmarks/bookmarks.dart';
import '../../features/downloads/downloads.dart';
import '../../features/pools/pools.dart';
import '../../features/feed/providers/feed_providers.dart';
import '../../features/feed/providers/tag_search_feed_providers.dart';
import '../../features/feed/presentation/tag_search_feed_screen.dart';
import '../../features/viewer/viewer.dart';
import '../../features/search/search.dart';
import '../../l10n/generated/app_localizations.dart';
import 'stage4_labels.dart';
import 'stage5_labels.dart';
import '../../features/settings/settings.dart';
import '../../features/profiles/presentation/profiles_manager_screen.dart';
import 'stage4_actions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../screens/backup_import_screen.dart';
import '../screens/home_screen.dart';
import '../../features/blacklist/presentation/blacklist_screen.dart';
import '../../features/kitsu_backup/kitsu_backup.dart';

abstract final class AppRoutes {
  static const String settings = '/settings';
  static const String profiles = '/profiles';
  static const String bookmarks = '/bookmarks';
  static const String downloads = '/downloads';
  static const String viewer = '/viewer';
  static const String tagFeed = '/tag-feed';
  static const String pools = '/pools';
  static const String home = '/';
  static const String importBackup = '/import';
  static const String kitsuBackup = '/kitsu-backup';
  static const String blacklists = '/blacklists';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.home,
    routes: [
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: AppRoutes.tagFeed,
          redirect: (_, state) =>
              state.extra is TagFeedLaunchArgs ? null : AppRoutes.home,
          pageBuilder: (_, state) => NoTransitionPage<void>(
              key: state.pageKey,
              child: TagSearchFeedScreen(
                  args: state.extra! as TagFeedLaunchArgs))),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: AppRoutes.pools,
          builder: (_, state) => _PoolsRoute(profileId: state.extra as int?)),
      GoRoute(
          path: AppRoutes.viewer,
          parentNavigatorKey: rootNavigatorKey,
          redirect: (_, state) =>
              state.extra is ViewerLaunchArgs ? null : AppRoutes.home,
          builder: (context, state) => FullscreenViewerScreen(
              args: state.extra! as ViewerLaunchArgs,
              labels: viewerLabels(AppLocalizations.of(context)))),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => _NavigationShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.home, builder: (_, __) => const HomeScreen())
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.bookmarks,
                builder: (_, __) => const _BookmarksRoute())
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.downloads,
                builder: (context, _) => DownloadsScreen(
                    labels: downloadsLabels(AppLocalizations.of(context))))
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.settings,
                builder: (context, _) => Consumer(
                    builder: (context, ref, _) => SettingsScreen(
                          activeProfile:
                              ref.watch(activeProfileProvider).valueOrNull,
                          labels: settingsLabels(AppLocalizations.of(context)),
                          onManageSitesAndProfiles: () =>
                              context.push(AppRoutes.profiles),
                          onBlacklists: () =>
                              context.push(AppRoutes.blacklists),
                          onBackupImport: () =>
                              context.push(AppRoutes.importBackup),
                          onKitsuBackup: () =>
                              context.push(AppRoutes.kitsuBackup),
                        )))
          ]),
        ],
      ),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: AppRoutes.blacklists,
          builder: (_, __) => const BlacklistScreen()),
      GoRoute(
          parentNavigatorKey: rootNavigatorKey,
          path: AppRoutes.profiles,
          builder: (context, _) => ProfilesManagerScreen(
              labels: profilesLabels(AppLocalizations.of(context)))),
      GoRoute(
        path: AppRoutes.importBackup,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const BackupImportScreen(),
      ),
      GoRoute(
        path: AppRoutes.kitsuBackup,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const KitsuBackupScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _PoolsRoute extends ConsumerWidget {
  const _PoolsRoute({this.profileId});
  final int? profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (profileId case final id?) return PoolsScreen(profileId: id);
    return ref.watch(activeProfileProvider).when(
        data: (profile) => profile == null
            ? const HomeScreen()
            : PoolsScreen(profileId: profile.profile.id),
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, __) => Scaffold(
            appBar:
                AppBar(title: Text(AppLocalizations.of(context).poolsTitle)),
            body: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(AppLocalizations.of(context).poolsLoadError),
              TextButton(
                  onPressed: () => ref.invalidate(activeProfileProvider),
                  child: Text(AppLocalizations.of(context).actionRetry)),
            ]))));
  }
}

class _BookmarksRoute extends ConsumerWidget {
  const _BookmarksRoute();
  @override
  Widget build(BuildContext context, WidgetRef ref) => BookmarksScreen(
      labels: bookmarksLabels(AppLocalizations.of(context)),
      onOpenBookmark: (posts, index, profileId, apiType) async {
        final data = ref.read(bookmarksControllerProvider).requireValue;
        final profile = data.profiles.firstWhere((p) => p.id == profileId);
        final server = data.servers.firstWhere((s) => s.id == profile.serverId);
        await context.push(AppRoutes.viewer,
            extra: collectionViewerArgs(
                context: context,
                ref: ref,
                profile: ProfileWithServer(
                    profile: profile,
                    server: server,
                    alwaysIncludeTags:
                        parseAlwaysIncludeTags(profile.alwaysIncludeTagsJson)),
                posts: posts,
                index: index,
                bookmarkedIds: posts.map((p) => p.postId).toSet()));
        if (context.mounted) {
          await ref.read(bookmarksControllerProvider.notifier).refresh();
        }
      },
      onBulkDownload: (entries) {
        final queue = ref.read(downloadQueueControllerProvider.notifier);
        for (final profileId
            in entries.map((e) => e.bookmark.profileId).toSet()) {
          final group =
              entries.where((e) => e.bookmark.profileId == profileId).toList();
          queue.enqueuePosts(
              profileId: profileId,
              profileName: group.first.profileName,
              siteName: group.first.serverName,
              posts: group.map((e) => e.toBooruPost()));
        }
      });
}

class _NavigationShell extends ConsumerStatefulWidget {
  const _NavigationShell({required this.shell});
  final StatefulNavigationShell shell;
  @override
  ConsumerState<_NavigationShell> createState() => _NavigationShellState();
}

class _NavigationShellState extends ConsumerState<_NavigationShell> {
  bool _dockVisible = true;
  DateTime? _lastFeedTabTap;

  @override
  void didUpdateWidget(covariant _NavigationShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shell.currentIndex != widget.shell.currentIndex) {
      _dockVisible = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    ref.listen(downloadQueueControllerProvider, (previous, next) {
      final added = next.tasks.length - (previous?.tasks.length ?? 0);
      if (added > 0) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1800),
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 88),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: colors.outlineVariant.withOpacity(0.45)),
          ),
          backgroundColor: colors.surfaceContainerHigh.withOpacity(0.94),
          elevation: 4,
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.download_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${l.downloadsTitle}: ${l.downloadsQueued} (+$added)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ));
      }
    });
    final activeCount = ref
        .watch(downloadQueueControllerProvider)
        .tasks
        .where((t) =>
            t.status == DownloadStatus.downloading ||
            t.status == DownloadStatus.queued)
        .length;
    final reduceMotion = ref.watch(kitsuSettingsControllerProvider
        .select((p) => p.valueOrNull?.reduceAnimations ?? false));
    final dockDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220);
    return Scaffold(
      extendBody: true,
      body: NotificationListener<UserScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.vertical) {
            final visible = switch (notification.direction) {
              ScrollDirection.reverse => false,
              ScrollDirection.forward => true,
              ScrollDirection.idle => _dockVisible,
            };
            if (visible != _dockVisible) {
              setState(() => _dockVisible = visible);
            }
          }
          return false;
        },
        child: widget.shell,
      ),
      bottomNavigationBar: IgnorePointer(
        ignoring: !_dockVisible,
        child: AnimatedSlide(
          offset: _dockVisible ? Offset.zero : const Offset(0, 1.6),
          duration: dockDuration,
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _dockVisible ? 1 : 0,
            duration: dockDuration,
            curve: Curves.easeOutCubic,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadow.withOpacity(0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHigh.withOpacity(0.84),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                              color: colors.outlineVariant.withOpacity(0.45)),
                        ),
                        child: NavigationBar(
                          animationDuration:
                              reduceMotion ? Duration.zero : null,
                          backgroundColor: Colors.transparent,
                          elevation: 0,
                          selectedIndex: widget.shell.currentIndex,
                          onDestinationSelected: (index) {
                            if (index == 0 && widget.shell.currentIndex == 0) {
                              final now = DateTime.now();
                              if (_lastFeedTabTap != null &&
                                  now.difference(_lastFeedTabTap!) <=
                                      const Duration(milliseconds: 400)) {
                                _lastFeedTabTap = null;
                                ref
                                    .read(feedNavCommandProvider.notifier)
                                    .trigger(FeedNavCommandType.resetSearch);
                              } else {
                                _lastFeedTabTap = now;
                                ref
                                    .read(feedNavCommandProvider.notifier)
                                    .trigger(FeedNavCommandType.scrollToTop);
                              }
                            } else {
                              _lastFeedTabTap = null;
                              widget.shell.goBranch(index);
                            }
                          },
                          destinations: [
                            NavigationDestination(
                                key: const Key('nav-feed'),
                                icon: const Icon(Icons.home_rounded),
                                selectedIcon: const Icon(Icons.home_rounded),
                                label: l.feedTitle),
                            NavigationDestination(
                                key: const Key('nav-bookmarks'),
                                icon: const Icon(Icons.bookmarks_rounded),
                                selectedIcon:
                                    const Icon(Icons.bookmarks_rounded),
                                label: l.bookmarksTitle),
                            NavigationDestination(
                                key: const Key('nav-downloads'),
                                icon: Badge.count(
                                    count: activeCount,
                                    isLabelVisible: activeCount > 0,
                                    child: const Icon(Icons.download_rounded)),
                                selectedIcon: Badge.count(
                                    count: activeCount,
                                    isLabelVisible: activeCount > 0,
                                    child: const Icon(Icons.download_rounded)),
                                label: l.downloadsTitle),
                            NavigationDestination(
                                key: const Key('nav-settings'),
                                icon: const Icon(Icons.settings_rounded),
                                selectedIcon:
                                    const Icon(Icons.settings_rounded),
                                label: l.settingsTitle),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
