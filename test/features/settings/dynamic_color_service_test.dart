import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/app/theme/dynamic_color_service.dart';
import 'package:kitsu/app/theme/kitsu_theme.dart';

const _palette = DynamicColorPalette(
  accent1: Color(0xFF536DFE),
  accent2: Color(0xFF625B71),
  accent3: Color(0xFF7D5260),
  neutral1: Color(0xFF605D62),
  neutral2: Color(0xFF625F69),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.kitsubooru.kitsu/dynamic_color');
  const service = DynamicColorService();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('native colors decode signed ARGB and request the expected method',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getDynamicSeedColors');
      return {
        'supported': true,
        'accent1': _palette.accent1.value.toSigned(32),
        'accent2': _palette.accent2.value,
        'accent3': _palette.accent3.value,
        'neutral1': _palette.neutral1.value,
        'neutral2': _palette.neutral2.value,
      };
    });
    expect(await service.getDynamicSeedColors(), _palette);
  });

  test('missing plugin, unsupported OS, null and partial palettes fall back',
      () async {
    expect(await service.getDynamicSeedColors(), isNull);
    for (final response in [
      null,
      {'supported': false},
      {'supported': true},
      {'supported': true, 'accent1': 'invalid'}
    ]) {
      messenger.setMockMethodCallHandler(channel, (_) async => response);
      expect(await service.getDynamicSeedColors(), isNull);
    }
  });

  test('platform failures fall back without exposing native details', () async {
    messenger.setMockMethodCallHandler(
        channel, (_) async => throw PlatformException(code: 'SYNTHETIC'));
    expect(await service.getDynamicSeedColors(), isNull);
  });

  test('gray Android swatches stay gray in light, dark and AMOLED', () {
    const gray = Color(0xFF777777);
    const palette = DynamicColorPalette(
        accent1: gray,
        accent2: gray,
        accent3: gray,
        neutral1: gray,
        neutral2: gray);
    for (final theme in [
      KitsuTheme.light(dynamicPalette: palette),
      KitsuTheme.dark(dynamicPalette: palette),
      KitsuTheme.amoled(dynamicPalette: palette),
    ]) {
      final c = theme.colorScheme;
      for (final color in [
        c.primary,
        c.secondary,
        c.tertiary,
        c.surface,
        c.surfaceContainerHigh,
        c.secondaryContainer,
        c.onSurface
      ]) {
        expect(color.red, color.green, reason: color.toString());
        expect(color.red, color.blue, reason: color.toString());
      }
    }
  });

  test(
      'system roles take precedence over the wallpaper and refresh theme identity',
      () {
    Map<String, int> roles(int gray) => {
          for (final name in const [
            'primary',
            'onPrimary',
            'primaryContainer',
            'onPrimaryContainer',
            'secondary',
            'onSecondary',
            'secondaryContainer',
            'onSecondaryContainer',
            'tertiary',
            'onTertiary',
            'tertiaryContainer',
            'onTertiaryContainer',
            'surface',
            'onSurface',
            'onSurfaceVariant',
            'surfaceDim',
            'surfaceBright',
            'surfaceContainerLowest',
            'surfaceContainerLow',
            'surfaceContainer',
            'surfaceContainerHigh',
            'surfaceContainerHighest',
            'outline',
            'outlineVariant',
            'error',
            'onError',
            'errorContainer',
            'onErrorContainer',
            'primaryFixed',
            'primaryFixedDim',
            'onPrimaryFixed',
            'onPrimaryFixedVariant',
            'secondaryFixed',
            'secondaryFixedDim',
            'onSecondaryFixed',
            'onSecondaryFixedVariant',
            'tertiaryFixed',
            'tertiaryFixedDim',
            'onTertiaryFixed',
            'onTertiaryFixedVariant'
          ])
            name: gray.toSigned(32),
        };
    final values = {
      'supported': true,
      'accent1': _palette.accent1.value,
      'accent2': _palette.accent2.value,
      'accent3': _palette.accent3.value,
      'neutral1': _palette.neutral1.value,
      'neutral2': _palette.neutral2.value,
      'light': roles(0xFF222222),
      'dark': {...roles(0xFFEEEEEE), 'secondary': 0xFFCCCCCC},
    };
    final native = DynamicColorPalette.fromMap(values)!;
    final light = KitsuTheme.light(dynamicPalette: native).colorScheme;
    final dark = KitsuTheme.dark(dynamicPalette: native).colorScheme;
    final amoled = KitsuTheme.amoled(dynamicPalette: native).colorScheme;
    expect(light.primary, const Color(0xFF222222));
    expect(dark.primary, const Color(0xFFEEEEEE));
    expect(dark.secondary, const Color(0xFFCCCCCC));
    expect(amoled.primary, dark.primary);
    expect(amoled.surface, Colors.black);
    expect(native, isNot(_palette));
    expect(DynamicColorPalette.fromMap({...values, 'dark': {}})!.darkScheme,
        isNull);
  });

  test('wallpaper themes retain contrast and AMOLED elevation hierarchy', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance();
      final y = b.computeLuminance();
      return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
    }

    for (final theme in [
      KitsuTheme.light(dynamicPalette: _palette),
      KitsuTheme.dark(dynamicPalette: _palette),
      KitsuTheme.amoled(dynamicPalette: _palette),
    ]) {
      final c = theme.colorScheme;
      expect(
          c.primary,
          ColorScheme.fromSeed(
                  seedColor: _palette.accent1,
                  brightness: c.brightness,
                  dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot)
              .primary);
      for (final pair in [
        (c.primary, c.onPrimary),
        (c.primaryContainer, c.onPrimaryContainer),
        (c.secondary, c.onSecondary),
        (c.secondaryContainer, c.onSecondaryContainer),
        (c.tertiary, c.onTertiary),
        (c.tertiaryContainer, c.onTertiaryContainer),
        (c.surface, c.onSurface),
        (c.surfaceContainerLow, c.onSurface),
        (c.surfaceContainerHighest, c.onSurface),
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
    }
    final c = KitsuTheme.amoled(dynamicPalette: _palette).colorScheme;
    expect(c.surface, const Color(0xFF000000));
    expect(c.surfaceContainerLowest, const Color(0xFF000000));
    final surfaces = [
      c.surface,
      c.surfaceContainerLow,
      c.surfaceContainer,
      c.surfaceContainerHigh,
      c.surfaceContainerHighest
    ];
    for (var i = 1; i < surfaces.length; i++) {
      expect(surfaces[i].computeLuminance(),
          greaterThan(surfaces[i - 1].computeLuminance()));
    }
  });
}
