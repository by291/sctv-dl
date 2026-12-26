package com.sctv.dl.feature.settings

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.DeleteSweep
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sctv.dl.core.media.download.MediaStoreVideoPublisher
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.SUPPORTED_PLAYBACK_SPEEDS
import com.sctv.dl.core.model.ThemeMode
import com.sctv.dl.core.model.formatPlaybackSpeed
import com.sctv.dl.core.ui.component.SctvCard
import com.sctv.dl.core.ui.component.SctvTopAppBar
import com.sctv.dl.core.ui.component.SectionHeader

/**
 * Grouped Material 3 settings screen built on [SctvTopAppBar], [SctvCard], and Material 3
 * [ListItem] rows.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SettingsScreen(onBack: () -> Unit, modifier: Modifier = Modifier, viewModel: SettingsViewModel = hiltViewModel()) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val prefs = uiState.preferences
    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(viewModel) {
        viewModel.snackbarMessages.collect { message ->
            snackbarHostState.showSnackbar(message)
        }
    }

    Scaffold(
        modifier = modifier.fillMaxSize(),
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
        topBar = { SctvTopAppBar(title = "设置", onBack = onBack) }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentAlignment = Alignment.TopCenter
        ) {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .widthIn(max = 720.dp),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp)
            ) {
                item(key = "appearance") {
                    SettingsSection(title = "外观与配色") {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text(
                                text = "外观主题",
                                style = MaterialTheme.typography.titleSmall.copy(
                                    fontWeight = FontWeight.SemiBold
                                ),
                                color = MaterialTheme.colorScheme.onSurface
                            )

                            val themeOptions = listOf(
                                ThemeMode.SYSTEM to "跟随系统",
                                ThemeMode.LIGHT to "浅色",
                                ThemeMode.DARK to "深色"
                            )
                            SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                                themeOptions.forEachIndexed { index, (mode, label) ->
                                    SegmentedButton(
                                        selected = prefs.themeMode == mode,
                                        onClick = { viewModel.setThemeMode(mode) },
                                        shape = SegmentedButtonDefaults.itemShape(
                                            index = index,
                                            count = themeOptions.size
                                        ),
                                        label = {
                                            Text(
                                                text = label,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                    )
                                }
                            }
                        }

                        SettingsDivider()

                        SettingsSwitchItem(
                            title = "Material You 动态取色",
                            subtitle = if (prefs.useDynamicColor) {
                                "当前：跟随壁纸动态取色"
                            } else {
                                "当前：川台绯红（默认）"
                            },
                            checked = prefs.useDynamicColor,
                            onCheckedChange = viewModel::setUseDynamicColor
                        )
                    }
                }

                item(key = "playback") {
                    SettingsSection(title = "播放偏好") {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text(
                                text = "默认倍速",
                                style = MaterialTheme.typography.titleSmall.copy(
                                    fontWeight = FontWeight.SemiBold
                                ),
                                color = MaterialTheme.colorScheme.onSurface
                            )

                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                SUPPORTED_PLAYBACK_SPEEDS.forEach { speed ->
                                    FilterChip(
                                        selected = prefs.defaultPlaybackSpeed == speed,
                                        onClick = { viewModel.setDefaultPlaybackSpeed(speed) },
                                        label = {
                                            Text(
                                                text = formatPlaybackSpeed(speed),
                                                style = MaterialTheme.typography.labelLarge.copy(
                                                    fontFeatureSettings = "tnum"
                                                )
                                            )
                                        }
                                    )
                                }
                            }
                        }

                        SettingsDivider()

                        SettingsSwitchItem(
                            title = "自动播放",
                            subtitle = "进入播放页或切换视频时自动开始播放",
                            checked = prefs.autoPlay,
                            onCheckedChange = viewModel::setAutoPlay
                        )

                        SettingsDivider()

                        SettingsSwitchItem(
                            title = "自动连播下一集",
                            subtitle = "当前分集播放完成后自动进入下一集",
                            checked = prefs.autoPlayNext,
                            onCheckedChange = viewModel::setAutoPlayNext
                        )
                    }
                }

                item(key = "downloads") {
                    SettingsSection(title = "下载偏好") {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text(
                                text = "默认下载画质",
                                style = MaterialTheme.typography.titleSmall.copy(
                                    fontWeight = FontWeight.SemiBold
                                ),
                                color = MaterialTheme.colorScheme.onSurface
                            )

                            val qualityOptions = listOf(
                                DownloadQuality.ORIGINAL to "原画优先",
                                DownloadQuality.STANDARD to "标清优先"
                            )
                            SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                                qualityOptions.forEachIndexed { index, (quality, label) ->
                                    SegmentedButton(
                                        selected = prefs.defaultDownloadQuality == quality,
                                        onClick = { viewModel.setDefaultDownloadQuality(quality) },
                                        shape = SegmentedButtonDefaults.itemShape(
                                            index = index,
                                            count = qualityOptions.size
                                        ),
                                        label = {
                                            Text(
                                                text = label,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                    )
                                }
                            }
                        }

                        SettingsDivider()

                        SettingsSwitchItem(
                            title = "仅 Wi-Fi 下载",
                            subtitle = "关闭时允许在移动网络下继续离线下载",
                            checked = prefs.wifiOnlyDownloads,
                            onCheckedChange = viewModel::setWifiOnlyDownloads
                        )

                        SettingsDivider()

                        ListItem(
                            supportingContent = {
                                Text(text = MediaStoreVideoPublisher.RELATIVE_DIRECTORY)
                            },
                            trailingContent = {
                                Icon(
                                    imageVector = Icons.Rounded.FolderOpen,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent)
                        ) {
                            Text(
                                text = "存储路径",
                                style = MaterialTheme.typography.titleSmall.copy(
                                    fontWeight = FontWeight.SemiBold
                                )
                            )
                        }
                    }
                }

                item(key = "cache") {
                    SettingsSection(title = "缓存管理") {
                        ListItem(
                            supportingContent = {
                                Text(text = "清空封面图缓存并强制重新拉取节目目录")
                            },
                            trailingContent = {
                                if (uiState.isClearingCache) {
                                    CircularProgressIndicator(
                                        modifier = Modifier.size(22.dp),
                                        strokeWidth = 2.dp
                                    )
                                } else {
                                    Icon(
                                        imageVector = Icons.Rounded.DeleteSweep,
                                        contentDescription = null,
                                        tint = MaterialTheme.colorScheme.primary
                                    )
                                }
                            },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                            modifier = Modifier.clickable(
                                enabled = !uiState.isClearingCache,
                                onClick = viewModel::clearCache
                            )
                        ) {
                            Text(
                                text = "清除图片与元数据缓存",
                                style = MaterialTheme.typography.titleSmall.copy(
                                    fontWeight = FontWeight.SemiBold
                                )
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SettingsSection(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionHeader(title = title)
        SctvCard(modifier = Modifier.fillMaxWidth()) {
            content()
        }
    }
}

@Composable
private fun SettingsSwitchItem(title: String, subtitle: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    ListItem(
        supportingContent = { Text(text = subtitle) },
        trailingContent = {
            Switch(checked = checked, onCheckedChange = null)
        },
        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
        modifier = Modifier.toggleable(
            value = checked,
            role = Role.Switch,
            onValueChange = onCheckedChange
        )
    ) {
        Text(
            text = title,
            style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold)
        )
    }
}

@Composable
private fun SettingsDivider() {
    HorizontalDivider(
        modifier = Modifier.padding(horizontal = 16.dp),
        color = MaterialTheme.colorScheme.outlineVariant
    )
}
