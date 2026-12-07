import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/network/booru_media_headers.dart';
import '../../../core/models/booru_api_type.dart';
import '../../booru_adapters/sankaku/sankaku_url_utils.dart';
import '../models/bookmark_models.dart';
import 'bookmarks_labels.dart';

class BookmarkGridCard extends StatelessWidget {
  const BookmarkGridCard(
      {super.key,
      required this.entry,
      required this.labels,
      required this.selected,
      required this.onTap,
      required this.onLongPress,
      required this.onRetry,
      required this.onLoadError,
      this.media});
  final BookmarkEntry entry;
  final BookmarksLabels labels;
  final bool selected;
  final BookmarkMediaState? media;
  final VoidCallback onTap, onLongPress, onRetry, onLoadError;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final post = entry.toBooruPost();
    final url = media?.resolution?.urlFor(MediaVariant.thumbnail) ??
        post.bestPreviewUrl;
    final status = media?.authRequired == true
        ? labels.authRequired
        : media?.rateLimited == true
            ? labels.rateLimited
            : media?.deletedOrUnavailable == true
                ? labels.unavailable
                : media?.networkError == true
                    ? labels.networkError
                    : null;
    return Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Stack(fit: StackFit.expand, children: [
              if (url != null && url.isNotEmpty)
                LayoutBuilder(builder: (context, constraints) {
                  final size = (constraints.maxWidth *
                          MediaQuery.devicePixelRatioOf(context))
                      .round()
                      .clamp(64, 1024);
                  return CachedNetworkImage(
                      imageUrl: url,
                      httpHeaders: buildMediaRequestHeaders(
                          apiType: entry.apiType,
                          baseUrl: entry.serverBaseUrl,
                          mediaUrl: url),
                      cacheKey: entry.apiType == BooruApiType.sankaku
                          ? buildStableMediaCacheKey(
                              profileId: entry.bookmark.profileId,
                              postId: entry.bookmark.postId,
                              variant: MediaVariant.thumbnail)
                          : null,
                      memCacheWidth: size,
                      memCacheHeight: size,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) {
                        if (entry.apiType == BooruApiType.sankaku &&
                            media == null) {
                          WidgetsBinding.instance
                              .addPostFrameCallback((_) => onLoadError());
                        }
                        return Icon(Icons.broken_image_outlined,
                            color: colors.onSurfaceVariant);
                      });
                })
              else
                Icon(Icons.image_not_supported_outlined,
                    color: colors.onSurfaceVariant),
              if (selected)
                Positioned(
                    top: 4,
                    right: 4,
                    child: Icon(Icons.check_circle, color: colors.primary)),
              if (media?.loading == true)
                const Center(child: CircularProgressIndicator()),
              if (status != null)
                Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ColoredBox(
                        color: colors.surface,
                        child: Row(children: [
                          Expanded(
                              child: Text(status,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis)),
                          IconButton(
                              tooltip: labels.retry,
                              onPressed: onRetry,
                              icon: const Icon(Icons.refresh))
                        ]))),
              if (status == null && entry.apiType == BooruApiType.sankaku)
                Positioned(
                    bottom: 0,
                    right: 0,
                    child: IconButton.filledTonal(
                        tooltip: labels.retry,
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh))),
            ])));
  }
}
