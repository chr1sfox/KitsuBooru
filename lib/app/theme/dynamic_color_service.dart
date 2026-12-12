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
    this.lightScheme,
    this.darkScheme,
  });

  final Color accent1;
  final Color accent2;
  final Color accent3;
  final Color neutral1;
  final Color neutral2;
  final ColorScheme? lightScheme;
  final ColorScheme? darkScheme;

  // Older Android versions expose swatches without Material color roles.
  // Never add chroma to an achromatic system palette.
  bool get isMonochrome {
    bool gray(Color c) =>
        (c.red - c.green).abs() <= 2 &&
        (c.red - c.blue).abs() <= 2 &&
        (c.green - c.blue).abs() <= 2;
    return gray(accent1) && gray(accent2) && gray(accent3);
  }

  @override
  bool operator ==(Object other) =>
      other is DynamicColorPalette &&
      accent1 == other.accent1 &&
      accent2 == other.accent2 &&
      accent3 == other.accent3 &&
      neutral1 == other.neutral1 &&
      neutral2 == other.neutral2 &&
      lightScheme == other.lightScheme &&
      darkScheme == other.darkScheme;

  @override
  int get hashCode => Object.hash(
      accent1, accent2, accent3, neutral1, neutral2, lightScheme, darkScheme);

  static DynamicColorPalette? fromMap(Map<Object?, Object?>? map) {
    if (map == null || map['supported'] != true) return null;
    const keys = ['accent1', 'accent2', 'accent3', 'neutral1', 'neutral2'];
    if (keys.any((key) => map[key] is! int)) return null;
    // Kotlin's signed Int and Dart's unsigned ARGB representation are equivalent.
    Color color(String key) => Color((map[key] as int) & 0xFFFFFFFF);
    ColorScheme? scheme(Brightness brightness) {
      final roles = map[brightness.name];
      final inverse = map[brightness == Brightness.dark ? 'light' : 'dark'];
      if (roles is! Map || inverse is! Map) return null;
      Color role(String key, {bool inverted = false}) {
        final argb = (inverted ? inverse : roles)[key];
        if (argb is! int) {
          throw const FormatException('Incomplete system palette');
        }
        return Color(argb & 0xFFFFFFFF);
      }

      try {
        return ColorScheme(
          brightness: brightness,
          primary: role('primary'),
          onPrimary: role('onPrimary'),
          primaryContainer: role('primaryContainer'),
          onPrimaryContainer: role('onPrimaryContainer'),
          secondary: role('secondary'),
          onSecondary: role('onSecondary'),
          secondaryContainer: role('secondaryContainer'),
          onSecondaryContainer: role('onSecondaryContainer'),
          tertiary: role('tertiary'),
          onTertiary: role('onTertiary'),
          tertiaryContainer: role('tertiaryContainer'),
          onTertiaryContainer: role('onTertiaryContainer'),
          surface: role('surface'),
          onSurface: role('onSurface'),
          onSurfaceVariant: role('onSurfaceVariant'),
          surfaceDim: role('surfaceDim'),
          surfaceBright: role('surfaceBright'),
          surfaceContainerLowest: role('surfaceContainerLowest'),
          surfaceContainerLow: role('surfaceContainerLow'),
          surfaceContainer: role('surfaceContainer'),
          surfaceContainerHigh: role('surfaceContainerHigh'),
          surfaceContainerHighest: role('surfaceContainerHighest'),
          outline: role('outline'),
          outlineVariant: role('outlineVariant'),
          error: role('error'),
          onError: role('onError'),
          errorContainer: role('errorContainer'),
          onErrorContainer: role('onErrorContainer'),
          primaryFixed: role('primaryFixed'),
          primaryFixedDim: role('primaryFixedDim'),
          onPrimaryFixed: role('onPrimaryFixed'),
          onPrimaryFixedVariant: role('onPrimaryFixedVariant'),
          secondaryFixed: role('secondaryFixed'),
          secondaryFixedDim: role('secondaryFixedDim'),
          onSecondaryFixed: role('onSecondaryFixed'),
          onSecondaryFixedVariant: role('onSecondaryFixedVariant'),
          tertiaryFixed: role('tertiaryFixed'),
          tertiaryFixedDim: role('tertiaryFixedDim'),
          onTertiaryFixed: role('onTertiaryFixed'),
          onTertiaryFixedVariant: role('onTertiaryFixedVariant'),
          inversePrimary: role('primary', inverted: true),
          inverseSurface: role('surface', inverted: true),
          onInverseSurface: role('onSurface', inverted: true),
          surfaceTint: role('primary'),
        );
      } on FormatException {
        return null;
      }
    }

    return DynamicColorPalette(
      accent1: color('accent1'),
      accent2: color('accent2'),
      accent3: color('accent3'),
      neutral1: color('neutral1'),
      neutral2: color('neutral2'),
      lightScheme: scheme(Brightness.light),
      darkScheme: scheme(Brightness.dark),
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
