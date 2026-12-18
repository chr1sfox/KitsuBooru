import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show listEquals, precisionErrorTolerance;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/booru/booru.dart';
import '../models/feed_models.dart';

/// Deterministic, O(log N) lookup masonry layout for [SliverGrid].
///
/// Precomputes card rects in one double-only pass without creating child
/// elements above the viewport, while honoring [initialColumnOffsets] so
/// front-window trims preserve every remaining card's exact column and stagger.
class MasonrySliverGridDelegate extends SliverGridDelegate {
  const MasonrySliverGridDelegate({
    required this.crossAxisCount,
    required this.mainAxisSpacing,
    required this.crossAxisSpacing,
    required this.aspectRatios,
    this.initialColumnOffsets = const [],
  }) : assert(crossAxisCount > 0);

  final int crossAxisCount;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final List<double> aspectRatios;
  final List<double> initialColumnOffsets;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final cols = math.max(1, crossAxisCount);
    final usableWidth = (constraints.crossAxisExtent -
            (cols - 1) * crossAxisSpacing)
        .clamp(0.0, double.infinity);
    final tileWidth = usableWidth / cols;
    final count = aspectRatios.length;
    final tops = Float64List(count);
    final extents = Float64List(count);
    final maxBottomPrefix = Float64List(count);
    final minTopSuffix = Float64List(count);
    final columns = Int32List(count);

    final heights = List<double>.filled(cols, 0.0);
    for (var i = 0; i < cols && i < initialColumnOffsets.length; i++) {
      final initial = initialColumnOffsets[i];
      if (initial.isFinite && initial > 0) heights[i] = initial;
    }

    var runningMaxBottom = 0.0;
    for (var i = 0; i < count; i++) {
      var col = 0;
      for (var c = 1; c < cols; c++) {
        if (heights[c] < heights[col]) col = c;
      }
      final top = heights[col];
      final rawRatio = aspectRatios[i];
      final ratio = rawRatio.isFinite && rawRatio > 0 ? rawRatio : 1.0;
      final rawExtent = tileWidth / ratio;
      final extent = rawExtent.isFinite && rawExtent >= 0 ? rawExtent : 0.0;
      final stepEnd = top + extent + mainAxisSpacing;

      tops[i] = top;
      extents[i] = extent;
      columns[i] = col;
      heights[col] = stepEnd;

      // Tracking (bottom + mainAxisSpacing) keeps maxBottomPrefix >= tops[k]
      // for the next card in the same column, guaranteeing firstIndex <= lastIndex.
      if (stepEnd > runningMaxBottom) runningMaxBottom = stepEnd;
      maxBottomPrefix[i] = runningMaxBottom;
    }

    var runningMinTop = double.infinity;
    for (var i = count - 1; i >= 0; i--) {
      if (tops[i] < runningMinTop) runningMinTop = tops[i];
      minTopSuffix[i] = runningMinTop;
    }

    var maxHeight = 0.0;
    if (count > 0) {
      for (final h in heights) {
        if (h > maxHeight) maxHeight = h;
      }
      maxHeight = math.max(0.0, maxHeight - mainAxisSpacing);
    }

    return _MasonrySliverGridLayout(
      count: count,
      crossAxisCount: cols,
      tileWidth: tileWidth,
      crossAxisStride: tileWidth + crossAxisSpacing,
      crossAxisExtent: constraints.crossAxisExtent,
      reverseCrossAxis:
          axisDirectionIsReversed(constraints.crossAxisDirection),
      tops: tops,
      extents: extents,
      columns: columns,
      maxBottomPrefix: maxBottomPrefix,
      minTopSuffix: minTopSuffix,
      maxScrollOffset: maxHeight,
    );
  }

  @override
  bool shouldRelayout(MasonrySliverGridDelegate oldDelegate) =>
      oldDelegate.crossAxisCount != crossAxisCount ||
      oldDelegate.mainAxisSpacing != mainAxisSpacing ||
      oldDelegate.crossAxisSpacing != crossAxisSpacing ||
      !listEquals(oldDelegate.initialColumnOffsets, initialColumnOffsets) ||
      !listEquals(oldDelegate.aspectRatios, aspectRatios);
}

