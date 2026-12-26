import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'sctv_extra_colors.dart';

/// Core SCTV brand palette constants shared across light and dark themes.
abstract final class SctvColors {
  /// SCTV Crimson primary accent for light surfaces.
  static const Color lightPrimary = Color(0xFFD92D3B);

  /// Clean alabaster scaffold canvas for light mode.
  static const Color lightCanvas = Color(0xFFF6F6F8);

  /// Pure elevated white card surface for light mode.
  static const Color lightSurface = Color(0xFFFFFFFF);

  /// Vivid crimson primary accent calibrated for dark obsidian surfaces.
  static const Color darkPrimary = Color(0xFFF04856);

  /// Deep obsidian scaffold canvas for dark mode.
  static const Color darkCanvas = Color(0xFF0D0F14);

  /// Primary elevated dark card surface.
  static const Color darkSurface = Color(0xFF151821);

  /// Secondary raised dark surface for sheets, inputs, and subtle controls.
  static const Color darkSurfaceElevated = Color(0xFF1C202C);

  /// Pure theater black reserved for video player chrome and fullscreen viewing.
  static const Color cinemaBlack = Color(0xFF050608);

  static const Color _lightOnSurface = Color(0xFF14161D);
  static const Color _lightOnSurfaceVariant = Color(0xFF5A6072);
  static const Color _darkOnSurface = Color(0xFFF2F3F7);
  static const Color _darkOnSurfaceVariant = Color(0xFFA0A7B8);
}

/// SCTV brand theme factory supporting light, dark, and optional Android dynamic color.
abstract final class SctvTheme {
  /// Builds the SCTV light [ThemeData].
  ///
  /// When [dynamicScheme] is provided (for example, from Android 12+ wallpaper
  /// dynamic color), it is harmonized with Material 3 tokens while keeping
  /// SCTV's semantic [SctvExtraColors] extension attached.
  static ThemeData light({ColorScheme? dynamicScheme}) {
    final scheme = dynamicScheme != null
        ? dynamicScheme.harmonized()
        : ColorScheme.fromSeed(
            seedColor: SctvColors.lightPrimary,
            brightness: Brightness.light,
          ).copyWith(
            primary: SctvColors.lightPrimary,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFFFE5E7),
            onPrimaryContainer: const Color(0xFF6B0E18),
            surface: SctvColors.lightCanvas,
            surfaceContainerLowest: SctvColors.lightSurface,
            surfaceContainerLow: SctvColors.lightSurface,
            surfaceContainer: const Color(0xFFEDEEF2),
            surfaceContainerHigh: const Color(0xFFE6E8EE),
            onSurface: SctvColors._lightOnSurface,
            onSurfaceVariant: SctvColors._lightOnSurfaceVariant,
            outlineVariant: SctvExtraColors.light.dividerHairline,
          );

    return _buildTheme(
      colorScheme: scheme,
      extraColors: SctvExtraColors.light,
      scaffoldBackground: dynamicScheme != null
          ? scheme.surface
          : SctvColors.lightCanvas,
      cardColor: dynamicScheme != null
          ? scheme.surfaceContainerLow
          : SctvColors.lightSurface,
    );
  }

  /// Builds the SCTV dark [ThemeData].
  ///
  /// Uses deep obsidian surfaces (`#0D0F14` / `#151821` / `#1C202C`) with vivid
  /// crimson (`#F04856`) accents unless overridden by [dynamicScheme].
  static ThemeData dark({ColorScheme? dynamicScheme}) {
    final scheme = dynamicScheme != null
        ? dynamicScheme.harmonized()
        : ColorScheme.fromSeed(
            seedColor: SctvColors.darkPrimary,
            brightness: Brightness.dark,
          ).copyWith(
            primary: SctvColors.darkPrimary,
            onPrimary: const Color(0xFF2B0207),
            primaryContainer: const Color(0xFF4F141B),
            onPrimaryContainer: const Color(0xFFFFD9DC),
            surface: SctvColors.darkCanvas,
            surfaceContainerLowest: SctvColors.cinemaBlack,
            surfaceContainerLow: SctvColors.darkSurface,
            surfaceContainer: SctvColors.darkSurfaceElevated,
            surfaceContainerHigh: const Color(0xFF242938),
            onSurface: SctvColors._darkOnSurface,
            onSurfaceVariant: SctvColors._darkOnSurfaceVariant,
            outlineVariant: SctvExtraColors.dark.dividerHairline,
          );

    return _buildTheme(
      colorScheme: scheme,
      extraColors: SctvExtraColors.dark,
      scaffoldBackground: dynamicScheme != null
          ? scheme.surface
          : SctvColors.darkCanvas,
      cardColor: dynamicScheme != null
          ? scheme.surfaceContainerLow
          : SctvColors.darkSurface,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required SctvExtraColors extraColors,
    required Color scaffoldBackground,
    required Color cardColor,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final snackBarBackground =
        isDark ? const Color(0xFF242938) : const Color(0xFF1C202C);

    return ThemeData(
      useMaterial3: true,
      brightness: colorScheme.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      cardColor: cardColor,
      dividerColor: extraColors.dividerHairline,
      extensions: <ThemeExtension<dynamic>>[extraColors],
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: colorScheme.brightness,
        primaryColor: colorScheme.primary,
        scaffoldBackgroundColor: scaffoldBackground,
        barBackgroundColor: cardColor.withValues(alpha: isDark ? 0.9 : 0.92),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackground,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: extraColors.dividerHairline,
        thickness: 0.75,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        height: 64,
        indicatorColor: colorScheme.primary.withValues(alpha: isDark ? 0.22 : 0.12),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: snackBarBackground,
        contentTextStyle: const TextStyle(color: Colors.white),
        actionTextColor: SctvColors.darkPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
