import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/network/booru_media_headers.dart';
import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../booru_adapters/booru_adapters.dart';
import '../../settings/models/kitsu_settings_models.dart';
import '../cache/ram_budget_manager.dart';
import 'nsfw_blur_overlay.dart';

enum GridThumbnailQuality { low, medium, high }

bool isUsableGridImageUrl(String url, BooruApiType apiType) {
  final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
  if (RegExp(r'\.(mp4|webm|m4v|mov|mkv|avi)$').hasMatch(path)) return false;
  if (apiType == BooruApiType.sankaku &&
      (path.contains('default-preview') ||
          path.contains('download-preview') ||
          path.contains('/images/no-image'))) return false;
  return true;
}

bool isAvifGridImageUrl(String url) =>
    (Uri.tryParse(url)?.path ?? '').toLowerCase().endsWith('.avif');

class PostGridCard extends StatelessWidget {
  const PostGridCard(
      {super.key,
      required this.post,
      required this.profileId,
      required this.apiType,
      this.baseUrl,
      this.showMediaBadges = true,
      this.borderRadius = 14,
      this.thumbnailQuality = GridThumbnailQuality.medium,
      this.columnCount = 2,
      this.maxThumbnailDecodePx = 720,
      this.blurred = false,
      this.bookmarkButtonMode = FeedBookmarkButtonMode.always,
      required this.bookmarked,
      required this.selected,
      required this.onTap,
      required this.onLongPress,
      required this.onBookmark});
  final BooruPost post;
  final int profileId;
  final BooruApiType apiType;
  final String? baseUrl;
  final bool showMediaBadges;
  final double borderRadius;
  final GridThumbnailQuality thumbnailQuality;
  final int columnCount;
  final int maxThumbnailDecodePx;
  final bool blurred;
  final FeedBookmarkButtonMode bookmarkButtonMode;
  final bool bookmarked;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onBookmark;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    var ext = post.mediaFormat?.trim().toLowerCase() ?? '';
    if (ext.isEmpty) {
      final url = [post.originalUrl, post.sampleUrl, post.thumbnailUrl]
          .whereType<String>()
          .map((url) => url.trim())
          .where((url) => url.isNotEmpty)
          .firstOrNull;
      final path = Uri.tryParse(url ?? '')?.path ?? '';
      final filename = path.split('/').last;
      final dot = filename.lastIndexOf('.');
      if (dot >= 0) ext = filename.substring(dot + 1).toLowerCase();
    }
    final isVideo = post.isVideo ||
        const {'mp4', 'webm', 'm4v', 'mov', 'mkv', 'avi'}.contains(ext);
    final isGif = ext == 'gif';
    final isAnimated = post.isAnimated ||
        post.tags.any((tag) =>
            tag.toLowerCase() == 'animated_gif' ||
            tag.toLowerCase() == 'animated');
    final candidates = <(String, MediaVariant)>[];
    void add(String? raw, MediaVariant variant) {
      final url = raw?.trim();
      if (url != null &&
          url.isNotEmpty &&
          isUsableGridImageUrl(url, apiType) &&
          !candidates.any((item) => item.$1 == url)) {
        candidates.add((url, variant));
      }
    }

