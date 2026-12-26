import 'package:flutter/material.dart';

/// Semantic SCTV surface and hairline tokens complementing Material 3's [ColorScheme].
@immutable
class SctvExtraColors extends ThemeExtension<SctvExtraColors> {
  /// Creates a set of SCTV extra semantic colors.
  const SctvExtraColors({
    required this.cinemaSurface,
    required this.subtleSurface,
    required this.dividerHairline,
    required this.progressTrack,
  });

  /// Deep theater-black surface backing video players and fullscreen overlays.
  final Color cinemaSurface;

  /// Elevated secondary surface used for subtle chips, skeletons, and grouped panels.
  final Color subtleSurface;

  /// Fine 1px divider color matching light alabaster and dark obsidian themes.
  final Color dividerHairline;

  /// Translucent track color behind inline watch and download progress bars.
  final Color progressTrack;

  /// Light-mode SCTV extra semantic colors.
  static const SctvExtraColors light = SctvExtraColors(
    cinemaSurface: Color(0xFF050608),
    subtleSurface: Color(0xFFEDEEF2),
    dividerHairline: Color(0xFFE1E3EA),
    progressTrack: Color(0x1F0D0F14),
  );

  /// Dark-mode SCTV extra semantic colors.
  static const SctvExtraColors dark = SctvExtraColors(
    cinemaSurface: Color(0xFF050608),
    subtleSurface: Color(0xFF1C202C),
    dividerHairline: Color(0xFF282D3B),
    progressTrack: Color(0x33FFFFFF),
  );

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
  }) {
    return SctvExtraColors(
      cinemaSurface: cinemaSurface ?? this.cinemaSurface,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      dividerHairline: dividerHairline ?? this.dividerHairline,
      progressTrack: progressTrack ?? this.progressTrack,
    );
  }

  @override
  SctvExtraColors lerp(ThemeExtension<SctvExtraColors>? other, double t) {
    if (other is! SctvExtraColors) {
      return this;
    }

    return SctvExtraColors(
      cinemaSurface: Color.lerp(cinemaSurface, other.cinemaSurface, t) ??
          cinemaSurface,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t) ??
          subtleSurface,
      dividerHairline: Color.lerp(dividerHairline, other.dividerHairline, t) ??
          dividerHairline,
      progressTrack: Color.lerp(progressTrack, other.progressTrack, t) ??
          progressTrack,
    );
  }
}
