import 'package:flutter/material.dart';

import 'dynamic_color_service.dart';

/// Supported appearance modes for Kitsu.
enum KitsuThemeMode {
  system,
  light,
  dark,
  amoled;

  ThemeMode toFlutterThemeMode() {
    switch (this) {
      case KitsuThemeMode.system:
        return ThemeMode.system;
      case KitsuThemeMode.light:
        return ThemeMode.light;
      case KitsuThemeMode.dark:
      case KitsuThemeMode.amoled:
        return ThemeMode.dark;
    }
  }
}

/// Centralized Material 3 theme definitions for Kitsu.
///
/// Colors derive from the selected palette seed so UI widgets never
/// rely on hardcoded component colors.
abstract final class KitsuTheme {
  static const Color brandSeed = Color(0xFFFF6D00);

  static ColorScheme _scheme(
      Color seedColor, DynamicColorPalette? palette, Brightness brightness) {
    final system = brightness == Brightness.light
        ? palette?.lightScheme
        : palette?.darkScheme;
    return system ??
        ColorScheme.fromSeed(
          seedColor: palette?.accent1 ?? seedColor,
          brightness: brightness,
          dynamicSchemeVariant: palette?.isMonochrome == true
              ? DynamicSchemeVariant.monochrome
              : DynamicSchemeVariant.tonalSpot,
        );
  }

  static ThemeData light({
    Color seedColor = brandSeed,
    DynamicColorPalette? dynamicPalette,
  }) {
    final colorScheme = _scheme(seedColor, dynamicPalette, Brightness.light);
    return _buildTheme(colorScheme);
  }

  static ThemeData dark({
    Color seedColor = brandSeed,
    DynamicColorPalette? dynamicPalette,
  }) {
    final colorScheme = _scheme(seedColor, dynamicPalette, Brightness.dark);
    return _buildTheme(colorScheme);
  }

  static ThemeData amoled({
    Color seedColor = brandSeed,
    DynamicColorPalette? dynamicPalette,
  }) {
    final baseScheme = _scheme(seedColor, dynamicPalette, Brightness.dark);
    Color elevated(int argb, double tint) {
      final base = Color(argb);
      final neutral = Color.fromARGB(255, base.red, base.red, base.red);
      return Color.alphaBlend(baseScheme.primary.withOpacity(tint),
          dynamicPalette == null ? base : neutral);
    }

    final amoledScheme = baseScheme.copyWith(
      surface: const Color(0xFF000000),
      surfaceContainerLowest: const Color(0xFF000000),
      surfaceContainerLow: elevated(0xFF0E0E12, 0.04),
      surfaceContainer: elevated(0xFF16161C, 0.05),
      surfaceContainerHigh: elevated(0xFF1E1E26, 0.06),
      surfaceContainerHighest: elevated(0xFF272732, 0.08),
    );
    return _buildTheme(amoledScheme);
  }

  static ThemeData _buildTheme(ColorScheme colorScheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
      ),
      cardTheme: CardTheme(
        color: colorScheme.surfaceContainerLow,
        surfaceTintColor: colorScheme.surfaceContainerLow,
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: colorScheme.outlineVariant.withOpacity(0.4),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colorScheme.onSurface.withOpacity(0.38);
          }
          return states.contains(WidgetState.selected)
              ? colorScheme.onPrimary
              : colorScheme.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colorScheme.onSurface.withOpacity(0.12);
          }
          return states.contains(WidgetState.selected)
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) => states
                .contains(WidgetState.selected)
            ? colorScheme.primary.withOpacity(0)
            : colorScheme.outline
                .withOpacity(states.contains(WidgetState.disabled) ? 0.12 : 1)),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: colorScheme.surfaceContainerHigh,
        surfaceTintColor: colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        labelStyle: TextStyle(color: colorScheme.onSurfaceVariant),
        floatingLabelStyle: TextStyle(
          color: colorScheme.primary,
          fontWeight: FontWeight.w500,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: colorScheme.outlineVariant.withOpacity(0.85),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        surfaceTintColor: colorScheme.surfaceContainer,
        indicatorColor: colorScheme.secondaryContainer,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? colorScheme.onSecondaryContainer
                : colorScheme.onSurfaceVariant)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colorScheme.surfaceContainerHigh,
        contentTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: colorScheme.outlineVariant.withOpacity(0.45),
          ),
        ),
        elevation: 4,
        insetPadding: const EdgeInsets.fromLTRB(24, 0, 24, 88),
      ),
    );
  }
}
