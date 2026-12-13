import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/booru/booru.dart';
import '../../core/models/booru_api_type.dart';
import '../../features/downloads/downloads.dart';
import '../../features/search/search.dart';
import '../../l10n/generated/app_localizations.dart';
import 'app_router.dart';

void enqueueDownloads(
  BuildContext context,
  WidgetRef ref, {
  required ProfileWithServer profile,
  required BooruApiType apiType,
  required Iterable<BooruPost> posts,
}) {
  final before = ref.read(downloadQueueControllerProvider).tasks.length;
  ref.read(downloadQueueControllerProvider.notifier).enqueuePosts(
      profileId: profile.profile.id,
      profileName: profile.profile.name,
      siteName: profile.server.name,
      apiType: apiType,
      baseUrl: profile.server.baseUrl,
      posts: posts);
  if (context.mounted) {
    showDownloadFeedback(context,
        ref.read(downloadQueueControllerProvider).tasks.length - before);
  }
}

void showDownloadFeedback(BuildContext context, int count) {
  final l = AppLocalizations.of(context);
  final router = GoRouter.maybeOf(context);
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 92),
      content: Text(l.addedToDownloads(count)),
      action: router == null
          ? null
          : SnackBarAction(
              label: l.openDownloads,
              onPressed: () => router.go(AppRoutes.downloads)),
    ));
}
