import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../sctv_playback_controller.dart';
import '../sctv_playback_state.dart';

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

/// Opens a dark cinema right-side drawer in landscape fullscreen for picking
/// playback speed without blinding the viewer with a bright portrait sheet.
Future<void> showFullscreenSpeedDrawer(BuildContext context) {
  return _showFullscreenRightDrawer(
    context,
    title: '倍速',
    barrierLabel: '关闭倍速选择',
    contentBuilder: (dialogContext) => _FullscreenSpeedDrawerList(
      onSelected: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

/// Opens a dark cinema right-side drawer in landscape fullscreen for switching
/// stream quality (`原画` / `标清`) while keeping most of the video visible.
Future<void> showFullscreenQualityDrawer(BuildContext context) {
  return _showFullscreenRightDrawer(
    context,
    title: '画质',
    barrierLabel: '关闭画质选择',
    contentBuilder: (dialogContext) => _FullscreenQualityDrawerList(
      onSelected: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

Future<void> _showFullscreenRightDrawer(
  BuildContext context, {
  required String title,
  required String barrierLabel,
  required WidgetBuilder contentBuilder,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (dialogContext, _, _) {
      return Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: const Color(0xEE12151E),
          child: SafeArea(
            left: false,
            child: SizedBox(
              width: 224,
              height: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
                    child: Row(
                      children: <Widget>[
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          color: Colors.white70,
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Colors.white12),
                  Expanded(child: contentBuilder(dialogContext)),
                ],
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      final offset = Tween<Offset>(
        begin: const Offset(1.0, 0.0),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
      );
      return SlideTransition(position: offset, child: child);
    },
  );
}

class _FullscreenSpeedDrawerList extends ConsumerWidget {
  const _FullscreenSpeedDrawerList({required this.onSelected});

  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch only speed so open drawers never rebuild on playback position ticks.
    final currentSpeed = ref.watch(
      sctvPlaybackControllerProvider.select((s) => s.speed),
    );
    final controller = ref.read(sctvPlaybackControllerProvider.notifier);

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      children: <Widget>[
        for (final speed in sctvPlaybackSpeeds)
          _FullscreenDrawerOptionTile(
            label: '${_formatPlaybackSpeed(speed)}x',
            selected: (currentSpeed - speed).abs() < 0.01,
            enabled: true,
            onTap: () {
              unawaited(controller.setSpeed(speed));
              onSelected();
            },
          ),
      ],
    );
  }
}

class _FullscreenQualityDrawerList extends ConsumerWidget {
  const _FullscreenQualityDrawerList({required this.onSelected});

  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Select only quality and source-availability fields so open drawers ignore
    // playback position and buffer ticks.
    final qualityState = ref.watch(
      sctvPlaybackControllerProvider.select(
        (s) => (
          activeQuality: s.activeQuality,
          isPlayingOfflineFile: s.isPlayingOfflineFile,
          hasOriginalUrl: s.currentItem?.videoUrl?.isNotEmpty ?? false,
          hasStandardUrl: s.currentItem?.standardVideoUrl?.isNotEmpty ?? false,
        ),
      ),
    );
    final controller = ref.read(sctvPlaybackControllerProvider.notifier);

    final canOriginal = qualityState.hasOriginalUrl ||
        (qualityState.isPlayingOfflineFile &&
            qualityState.activeQuality == DownloadQuality.original);
    final canStandard = qualityState.hasStandardUrl ||
        (qualityState.isPlayingOfflineFile &&
            qualityState.activeQuality == DownloadQuality.standard);

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      children: <Widget>[
        _FullscreenDrawerOptionTile(
          label: qualityState.isPlayingOfflineFile &&
                  qualityState.activeQuality == DownloadQuality.original
              ? '原画 · 已离线'
              : '原画',
          selected: qualityState.activeQuality == DownloadQuality.original,
          enabled: canOriginal,
          onTap: () {
            unawaited(controller.switchQuality(DownloadQuality.original));
            onSelected();
          },
        ),
        _FullscreenDrawerOptionTile(
          label: qualityState.isPlayingOfflineFile &&
                  qualityState.activeQuality == DownloadQuality.standard
              ? '标清 · 已离线'
              : '标清',
          selected: qualityState.activeQuality == DownloadQuality.standard,
          enabled: canStandard,
          onTap: () {
            unawaited(controller.switchQuality(DownloadQuality.standard));
            onSelected();
          },
        ),
      ],
    );
  }
}

class _FullscreenDrawerOptionTile extends StatelessWidget {
  const _FullscreenDrawerOptionTile({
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
    final foregroundColor = !enabled
        ? Colors.white30
        : selected
            ? SctvColors.darkPrimary
            : Colors.white;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: selected
            ? SctvColors.darkPrimary.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: foregroundColor,
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: SctvColors.darkPrimary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatPlaybackSpeed(double speed) {
  if (speed == speed.roundToDouble()) {
    return speed.toStringAsFixed(1);
  }
  return speed.toString();
}

class _PlaybackSettingsSheetBody extends ConsumerWidget {
  const _PlaybackSettingsSheetBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Scope subscriptions to settings-only fields so an open playback settings
    // sheet never rebuilds on playback position or buffer ticks.
    final settings = ref.watch(
      sctvPlaybackControllerProvider.select(
        (s) => (
          autoPlay: s.autoPlay,
          autoPlayNext: s.autoPlayNext,
          activeQuality: s.activeQuality,
          isPlayingOfflineFile: s.isPlayingOfflineFile,
          speed: s.speed,
          hasOriginalUrl: s.currentItem?.videoUrl?.isNotEmpty ?? false,
          hasStandardUrl: s.currentItem?.standardVideoUrl?.isNotEmpty ?? false,
        ),
      ),
    );
    final controller = ref.read(sctvPlaybackControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final extraColors = SctvExtraColors.of(context);

    final canOriginal = settings.hasOriginalUrl ||
        (settings.isPlayingOfflineFile &&
            settings.activeQuality == DownloadQuality.original);
    final canStandard = settings.hasStandardUrl ||
        (settings.isPlayingOfflineFile &&
            settings.activeQuality == DownloadQuality.standard);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _SwitchRow(
            label: '自动播放',
            subtitle: '打开或切换视频时立即开始播放',
            value: settings.autoPlay,
            onChanged: (value) => unawaited(controller.setAutoPlay(value)),
          ),
          Divider(height: 1, color: extraColors.dividerHairline),
          _SwitchRow(
            label: '自动连播',
            subtitle: '播完当前视频后自动播放下一集',
            value: settings.autoPlayNext,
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
                label: settings.isPlayingOfflineFile &&
                        settings.activeQuality == DownloadQuality.original
                    ? '原画 · 已离线'
                    : '原画',
                selected: settings.activeQuality == DownloadQuality.original,
                enabled: canOriginal,
                onTap: () =>
                    unawaited(controller.switchQuality(DownloadQuality.original)),
              ),
              _OptionPill(
                label: settings.isPlayingOfflineFile &&
                        settings.activeQuality == DownloadQuality.standard
                    ? '标清 · 已离线'
                    : '标清',
                selected: settings.activeQuality == DownloadQuality.standard,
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
                  label: '${_formatPlaybackSpeed(speed)}x',
                  selected: (settings.speed - speed).abs() < 0.01,
                  enabled: true,
                  onTap: () => unawaited(controller.setSpeed(speed)),
                ),
            ],
          ),
        ],
      ),
    );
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
          Switch.adaptive(value: value, onChanged: onChanged),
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
