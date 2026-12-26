import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sctv_mobile/core/model/model.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../sctv_playback_state.dart';
import 'player_scrubber.dart';

/// Minimal portrait overlay rendered inside the 16:9 player viewport.
class PortraitPlayerOverlay extends StatelessWidget {
  /// Creates a [PortraitPlayerOverlay].
  const PortraitPlayerOverlay({
    super.key,
    required this.status,
    required this.isPipSupported,
    required this.isCupertino,
    required this.scrubValueMsNotifier,
    required this.onBack,
    required this.onEnterPip,
    required this.onOpenSettings,
    required this.onTogglePlayPause,
    required this.onScrubStart,
    required this.onScrubUpdate,
    required this.onScrubEnd,
    required this.onEnterFullscreen,
  });

  final SctvPlaybackStatus status;
  final bool isPipSupported;
  final bool isCupertino;
  final ValueNotifier<double?> scrubValueMsNotifier;
  final VoidCallback onBack;
  final VoidCallback onEnterPip;
  final VoidCallback onOpenSettings;
  final VoidCallback onTogglePlayPause;
  final ValueChanged<double> onScrubStart;
  final ValueChanged<double> onScrubUpdate;
  final ValueChanged<double> onScrubEnd;
  final VoidCallback onEnterFullscreen;

