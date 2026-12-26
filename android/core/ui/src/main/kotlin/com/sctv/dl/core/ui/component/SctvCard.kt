package com.sctv.dl.core.ui.component

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.ui.motion.pressScale
import com.sctv.dl.core.ui.theme.SctvTheme

/**
 * Standard bordered surface card used consistently across Bookmarks, History, Downloads,
 * Settings, and Watch sections.
 */
@Composable
fun SctvCard(
    modifier: Modifier = Modifier,
    shape: Shape = MaterialTheme.shapes.large,
    containerColor: Color = MaterialTheme.colorScheme.surfaceContainer,
    borderColor: Color = SctvTheme.extraColors.borderSubtle,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val border = BorderStroke(1.dp, borderColor)

    if (onClick != null) {
        val interactionSource = remember { MutableInteractionSource() }
        Surface(
            onClick = onClick,
            interactionSource = interactionSource,
            shape = shape,
            color = containerColor,
            border = border,
            modifier = modifier.pressScale(interactionSource),
        ) {
            Column(content = content)
        }
    } else {
        Surface(
            shape = shape,
            color = containerColor,
            border = border,
            modifier = modifier,
        ) {
            Column(content = content)
        }
    }
}
