package com.sctv.dl.core.designsystem.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.MaterialExpressiveTheme
import androidx.compose.material3.MotionScheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sctv.dl.core.model.ThemeMode

/**
 * Semantic design tokens that sit alongside Material 3's standard [ColorScheme]
 * for streaming surfaces such as the video theater stage, download status badges,
 * and loading shimmer ramps.
 */
@Immutable
data class SctvExtraColors(
    val cinemaStage: Color,
    val elevatedCard: Color,
    val subtleSurface: Color,
    val borderSubtle: Color,
    val statusSuccess: Color,
    val statusSuccessContainer: Color,
    val statusWarning: Color,
    val statusWarningContainer: Color,
    val statusInfo: Color,
    val statusInfoContainer: Color,
    val statusDanger: Color,
    val statusDangerContainer: Color,
    val shimmerBase: Color,
    val shimmerHighlight: Color,
)

/** Light polarity extended tokens. */
val LightSctvExtraColors = SctvExtraColors(
    cinemaStage = SctvCinemaStageLight,
    elevatedCard = SctvLightSurface,
    subtleSurface = SctvLightSurfaceSubtle,
    borderSubtle = SctvBorderSubtleLight,
    statusSuccess = SctvSuccessLight,
    statusSuccessContainer = SctvSuccessLightContainer,
    statusWarning = SctvWarningLight,
    statusWarningContainer = SctvWarningLightContainer,
    statusInfo = SctvInfoLight,
    statusInfoContainer = SctvInfoLightContainer,
    statusDanger = SctvDangerLight,
    statusDangerContainer = SctvDangerLightContainer,
    shimmerBase = SctvShimmerBaseLight,
    shimmerHighlight = SctvShimmerHighlightLight,
)

/** Dark polarity extended tokens. */
val DarkSctvExtraColors = SctvExtraColors(
    cinemaStage = SctvCinemaStageDark,
    elevatedCard = SctvDarkSurfaceElevated,
    subtleSurface = SctvDarkSurfaceSubtle,
    borderSubtle = SctvBorderSubtleDark,
    statusSuccess = SctvSuccessDark,
    statusSuccessContainer = SctvSuccessDarkContainer,
    statusWarning = SctvWarningDark,
    statusWarningContainer = SctvWarningDarkContainer,
    statusInfo = SctvInfoDark,
    statusInfoContainer = SctvInfoDarkContainer,
    statusDanger = SctvDangerDark,
    statusDangerContainer = SctvDangerDarkContainer,
    shimmerBase = SctvShimmerBaseDark,
    shimmerHighlight = SctvShimmerHighlightDark,
)

/**
 * CompositionLocal carrying SCTV's extended streaming color tokens for the current
 * light/dark appearance polarity.
 */
val LocalSctvExtraColors = staticCompositionLocalOf { LightSctvExtraColors }

private val SctvLightColorScheme = lightColorScheme(
    primary = SctvCrimsonLight,
    onPrimary = SctvOnCrimsonLight,
    primaryContainer = SctvCrimsonLightContainer,
    onPrimaryContainer = SctvOnCrimsonLightContainer,
    secondary = SctvSlateLight,
    onSecondary = Color.White,
    secondaryContainer = SctvSlateLightContainer,
    onSecondaryContainer = SctvOnSlateLightContainer,
    tertiary = SctvCobaltLight,
    onTertiary = Color.White,
    tertiaryContainer = SctvCobaltLightContainer,
    onTertiaryContainer = SctvOnCobaltLightContainer,
    background = SctvLightCanvas,
    onBackground = SctvLightTextPrimary,
    surface = SctvLightCanvas,
    onSurface = SctvLightTextPrimary,
    surfaceVariant = SctvLightSurfaceSubtle,
    onSurfaceVariant = SctvLightTextSecondary,
    surfaceContainerLowest = SctvLightSurface,
    surfaceContainerLow = SctvLightSurface,
    surfaceContainer = SctvLightSurface,
    surfaceContainerHigh = SctvLightSurfaceSubtle,
    surfaceContainerHighest = SctvLightSurfaceHover,
    outline = SctvLightOutline,
    outlineVariant = SctvLightOutlineVariant,
    inverseSurface = SctvLightInverseSurface,
    inverseOnSurface = SctvLightInverseOnSurface,
    inversePrimary = SctvCrimsonDark,
    error = SctvDangerLight,
    onError = Color.White,
    errorContainer = SctvDangerLightContainer,
    onErrorContainer = SctvOnDangerLightContainer,
)

