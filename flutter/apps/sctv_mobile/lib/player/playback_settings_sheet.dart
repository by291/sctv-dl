import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_domain/sctv_domain.dart';
import 'package:sctv_ui/sctv_ui.dart';

import 'sctv_playback_controller.dart';
import 'sctv_playback_state.dart';

/// Opens the platform-adaptive in-player settings sheet containing:
/// - `自动播放`
/// - `自动连播`
/// - `画质` (`原画` / `标清`, noting offline local state when active)
/// - `倍速` (`0.75x`, `1.0x`, `1.25x`, `1.5x`, `2.0x`)
Future<void> showPlaybackSettingsSheet(BuildContext context) {
  return showAdaptiveModalSheet<void>(
    context,
    title: '播放设置',
    builder: (sheetContext) => const _PlaybackSettingsSheetBody(),
  );
}

class _PlaybackSettingsSheetBody extends ConsumerWidget {
  const _PlaybackSettingsSheetBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sctvPlaybackControllerProvider);
    final controller = ref.read(sctvPlaybackControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);
    final currentItem = state.currentItem;

    final canOriginal = (currentItem?.videoUrl?.isNotEmpty ?? false) ||
        (state.isPlayingOfflineFile &&
            state.activeQuality == DownloadQuality.original);
    final canStandard = (currentItem?.standardVideoUrl?.isNotEmpty ?? false) ||
        (state.isPlayingOfflineFile &&
            state.activeQuality == DownloadQuality.standard);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _SwitchRow(
            label: '自动播放',
            subtitle: '打开或切换视频时立即开始播放',
            value: state.autoPlay,
            onChanged: (value) => unawaited(controller.setAutoPlay(value)),
          ),
          Divider(height: 1, color: extraColors.dividerHairline),
          _SwitchRow(
            label: '自动连播',
            subtitle: '播完当前视频后自动播放下一集',
            value: state.autoPlayNext,
            onChanged: (value) => unawaited(controller.setAutoPlayNext(value)),
          ),
          const SizedBox(height: 20),
          Text(
            '画质',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              _OptionPill(
                label: state.isPlayingOfflineFile &&
                        state.activeQuality == DownloadQuality.original
                    ? '原画 · 已离线'
                    : '原画',
                selected: state.activeQuality == DownloadQuality.original,
                enabled: canOriginal,
                onTap: () =>
                    unawaited(controller.switchQuality(DownloadQuality.original)),
              ),
              _OptionPill(
                label: state.isPlayingOfflineFile &&
                        state.activeQuality == DownloadQuality.standard
                    ? '标清 · 已离线'
                    : '标清',
                selected: state.activeQuality == DownloadQuality.standard,
                enabled: canStandard,
                onTap: () =>
                    unawaited(controller.switchQuality(DownloadQuality.standard)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            '倍速',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              for (final speed in sctvPlaybackSpeeds)
                _OptionPill(
                  label: '${_formatSpeed(speed)}x',
                  selected: (state.speed - speed).abs() < 0.01,
                  enabled: true,
                  onTap: () => unawaited(controller.setSpeed(speed)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatSpeed(double speed) {
    if (speed == speed.roundToDouble()) {
      return speed.toStringAsFixed(1);
    }
    return speed.toString();
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          AdaptiveSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _OptionPill extends StatelessWidget {
  const _OptionPill({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final extraColors = SctvExtraColors.of(context);

    final backgroundColor = selected
        ? colorScheme.primary.withValues(alpha: 0.14)
        : extraColors.subtleSurface;
    final foregroundColor = !enabled
        ? colorScheme.onSurfaceVariant.withValues(alpha: 0.45)
        : selected
            ? colorScheme.primary
            : colorScheme.onSurface;
    final borderColor = selected
        ? colorScheme.primary.withValues(alpha: 0.65)
        : Colors.transparent;

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: foregroundColor,
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
