import 'package:flutter/material.dart';

/// Semantic SCTV surface, border, and status tokens complementing Material 3's
/// [ColorScheme], mirrored from the native Android design system.
@immutable
class SctvExtraColors extends ThemeExtension<SctvExtraColors> {
  /// Creates a set of SCTV extra semantic colors.
  const SctvExtraColors({
    required this.cinemaSurface,
    required this.subtleSurface,
    required this.dividerHairline,
    required this.progressTrack,
    this.borderSubtle = const Color(0x0F11141E),
    this.statusSuccess = const Color(0xFF16A34A),
    this.statusSuccessContainer = const Color(0x1F16A34A),
    this.statusWarning = const Color(0xFFD97706),
    this.statusWarningContainer = const Color(0x21D97706),
    this.statusInfo = const Color(0xFF2563EB),
    this.statusInfoContainer = const Color(0x1C2563EB),
    this.statusDanger = const Color(0xFFDC2626),
    this.statusDangerContainer = const Color(0xFFFEE2E2),
  });

  /// Deep theater-black surface backing video players and fullscreen overlays.
  final Color cinemaSurface;

  /// Elevated secondary surface used for subtle chips, skeletons, and grouped panels.
  final Color subtleSurface;

  /// Fine 1px divider color matching light alabaster and dark obsidian themes.
  final Color dividerHairline;

  /// Translucent track color behind inline watch and download progress bars.
  final Color progressTrack;

  /// Subtle 1dp outline border framing cards against canvas backgrounds.
  final Color borderSubtle;

  /// Semantic success foreground (completed watch progress, verified offline badges).
  final Color statusSuccess;

  /// Translucent success container tint behind status pills.
  final Color statusSuccessContainer;

  /// Semantic warning foreground (paused transfer status).
  final Color statusWarning;

  /// Translucent warning container tint behind status pills.
  final Color statusWarningContainer;

  /// Semantic informational foreground (active downloading status).
  final Color statusInfo;

  /// Translucent informational container tint behind status pills.
  final Color statusInfoContainer;

  /// Semantic danger foreground (failed transfers, missing files).
  final Color statusDanger;

  /// Soft danger container tint behind error status pills.
  final Color statusDangerContainer;

  /// Light-mode SCTV extra semantic colors.
  static const SctvExtraColors light = SctvExtraColors(
    cinemaSurface: Color(0xFF050608),
    subtleSurface: Color(0xFFEDEEF2),
    dividerHairline: Color(0xFFE1E3EA),
    progressTrack: Color(0x1F0D0F14),
    borderSubtle: Color(0x0F11141E),
    statusSuccess: Color(0xFF16A34A),
    statusSuccessContainer: Color(0x1F16A34A),
    statusWarning: Color(0xFFD97706),
    statusWarningContainer: Color(0x21D97706),
    statusInfo: Color(0xFF2563EB),
    statusInfoContainer: Color(0x1C2563EB),
    statusDanger: Color(0xFFDC2626),
    statusDangerContainer: Color(0xFFFEE2E2),
  );

  /// Dark-mode SCTV extra semantic colors.
  static const SctvExtraColors dark = SctvExtraColors(
    cinemaSurface: Color(0xFF050608),
    subtleSurface: Color(0xFF1C202C),
    dividerHairline: Color(0xFF282D3B),
    progressTrack: Color(0x33FFFFFF),
    borderSubtle: Color(0x0FFFFFFF),
    statusSuccess: Color(0xFF34D399),
    statusSuccessContainer: Color(0x2934D399),
    statusWarning: Color(0xFFFBBF24),
    statusWarningContainer: Color(0x29FBBF24),
    statusInfo: Color(0xFF60A5FA),
    statusInfoContainer: Color(0x2960A5FA),
    statusDanger: Color(0xFFF87171),
    statusDangerContainer: Color(0xFF4C1D24),
  );

