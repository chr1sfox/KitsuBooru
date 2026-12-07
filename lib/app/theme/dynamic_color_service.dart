import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Wallpaper palette supplied by Android 12 and newer.
@immutable
class DynamicColorPalette {
  const DynamicColorPalette({
    required this.accent1,
    required this.accent2,
    required this.accent3,
    required this.neutral1,
    required this.neutral2,
  });

  final Color accent1;
  final Color accent2;
  final Color accent3;
  final Color neutral1;
  final Color neutral2;

  @override
  bool operator ==(Object other) =>
      other is DynamicColorPalette &&
      accent1 == other.accent1 &&
      accent2 == other.accent2 &&
      accent3 == other.accent3 &&
      neutral1 == other.neutral1 &&
      neutral2 == other.neutral2;

  @override
  int get hashCode =>
      Object.hash(accent1, accent2, accent3, neutral1, neutral2);

  static DynamicColorPalette? fromMap(Map<Object?, Object?>? map) {
    if (map == null || map['supported'] != true) return null;
    const keys = ['accent1', 'accent2', 'accent3', 'neutral1', 'neutral2'];
    if (keys.any((key) => map[key] is! int)) return null;
    // Kotlin's signed Int and Dart's unsigned ARGB representation are equivalent.
    Color color(String key) => Color((map[key] as int) & 0xFFFFFFFF);
    return DynamicColorPalette(
      accent1: color('accent1'),
      accent2: color('accent2'),
      accent3: color('accent3'),
      neutral1: color('neutral1'),
      neutral2: color('neutral2'),
    );
  }
}

class DynamicColorService {
  const DynamicColorService({
    MethodChannel channel =
        const MethodChannel('com.kitsubooru.kitsu/dynamic_color'),
  }) : _channel = channel;

  final MethodChannel _channel;

  Future<DynamicColorPalette?> getDynamicSeedColors() async {
    try {
      final result = await _channel
          .invokeMapMethod<Object?, Object?>('getDynamicSeedColors');
      return DynamicColorPalette.fromMap(result);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

final dynamicColorServiceProvider =
    Provider<DynamicColorService>((ref) => const DynamicColorService());

final dynamicColorPaletteProvider = FutureProvider<DynamicColorPalette?>(
    (ref) => ref.watch(dynamicColorServiceProvider).getDynamicSeedColors());
