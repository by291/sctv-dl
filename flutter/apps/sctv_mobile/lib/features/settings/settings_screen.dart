import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

import '../../app/providers.dart';

/// Level-2 application settings screen (`设置`) with platform-adapted grouped
/// sections (iOS inset-grouped cards vs Android M3 clean cards).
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

  Future<void> _selectThemeMode(ThemePreference current) async {
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final selected = await _showOptionPicker<ThemePreference>(
      context: context,
      title: '主题模式',
      currentValue: current,
      options: const <_PickerOption<ThemePreference>>[
        _PickerOption(value: ThemePreference.system, label: '跟随系统'),
        _PickerOption(value: ThemePreference.light, label: '浅色'),
        _PickerOption(value: ThemePreference.dark, label: '深色'),
      ],
    );
    if (!mounted || selected == null) {
      return;
    }
    await prefsRepo.setThemeMode(selected);
  }

  Future<void> _selectPlaybackSpeed(double current) async {
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final selected = await _showOptionPicker<double>(
      context: context,
      title: '默认倍速',
      currentValue: current,
      options: _speedOptions
          .map(
            (speed) => _PickerOption<double>(
              value: speed,
              label: _formatSpeed(speed),
            ),
          )
          .toList(growable: false),
    );
    if (!mounted || selected == null) {
      return;
    }
    await prefsRepo.setDefaultPlaybackSpeed(selected);
  }

  Future<void> _selectDownloadQuality(DownloadQuality current) async {
    final prefsRepo = ref.read(preferencesRepositoryProvider);
    final selected = await _showOptionPicker<DownloadQuality>(
      context: context,
      title: '默认下载画质',
      currentValue: current,
      options: const <_PickerOption<DownloadQuality>>[
        _PickerOption(value: DownloadQuality.original, label: '原画优先'),
        _PickerOption(value: DownloadQuality.standard, label: '标清优先'),
      ],
    );
    if (!mounted || selected == null) {
      return;
    }
    await prefsRepo.setDefaultDownloadQuality(selected);
  }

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
              padding: EdgeInsets.fromLTRB(16, 8, 16, bottomClearance),
              children: <Widget>[
                _SettingsSectionGroup(
                  title: '外观',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    _SettingsValueTile(
                      title: '主题模式',
                      value: _themeModeLabel(preferences.themeMode),
                      isCupertino: isCupertino,
                      onTap: () => unawaited(
                        _selectThemeMode(preferences.themeMode),
                      ),
                    ),
                    // Wallpaper dynamic theming is strictly Android 12+ only.
                    if (!isCupertino)
                      _SettingsSwitchTile(
                        switchKey: const ValueKey<String>(
                          'settings-dynamic-color-switch',
                        ),
                        title: '跟随壁纸动态取色',
                        subtitle: '启用 Material You 动态主题配色',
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
                    _SettingsSwitchTile(
                      switchKey: const ValueKey<String>(
                        'settings-auto-play-switch',
                      ),
                      title: '自动播放',
                      subtitle: '打开或切换视频时自动开始播放',
                      value: preferences.autoPlay,
                      onChanged: (value) =>
                          unawaited(prefsRepo.setAutoPlay(value)),
                    ),
                    _SettingsSwitchTile(
                      switchKey: const ValueKey<String>(
                        'settings-auto-play-next-switch',
                      ),
                      title: '自动连播',
                      subtitle: '当前视频结束后自动播放下一条',
                      value: preferences.autoPlayNext,
                      onChanged: (value) =>
                          unawaited(prefsRepo.setAutoPlayNext(value)),
                    ),
                    _SettingsValueTile(
                      title: '默认倍速',
                      value: _formatSpeed(preferences.defaultPlaybackSpeed),
                      isCupertino: isCupertino,
                      onTap: () => unawaited(
                        _selectPlaybackSpeed(preferences.defaultPlaybackSpeed),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _SettingsSectionGroup(
                  title: '下载偏好',
                  isCupertino: isCupertino,
                  children: <Widget>[
                    _SettingsValueTile(
                      title: '默认下载画质',
                      value: _downloadQualityLabel(
                        preferences.defaultDownloadQuality,
                      ),
                      isCupertino: isCupertino,
                      onTap: () => unawaited(
                        _selectDownloadQuality(
                          preferences.defaultDownloadQuality,
                        ),
                      ),
                    ),
                    _SettingsSwitchTile(
                      switchKey: const ValueKey<String>(
                        'settings-wifi-only-switch',
                      ),
                      title: '仅 Wi-Fi 下载',
                      subtitle: '移动网络下等待连接 Wi-Fi 后再下载',
                      value: preferences.wifiOnlyDownloads,
                      onChanged: (value) =>
                          unawaited(prefsRepo.setWifiOnlyDownloads(value)),
                    ),
                    _SettingsInfoTile(
                      title: '存储位置',
                      value: isCupertino
                          ? '文件 App → 四川观察 → SCTV'
                          : 'Movies/SCTV',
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
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final radius = BorderRadius.circular(isCupertino ? 12 : 16);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(
            left: isCupertino ? 14 : 4,
            bottom: 8,
          ),
          child: Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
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

class _SettingsValueTile extends StatelessWidget {
  const _SettingsValueTile({
    required this.title,
    required this.value,
    required this.isCupertino,
    required this.onTap,
  });

  final String title;
  final String value;
  final bool isCupertino;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AdaptivePressCard(
      onTap: onTap,
      borderRadius: BorderRadius.zero,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            isCupertino
                ? CupertinoIcons.chevron_right
                : Icons.chevron_right_rounded,
            size: 18,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ],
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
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
          AdaptiveSwitch(
            key: switchKey,
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _SettingsInfoTile extends StatelessWidget {
  const _SettingsInfoTile({
    required this.title,
    required this.value,
  });

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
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

final class _PickerOption<T> {
  const _PickerOption({
    required this.value,
    required this.label,
  });

  final T value;
  final String label;
}

Future<T?> _showOptionPicker<T>({
  required BuildContext context,
  required String title,
  required T currentValue,
  required List<_PickerOption<T>> options,
}) {
  if (isCupertinoPlatform(context)) {
    return showCupertinoModalPopup<T>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(title),
        actions: options
            .map(
              (option) => CupertinoActionSheetAction(
                isDefaultAction: option.value == currentValue,
                onPressed: () => Navigator.of(sheetContext).pop(option.value),
                child: Text(option.label),
              ),
            )
            .toList(growable: false),
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: const Text('取消'),
        ),
      ),
    );
  }

  final colorScheme = Theme.of(context).colorScheme;
  return showAdaptiveModalSheet<T>(
    context,
    title: title,
    builder: (sheetContext) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 12),
      children: options
          .map(
            (option) => ListTile(
              title: Text(
                option.label,
                style: TextStyle(
                  fontWeight: option.value == currentValue
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: option.value == currentValue
                      ? colorScheme.primary
                      : colorScheme.onSurface,
                ),
              ),
              trailing: option.value == currentValue
                  ? Icon(Icons.check_rounded, color: colorScheme.primary)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(option.value),
            ),
          )
          .toList(growable: false),
    ),
  );
}

String _themeModeLabel(ThemePreference preference) => switch (preference) {
      ThemePreference.system => '跟随系统',
      ThemePreference.light => '浅色',
      ThemePreference.dark => '深色',
    };

String _downloadQualityLabel(DownloadQuality quality) => switch (quality) {
      DownloadQuality.original => '原画优先',
      DownloadQuality.standard => '标清优先',
    };

String _formatSpeed(double speed) {
  final rounded = speed.toStringAsFixed(2);
  if (rounded.endsWith('0')) {
    return '${speed.toStringAsFixed(1)}x';
  }
  return '${rounded}x';
}
