package com.sctv.dl.core.designsystem.component

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.SubcomposeAsyncImage
import coil3.request.ImageRequest
import coil3.request.crossfade
import com.sctv.dl.core.designsystem.theme.studioPosterPalette

/**
 * Resilient media cover frame powered by Coil 3 [SubcomposeAsyncImage].
 *
 * Displays a smooth shimmer placeholder while loading and degrades to a
 * deterministic studio-gradient poster card (showing monogram + title) when
 * [url] is blank or fails to load (for example, upstream HTTP 404).
 */
@Composable
fun PosterImage(
    url: String?,
    title: String,
    seedKey: String,
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 12.dp,
    aspectRatio: Float? = 16f / 9f,
) {
    val shape = RoundedCornerShape(cornerRadius)
    val frameModifier = modifier
        .let { base -> if (aspectRatio != null) base.aspectRatio(aspectRatio) else base }
        .clip(shape)
        .background(MaterialTheme.colorScheme.surfaceContainerHigh)

    val normalizedUrl = url?.trim()?.takeIf { it.isNotEmpty() }

    Box(modifier = frameModifier) {
        if (normalizedUrl == null) {
            PosterFallback(
                title = title,
                seedKey = seedKey,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            val context = LocalContext.current
            val imageRequest = remember(context, normalizedUrl) {
                ImageRequest.Builder(context)
                    .data(normalizedUrl)
                    .crossfade(true)
                    .build()
            }

            SubcomposeAsyncImage(
                model = imageRequest,
                contentDescription = title,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
                loading = {
                    ShimmerBox(
                        modifier = Modifier.fillMaxSize(),
                        cornerRadius = 0.dp,
                    )
                },
                error = {
                    PosterFallback(
                        title = title,
                        seedKey = seedKey,
                        modifier = Modifier.fillMaxSize(),
                    )
                },
            )
        }
    }
}

@Composable
private fun PosterFallback(
    title: String,
    seedKey: String,
    modifier: Modifier = Modifier,
) {
    val palette = remember(seedKey) { studioPosterPalette(seedKey) }
    val monogram = remember(title) { extractTitleMonogram(title) }

    BoxWithConstraints(
        modifier = modifier
            .background(
                brush = Brush.linearGradient(
                    0f to palette.startColor,
                    0.52f to palette.midColor,
                    1f to palette.endColor,
                ),
            )
            // Expose a single accessible image node so decorative watermarks are not read separately.
            .clearAndSetSemantics {
                contentDescription = title
                role = Role.Image
            },
    ) {
        val isCompactTile = maxWidth < 120.dp || maxHeight < 76.dp

        // Ambient radial glow and subtle geometric broadcast ring echoing @sctv/web.
        Canvas(modifier = Modifier.fillMaxSize()) {
            val glowRadius = size.maxDimension * 0.56f
            val glowCenter = Offset(x = size.width * 0.88f, y = size.height * 0.14f)

            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(palette.glowColor, Color.Transparent),
                    center = glowCenter,
                    radius = glowRadius,
                ),
                radius = glowRadius,
                center = glowCenter,
            )

            val ringRadius = size.minDimension * 0.28f
            val ringCenter = Offset(x = size.width * 0.80f, y = size.height * 0.30f)

            drawCircle(
                color = Color.White.copy(alpha = 0.12f),
                radius = ringRadius,
                center = ringCenter,
                style = Stroke(width = 1.5.dp.toPx()),
            )
            drawCircle(
                color = Color.White.copy(alpha = 0.04f),
                radius = ringRadius * 0.72f,
                center = ringCenter,
            )
        }

        if (isCompactTile) {
            Box(
                modifier = Modifier
                    .align(Alignment.Center)
                    .size(maxHeight * 0.56f),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = monogram,
                    style = MaterialTheme.typography.titleMedium.copy(
                        color = Color.White.copy(alpha = 0.92f),
                        fontWeight = FontWeight.Bold,
                        shadow = Shadow(
                            color = Color.Black.copy(alpha = 0.35f),
                            offset = Offset(0f, 2f),
                            blurRadius = 8f,
                        ),
                    ),
                    maxLines = 1,
                )
            }
        } else {
            Text(
                text = "SCTV",
                style = MaterialTheme.typography.labelSmall.copy(
                    color = Color.White.copy(alpha = 0.56f),
                    fontWeight = FontWeight.SemiBold,
                    letterSpacing = 1.8.sp,
                ),
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .padding(horizontal = 14.dp, vertical = 10.dp),
            )

            if (monogram.isNotEmpty()) {
                Text(
                    text = monogram,
                    style = MaterialTheme.typography.headlineMedium.copy(
                        color = Color.White.copy(alpha = 0.16f),
                        fontWeight = FontWeight.Bold,
                    ),
                    maxLines = 1,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(horizontal = 14.dp, vertical = 8.dp),
                )
            }

            Text(
                text = title,
                style = MaterialTheme.typography.titleSmall.copy(
                    color = Color.White.copy(alpha = 0.94f),
                    fontWeight = FontWeight.SemiBold,
                    shadow = Shadow(
                        color = Color.Black.copy(alpha = 0.38f),
                        offset = Offset(0f, 2f),
                        blurRadius = 10f,
                    ),
                ),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .align(Alignment.BottomStart)
                    .padding(14.dp),
            )
        }
    }
}

private fun extractTitleMonogram(title: String): String {
    val meaningful = title.trim().filter { it.isLetterOrDigit() }
    return meaningful.take(1).uppercase()
}