private val SctvDarkColorScheme = darkColorScheme(
    primary = SctvCrimsonDark,
    onPrimary = SctvOnCrimsonDark,
    primaryContainer = SctvCrimsonDarkContainer,
    onPrimaryContainer = SctvOnCrimsonDarkContainer,
    secondary = SctvSlateDark,
    onSecondary = SctvDarkCanvas,
    secondaryContainer = SctvSlateDarkContainer,
    onSecondaryContainer = SctvOnSlateDarkContainer,
    tertiary = SctvCobaltDark,
    onTertiary = SctvDarkCanvas,
    tertiaryContainer = SctvCobaltDarkContainer,
    onTertiaryContainer = SctvOnCobaltDarkContainer,
    background = SctvDarkCanvas,
    onBackground = SctvDarkTextPrimary,
    surface = SctvDarkCanvas,
    onSurface = SctvDarkTextPrimary,
    surfaceVariant = SctvDarkSurfaceSubtle,
    onSurfaceVariant = SctvDarkTextSecondary,
    surfaceContainerLowest = SctvDarkSurfaceLowest,
    surfaceContainerLow = SctvDarkSurface,
    surfaceContainer = SctvDarkSurface,
    surfaceContainerHigh = SctvDarkSurfaceElevated,
    surfaceContainerHighest = SctvDarkSurfaceHover,
    outline = SctvDarkOutline,
    outlineVariant = SctvDarkOutlineVariant,
    inverseSurface = SctvDarkInverseSurface,
    inverseOnSurface = SctvDarkInverseOnSurface,
    inversePrimary = SctvCrimsonLight,
    error = SctvDangerDark,
    onError = Color(0xFF450A0A),
    errorContainer = SctvDangerDarkContainer,
    onErrorContainer = SctvOnDangerDarkContainer,
)

/**
 * Shared corner radii matching SCTV's crisp consumer streaming card hierarchy.
 */
val SctvShapes = Shapes(
    extraSmall = RoundedCornerShape(6.dp),
    small = RoundedCornerShape(8.dp),
    medium = RoundedCornerShape(12.dp),
    large = RoundedCornerShape(16.dp),
    extraLarge = RoundedCornerShape(24.dp),
)

/**
 * Expressive type ramp balancing bold media headlines with legible CJK/Latin metadata.
 */
val SctvTypography = Typography(
    displaySmall = TextStyle(
        fontSize = 32.sp,
        lineHeight = 38.sp,
        fontWeight = FontWeight.Bold,
        letterSpacing = (-0.5).sp,
    ),
    headlineMedium = TextStyle(
        fontSize = 26.sp,
        lineHeight = 32.sp,
        fontWeight = FontWeight.Bold,
        letterSpacing = (-0.3).sp,
    ),
    headlineSmall = TextStyle(
        fontSize = 22.sp,
        lineHeight = 28.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = (-0.2).sp,
    ),
    titleLarge = TextStyle(
        fontSize = 20.sp,
        lineHeight = 26.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = (-0.15).sp,
    ),
    titleMedium = TextStyle(
        fontSize = 16.sp,
        lineHeight = 22.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = 0.sp,
    ),
    titleSmall = TextStyle(
        fontSize = 14.sp,
        lineHeight = 20.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = 0.sp,
    ),
    bodyLarge = TextStyle(
        fontSize = 16.sp,
        lineHeight = 24.sp,
        fontWeight = FontWeight.Normal,
        letterSpacing = 0.1.sp,
    ),
    bodyMedium = TextStyle(
        fontSize = 14.sp,
        lineHeight = 20.sp,
        fontWeight = FontWeight.Normal,
        letterSpacing = 0.1.sp,
    ),
    bodySmall = TextStyle(
        fontSize = 12.sp,
        lineHeight = 17.sp,
        fontWeight = FontWeight.Normal,
        letterSpacing = 0.15.sp,
    ),
    labelLarge = TextStyle(
        fontSize = 14.sp,
        lineHeight = 20.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = 0.1.sp,
    ),
    labelMedium = TextStyle(
        fontSize = 12.sp,
        lineHeight = 16.sp,
        fontWeight = FontWeight.Medium,
        letterSpacing = 0.25.sp,
    ),
    labelSmall = TextStyle(
        fontSize = 11.sp,
        lineHeight = 14.sp,
        fontWeight = FontWeight.Medium,
        letterSpacing = 0.3.sp,
    ),
)

/**
 * Accessor namespace mirroring `MaterialTheme` for SCTV-specific theme tokens.
 */
object SctvTheme {
    /** Extended streaming tokens aligned with the active light or dark polarity. */
    val extraColors: SctvExtraColors
        @Composable
        @ReadOnlyComposable
        get() = LocalSctvExtraColors.current
}

/**
 * Root Material 3 Expressive theme for SCTV Player & Downloader.
 *
 * Uses SCTV's Broadcast Crimson palette by default and switches to Android 12+
 * wallpaper-derived dynamic color when [useDynamicColor] is enabled.
 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun SctvTheme(
    themeMode: ThemeMode = ThemeMode.SYSTEM,
    useDynamicColor: Boolean = false,
    content: @Composable () -> Unit,
) {
    val darkTheme = when (themeMode) {
        ThemeMode.SYSTEM -> isSystemInDarkTheme()
        ThemeMode.LIGHT -> false
        ThemeMode.DARK -> true
    }

    // minSdk is 31 (Android 12), so dynamic color schemes are available on every supported device.
    val colorScheme = if (useDynamicColor) {
        val context = LocalContext.current
        if (darkTheme) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
    } else {
        if (darkTheme) SctvDarkColorScheme else SctvLightColorScheme
    }

    val extraColors = if (darkTheme) DarkSctvExtraColors else LightSctvExtraColors

    CompositionLocalProvider(
        LocalSctvExtraColors provides extraColors,
    ) {
        MaterialExpressiveTheme(
            colorScheme = colorScheme,
            motionScheme = MotionScheme.expressive(),
            shapes = SctvShapes,
            typography = SctvTypography,
            content = content,
        )
    }
}