    // Small previews need a sample in wider cards. Engines with crisp
    // thumbnails and denser grids can avoid downloading viewer-sized samples.
    final preferSample = thumbnailQuality != GridThumbnailQuality.low &&
        columnCount == 2 &&
        const {
          BooruApiType.gelbooru,
          BooruApiType.gelbooruV2,
          BooruApiType.e621,
          BooruApiType.moebooru,
          BooruApiType.shimmie2,
        }.contains(apiType);
    if (preferSample) {
      add(post.sampleUrl, MediaVariant.sample);
    }
    add(post.thumbnailUrl, MediaVariant.thumbnail);
    add(post.sampleUrl, MediaVariant.sample);
    add(post.originalUrl, MediaVariant.original);
    final avif =
        candidates.where((item) => isAvifGridImageUrl(item.$1)).toList();
    candidates.removeWhere((item) => isAvifGridImageUrl(item.$1));
    candidates.addAll(avif);
    return Semantics(
      selected: selected,
      child: Card(
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(borderRadius),
            side: BorderSide(
                color: selected ? colors.primary : colors.outlineVariant,
                width: selected ? 3 : 1)),
        child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: LayoutBuilder(builder: (context, constraints) {
              final qualityCap = switch (thumbnailQuality) {
                GridThumbnailQuality.low => 360,
                GridThumbnailQuality.medium => 600,
                GridThumbnailQuality.high => 900,
              };
              final cap =
                  qualityCap.clamp(1, maxThumbnailDecodePx.clamp(1, 4096));
              final decode = computeAdaptiveThumbnailDecodeSize(
                  cardWidthLogical: cap.toDouble(),
                  aspectRatio: post.aspectRatio ?? 1,
                  devicePixelRatio: 1,
                  maxDimensionPx: cap);
              Widget imageAt(int index) {
                if (index >= candidates.length) {
                  return Center(
                      child: Icon(Icons.broken_image_outlined,
                          semanticLabel: l.previewUnavailable));
                }
                final (url, variant) = candidates[index];
                return CachedNetworkImage(
                  imageUrl: url,
                  fadeInDuration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 500),
                  fadeOutDuration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 1000),
                  httpHeaders: buildMediaRequestHeaders(
                      apiType: apiType, baseUrl: baseUrl, mediaUrl: url),
                  cacheKey: apiType == BooruApiType.sankaku
                      ? SankakuMediaRefreshService.buildStableMediaCacheKey(
                          profileId: profileId,
                          postId: post.postId,
                          variant: variant)
                      : url,
                  memCacheWidth: decode.memCacheWidth,
                  memCacheHeight: decode.memCacheHeight,
                  fit: BoxFit.cover,
                  placeholder: (_, __) =>
                      ColoredBox(color: colors.surfaceContainerHighest),
                  errorWidget: (_, __, ___) => imageAt(index + 1),
                );
              }

              return Stack(fit: StackFit.expand, children: [
                if (candidates.isEmpty)
                  Center(
                      child: Icon(Icons.image_not_supported_outlined,
                          semanticLabel: l.previewUnavailable))
                else
                  NsfwBlurOverlay(blurred: blurred, child: imageAt(0)),
                if (showMediaBadges && (isVideo || isAnimated || isGif))
                  Positioned(
                      left: 6,
                      top: 6,
                      child: MediaTypeBadge(isVideo: isVideo, isGif: isGif)),
                if (bookmarkButtonMode == FeedBookmarkButtonMode.always ||
                    (bookmarkButtonMode ==
                            FeedBookmarkButtonMode.bookmarkedOnly &&
                        bookmarked))
                  Positioned(
                      right: 6,
                      top: 6,
                      child: Material(
                        color: colors.surfaceContainerHigh.withOpacity(0.82),
                        shape: const CircleBorder(),
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: IconButton(
                            tooltip: l.bookmarkToggle,
                            onPressed: onBookmark,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                                width: 32, height: 32),
                            iconSize: 18,
                            color: colors.onSurface,
                            icon: Icon(bookmarked
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded),
                          ),
                        ),
                      )),
                if (selected)
                  Positioned(
                      left: 4,
                      bottom: 4,
                      child: Icon(Icons.check_circle, color: colors.primary)),
              ]);
            })),
      ),
    );
  }
}

/// Shared compact media label for feed cards and local bookmark tiles.
class MediaTypeBadge extends StatelessWidget {
  const MediaTypeBadge({super.key, required this.isVideo, required this.isGif});

  final bool isVideo, isGif;

  @override
  Widget build(BuildContext context) {
    final l = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final colors = Theme.of(context).colorScheme;
    final foreground = colors.brightness == Brightness.dark
        ? colors.onSurface
        : colors.surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.scrim.withOpacity(0.78),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(
            isVideo
                ? Icons.play_arrow_rounded
                : isGif
                    ? Icons.gif_rounded
                    : Icons.motion_photos_on_rounded,
            size: 14,
            color: foreground,
          ),
          const SizedBox(width: 3),
          Text(
            isVideo
                ? l?.mediaVideo ?? 'VIDEO'
                : isGif
                    ? l?.mediaGif ?? 'GIF'
                    : l?.mediaAnimated ?? 'ANIM',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
                fontSize: 10,
                height: 1.1,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3),
          ),
        ]),
      ),
    );
  }
}
