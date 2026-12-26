import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/app/providers.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import 'widgets/settings_tiles.dart';

/// Level-2 application settings screen (`设置`) with platform-adapted grouped
/// sections and direct inline controls (one-tap theme, speed pills, and
/// download quality segments on both iOS and Android).
class SettingsScreen extends ConsumerStatefulWidget {
  /// Creates a [SettingsScreen].
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isClearingCache = false;

  Future<void> _clearCaches() async {
    if (_isClearingCache) {
      return;
    }

    setState(() => _isClearingCache = true);
    try {
      ref.read(programmeRepositoryProvider).clearCache();
      await ref.read(imageCacheManagerProvider).emptyCache();
      if (mounted) {
        showAdaptiveFeedback(context, message: '已清除图片与元数据缓存');
      }
    } catch (_) {
      if (mounted) {
        showAdaptiveFeedback(context, message: '缓存清除失败，请重试');
      }
    } finally {
      if (mounted) {
        setState(() => _isClearingCache = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallbackPrefs = ref.read(preferencesRepositoryProvider).current;
    final preferences = ref.watch(
      userPreferencesProvider.select((async) => async.value ?? fallbackPrefs),
    );
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final isCupertino = isCupertinoPlatform(context);
    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;

    return Scaffold(
      body: Column(
        children: <Widget>[
          AdaptiveTopBar(
            title: '设置',
            showBackButton: true,
            onBack: () {
              if (context.canPop()) {
                context.pop();
              }
            },
          ),
          Expanded(
            child: ListView(
              physics: adaptiveScrollPhysics(context),
              padding: EdgeInsets.fromLTRB(12, 8, 12, bottomClearance),
              children: <Widget>[
                SettingsSectionGroup(
                  title: '外观',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    SettingsSegmentedTile<ThemePreference>(
                      title: '主题模式',
                      value: preferences.themeMode,
                      segments: const <ThemePreference, String>{
                        ThemePreference.system: '跟随系统',
                        ThemePreference.light: '浅色',
                        ThemePreference.dark: '深色',
                      },
                      onChanged: (mode) =>
                          unawaited(prefsRepo.setThemeMode(mode)),
                    ),
                    // Wallpaper dynamic theming is strictly Android 12+ only.
                    if (!isCupertino)
                      SettingsSwitchTile(
                        switchKey: const ValueKey<String>(
                          'settings-dynamic-color-switch',
                        ),
                        title: '跟随壁纸动态取色',
                        subtitle: preferences.useDynamicColor
                            ? '当前：跟随系统壁纸（Material You）'
                            : '当前：川台绯红（默认）',
                        value: preferences.useDynamicColor,
                        onChanged: (value) =>
                            unawaited(prefsRepo.setUseDynamicColor(value)),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                SettingsSectionGroup(
                  title: '播放偏好',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    SettingsSpeedPillsTile(
                      title: '默认倍速',
                      selectedSpeed: preferences.defaultPlaybackSpeed,
                      onSelected: (speed) =>
                          unawaited(prefsRepo.setDefaultPlaybackSpeed(speed)),
                    ),
                    SettingsSwitchTile(
                      switchKey: const ValueKey<String>(
                        'settings-auto-play-switch',
                      ),
                      title: '自动播放',
                      subtitle: '进入播放页或切换视频时自动开始播放',
                      value: preferences.autoPlay,
                      onChanged: (value) =>
                          unawaited(prefsRepo.setAutoPlay(value)),
                    ),
                    SettingsSwitchTile(
                      switchKey: const ValueKey<String>(
                        'settings-auto-play-next-switch',
                      ),
                      title: '自动连播',
                      subtitle: '当前分集播放完成后自动进入下一集',
                      value: preferences.autoPlayNext,
                      onChanged: (value) =>
                          unawaited(prefsRepo.setAutoPlayNext(value)),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SettingsSectionGroup(
                  title: '下载偏好',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    SettingsSegmentedTile<DownloadQuality>(
                      title: '默认下载画质',
                      value: preferences.defaultDownloadQuality,
                      segments: const <DownloadQuality, String>{
                        DownloadQuality.original: '原画优先',
                        DownloadQuality.standard: '标清优先',
                      },
                      onChanged: (quality) => unawaited(
                        prefsRepo.setDefaultDownloadQuality(quality),
                      ),
                    ),
                    SettingsSwitchTile(
                      switchKey: const ValueKey<String>(
                        'settings-wifi-only-switch',
                      ),
                      title: '仅 Wi-Fi 下载',
                      subtitle: '关闭时允许在移动网络下继续离线下载',
                      value: preferences.wifiOnlyDownloads,
                      onChanged: (value) =>
                          unawaited(prefsRepo.setWifiOnlyDownloads(value)),
                    ),
                    SettingsInfoTile(
                      title: '存储位置',
                      value: isCupertino
                          ? '文件 App → 观察四川 → SCTV'
                          : 'Movies/SCTV',
                      isCupertino: isCupertino,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SettingsSectionGroup(
                  title: '缓存',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    SettingsActionTile(
                      title: '清除图片与元数据缓存',
                      subtitle: '不会删除已下载的视频、收藏或观看历史',
                      isBusy: _isClearingCache,
                      onTap: () => unawaited(_clearCaches()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
