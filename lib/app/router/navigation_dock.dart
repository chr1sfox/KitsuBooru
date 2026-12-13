import 'package:flutter/material.dart';

class NavigationDockScope extends InheritedWidget {
  const NavigationDockScope({
    super.key,
    required this.hiddenBottom,
    required this.duration,
    required super.child,
  });

  final double? hiddenBottom;
  final Duration duration;
  static const curve = Curves.easeOutCubic;

  @override
  bool updateShouldNotify(NavigationDockScope oldWidget) =>
      hiddenBottom != oldWidget.hiddenBottom || duration != oldWidget.duration;
}

class DockAwareSafeArea extends StatelessWidget {
  const DockAwareSafeArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dock =
        context.dependOnInheritedWidgetOfExactType<NavigationDockScope>();
    // The extended shell body keeps the dock in padding even when offscreen.
    final bottom = dock?.hiddenBottom ?? MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      top: false,
      bottom: false,
      child: AnimatedPadding(
        duration: dock?.duration ?? Duration.zero,
        curve: NavigationDockScope.curve,
        padding: EdgeInsets.only(bottom: bottom),
        child: child,
      ),
    );
  }
}