class _MasonrySliverGridLayout extends SliverGridLayout {
  const _MasonrySliverGridLayout({
    required this.count,
    required this.crossAxisCount,
    required this.tileWidth,
    required this.crossAxisStride,
    required this.crossAxisExtent,
    required this.reverseCrossAxis,
    required this.tops,
    required this.extents,
    required this.columns,
    required this.maxBottomPrefix,
    required this.minTopSuffix,
    required this.maxScrollOffset,
  });

  final int count;
  final int crossAxisCount;
  final double tileWidth;
  final double crossAxisStride;
  final double crossAxisExtent;
  final bool reverseCrossAxis;
  final Float64List tops;
  final Float64List extents;
  final Int32List columns;
  final Float64List maxBottomPrefix;
  final Float64List minTopSuffix;
  final double maxScrollOffset;

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) {
    if (count == 0) return 0;
    var low = 0;
    var high = count;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (maxBottomPrefix[mid] <= scrollOffset) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) {
    if (count == 0) return 0;
    var low = 0;
    var high = count;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (minTopSuffix[mid] <= scrollOffset) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return math.max(0, low - 1);
  }

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    if (count == 0) {
      return SliverGridGeometry(
        scrollOffset: 0,
        crossAxisOffset: 0,
        mainAxisExtent: 0,
        crossAxisExtent: tileWidth,
      );
    }
    if (index < 0 || index >= count) {
      return SliverGridGeometry(
        scrollOffset: maxScrollOffset,
        crossAxisOffset: 0,
        mainAxisExtent: 0,
        crossAxisExtent: tileWidth,
      );
    }
    final col = columns[index];
    final start = col * crossAxisStride;
    final crossAxisOffset =
        reverseCrossAxis ? crossAxisExtent - start - tileWidth : start;
    return SliverGridGeometry(
      scrollOffset: tops[index],
      crossAxisOffset: crossAxisOffset,
      mainAxisExtent: extents[index],
      crossAxisExtent: tileWidth,
    );
  }

  @override
  double computeMaxScrollOffset(int childCount) =>
      childCount == 0 ? 0.0 : maxScrollOffset;
}

/// Tracks the grid's position in the viewport, including preceding slivers.
class GridScrollPosition {
  GridScrollPosition(this.scroll, {this.onCorrection});

  final ScrollController scroll;
  final VoidCallback? onCorrection;
  final key = GlobalKey();
  int _trimRevision = 0;
  double? _pendingOffset;
  List<double> _columnOffsets = const [];
  int? _columnOffsetsCount;
  FeedLayoutType? _columnOffsetsLayout;
  double? _columnOffsetsWidth;

  bool get hasCorrection => _pendingOffset != null;

  void clearCorrection() {
    _pendingOffset = null;
    _resetColumnOffsets();
  }

  void _resetColumnOffsets() {
    _columnOffsets = const [];
    _columnOffsetsCount = null;
    _columnOffsetsLayout = null;
    _columnOffsetsWidth = null;
  }

  RenderSliver? get _grid =>
      key.currentContext?.findRenderObject() as RenderSliver?;

  List<double> columnOffsetsFor(FeedViewConfig config,
      {double? crossAxisExtent}) {
    if (config.layoutType != FeedLayoutType.masonry ||
        _columnOffsetsLayout != FeedLayoutType.masonry ||
        _columnOffsetsCount != config.columnCount ||
        _columnOffsets.length != config.columnCount) {
      return List<double>.filled(config.columnCount, 0.0);
    }
    if (crossAxisExtent != null &&
        _columnOffsetsWidth != null &&
        (crossAxisExtent - _columnOffsetsWidth!).abs() >
            precisionErrorTolerance) {
      return List<double>.filled(config.columnCount, 0.0);
    }
    return _columnOffsets;
  }

