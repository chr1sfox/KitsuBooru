import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Configurable limits for feed-owned image and post memory.
class RamBudgetConfig {
  static const defaultMaxRetainedFeedPosts = 1500;

  const RamBudgetConfig({
    this.maxImageCacheEntries = 150,
    this.maxImageCacheBytes = 80 * 1024 * 1024,
    this.maxThumbnailDecodePx = 720,
    this.maxRetainedFeedPosts = defaultMaxRetainedFeedPosts,
    this.maxSessionSnapshotPosts = 60,
  });

  final int maxImageCacheEntries;
  final int maxImageCacheBytes;
  final int maxThumbnailDecodePx;
  final int maxRetainedFeedPosts;
  final int maxSessionSnapshotPosts;
}

/// Applies the feed's explicit upper bounds to Flutter's shared image cache.
void applyImageCacheLimits(ImageCache cache, RamBudgetConfig config) {
  cache
    ..maximumSize = math.max(0, config.maxImageCacheEntries)
    ..maximumSizeBytes = math.max(0, config.maxImageCacheBytes);
}

/// Drops both cached and currently live image references.
void clearImageCache(ImageCache cache) {
  cache
    ..clear()
    ..clearLiveImages();
}

/// Decode dimensions for a thumbnail, in physical pixels.
class ThumbnailDecodeSize {
  const ThumbnailDecodeSize({
    required this.memCacheWidth,
    required this.memCacheHeight,
  });

  final int memCacheWidth;
  final int memCacheHeight;

  @override
  bool operator ==(Object other) =>
      other is ThumbnailDecodeSize &&
      other.memCacheWidth == memCacheWidth &&
      other.memCacheHeight == memCacheHeight;

  @override
  int get hashCode => Object.hash(memCacheWidth, memCacheHeight);
}

/// Computes bounded thumbnail dimensions while preserving the source ratio.
///
/// Invalid or non-positive inputs fall back to a safe 1:1 target. Neither edge
/// can exceed [maxDimensionPx], even on high-density displays.
ThumbnailDecodeSize computeAdaptiveThumbnailDecodeSize({
  required double cardWidthLogical,
  required double aspectRatio,
  required double devicePixelRatio,
  int maxDimensionPx = 720,
}) {
  final cap = math.max(1, maxDimensionPx);
  final width = cardWidthLogical.isFinite && cardWidthLogical > 0
      ? cardWidthLogical
      : 1.0;
  final ratio = aspectRatio.isFinite && aspectRatio > 0 ? aspectRatio : 1.0;
  final pixelRatio = devicePixelRatio.isFinite && devicePixelRatio > 0
      ? devicePixelRatio
      : 1.0;

  var physicalWidth = width * pixelRatio;
  var physicalHeight = physicalWidth / ratio;
  final largest = math.max(physicalWidth, physicalHeight);
  if (!largest.isFinite || largest <= 0) {
    physicalWidth = 1;
    physicalHeight = 1;
  } else if (largest > cap) {
    final scale = cap / largest;
    physicalWidth *= scale;
    physicalHeight *= scale;
  }

  return ThumbnailDecodeSize(
    memCacheWidth: math.max(1, physicalWidth.round()),
    memCacheHeight: math.max(1, physicalHeight.round()),
  );
}
