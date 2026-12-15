import 'package:flutter/material.dart';

class NavigationDock extends StatelessWidget {
  const NavigationDock({
    super.key,
    required this.visible,
    required this.duration,
    required this.child,
  });

  final bool visible;
  final Duration duration;
  final Widget child;
  static const _curve = Curves.easeOutCubic;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: !visible,
        // Scaffold uses the animated dock height for its floating SnackBars
        // and for the bottom padding of the extended body.
        child: AnimatedSize(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          duration: duration,
          curve: _curve,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: visible ? 1 : 0,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: duration,
              curve: _curve,
              child: child,
            ),
          ),
        ),
      );
}
