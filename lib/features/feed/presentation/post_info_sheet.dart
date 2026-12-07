import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../blacklist/blacklist.dart';
import '../../search/search.dart';
import '../providers/feed_actions_provider.dart';
import 'feed_labels.dart';
import 'post_grid_card.dart';

class PostInfoSheet extends ConsumerWidget {
  const PostInfoSheet(
      {super.key,
      required this.post,
      required this.profileId,
      required this.serverId,
      required this.apiType,
      required this.onSearchTag});
  final BooruPost post;
  final int profileId;
  final int serverId;
  final BooruApiType apiType;
  final void Function(String tag, bool exclude) onSearchTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final bookmarked = ref
            .watch(feedBookmarkIdsProvider(profileId))
            .valueOrNull
            ?.contains(post.postId) ??
        false;
    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l.errorStorage)));
        }
      }
    }

    void search(String tag, bool exclude) {
      Navigator.pop(context);
      onSearchTag(tag, exclude);
    }

    return SafeArea(
        child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(l.postInfo, style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        SizedBox(
            height: 160,
            child: PostGridCard(
                post: post,
                profileId: profileId,
                apiType: apiType,
                bookmarked: bookmarked,
                selected: false,
                onTap: () {},
                onLongPress: () {},
                onBookmark: () => run(() => ref
                    .read(feedActionsProvider)
                    .toggleBookmark(profileId, post)))),
        const SizedBox(height: 12),
        Text(l.postMetadata(
            post.postId,
            post.width?.round().toString() ?? '—',
            post.height?.round().toString() ?? '—',
            ratingLabel(l, post.rating))),
        Wrap(spacing: 8, children: [
          TextButton.icon(
              onPressed: () => run(() => ref
                  .read(feedActionsProvider)
                  .toggleBookmark(profileId, post)),
              icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_border),
              label: Text(l.bookmarkToggle)),
          TextButton.icon(
              onPressed: () => run(() => Clipboard.setData(
                  ClipboardData(text: copyFullTagList(post.tags)))),
              icon: const Icon(Icons.copy_all),
              label: Text(l.tagsCopyAll)),
        ]),
        for (final tag in post.tags)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Chip(
                label: Text(
                    categoryLabel(
                        l, post.tagCategories[tag] ?? TagCategory.unknown),
                    style: TextStyle(
                        color: TagCategoryStyle.colorFor(
                            post.tagCategories[tag] ?? TagCategory.unknown,
                            theme.brightness)))),
            title: Text(tag),
            onTap: () => search(tag, false),
            trailing: PopupMenuButton<String>(
                tooltip: l.postInfo,
                onSelected: (action) {
                  if (action == 'exclude') {
                    search(tag, true);
                    return;
                  }
                  if (action == 'copy') {
                    run(() => Clipboard.setData(
                        ClipboardData(text: copySingleTag(tag))));
                    return;
                  }
                  final scope = BlacklistScope.values.byName(action);
                  final target = switch (scope) {
                    BlacklistScope.global => const BlacklistTarget.global(),
                    BlacklistScope.server => BlacklistTarget.server(serverId),
                    BlacklistScope.profile =>
                      BlacklistTarget.profile(profileId),
                  };
                  run(() async {
                    await ref
                        .read(blacklistManagerControllerProvider.notifier)
                        .quickAddTag(target, tag,
                            scopeName: scopeLabel(l, scope));
                  });
                },
                itemBuilder: (_) => [
                      PopupMenuItem(
                          value: 'exclude', child: Text(l.tagExclude)),
                      PopupMenuItem(value: 'copy', child: Text(l.tagCopy)),
                      for (final scope in BlacklistScope.values)
                        PopupMenuItem(
                            value: scope.name,
                            child: Text(
                                '${l.tagBlacklist} · ${scopeLabel(l, scope)}')),
                    ]),
          ),
      ]),
    ));
  }
}
