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
  final count =
      queueDownloads(ref, profile: profile, apiType: apiType, posts: posts);
  if (context.mounted) showDownloadFeedback(context, count);
}

int queueDownloads(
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
  return ref.read(downloadQueueControllerProvider).tasks.length - before;
}

// Scaffold already positions floating SnackBars above its dock or safe inset.
const collectionFeedbackMargin = EdgeInsets.fromLTRB(16, 0, 16, 12);
const viewerFeedbackMargin = EdgeInsets.fromLTRB(16, 0, 16, 80);

void showDownloadFeedback(BuildContext context, int count,
    {EdgeInsets margin = collectionFeedbackMargin,
    ScaffoldMessengerState? messenger}) {
  final l = AppLocalizations.of(context);
  final router = GoRouter.maybeOf(context);
  (messenger ?? ScaffoldMessenger.of(context))
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: margin,
      content: Text(l.addedToDownloads(count)),
      action: router == null
          ? null
          : SnackBarAction(
              label: l.openDownloads,
              onPressed: () => router.go(AppRoutes.downloads)),
    ));
}
