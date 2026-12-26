import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../../app/providers.dart';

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
  static const List<double> _speedOptions = <double>[
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
  ];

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
    final preferences =
        ref.watch(userPreferencesProvider).value ?? UserPreferences.defaults;
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final isCupertino = isCupertinoPlatform(context);
    final bottomClearance = MediaQuery.paddingOf(context).bottom + 24;

    return Scaffold(
      body: Column(
        children: <Widget>[
          _SettingsTopBar(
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
                _SettingsSectionGroup(
                  title: '外观',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    _SettingsSegmentedTile<ThemePreference>(
                      title: '主题模式',
                      isCupertino: isCupertino,
                      value: preferences.themeMode,
                      options: const <_SegmentOption<ThemePreference>>[
                        _SegmentOption(
                          value: ThemePreference.system,
                          label: '跟随系统',
                        ),
                        _SegmentOption(
                          value: ThemePreference.light,
                          label: '浅色',
                        ),
                        _SegmentOption(
                          value: ThemePreference.dark,
                          label: '深色',
                        ),
                      ],
                      onChanged: (mode) =>
                          unawaited(prefsRepo.setThemeMode(mode)),
                    ),
                    // Wallpaper dynamic theming is strictly Android 12+ only.
                    if (!isCupertino)
                      _SettingsSwitchTile(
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
                _SettingsSectionGroup(
                  title: '播放偏好',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    _SettingsSpeedPillsTile(
                      title: '默认倍速',
                      selectedSpeed: preferences.defaultPlaybackSpeed,
                      speedOptions: _speedOptions,
                      onSelected: (speed) => unawaited(
                        prefsRepo.setDefaultPlaybackSpeed(speed),
                      ),
                    ),
                    _SettingsSwitchTile(
                      switchKey: const ValueKey<String>(
                        'settings-auto-play-switch',
                      ),
                      title: '自动播放',
                      subtitle: '进入播放页或切换视频时自动开始播放',
                      value: preferences.autoPlay,
                      onChanged: (value) =>
                          unawaited(prefsRepo.setAutoPlay(value)),
                    ),
                    _SettingsSwitchTile(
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
                _SettingsSectionGroup(
                  title: '下载偏好',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    _SettingsSegmentedTile<DownloadQuality>(
                      title: '默认下载画质',
                      isCupertino: isCupertino,
                      value: preferences.defaultDownloadQuality,
                      options: const <_SegmentOption<DownloadQuality>>[
                        _SegmentOption(
                          value: DownloadQuality.original,
                          label: '原画优先',
                        ),
                        _SegmentOption(
                          value: DownloadQuality.standard,
                          label: '标清优先',
                        ),
                      ],
                      onChanged: (quality) => unawaited(
                        prefsRepo.setDefaultDownloadQuality(quality),
                      ),
                    ),
                    _SettingsSwitchTile(
                      switchKey: const ValueKey<String>(
                        'settings-wifi-only-switch',
                      ),
                      title: '仅 Wi-Fi 下载',
                      subtitle: '关闭时允许在移动网络下继续离线下载',
                      value: preferences.wifiOnlyDownloads,
                      onChanged: (value) =>
                          unawaited(prefsRepo.setWifiOnlyDownloads(value)),
                    ),
                    _SettingsInfoTile(
                      title: '存储位置',
                      value: isCupertino
                          ? '文件 App → 观察四川 → SCTV'
                          : 'Movies/SCTV',
                      isCupertino: isCupertino,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _SettingsSectionGroup(
                  title: '缓存',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    _SettingsActionTile(
                      title: '清除图片与元数据缓存',
                      subtitle: '不会删除已下载的视频、收藏或观看历史',
                      isBusy: _isClearingCache,
                      isCupertino: isCupertino,
                      onTap: _clearCaches,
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

class _SettingsTopBar extends StatelessWidget {
  const _SettingsTopBar({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCupertino = isCupertinoPlatform(context);

    return SafeArea(
      top: true,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
        child: Row(
          children: <Widget>[
            if (isCupertino)
              Semantics(
                button: true,
                label: '返回',
                child: CupertinoButton(
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(40, 40),
                  onPressed: onBack,
                  child: Icon(
                    CupertinoIcons.back,
                    color: colorScheme.onSurface,
                  ),
                ),
              )
            else
              IconButton(
                tooltip: '返回',
                onPressed: onBack,
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: colorScheme.onSurface,
                ),
              ),
            const SizedBox(width: 2),
            Text(
              '设置',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSectionGroup extends StatelessWidget {
  const _SettingsSectionGroup({
    required this.title,
    required this.isCupertino,
    required this.children,
  });

  final String title;
  final bool isCupertino;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extraColors = SctvExtraColors.of(context);
    final radius = BorderRadius.circular(isCupertino ? 12 : 16);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(
            left: isCupertino ? 12 : 4,
            bottom: 10,
          ),
          child: isCupertino
              ? Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : SctvSectionHeader(title: title),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: radius,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Column(
              children: <Widget>[
                for (var i = 0; i < children.length; i++) ...<Widget>[
                  children[i],
                  if (i < children.length - 1)
                    Divider(
                      height: 1,
                      thickness: 0.75,
                      indent: 16,
                      endIndent: isCupertino ? 0 : 16,
                      color: extraColors.dividerHairline,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

final class _SegmentOption<T> {
  const _SegmentOption({
    required this.value,
    required this.label,
  });

  final T value;
  final String label;
}

class _SettingsSegmentedTile<T extends Object> extends StatelessWidget {
  const _SettingsSegmentedTile({
    required this.title,
    required this.isCupertino,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final bool isCupertino;
  final T value;
  final List<_SegmentOption<T>> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: isCupertino
                ? CupertinoSlidingSegmentedControl<T>(
                    groupValue: value,
                    onValueChanged: (selected) {
                      if (selected != null) {
                        onChanged(selected);
                      }
                    },
                    children: <T, Widget>{
                      for (final option in options)
                        option.value: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(option.label),
                        ),
                    },
                  )
                : SegmentedButton<T>(
                    showSelectedIcon: true,
                    segments: options
                        .map(
                          (option) => ButtonSegment<T>(
                            value: option.value,
                            label: Text(option.label),
                          ),
                        )
                        .toList(growable: false),
                    selected: <T>{value},
                    onSelectionChanged: (selection) {
                      if (selection.isNotEmpty) {
                        onChanged(selection.first);
                      }
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SettingsSpeedPillsTile extends StatelessWidget {
  const _SettingsSpeedPillsTile({
    required this.title,
    required this.selectedSpeed,
    required this.speedOptions,
    required this.onSelected,
  });

  final String title;
  final double selectedSpeed;
  final List<double> speedOptions;
  final ValueChanged<double> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              for (var i = 0; i < speedOptions.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _SpeedPillButton(
                    label: _formatSpeed(speedOptions[i]),
                    selected: (speedOptions[i] - selectedSpeed).abs() < 0.01,
                    onTap: () => onSelected(speedOptions[i]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SpeedPillButton extends StatelessWidget {
  const _SpeedPillButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AdaptivePressCard(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      color: selected ? colorScheme.secondaryContainer : Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? Colors.transparent
                : colorScheme.outlineVariant,
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? colorScheme.onSecondaryContainer
                    : colorScheme.onSurface,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    required this.switchKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Key switchKey;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch.adaptive(
              key: switchKey,
              value: value,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsInfoTile extends StatelessWidget {
  const _SettingsInfoTile({
    required this.title,
    required this.value,
    required this.isCupertino,
  });

  final String title;
  final String value;
  final bool isCupertino;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Icon(
            isCupertino ? CupertinoIcons.folder : Icons.folder_outlined,
            size: 20,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  const _SettingsActionTile({
    required this.title,
    required this.subtitle,
    required this.isBusy,
    required this.isCupertino,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isBusy;
  final bool isCupertino;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AdaptivePressCard(
      onTap: isBusy ? null : onTap,
      borderRadius: BorderRadius.zero,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (isBusy) ...<Widget>[
            const SizedBox(width: 12),
            isCupertino
                ? const CupertinoActivityIndicator(radius: 9)
                : const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
          ],
        ],
      ),
    );
  }
}

String _formatSpeed(double speed) {
  final rounded = speed.toStringAsFixed(2);
  if (rounded.endsWith('0')) {
    return '${speed.toStringAsFixed(1)}x';
  }
  return '${rounded}x';
}
