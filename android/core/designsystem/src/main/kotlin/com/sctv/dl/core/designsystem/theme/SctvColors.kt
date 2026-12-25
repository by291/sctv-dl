package com.sctv.dl.core.designsystem.theme

import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color

// SCTV Brand Crimson accent tokens (mirrored from @sctv/web/src/styles/tokens.css)
internal val SctvCrimsonLight = Color(0xFFD92D3B)
internal val SctvOnCrimsonLight = Color(0xFFFFFFFF)
internal val SctvCrimsonLightContainer = Color(0xFFFDE8EA)
internal val SctvOnCrimsonLightContainer = Color(0xFF7C111D)

internal val SctvCrimsonDark = Color(0xFFF04856)
internal val SctvOnCrimsonDark = Color(0xFFFFFFFF)
internal val SctvCrimsonDarkContainer = Color(0xFF4A1820)
internal val SctvOnCrimsonDarkContainer = Color(0xFFFFD9DC)

// Neutral secondary & tertiary tones tuned to complement Broadcast Crimson
internal val SctvSlateLight = Color(0xFF525665)
internal val SctvSlateLightContainer = Color(0xFFEEEEF2)
internal val SctvOnSlateLightContainer = Color(0xFF1E222E)

internal val SctvSlateDark = Color(0xFFA8B0C2)
internal val SctvSlateDarkContainer = Color(0xFF202532)
internal val SctvOnSlateDarkContainer = Color(0xFFE5E9F2)

internal val SctvCobaltLight = Color(0xFF2563EB)
internal val SctvCobaltLightContainer = Color(0xFFE0ECFF)
internal val SctvOnCobaltLightContainer = Color(0xFF0E2F6B)

internal val SctvCobaltDark = Color(0xFF60A5FA)
internal val SctvCobaltDarkContainer = Color(0xFF192B48)
internal val SctvOnCobaltDarkContainer = Color(0xFFD6E6FF)

// Light alabaster surface hierarchy
internal val SctvLightCanvas = Color(0xFFF6F6F8)
internal val SctvLightSurface = Color(0xFFFFFFFF)
internal val SctvLightSurfaceSubtle = Color(0xFFEEEEF2)
internal val SctvLightSurfaceHover = Color(0xFFE6E6EC)
internal val SctvLightTextPrimary = Color(0xFF14151A)
internal val SctvLightTextSecondary = Color(0xFF525665)
internal val SctvLightOutline = Color(0xFF737888)
internal val SctvLightOutlineVariant = Color(0xFFE2E4EC)
internal val SctvLightInverseSurface = Color(0xFF1B1E27)
internal val SctvLightInverseOnSurface = Color(0xFFF2F4F8)

// Dark obsidian surface hierarchy
internal val SctvDarkCanvas = Color(0xFF0D0F14)
internal val SctvDarkSurfaceLowest = Color(0xFF0A0C10)
internal val SctvDarkSurface = Color(0xFF151821)
internal val SctvDarkSurfaceElevated = Color(0xFF1C202C)
internal val SctvDarkSurfaceSubtle = Color(0xFF202532)
internal val SctvDarkSurfaceHover = Color(0xFF292F40)
internal val SctvDarkTextPrimary = Color(0xFFF2F4F8)
internal val SctvDarkTextSecondary = Color(0xFFA8B0C2)
internal val SctvDarkOutline = Color(0xFF6D7588)
internal val SctvDarkOutlineVariant = Color(0xFF2A2F3D)
internal val SctvDarkInverseSurface = Color(0xFFF2F4F8)
internal val SctvDarkInverseOnSurface = Color(0xFF14151A)

// Pure cinema theater stage backdrops
internal val SctvCinemaStageLight = Color(0xFF0B0C10)
internal val SctvCinemaStageDark = Color(0xFF050608)

// Semantic status tokens
internal val SctvDangerLight = Color(0xFFDC2626)
internal val SctvDangerLightContainer = Color(0xFFFEE2E2)
internal val SctvOnDangerLightContainer = Color(0xFF7F1D1D)

internal val SctvDangerDark = Color(0xFFF87171)
internal val SctvDangerDarkContainer = Color(0xFF4C1D24)
internal val SctvOnDangerDarkContainer = Color(0xFFFECACA)

internal val SctvSuccessLight = Color(0xFF16A34A)
internal val SctvSuccessLightContainer = Color(0x1F16A34A)
internal val SctvSuccessDark = Color(0xFF34D399)
internal val SctvSuccessDarkContainer = Color(0x2934D399)