  void preservePosition(List<BooruPost>? before, List<BooruPost> after,
      FeedViewConfig config, int revision) {
    if (_trimRevision == revision) return;
    _trimRevision = revision;
    if (before == null || before.isEmpty || after.isEmpty) {
      _resetColumnOffsets();
      return;
    }
    final removed =
        before.indexWhere((post) => post.postId == after.first.postId);
    if (removed == 0) return;

    if (removed < 0) {
      _resetColumnOffsets();
      final grid = _grid;
      if (scroll.hasClients &&
          grid?.geometry != null &&
          (scroll.offset > 0 || hasCorrection)) {
        _pendingOffset = -config.cardPadding;
      }
      return;
    }

    final grid = _grid;
    final constraints = grid?.constraints;
    final crossAxisExtent = constraints?.crossAxisExtent ?? _columnOffsetsWidth;

    if (config.layoutType == FeedLayoutType.masonry &&
        crossAxisExtent != null) {
      final layout = _GridPlacement(
        crossAxisExtent,
        config,
        horizontalPadding: config.cardPadding,
        initialOffsets:
            columnOffsetsFor(config, crossAxisExtent: crossAxisExtent),
      );
      for (var index = 0; index < removed; index++) {
        layout.place(feedCardAspectRatio(before[index], config));
      }
      final minHeight = layout.minHeight;
      _columnOffsets = layout.normalizedHeights(minHeight);
      _columnOffsetsCount = config.columnCount;
      _columnOffsetsLayout = FeedLayoutType.masonry;
      _columnOffsetsWidth = crossAxisExtent;

      if (!scroll.hasClients ||
          grid?.geometry == null ||
          (scroll.offset <= 0 && !hasCorrection)) {
        return;
      }
      final offset = _pendingOffset ??
          scroll.offset -
              constraints!.precedingScrollExtent -
              config.cardPadding;
      _pendingOffset = (offset - minHeight).clamp(0.0, double.infinity);
      return;
    }

    _resetColumnOffsets();
    if (!scroll.hasClients ||
        grid?.geometry == null ||
        (scroll.offset <= 0 && !hasCorrection)) return;

    final offset = _pendingOffset ??
        scroll.offset - constraints!.precedingScrollExtent - config.cardPadding;
    final layout = _GridPlacement(constraints!.crossAxisExtent, config,
        horizontalPadding: config.cardPadding);
    var anchor = removed;
    var oldTop = 0.0;
    for (var index = 0; index < before.length; index++) {
      final top = layout.place(feedCardAspectRatio(before[index], config));
      if (index < removed) continue;
      anchor = index;
      oldTop = top;
      if (top >= offset) break;
    }
    final newTop = layout.topOf(
        anchor - removed, (index) => feedCardAspectRatio(after[index], config));
    _pendingOffset = offset - oldTop + newTop;
  }

  double? takeCorrection() {
    final offset = _pendingOffset;
    _pendingOffset = null;
    if (offset != null) onCorrection?.call();
    return offset;
  }

  Future<void> reveal(
      int index, FeedViewConfig config, double Function(int) aspectRatio,
      {required double topPadding, required double horizontalPadding}) async {
    final grid = _grid;
    if (index < 0 || !scroll.hasClients || grid?.geometry == null) return;
    final constraints = grid!.constraints;
    final layout = _GridPlacement(
      constraints.crossAxisExtent,
      config,
      horizontalPadding: horizontalPadding,
      initialOffsets: columnOffsetsFor(config,
          crossAxisExtent: constraints.crossAxisExtent),
    );
    final top = layout.topOf(index, aspectRatio);
    // Leave room for floating headers and put the tile near the viewport center.
    final position = scroll.position;
    final offset = constraints.precedingScrollExtent +
        topPadding +
        top -
        position.viewportDimension * .3;
    var target = offset.clamp(0.0, position.maxScrollExtent);
    scroll.jumpTo(target);
    // Re-clamp once in case maxScrollExtent settled during layout.
    await WidgetsBinding.instance.endOfFrame;
    if (!scroll.hasClients ||
        scroll.position != position ||
        scroll.offset != target) {
      return;
    }
    final settled = offset.clamp(0.0, position.maxScrollExtent);
    if ((settled - target).abs() > precisionErrorTolerance) {
      scroll.jumpTo(settled);
    }
  }
}

