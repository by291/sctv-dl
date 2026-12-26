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
        : const ColorScheme.light(
            primary: SctvColors.lightPrimary,
            onPrimary: Colors.white,
            primaryContainer: Color(0xFFFDE8EA),
            onPrimaryContainer: Color(0xFF7C111D),
            secondary: Color(0xFF525665),
            onSecondary: Colors.white,
            secondaryContainer: Color(0xFFEEEEF2),
            onSecondaryContainer: Color(0xFF1E222E),
            tertiary: Color(0xFF2563EB),
            onTertiary: Colors.white,
            tertiaryContainer: Color(0xFFE0ECFF),
            onTertiaryContainer: Color(0xFF0E2F6B),
            error: Color(0xFFDC2626),
            onError: Colors.white,
            errorContainer: Color(0xFFFEE2E2),
            onErrorContainer: Color(0xFF7F1D1D),
            surface: SctvColors.lightCanvas,
            onSurface: Color(0xFF14151A),
            onSurfaceVariant: Color(0xFF525665),
            surfaceContainerLowest: SctvColors.lightSurface,
            surfaceContainerLow: SctvColors.lightSurface,
            surfaceContainer: SctvColors.lightSurface,
            surfaceContainerHigh: Color(0xFFEEEEF2),
            surfaceContainerHighest: Color(0xFFE6E6EC),
            outline: Color(0xFF737888),
            outlineVariant: Color(0xFFE2E4EC),
            inverseSurface: Color(0xFF1B1E27),
            onInverseSurface: Color(0xFFF2F4F8),
            inversePrimary: SctvColors.darkPrimary,
          );

    return _buildTheme(
      colorScheme: scheme,
      extraColors: dynamicScheme != null
          ? SctvExtraColors.fromScheme(scheme)
          : SctvExtraColors.light,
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
        : const ColorScheme.dark(
            primary: SctvColors.darkPrimary,
            onPrimary: Colors.white,
            primaryContainer: Color(0xFF4A1820),
            onPrimaryContainer: Color(0xFFFFD9DC),
            secondary: Color(0xFFA8B0C2),
            onSecondary: SctvColors.darkCanvas,
            secondaryContainer: Color(0xFF202532),
            onSecondaryContainer: Color(0xFFE5E9F2),
            tertiary: Color(0xFF60A5FA),
            onTertiary: SctvColors.darkCanvas,
            tertiaryContainer: Color(0xFF192B48),
            onTertiaryContainer: Color(0xFFD6E6FF),
            error: Color(0xFFF87171),
            onError: Color(0xFF450A0A),
            errorContainer: Color(0xFF4C1D24),
            onErrorContainer: Color(0xFFFECACA),
            surface: SctvColors.darkCanvas,
            onSurface: Color(0xFFF2F4F8),
            onSurfaceVariant: Color(0xFFA8B0C2),
            surfaceContainerLowest: Color(0xFF0A0C10),
            surfaceContainerLow: SctvColors.darkSurface,
            surfaceContainer: SctvColors.darkSurface,
            surfaceContainerHigh: SctvColors.darkSurfaceElevated,
            surfaceContainerHighest: Color(0xFF292F40),
            outline: Color(0xFF6D7588),
            outlineVariant: Color(0xFF2A2F3D),
            inverseSurface: Color(0xFFF2F4F8),
            onInverseSurface: Color(0xFF14151A),
            inversePrimary: SctvColors.lightPrimary,
          );

    return _buildTheme(
      colorScheme: scheme,
      extraColors: dynamicScheme != null
          ? SctvExtraColors.fromScheme(scheme)
          : SctvExtraColors.dark,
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
    final snackBarBackground = isDark
        ? const Color(0xFF242938)
        : const Color(0xFF1B1E27);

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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: DividerThemeData(
        color: extraColors.dividerHairline,
        thickness: 0.75,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
        height: 68,
        indicatorColor: colorScheme.secondaryContainer,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: isSelected
                ? colorScheme.onSecondaryContainer
                : colorScheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected
                ? colorScheme.onSurface
                : colorScheme.onSurfaceVariant,
          );
        }),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardColor,
        indicatorColor: colorScheme.secondaryContainer,
        selectedIconTheme: IconThemeData(
          size: 24,
          color: colorScheme.onSecondaryContainer,
        ),
        unselectedIconTheme: IconThemeData(
          size: 24,
          color: colorScheme.onSurfaceVariant,
        ),
        selectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurfaceVariant,
        ),
        labelType: NavigationRailLabelType.all,
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primary;
          }
          return colorScheme.surfaceContainerHighest;
        }),
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.onPrimary;
          }
          return colorScheme.outline;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return colorScheme.outline;
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.selected)) {
              return colorScheme.secondaryContainer;
            }
            return Colors.transparent;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.selected)) {
              return colorScheme.onSecondaryContainer;
            }
            return colorScheme.onSurface;
          }),
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: colorScheme.outline, width: 1),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: snackBarBackground,
        contentTextStyle: const TextStyle(color: Colors.white),
        actionTextColor: SctvColors.darkPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
