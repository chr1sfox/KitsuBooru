import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/booru/booru.dart';
import '../../settings/models/kitsu_settings_models.dart';

bool shouldBlurPostRating(PostRating rating, NsfwBlurMode mode) {
  switch (mode) {
    case NsfwBlurMode.off:
      return false;
    case NsfwBlurMode.explicitOnly:
      return rating == PostRating.explicit;
    case NsfwBlurMode.questionableAndExplicit:
      return rating == PostRating.explicit ||
          rating == PostRating.questionable;
  }
}

class NsfwBlurOverlay extends StatelessWidget {
  const NsfwBlurOverlay(
      {super.key,
      required this.blurred,
      required this.child,
      this.label = '18+'});
  final bool blurred;
  final Widget child;
  final String label;

  @override
  Widget build(BuildContext context) {
    if (!blurred) return child;
    final colors = Theme.of(context).colorScheme;
    return ClipRect(
        child: Stack(fit: StackFit.passthrough, children: [
      ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: child),
      Positioned.fill(
          child: Center(
              child: DecoratedBox(
        decoration: BoxDecoration(
            color: colors.inverseSurface.withOpacity(.85),
            borderRadius: BorderRadius.circular(24)),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.visibility_off_outlined,
                  size: 16, color: colors.onInverseSurface),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(color: colors.onInverseSurface)),
            ])),
      ))),
    ]));
  }
}
