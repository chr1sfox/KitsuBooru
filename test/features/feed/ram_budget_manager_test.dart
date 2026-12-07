import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/feed/cache/ram_budget_manager.dart';

void main() {
  group('computeAdaptiveThumbnailDecodeSize', () {
    test('preserves portrait and landscape aspect ratios', () {
      final portrait = computeAdaptiveThumbnailDecodeSize(
        cardWidthLogical: 180,
        aspectRatio: 0.5,
        devicePixelRatio: 2,
      );
      expect(portrait.memCacheWidth, 360);
      expect(portrait.memCacheHeight, 720);

      final landscape = computeAdaptiveThumbnailDecodeSize(
        cardWidthLogical: 180,
        aspectRatio: 2,
        devicePixelRatio: 2,
      );
      expect(landscape.memCacheWidth, 360);
      expect(landscape.memCacheHeight, 180);
    });

    test('caps high-DPI dimensions at 720 while retaining ratio', () {
      final size = computeAdaptiveThumbnailDecodeSize(
        cardWidthLogical: 500,
        aspectRatio: 2,
        devicePixelRatio: 4,
      );
      expect(size.memCacheWidth, 720);
      expect(size.memCacheHeight, 360);
      expect(size.memCacheWidth, lessThanOrEqualTo(720));
      expect(size.memCacheHeight, lessThanOrEqualTo(720));
    });

    test('guards zero and NaN inputs with positive bounded dimensions', () {
      final size = computeAdaptiveThumbnailDecodeSize(
        cardWidthLogical: double.nan,
        aspectRatio: 0,
        devicePixelRatio: double.infinity,
      );
      expect(size.memCacheWidth, 1);
      expect(size.memCacheHeight, 1);
      final zeroCap = computeAdaptiveThumbnailDecodeSize(
        cardWidthLogical: 100,
        aspectRatio: double.nan,
        devicePixelRatio: 2,
        maxDimensionPx: 0,
      );
      expect(zeroCap.memCacheWidth, 1);
      expect(zeroCap.memCacheHeight, 1);
    });
  });

  test('applies entry/byte caps and clears cached and live images', () {
    final cache = ImageCache();
    const config = RamBudgetConfig(
      maxImageCacheEntries: 30,
      maxImageCacheBytes: 1024,
    );
    applyImageCacheLimits(cache, config);
    expect(cache.maximumSize, 30);
    expect(cache.maximumSizeBytes, 1024);
    clearImageCache(cache);
    expect(cache.currentSize, 0);
    expect(cache.currentSizeBytes, 0);
  });
}
