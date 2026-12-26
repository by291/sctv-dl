package com.sctv.dl.core.ui.component

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.ui.theme.SctvExtraColors

/**
 * Resolved visual presentation for a [DownloadStatus] badge shared across Watch, Episodes,
 * and Downloads screens.
 */
@Immutable
data class DownloadStatusStyle(
    val label: String,
    val contentColor: Color,
    val containerColor: Color,
)

/**
 * Maps a [DownloadStatus] to its canonical Chinese label and semantic color pair.
 */
fun DownloadStatus.toBadgeStyle(
    extraColors: SctvExtraColors,
    neutralContent: Color,
    neutralContainer: Color,
): DownloadStatusStyle = when (this) {
    DownloadStatus.QUEUED -> DownloadStatusStyle(
        label = "排队中",
        contentColor = extraColors.statusInfo,
        containerColor = extraColors.statusInfoContainer,
    )

    DownloadStatus.DOWNLOADING -> DownloadStatusStyle(
        label = "下载中",
        contentColor = extraColors.statusInfo,
        containerColor = extraColors.statusInfoContainer,
    )

    DownloadStatus.PAUSED -> DownloadStatusStyle(
        label = "已暂停",
        contentColor = extraColors.statusWarning,
        containerColor = extraColors.statusWarningContainer,
    )

    DownloadStatus.COMPLETED -> DownloadStatusStyle(
        label = "已下载",
        contentColor = extraColors.statusSuccess,
        containerColor = extraColors.statusSuccessContainer,
    )

    DownloadStatus.FAILED -> DownloadStatusStyle(
        label = "失败",
        contentColor = extraColors.statusDanger,
        containerColor = extraColors.statusDangerContainer,
    )

    DownloadStatus.CANCELED -> DownloadStatusStyle(
        label = "已取消",
        contentColor = neutralContent,
        containerColor = neutralContainer,
    )
}

/**
 * Compact semantic status pill used across Downloads, Watch episodes, Bookmarks, and Home cards.
 */
@Composable
fun StatusBadge(
    label: String,
    contentColor: Color,
    containerColor: Color,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    shape: Shape = CircleShape,
) {
    Surface(
        shape = shape,
        color = containerColor,
        modifier = modifier,
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            if (icon != null) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = contentColor,
                    modifier = Modifier.size(12.dp),
                )
            }
            Text(
                text = label,
                style = MaterialTheme.typography.labelSmall.copy(
                    fontWeight = FontWeight.SemiBold,
                    fontFeatureSettings = "tnum",
                ),
                color = contentColor,
                maxLines = 1,
            )
        }
    }
}