internal val SctvWarningLight = Color(0xFFD97706)
internal val SctvWarningLightContainer = Color(0x21D97706)
internal val SctvWarningDark = Color(0xFFFBBF24)
internal val SctvWarningDarkContainer = Color(0x29FBBF24)

internal val SctvInfoLight = Color(0xFF2563EB)
internal val SctvInfoLightContainer = Color(0x1C2563EB)
internal val SctvInfoDark = Color(0xFF60A5FA)
internal val SctvInfoDarkContainer = Color(0x2960A5FA)

// Shimmer skeleton ramps
internal val SctvShimmerBaseLight = Color(0xFFE7E8ED)
internal val SctvShimmerHighlightLight = Color(0xFFF3F4F7)
internal val SctvShimmerBaseDark = Color(0xFF1D212D)
internal val SctvShimmerHighlightDark = Color(0xFF272C3C)

// Subtle hairline dividers
internal val SctvBorderSubtleLight = Color(0x0F11141E)
internal val SctvBorderSubtleDark = Color(0x0FFFFFFF)

/**
 * Curated cinema-poster gradient palette used deterministically when an upstream
 * cover URL is missing or fails to load (for example, HTTP 404 or hotlink block).
 */
@Immutable
data class StudioPosterPalette(
    val id: String,
    val startColor: Color,
    val midColor: Color,
    val endColor: Color,
    val glowColor: Color,
)

/**
 * Six deterministic studio poster gradients aligned with `@sctv/web`'s `CoverImage`
 * fallback artwork so identical programmes feel consistent across web and Android.
 */
val StudioPosterPalettes: List<StudioPosterPalette> = listOf(
    StudioPosterPalette(
        id = "crimson",
        startColor = Color(0xFF3C1722),
        midColor = Color(0xFF6D2031),
        endColor = Color(0xFF1D1522),
        glowColor = Color(0x47F47284),
    ),
    StudioPosterPalette(
        id = "cobalt",
        startColor = Color(0xFF162447),
        midColor = Color(0xFF1F4068),
        endColor = Color(0xFF101626),
        glowColor = Color(0x4760A5FA),
    ),
    StudioPosterPalette(
        id = "emerald",
        startColor = Color(0xFF113537),
        midColor = Color(0xFF1D5B56),
        endColor = Color(0xFF0F1B20),
        glowColor = Color(0x4234D399),
    ),
    StudioPosterPalette(
        id = "amber",
        startColor = Color(0xFF3F2318),
        midColor = Color(0xFF7C3B20),
        endColor = Color(0xFF1F1716),
        glowColor = Color(0x42FBBF24),
    ),
    StudioPosterPalette(
        id = "plum",
        startColor = Color(0xFF271A3F),
        midColor = Color(0xFF52306F),
        endColor = Color(0xFF141222),
        glowColor = Color(0x42C084FC),
    ),
    StudioPosterPalette(
        id = "slate",
        startColor = Color(0xFF1E293B),
        midColor = Color(0xFF334155),
        endColor = Color(0xFF0F172A),
        glowColor = Color(0x4794A3B8),
    ),
)

/**
 * Computes a deterministic, non-negative palette index in [StudioPosterPalettes]
 * using 32-bit FNV-1a hashing so the same programme or clip always maps to the
 * same studio poster palette.
 */
fun posterGradientSeed(seedKey: String): Int {
    var hash = 0x811C9DC5.toInt()

    for (ch in seedKey) {
        hash = hash xor ch.code
        hash *= 0x01000193
    }

    // Mask out the sign bit before modulo so Int.MIN_VALUE can never produce a negative index.
    return (hash and 0x7FFF_FFFF) % StudioPosterPalettes.size
}

/**
 * Returns the full [StudioPosterPalette] selected deterministically for [seedKey].
 */
fun studioPosterPalette(seedKey: String): StudioPosterPalette =
    StudioPosterPalettes[posterGradientSeed(seedKey)]

/**
 * Returns the deterministic primary two-color gradient pair (`startColor` to `midColor`)
 * derived from [seedKey] for fallback poster artwork and decorative accents.
 */
fun posterGradientColors(seedKey: String): Pair<Color, Color> {
    val palette = studioPosterPalette(seedKey)
    return palette.startColor to palette.midColor
}
