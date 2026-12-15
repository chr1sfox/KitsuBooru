import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../../core/booru/booru.dart';
import '../models/feed_models.dart';

/// Tracks the grid's position in the viewport, including preceding slivers.
class GridScrollPosition {
  GridScrollPosition(this.scroll, {this.onCorrection});

  final ScrollController scroll;
  final VoidCallback? onCorrection;
  final key = GlobalKey();
  int _trimRevision = 0;
  int masonryRevision = 0;
  double? _pendingOffset;

  bool get hasCorrection => _pendingOffset != null;
  void clearCorrection() => _pendingOffset = null;

  RenderSliver? get _grid =>
      key.currentContext?.findRenderObject() as RenderSliver?;

  void preservePosition(List<BooruPost>? before, List<BooruPost> after,
      FeedViewConfig config, int revision) {
    if (_trimRevision == revision) return;
    _trimRevision = revision;
    if (before == null || before.isEmpty || after.isEmpty) return;
    final removed =
        before.indexWhere((post) => post.postId == after.first.postId);
    if (removed == 0) return;
    masonryRevision++;
    final grid = _grid;
    if (!scroll.hasClients ||
        grid?.geometry == null ||
        (scroll.offset <= 0 && !hasCorrection)) return;

    if (removed < 0) {
      _pendingOffset = -config.cardPadding;
      return;
    }

    final constraints = grid!.constraints;
    final offset = _pendingOffset ??
        scroll.offset - constraints.precedingScrollExtent - config.cardPadding;
    final layout = _GridPlacement(constraints.crossAxisExtent, config,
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
    clearCorrection();
    if (offset != null) onCorrection?.call();
    return offset;
  }

  Future<void> reveal(
      int index, FeedViewConfig config, double Function(int) aspectRatio,
      {required double topPadding, required double horizontalPadding}) async {
    final grid = _grid;
    if (index < 0 || !scroll.hasClients || grid?.geometry == null) return;
    final constraints = grid!.constraints;
    final layout = _GridPlacement(constraints.crossAxisExtent, config,
        horizontalPadding: horizontalPadding);
    final top = layout.topOf(index, aspectRatio);
    // Leave room for floating headers and put the tile near the viewport center.
    final position = scroll.position;
    final offset = constraints.precedingScrollExtent +
        topPadding +
        top -
        position.viewportDimension * .3;
    var target = offset.clamp(0.0, position.maxScrollExtent);
    scroll.jumpTo(target);
    // Masonry may report an estimated maximum until it lays out more cards.
    while (target < offset) {
      await WidgetsBinding.instance.endOfFrame;
      if (!scroll.hasClients ||
          scroll.position != position ||
          scroll.offset != target ||
          position.maxScrollExtent <= target) {
        return;
      }
      target = offset.clamp(0.0, position.maxScrollExtent);
      scroll.jumpTo(target);
    }
  }
}

double feedCardAspectRatio(BooruPost post, FeedViewConfig config) =>
    config.layoutType == FeedLayoutType.grid ? 1 : post.aspectRatio ?? 1;

class _GridPlacement {
  _GridPlacement(double crossAxisExtent, FeedViewConfig config,
      {required double horizontalPadding})
      : _heights = List.filled(config.columnCount, 0),
        _spacing = config.cardSpacing,
        _width = ((crossAxisExtent -
                    2 * horizontalPadding -
                    (config.columnCount - 1) * config.cardSpacing) /
                config.columnCount)
            .clamp(0.0, double.infinity);

  final List<double> _heights;
  final double _spacing;
  final double _width;

  double place(double aspectRatio) {
    var column = 0;
    for (var index = 1; index < _heights.length; index++) {
      if (_heights[index] < _heights[column]) column = index;
    }
    final top = _heights[column];
    _heights[column] += _width / aspectRatio + _spacing;
    return top;
  }

  double topOf(int index, double Function(int) aspectRatio) {
    _heights.fillRange(0, _heights.length, 0);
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
      final grid = child;
      if (grid is RenderSliverMasonryGrid) {
        // A new masonry grid needs its first column offsets before laying
        // out at a nonzero offset. Otherwise it requests a correction to zero.
        grid.layout(
            constraints.copyWith(
              scrollOffset: 0,
              cacheOrigin: 0,
              crossAxisExtent: (constraints.crossAxisExtent - 2 * cardPadding)
                  .clamp(0.0, double.infinity),
            ),
            parentUsesSize: true);
      }
      // Apply the anchor before the shortened grid reports its new extent.
      // A post-frame jump may see an estimated extent that omits tall cards.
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