double feedCardAspectRatio(BooruPost post, FeedViewConfig config) =>
    config.layoutType == FeedLayoutType.grid ? 1 : post.aspectRatio ?? 1;

class _GridPlacement {
  _GridPlacement(double crossAxisExtent, FeedViewConfig config,
      {required double horizontalPadding, List<double> initialOffsets = const []})
      : _initialOffsets = List<double>.generate(
          config.columnCount,
          (i) => i < initialOffsets.length &&
                  initialOffsets[i].isFinite &&
                  initialOffsets[i] > 0
              ? initialOffsets[i]
              : 0.0,
          growable: false,
        ),
        _heights = List<double>.filled(config.columnCount, 0),
        _spacing = config.cardSpacing,
        _width = ((crossAxisExtent -
                    2 * horizontalPadding -
                    (config.columnCount - 1) * config.cardSpacing) /
                config.columnCount)
            .clamp(0.0, double.infinity) {
    _heights.setAll(0, _initialOffsets);
  }

  final List<double> _initialOffsets;
  final List<double> _heights;
  final double _spacing;
  final double _width;

  double get minHeight {
    var min = _heights[0];
    for (var i = 1; i < _heights.length; i++) {
      if (_heights[i] < min) min = _heights[i];
    }
    return min;
  }

  List<double> normalizedHeights(double minH) => List<double>.unmodifiable(
        [for (final h in _heights) (h - minH).clamp(0.0, double.infinity)],
      );

  double place(double aspectRatio) {
    final safeRatio = aspectRatio.isFinite && aspectRatio > 0 ? aspectRatio : 1.0;
    var column = 0;
    for (var index = 1; index < _heights.length; index++) {
      if (_heights[index] < _heights[column]) column = index;
    }
    final top = _heights[column];
    _heights[column] += _width / safeRatio + _spacing;
    return top;
  }

  double topOf(int index, double Function(int) aspectRatio) {
    _heights.setAll(0, _initialOffsets);
    for (var i = 0; i < index; i++) {
      place(aspectRatio(i));
    }
    return place(aspectRatio(index));
  }
}

class RetainedGridPadding extends SliverPadding {
  RetainedGridPadding({
    required GridScrollPosition position,
    required this.cardPadding,
    required super.sliver,
  })  : hasTrimOffset = position.hasCorrection,
        takeTrimOffset = position.takeCorrection,
        super(key: position.key, padding: EdgeInsets.all(cardPadding));

  final double cardPadding;
  final bool hasTrimOffset;
  final double? Function() takeTrimOffset;

  @override
  RenderSliverPadding createRenderObject(BuildContext context) =>
      _RenderFeedGridPadding(
          cardPadding, Directionality.of(context), takeTrimOffset);

  @override
  void updateRenderObject(
      BuildContext context, RenderSliverPadding renderObject) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderFeedGridPadding)
      ..cardPadding = cardPadding
      ..takeTrimOffset = takeTrimOffset;
    if (hasTrimOffset) renderObject.markNeedsLayout();
  }
}

class _RenderFeedGridPadding extends RenderSliverPadding {
  _RenderFeedGridPadding(
      this.cardPadding, TextDirection textDirection, this.takeTrimOffset)
      : super(
            padding: EdgeInsets.all(cardPadding), textDirection: textDirection);

  double cardPadding;
  double? Function() takeTrimOffset;

  @override
  void performLayout() {
    final target = takeTrimOffset();
    if (target != null) {
      // Apply the anchor before the shortened grid reports its new extent.
      // MasonrySliverGridDelegate lays out in O(log N) from the corrected offset.
      final correction = (target + cardPadding).clamp(0.0, double.infinity) -
          constraints.scrollOffset;
      if (correction.abs() > precisionErrorTolerance) {
        geometry = SliverGeometry(scrollOffsetCorrection: correction);
        return;
      }
    }
    super.performLayout();
  }
}