  /// Derives [SctvExtraColors] aligned with a Material 3 [ColorScheme] (for
  /// example, Android 12+ dynamic wallpaper color) so surfaces, hairlines, and
  /// danger/info accents stay harmonized with the active scheme.
  factory SctvExtraColors.fromScheme(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final base = isDark ? dark : light;
    return base.copyWith(
      subtleSurface: scheme.surfaceContainerHigh,
      dividerHairline: scheme.outlineVariant,
      borderSubtle: scheme.outlineVariant.withValues(alpha: isDark ? 0.4 : 0.6),
      statusInfo: scheme.tertiary,
      statusInfoContainer: scheme.tertiaryContainer,
      statusDanger: scheme.error,
      statusDangerContainer: scheme.errorContainer,
    );
  }

  /// Resolves the active [SctvExtraColors] extension from [context], falling
  /// back to [light] or [dark] based on the theme brightness.
  static SctvExtraColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<SctvExtraColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  SctvExtraColors copyWith({
    Color? cinemaSurface,
    Color? subtleSurface,
    Color? dividerHairline,
    Color? progressTrack,
    Color? borderSubtle,
    Color? statusSuccess,
    Color? statusSuccessContainer,
    Color? statusWarning,
    Color? statusWarningContainer,
    Color? statusInfo,
    Color? statusInfoContainer,
    Color? statusDanger,
    Color? statusDangerContainer,
  }) {
    return SctvExtraColors(
      cinemaSurface: cinemaSurface ?? this.cinemaSurface,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      dividerHairline: dividerHairline ?? this.dividerHairline,
      progressTrack: progressTrack ?? this.progressTrack,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      statusSuccess: statusSuccess ?? this.statusSuccess,
      statusSuccessContainer:
          statusSuccessContainer ?? this.statusSuccessContainer,
      statusWarning: statusWarning ?? this.statusWarning,
      statusWarningContainer:
          statusWarningContainer ?? this.statusWarningContainer,
      statusInfo: statusInfo ?? this.statusInfo,
      statusInfoContainer: statusInfoContainer ?? this.statusInfoContainer,
      statusDanger: statusDanger ?? this.statusDanger,
      statusDangerContainer:
          statusDangerContainer ?? this.statusDangerContainer,
    );
  }

  @override
  SctvExtraColors lerp(ThemeExtension<SctvExtraColors>? other, double t) {
    if (other is! SctvExtraColors) {
      return this;
    }

    return SctvExtraColors(
      cinemaSurface:
          Color.lerp(cinemaSurface, other.cinemaSurface, t) ?? cinemaSurface,
      subtleSurface:
          Color.lerp(subtleSurface, other.subtleSurface, t) ?? subtleSurface,
      dividerHairline:
          Color.lerp(dividerHairline, other.dividerHairline, t) ??
          dividerHairline,
      progressTrack:
          Color.lerp(progressTrack, other.progressTrack, t) ?? progressTrack,
      borderSubtle:
          Color.lerp(borderSubtle, other.borderSubtle, t) ?? borderSubtle,
      statusSuccess:
          Color.lerp(statusSuccess, other.statusSuccess, t) ?? statusSuccess,
      statusSuccessContainer:
          Color.lerp(statusSuccessContainer, other.statusSuccessContainer, t) ??
          statusSuccessContainer,
      statusWarning:
          Color.lerp(statusWarning, other.statusWarning, t) ?? statusWarning,
      statusWarningContainer:
          Color.lerp(statusWarningContainer, other.statusWarningContainer, t) ??
          statusWarningContainer,
      statusInfo: Color.lerp(statusInfo, other.statusInfo, t) ?? statusInfo,
      statusInfoContainer:
          Color.lerp(statusInfoContainer, other.statusInfoContainer, t) ??
          statusInfoContainer,
      statusDanger:
          Color.lerp(statusDanger, other.statusDanger, t) ?? statusDanger,
      statusDangerContainer:
          Color.lerp(statusDangerContainer, other.statusDangerContainer, t) ??
          statusDangerContainer,
    );
  }
}