  @override
  Widget build(BuildContext context) {
    final topSafe = MediaQuery.paddingOf(context).top;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 76,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0xAA000000), Color(0x00000000)],
              ),
            ),
          ),
        ),
        const Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 68,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: <Color>[Color(0xC2000000), Color(0x00000000)],
              ),
            ),
          ),
        ),
        Positioned(
          top: topSafe > 0 ? topSafe + 4 : 6,
          left: 6,
          right: 6,
          child: Row(
            children: <Widget>[
              IconButton(
                key: const ValueKey<String>('player-back-button'),
                color: Colors.white,
                onPressed: onBack,
                icon: Icon(
                  isCupertino ? CupertinoIcons.back : Icons.arrow_back_rounded,
                  size: 22,
                ),
              ),
              const Spacer(),
              if (isPipSupported)
                IconButton(
                  key: const ValueKey<String>('player-pip-button'),
                  color: Colors.white,
                  tooltip: '画中画',
                  onPressed: onEnterPip,
                  icon: const Icon(
                    Icons.picture_in_picture_alt_rounded,
                    size: 20,
                  ),
                ),
              IconButton(
                key: const ValueKey<String>('player-settings-button'),
                color: Colors.white,
                tooltip: '播放设置',
                onPressed: onOpenSettings,
                icon: const Icon(Icons.more_vert_rounded, size: 21),
              ),
            ],
          ),
        ),
        Center(
          child: _CenterPlayButton(
            status: status,
            onPressed: onTogglePlayPause,
          ),
        ),
        Positioned(
          left: 12,
          right: 6,
          bottom: 4,
          child: Row(
            children: <Widget>[
              Expanded(
                child: PlayerScrubberRow(
                  scrubValueMsNotifier: scrubValueMsNotifier,
                  onScrubStart: onScrubStart,
                  onScrubUpdate: onScrubUpdate,
                  onScrubEnd: onScrubEnd,
                  boldTimestamps: true,
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                key: const ValueKey<String>('player-fullscreen-button'),
                borderRadius: BorderRadius.circular(16),
                onTap: onEnterFullscreen,
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(
                    Icons.fullscreen_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Immersive landscape fullscreen overlay with top actions (including PiP when
/// supported), center play/pause, timeline scrubber, and bottom drawer actions.
class LandscapePlayerOverlay extends StatelessWidget {
  /// Creates a [LandscapePlayerOverlay].
  const LandscapePlayerOverlay({
    super.key,
    required this.status,
    required this.title,
    required this.queueLength,
    required this.currentIndex,
    required this.hasNext,
    required this.autoPlayNext,
    required this.qualityBadgeLabel,
    required this.speed,
    required this.isPipSupported,
    required this.isCupertino,
    required this.scrubValueMsNotifier,
    required this.onBackToPortrait,
    required this.onEnterPip,
    required this.onDownloadCurrent,
    required this.onToggleLock,
    required this.onTogglePlayPause,
    required this.onNext,
    required this.onToggleAutoPlayNext,
    required this.onOpenQualityDrawer,
    required this.onOpenSpeedDrawer,
    required this.onOpenEpisodesDrawer,
    required this.onScrubStart,
    required this.onScrubUpdate,
    required this.onScrubEnd,
    required this.onExitFullscreen,
  });

  final SctvPlaybackStatus status;
  final String title;
  final int queueLength;
  final int currentIndex;
  final bool hasNext;
  final bool autoPlayNext;
  final String qualityBadgeLabel;
  final double speed;
  final bool isPipSupported;
  final bool isCupertino;
  final ValueNotifier<double?> scrubValueMsNotifier;
  final VoidCallback onBackToPortrait;
  final VoidCallback onEnterPip;
  final VoidCallback? onDownloadCurrent;
  final VoidCallback onToggleLock;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onNext;
  final VoidCallback onToggleAutoPlayNext;
  final VoidCallback onOpenQualityDrawer;
  final VoidCallback onOpenSpeedDrawer;
  final VoidCallback? onOpenEpisodesDrawer;
  final ValueChanged<double> onScrubStart;
  final ValueChanged<double> onScrubUpdate;
  final ValueChanged<double> onScrubEnd;
  final VoidCallback onExitFullscreen;

  @override
  Widget build(BuildContext context) {
    final indexBadge = queueLength > 0 && currentIndex >= 0
        ? '${currentIndex + 1}/$queueLength'
        : '';

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 82,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0xC2000000), Color(0x00000000)],
              ),
            ),
          ),
        ),
        const Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 92,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: <Color>[Color(0xD0000000), Color(0x00000000)],
              ),
            ),
          ),
        ),
        Positioned(
          top: 8,
          left: 16,
          right: 16,
          child: SafeArea(
            bottom: false,
            child: Row(
              children: <Widget>[
                IconButton(
                  color: Colors.white,
                  onPressed: onBackToPortrait,
                  icon: Icon(
                    isCupertino
                        ? CupertinoIcons.back
                        : Icons.arrow_back_rounded,
                  ),
                ),
                Expanded(
                  child: Text(
                    indexBadge.isNotEmpty ? '$title  ·  $indexBadge' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isPipSupported)
                  IconButton(
                    key: const ValueKey<String>('player-pip-button'),
                    color: Colors.white,
                    tooltip: '画中画',
                    onPressed: onEnterPip,
                    icon: const Icon(
                      Icons.picture_in_picture_alt_rounded,
                      size: 21,
                    ),
                  ),
                if (onDownloadCurrent != null)
                  IconButton(
                    color: Colors.white,
                    tooltip: '下载当前视频',
                    onPressed: onDownloadCurrent,
                    icon: const Icon(Icons.download_rounded, size: 22),
                  ),
                IconButton(
                  key: const ValueKey<String>('player-lock-button'),
                  color: Colors.white,
                  tooltip: '锁定屏幕',
                  onPressed: onToggleLock,
                  icon: const Icon(Icons.lock_open_rounded, size: 21),
                ),
              ],
            ),
          ),
        ),
        Center(
          child: _CenterPlayButton(
            status: status,
            onPressed: onTogglePlayPause,
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 10,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                PlayerScrubberRow(
                  scrubValueMsNotifier: scrubValueMsNotifier,
                  onScrubStart: onScrubStart,
                  onScrubUpdate: onScrubUpdate,
                  onScrubEnd: onScrubEnd,
                  boldTimestamps: false,
                ),
                const SizedBox(height: 2),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (hasNext)
                              IconButton(
                                color: Colors.white,
                                tooltip: '下一集',
                                onPressed: onNext,
                                icon: const Icon(
                                  Icons.skip_next_rounded,
                                  size: 24,
                                ),
                              ),
                            _LandscapeTextAction(
                              label: autoPlayNext ? '自动连播: 开' : '自动连播: 关',
                              highlighted: autoPlayNext,
                              onTap: onToggleAutoPlayNext,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _LandscapeTextAction(
                      key: const ValueKey<String>(
                        'player-landscape-quality-button',
                      ),
                      label: qualityBadgeLabel,
                      onTap: onOpenQualityDrawer,
                    ),
                    const SizedBox(width: 8),
                    _LandscapeTextAction(
                      key: const ValueKey<String>(
                        'player-landscape-speed-button',
                      ),
                      label: formatPlaybackSpeed(speed),
                      onTap: onOpenSpeedDrawer,
                    ),
                    if (onOpenEpisodesDrawer != null) ...<Widget>[
                      const SizedBox(width: 8),
                      _LandscapeTextAction(
                        label: '选集',
                        onTap: onOpenEpisodesDrawer!,
                      ),
                    ],
                    const SizedBox(width: 4),
                    IconButton(
                      key: const ValueKey<String>('player-fullscreen-button'),
                      color: Colors.white,
                      tooltip: '退出全屏',
                      onPressed: onExitFullscreen,
                      icon: const Icon(Icons.fullscreen_exit_rounded, size: 24),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Floating unlock button rendered while fullscreen screen-lock is active.
class LockedPlayerOverlay extends StatelessWidget {
  /// Creates a [LockedPlayerOverlay].
  const LockedPlayerOverlay({
    super.key,
    required this.visible,
    required this.onUnlock,
  });

  final bool visible;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const SizedBox.shrink();
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 20),
        child: Material(
          color: const Color(0x99000000),
          shape: const CircleBorder(),
          child: IconButton(
            key: const ValueKey<String>('player-lock-button'),
            color: Colors.white,
            tooltip: '解锁屏幕',
            onPressed: onUnlock,
            icon: const Icon(Icons.lock_rounded, size: 22),
          ),
        ),
      ),
    );
  }
}

/// Fatal playback error overlay with Retry and optional Play Next actions.
class ErrorPlayerOverlay extends StatelessWidget {
  /// Creates an [ErrorPlayerOverlay].
  const ErrorPlayerOverlay({
    super.key,
    required this.message,
    required this.hasNext,
    required this.onRetry,
    required this.onNext,
  });

  final String message;
  final bool hasNext;
  final VoidCallback onRetry;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xCC050608),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: SctvColors.darkPrimary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: onRetry,
                    child: const Text('重试'),
                  ),
                  if (hasNext) ...<Widget>[
                    const SizedBox(width: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                      onPressed: onNext,
                      child: const Text('播放下一集'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dismissible auto-resume banner allowing the viewer to restart from 00:00.
class ResumeHintBanner extends StatelessWidget {
  /// Creates a [ResumeHintBanner].
  const ResumeHintBanner({
    super.key,
    required this.hint,
    required this.onRestart,
    required this.onDismiss,
  });

  final String hint;
  final VoidCallback onRestart;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xCC14161D),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(hint, style: const TextStyle(color: Colors.white, fontSize: 12)),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onRestart,
            child: const Text(
              '从头看',
              style: TextStyle(
                color: SctvColors.darkPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onDismiss,
            child: const Icon(
              Icons.close_rounded,
              color: Colors.white70,
              size: 14,
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating pill shown during landscape long-press 2.0x temporary speed boost.
class FastSpeedPill extends StatelessWidget {
  /// Creates a [FastSpeedPill].
  const FastSpeedPill({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xBB000000),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Text(
        '2.0x 倍速播放中',
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Center HUD pill showing brightness, volume, or seek preview during drags.
class GestureHudPill extends StatelessWidget {
  /// Creates a [GestureHudPill].
  const GestureHudPill({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xC2000000),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _CenterPlayButton extends StatelessWidget {
  const _CenterPlayButton({required this.status, required this.onPressed});

  final SctvPlaybackStatus status;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (status == SctvPlaybackStatus.loading ||
        status == SctvPlaybackStatus.buffering) {
      return const SizedBox(
        width: 36,
        height: 36,
        child: CircularProgressIndicator(
          strokeWidth: 2.6,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      );
    }

    return Material(
      color: const Color(0x88000000),
      shape: const CircleBorder(),
      child: IconButton(
        key: const ValueKey<String>('player-play-pause-button'),
        iconSize: 34,
        color: Colors.white,
        onPressed: onPressed,
        icon: Icon(
          status == SctvPlaybackStatus.playing
              ? Icons.pause_rounded
              : Icons.play_arrow_rounded,
        ),
      ),
    );
  }
}

class _LandscapeTextAction extends StatelessWidget {
  const _LandscapeTextAction({
    super.key,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Text(
          label,
          style: TextStyle(
            color: highlighted ? SctvColors.darkPrimary : Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
