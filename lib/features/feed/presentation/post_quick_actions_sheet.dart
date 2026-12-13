import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/router/stage4_labels.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/network/booru_media_headers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../downloads/utils/download_media.dart';
import '../../settings/settings.dart';
import '../../viewer/viewer.dart';
import '../../viewer/presentation/https_link.dart';
import '../../viewer/presentation/viewer_info_sheet.dart';
import 'feed_labels.dart';
import 'nsfw_blur_overlay.dart';

enum _Action {
  select,
  download,
  bookmark,
  info,
  original,
  copyOriginal,
  page,
  copyPage
}

Future<void> handlePostLongPress(
  BuildContext context,
  WidgetRef ref, {
  required FeedLongPressAction action,
  required BooruPost post,
  required BooruApiType apiType,
  required String? baseUrl,
  required bool bookmarked,
  required bool blurred,
  required VoidCallback select,
  required VoidCallback download,
  required VoidCallback bookmark,
  required ViewerLaunchArgs Function() viewerArgs,
  VoidCallback? directInfo,
}) async {
  switch (action) {
    case FeedLongPressAction.select:
      return select();
    case FeedLongPressAction.download:
      return download();
    case FeedLongPressAction.bookmark:
      return bookmark();
    case FeedLongPressAction.info:
      if (directInfo != null) return directInfo();
    case FeedLongPressAction.menu:
      break;
  }
  final raw = post.originalUrl;
  final original = raw == null || raw.trim().isEmpty
      ? httpsLink(resolveDownloadUrl(post))
      : httpsLink(raw);
  final page = httpsLink(post.sourceUrl);
  final result = action == FeedLongPressAction.info
      ? _Action.info
      : await showModalBottomSheet<_Action>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (_) => PostQuickActionsSheet(
              post: post,
              apiType: apiType,
              baseUrl: baseUrl,
              blurred: blurred,
              bookmarked: bookmarked,
              hasOriginal: original != null,
              hasPage: page != null));
  if (!context.mounted || result == null) return;
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void notify(String message) => messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  Future<void> run(FutureOr<void> Function() task) async {
    try {
      await task();
    } catch (_) {
      if (context.mounted) notify(l.viewerActionError);
    }
  }

  switch (result) {
    case _Action.select:
      select();
    case _Action.download:
      download();
    case _Action.bookmark:
      bookmark();
    case _Action.info:
      final args = viewerArgs();
      await showModalBottomSheet<void>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (_) => ViewerInfoSheet(
              post: post,
              args: args,
              labels: viewerLabels(l),
              run: run,
              loadTagCategories: args.loadTagCategories,
              loadRelatedPosts: args.loadRelatedPosts ?? (_) async => const [],
              onOpenExternal:
                  ref.read(viewerExternalActionsProvider).openExternalUrl));
    case _Action.copyOriginal:
    case _Action.copyPage:
      final link = result == _Action.copyOriginal ? original! : page!;
      await run(() async {
        await Clipboard.setData(ClipboardData(text: link.toString()));
        if (context.mounted) notify(l.linkCopied);
      });
    case _Action.original:
    case _Action.page:
      final link = result == _Action.original ? original! : page!;
      await run(() => ref
          .read(viewerExternalActionsProvider)
          .openExternalUrl(link.toString()));
  }
}

class PostQuickActionsSheet extends StatelessWidget {
  const PostQuickActionsSheet(
      {super.key,
      required this.post,
      required this.apiType,
      required this.baseUrl,
      required this.blurred,
      required this.bookmarked,
      required this.hasOriginal,
      required this.hasPage});
  final BooruPost post;
  final BooruApiType apiType;
  final String? baseUrl;
  final bool blurred, bookmarked, hasOriginal, hasPage;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l = AppLocalizations.of(context);
    final preview = httpsLink(post.bestPreviewUrl)?.toString();
    const placeholder = Icon(Icons.image_outlined);
    Widget copyButton(_Action action) => IconButton(
        tooltip: l.viewerCopyLink,
        icon: const Icon(Icons.copy_rounded),
        onPressed: () => Navigator.pop(context, action));
    Widget tile(IconData icon, String label, _Action action,
            {Widget? trailing}) =>
        ListTile(
            leading: Icon(icon),
            title: Text(label),
            trailing: trailing,
            onTap: () => Navigator.pop(context, action));
    return SafeArea(
        top: false,
        child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(children: [
                ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox.square(
                        dimension: 56,
                        child: NsfwBlurOverlay(
                            blurred: blurred,
                            child: preview == null
                                ? placeholder
                                : CachedNetworkImage(
                                    imageUrl: preview,
                                    memCacheWidth: 160,
                                    fit: BoxFit.cover,
                                    httpHeaders: buildMediaRequestHeaders(
                                        apiType: apiType,
                                        baseUrl: baseUrl,
                                        mediaUrl: preview),
                                    errorWidget: (_, __, ___) =>
                                        placeholder)))),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('#${post.postId}',
                          style: theme.textTheme.titleMedium),
                      Text(
                          [
                            if (post.width != null && post.height != null)
                              '${post.width!.round()} × ${post.height!.round()}',
                            if (post.mediaFormat != null)
                              post.mediaFormat!.toUpperCase()
                          ].join(' · '),
                          style: theme.textTheme.bodySmall)
                    ])),
                Material(
                    color: colors.secondaryContainer,
                    shape: const StadiumBorder(),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        child: Text(ratingLabel(l, post.rating),
                            style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.onSecondaryContainer))))
              ])),
          const Divider(height: 1),
          tile(Icons.check_circle_outline, l.quickSelect, _Action.select),
          tile(Icons.download_rounded, l.quickDownload, _Action.download),
          tile(
              bookmarked
                  ? Icons.bookmark_remove_outlined
                  : Icons.bookmark_add_outlined,
              bookmarked ? l.quickRemoveBookmark : l.quickBookmark,
              _Action.bookmark),
          tile(Icons.info_outline, l.settingsGestureInfo, _Action.info),
          if (hasOriginal)
            tile(Icons.link, l.originalFileLink, _Action.original,
                trailing: copyButton(_Action.copyOriginal)),
          if (hasPage)
            tile(Icons.open_in_new, l.quickPostPage, _Action.page,
                trailing: copyButton(_Action.copyPage)),
        ])));
  }
}
