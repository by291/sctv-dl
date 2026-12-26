import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import 'playback_settings_sheet.dart';
import '../sctv_playback_controller.dart';
import '../sctv_playback_state.dart';

/// Abstraction over screen brightness control so landscape gesture tests run
/// deterministically without native platform channels.
abstract interface class SctvBrightnessAdapter {
  /// Returns current application brightness in `[0.0, 1.0]`.
  Future<double> getBrightness();

  /// Sets application brightness clamped to `[0.0, 1.0]`.
  Future<void> setBrightness(double brightness);
}

/// Abstraction over system media volume control for landscape gesture drags.
abstract interface class SctvVolumeAdapter {
  /// Returns current media volume in `[0.0, 1.0]`.
  Future<double> getVolume();

  /// Sets media volume clamped to `[0.0, 1.0]`.
  Future<void> setVolume(double volume);
}

class _PlatformBrightnessAdapter implements SctvBrightnessAdapter {
  @override
  Future<double> getBrightness() async {
    try {
      return await ScreenBrightness.instance.application;
    } catch (_) {
      return 0.5;
    }
  }

  @override
  Future<void> setBrightness(double brightness) async {
    try {
      await ScreenBrightness.instance
          .setApplicationScreenBrightness(brightness.clamp(0.0, 1.0));
    } catch (_) {}
  }
}

class _PlatformVolumeAdapter implements SctvVolumeAdapter {
  // Suppress the native volume HUD once per session rather than invoking an
  // extra platform channel call on every vertical pointer-move frame.
  bool _systemUiHidden = false;

  Future<void> _hideSystemUiOnce() async {
    if (_systemUiHidden) {
      return;
    }
    _systemUiHidden = true;
    try {
      await FlutterVolumeController.updateShowSystemUI(false);
    } catch (_) {
      _systemUiHidden = false;
    }
  }

  @override
  Future<double> getVolume() async {
    unawaited(_hideSystemUiOnce());
    try {
      return await FlutterVolumeController.getVolume() ?? 0.5;
    } catch (_) {
      return 0.5;
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    try {
      await _hideSystemUiOnce();
      await FlutterVolumeController.setVolume(volume.clamp(0.0, 1.0));
    } catch (_) {}
  }
}

/// Provider supplying the brightness adapter used by [SctvVideoPlayerSurface].
final sctvBrightnessAdapterProvider = Provider<SctvBrightnessAdapter>((ref) {
  return _PlatformBrightnessAdapter();
});

/// Provider supplying the volume adapter used by [SctvVideoPlayerSurface].
final sctvVolumeAdapterProvider = Provider<SctvVolumeAdapter>((ref) {
  return _PlatformVolumeAdapter();
});

enum _DragGestureMode {
  none,
  brightness,
  volume,
  seek,
}

/// Adaptive video player surface hosting both portrait minimal chrome and the
/// landscape immersive fullscreen overlay + gesture suite.
class SctvVideoPlayerSurface extends ConsumerStatefulWidget {
  /// Creates an [SctvVideoPlayerSurface].
  const SctvVideoPlayerSurface({
    super.key,
    required this.isFullscreen,
    required this.onBack,
    required this.onToggleFullscreen,
    this.onDownloadCurrent,
    this.onOpenEpisodesDrawer,
  });

  /// Whether the player is rendered in immersive landscape fullscreen mode.
  final bool isFullscreen;

  /// Invoked when the top-left back button is tapped in portrait mode.
  final VoidCallback onBack;

  /// Invoked to enter or exit landscape fullscreen mode.
  final VoidCallback onToggleFullscreen;

  /// Optional callback invoked by the landscape top-bar download action.
  final VoidCallback? onDownloadCurrent;

  /// Optional callback opening the landscape episode drawer (`选集`).
  final VoidCallback? onOpenEpisodesDrawer;

  @override
  ConsumerState<SctvVideoPlayerSurface> createState() =>
      _SctvVideoPlayerSurfaceState();
}

class _SctvVideoPlayerSurfaceState
    extends ConsumerState<SctvVideoPlayerSurface> {
  static const double _dragSensitivityPx = 220.0;
  static const double _dragApplyThreshold = 0.01;
  static const Duration _seekStep = Duration(seconds: 10);

  bool _controlsVisible = true;
  bool _isScreenLocked = false;
  bool _isScrubbing = false;
  double _lastDoubleTapX = 0;

  _DragGestureMode _dragMode = _DragGestureMode.none;
  double _dragStartValue = 0.5;
  double _dragDelta = 0.0;
  double? _lastAppliedDragValue;
  Duration _dragStartPosition = Duration.zero;
  Duration? _dragSeekTarget;

  // Drive high-frequency transient UI (gesture HUD pill, scrubber drag preview,
  // and temporary 2.0x speed badge) via localized ValueNotifiers so drags and
  // scrubbing never trigger setState on the full player surface.
  final ValueNotifier<({IconData icon, String label})?> _hudNotifier =
      ValueNotifier<({IconData icon, String label})?>(null);
  final ValueNotifier<double?> _scrubValueMsNotifier =
      ValueNotifier<double?>(null);
  final ValueNotifier<bool> _longPressSpeedNotifier =
      ValueNotifier<bool>(false);

  Timer? _hudClearTimer;
  Timer? _autoHideTimer;
  bool _appliedImmersive = false;

  @override
  void initState() {
    super.initState();
    if (widget.isFullscreen) {
      _enterImmersiveMode();
    }
    _scheduleAutoHide();
  }

  @override
  void didUpdateWidget(SctvVideoPlayerSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFullscreen != oldWidget.isFullscreen) {
      if (widget.isFullscreen) {
        _enterImmersiveMode();
      } else {
        _exitImmersiveMode();
        _isScreenLocked = false;
      }
      _controlsVisible = true;
      _scheduleAutoHide();
    }
  }

  @override
  void dispose() {
    _hudClearTimer?.cancel();
    _autoHideTimer?.cancel();
    _hudNotifier.dispose();
    _scrubValueMsNotifier.dispose();
    _longPressSpeedNotifier.dispose();
    if (_appliedImmersive) {
      _exitImmersiveMode();
    }
    super.dispose();
  }

  void _enterImmersiveMode() {
    _appliedImmersive = true;
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    unawaited(
      SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]),
    );
  }

  void _exitImmersiveMode() {
    _appliedImmersive = false;
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    unawaited(
      SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
        DeviceOrientation.portraitUp,
      ]),
    );
  }

  void _scheduleAutoHide() {
    _autoHideTimer?.cancel();
    if (!_controlsVisible || _isScrubbing || _isScreenLocked) {
      return;
    }
    _autoHideTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) {
        return;
      }
      final status = ref.read(sctvPlaybackControllerProvider).status;
      if (status == SctvPlaybackStatus.playing && !_isScrubbing) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _scheduleAutoHide();
    } else {
      _autoHideTimer?.cancel();
    }
  }

  void _showHud(IconData icon, String text, {bool autoClear = true}) {
    _hudClearTimer?.cancel();
    _hudNotifier.value = (icon: icon, label: text);
    if (autoClear) {
      _hudClearTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) {
          _hudNotifier.value = null;
        }
      });
    }
  }

  void _clearHud() {
    _hudClearTimer?.cancel();
    if (mounted) {
      _hudNotifier.value = null;
    }
  }

  void _handleDoubleTap(double width) {
    if (!widget.isFullscreen || _isScreenLocked) {
      if (!_isScreenLocked) {
        unawaited(ref.read(sctvPlaybackControllerProvider.notifier).togglePlayPause());
      }
      return;
    }

    final controller = ref.read(sctvPlaybackControllerProvider.notifier);
    if (_lastDoubleTapX < width / 3) {
      unawaited(controller.seekRelative(-_seekStep));
      _showHud(Icons.replay_10_rounded, '快退 10 秒');
    } else if (_lastDoubleTapX > width * 2 / 3) {
      unawaited(controller.seekRelative(_seekStep));
      _showHud(Icons.forward_10_rounded, '快进 10 秒');
    } else {
      unawaited(controller.togglePlayPause());
      _controlsVisible = true;
      _scheduleAutoHide();
    }
  }

  Future<void> _handleVerticalDragStart(
    DragStartDetails details,
    double width,
  ) async {
    if (!widget.isFullscreen || _isScreenLocked) {
      return;
    }
    _dragDelta = 0.0;
    final isLeftHalf = details.localPosition.dx < width / 2;
    final requestedMode =
        isLeftHalf ? _DragGestureMode.brightness : _DragGestureMode.volume;
    _dragMode = requestedMode;
    final initialValue = isLeftHalf
        ? await ref.read(sctvBrightnessAdapterProvider).getBrightness()
        : await ref.read(sctvVolumeAdapterProvider).getVolume();
    if (!mounted || _isScreenLocked || _dragMode != requestedMode) {
      return;
    }
    _dragStartValue = initialValue;
    _lastAppliedDragValue = initialValue;
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    if (!widget.isFullscreen || _isScreenLocked) {
      return;
    }
    if (_dragMode != _DragGestureMode.brightness &&
        _dragMode != _DragGestureMode.volume) {
      return;
    }

    // Dragging upward produces negative dy and should increase brightness/volume.
    _dragDelta -= details.delta.dy;
    final nextValue =
        (_dragStartValue + _dragDelta / _dragSensitivityPx).clamp(0.0, 1.0);
    final percent = (nextValue * 100).round();

    // Deduplicate and threshold platform channel writes to >= 1% steps (plus
    // exact 0%/100% clamp boundaries) so 120Hz drags do not flood native IPC.
    final hitBoundary = (nextValue == 0.0 || nextValue == 1.0) &&
        _lastAppliedDragValue != nextValue;
    final exceedsDelta = _lastAppliedDragValue == null ||
        (nextValue - _lastAppliedDragValue!).abs() >= _dragApplyThreshold;

    if (_dragMode == _DragGestureMode.brightness) {
      if (exceedsDelta || hitBoundary) {
        _lastAppliedDragValue = nextValue;
        unawaited(
          ref.read(sctvBrightnessAdapterProvider).setBrightness(nextValue),
        );
      }
      _showHud(Icons.brightness_6_rounded, '亮度 $percent%', autoClear: false);
    } else {
      if (exceedsDelta || hitBoundary) {
        _lastAppliedDragValue = nextValue;
        unawaited(ref.read(sctvVolumeAdapterProvider).setVolume(nextValue));
      }
      _showHud(
        percent == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
        '音量 $percent%',
        autoClear: false,
      );
    }
  }

  void _handleVerticalDragEnd(DragEndDetails _) {
    if (_dragMode == _DragGestureMode.brightness ||
        _dragMode == _DragGestureMode.volume) {
      _dragMode = _DragGestureMode.none;
      _lastAppliedDragValue = null;
      _clearHud();
    }
  }

  void _handleHorizontalDragStart(DragStartDetails _) {
    if (!widget.isFullscreen || _isScreenLocked || _isScrubbing) {
      return;
    }
    final state = ref.read(sctvPlaybackControllerProvider);
    if (state.duration <= Duration.zero) {
      return;
    }
    _dragMode = _DragGestureMode.seek;
    _dragDelta = 0.0;
    _dragStartPosition = state.position;
    _dragSeekTarget = state.position;
  }

  void _handleHorizontalDragUpdate(
    DragUpdateDetails details,
    double width,
  ) {
    if (!widget.isFullscreen ||
        _isScreenLocked ||
        _isScrubbing ||
        _dragMode != _DragGestureMode.seek) {
      return;
    }
    final state = ref.read(sctvPlaybackControllerProvider);
    if (state.duration <= Duration.zero) {
      return;
    }
    _dragDelta += details.delta.dx;
    final maxSeekSpanMs = state.duration.inMilliseconds.clamp(30000, 180000);
    final deltaMs =
        (_dragDelta / width.clamp(200.0, 1200.0) * maxSeekSpanMs).round();
    final targetMs = (_dragStartPosition.inMilliseconds + deltaMs)
        .clamp(0, state.duration.inMilliseconds);
    final target = Duration(milliseconds: targetMs);
    _dragSeekTarget = target;
    _showHud(
      deltaMs >= 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
      '${formatPlaybackDuration(target)} / ${formatPlaybackDuration(state.duration)}',
      autoClear: false,
    );
  }

  void _handleHorizontalDragEnd(DragEndDetails _) {
    if (_dragMode != _DragGestureMode.seek) {
      return;
    }
    final target = _dragSeekTarget;
    _dragMode = _DragGestureMode.none;
    _dragSeekTarget = null;
    _clearHud();
    if (target != null && !_isScreenLocked) {
      unawaited(ref.read(sctvPlaybackControllerProvider.notifier).seekTo(target));
    }
  }

  void _handleLongPressStart(LongPressStartDetails _) {
    if (!widget.isFullscreen || _isScreenLocked) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    _longPressSpeedNotifier.value = true;
    unawaited(
      ref.read(sctvPlaybackControllerProvider.notifier).setTemporarySpeed(2.0),
    );
  }

  void _handleLongPressFinish() {
    if (!_longPressSpeedNotifier.value) {
      return;
    }
    _longPressSpeedNotifier.value = false;
    unawaited(
      ref.read(sctvPlaybackControllerProvider.notifier).setTemporarySpeed(null),
    );
  }

  Future<void> _openFullscreenDrawer(Future<void> Function() open) async {
    _autoHideTimer?.cancel();
    await open();
    if (mounted) {
      _scheduleAutoHide();
    }
  }

  void _handleScrubStart(double ms) {
    _autoHideTimer?.cancel();
    _isScrubbing = true;
    _scrubValueMsNotifier.value = ms;
  }

  void _handleScrubUpdate(double ms) {
    _scrubValueMsNotifier.value = ms;
  }

  void _handleScrubEnd(double ms) {
    _isScrubbing = false;
    _scrubValueMsNotifier.value = null;
    unawaited(
      ref
          .read(sctvPlaybackControllerProvider.notifier)
          .seekTo(Duration(milliseconds: ms.round())),
    );
    _scheduleAutoHide();
  }

  @override
  Widget build(BuildContext context) {
    // Select strictly non-ticking playback fields at the surface level so
    // hidden controls perform zero work on every position/buffer tick. Live
    // timeline updates are isolated to _PlayerScrubberRow when controls show.
    final chromeState = ref.watch(
      sctvPlaybackControllerProvider.select(
        (s) => (
          hasError: s.hasError,
          errorMessage: s.errorMessage,
          hasNext: s.hasNext,
          status: s.status,
          isPipSupported: s.isPipSupported,
          resumeHint: s.resumeHint,
          speed: s.speed,
          qualityBadgeLabel: s.qualityBadgeLabel,
          autoPlayNext: s.autoPlayNext,
          title: s.currentItem?.title ?? '',
          queueLength: s.queue.length,
          currentIndex: s.currentIndex,
        ),
      ),
    );
    final engine = ref.watch(sctvVideoEngineProvider);
    final controller = ref.read(sctvPlaybackControllerProvider.notifier);
    final isCupertino = isCupertinoPlatform(context);

    return ColoredBox(
      color: SctvColors.cinemaBlack,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth > 0 ? constraints.maxWidth : 390.0;
          // Keep drag and long-press recognizers wrapping the overlay so
          // landscape gestures start anywhere (even over the center button)
          // while single/double-tap stay underneath buttons for instant taps.
          return GestureDetector(
            key: const ValueKey<String>('player-gesture-layer'),
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: widget.isFullscreen
                ? (details) =>
                    unawaited(_handleVerticalDragStart(details, width))
                : null,
            onVerticalDragUpdate:
                widget.isFullscreen ? _handleVerticalDragUpdate : null,
            onVerticalDragEnd:
                widget.isFullscreen ? _handleVerticalDragEnd : null,
            onHorizontalDragStart:
                widget.isFullscreen ? _handleHorizontalDragStart : null,
            onHorizontalDragUpdate: widget.isFullscreen
                ? (details) => _handleHorizontalDragUpdate(details, width)
                : null,
            onHorizontalDragEnd:
                widget.isFullscreen ? _handleHorizontalDragEnd : null,
            onLongPressStart:
                widget.isFullscreen ? _handleLongPressStart : null,
            onLongPressEnd: widget.isFullscreen
                ? (_) => _handleLongPressFinish()
                : null,
            onLongPressCancel:
                widget.isFullscreen ? _handleLongPressFinish : null,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // Ignore native PlatformView pointer events so taps,
                // double-taps, and fullscreen drag gestures always route to
                // Flutter's custom player overlay on both Android and iOS.
                IgnorePointer(
                  child: engine.buildView(context),
                ),
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleControls,
                    onDoubleTapDown: (details) =>
                        _lastDoubleTapX = details.localPosition.dx,
                    onDoubleTap: () => _handleDoubleTap(width),
                    child: const SizedBox.expand(),
                  ),
                ),
                if (chromeState.hasError)
                  _ErrorOverlay(
                    message: chromeState.errorMessage ?? '视频加载失败，请重试',
                    hasNext: chromeState.hasNext,
                    onRetry: () => unawaited(controller.retryCurrent()),
                    onNext: () => unawaited(controller.playNext()),
                  )
                else if (_isScreenLocked && widget.isFullscreen)
                  _LockedControlsOverlay(
                    visible: _controlsVisible,
                    onUnlock: () {
                      setState(() {
                        _isScreenLocked = false;
                        _controlsVisible = true;
                      });
                      _scheduleAutoHide();
                    },
                  )
                else if (_controlsVisible)
                  widget.isFullscreen
                      ? _LandscapeOverlay(
                          status: chromeState.status,
                          title: chromeState.title,
                          queueLength: chromeState.queueLength,
                          currentIndex: chromeState.currentIndex,
                          hasNext: chromeState.hasNext,
                          autoPlayNext: chromeState.autoPlayNext,
                          qualityBadgeLabel: chromeState.qualityBadgeLabel,
                          speed: chromeState.speed,
                          isCupertino: isCupertino,
                          scrubValueMsNotifier: _scrubValueMsNotifier,
                          onBackToPortrait: widget.onToggleFullscreen,
                          onDownloadCurrent: widget.onDownloadCurrent,
                          onToggleLock: () {
                            setState(() {
                              _isScreenLocked = true;
                              _controlsVisible = true;
                            });
                          },
                          onTogglePlayPause: () =>
                              unawaited(controller.togglePlayPause()),
                          onNext: () => unawaited(controller.playNext()),
                          onToggleAutoPlayNext: () => unawaited(
                            controller.setAutoPlayNext(!chromeState.autoPlayNext),
                          ),
                          onOpenQualityDrawer: () => unawaited(
                            _openFullscreenDrawer(
                              () => showFullscreenQualityDrawer(context),
                            ),
                          ),
                          onOpenSpeedDrawer: () => unawaited(
                            _openFullscreenDrawer(
                              () => showFullscreenSpeedDrawer(context),
                            ),
                          ),
                          onOpenEpisodesDrawer: widget.onOpenEpisodesDrawer,
                          onScrubStart: _handleScrubStart,
                          onScrubUpdate: _handleScrubUpdate,
                          onScrubEnd: _handleScrubEnd,
                          onExitFullscreen: widget.onToggleFullscreen,
                        )
                      : _PortraitOverlay(
                          status: chromeState.status,
                          isPipSupported: chromeState.isPipSupported,
                          isCupertino: isCupertino,
                          scrubValueMsNotifier: _scrubValueMsNotifier,
                          onBack: widget.onBack,
                          onEnterPip: () =>
                              unawaited(controller.enterPictureInPicture()),
                          onOpenSettings: () =>
                              unawaited(showPlaybackSettingsSheet(context)),
                          onTogglePlayPause: () =>
                              unawaited(controller.togglePlayPause()),
                          onScrubStart: _handleScrubStart,
                          onScrubUpdate: _handleScrubUpdate,
                          onScrubEnd: _handleScrubEnd,
                          onEnterFullscreen: widget.onToggleFullscreen,
                        ),
                if (chromeState.resumeHint != null && !chromeState.hasError)
                  Positioned(
                    left: 12,
                    bottom: widget.isFullscreen ? 66 : 46,
                    child: _ResumeHintBanner(
                      hint: chromeState.resumeHint!,
                      onRestart: () =>
                          unawaited(controller.restartFromBeginning()),
                      onDismiss: controller.dismissResumeHint,
                    ),
                  ),
                Positioned(
                  top: 18,
                  left: 0,
                  right: 0,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _longPressSpeedNotifier,
                    builder: (context, isFastSpeed, _) {
                      if (!isFastSpeed) {
                        return const SizedBox.shrink();
                      }
                      return const Center(child: _FastSpeedPill());
                    },
                  ),
                ),
                IgnorePointer(
                  child: Center(
                    child: ValueListenableBuilder<({IconData icon, String label})?>(
                      valueListenable: _hudNotifier,
                      builder: (context, hud, _) {
                        if (hud == null) {
                          return const SizedBox.shrink();
                        }
                        return _GestureHudPill(
                          icon: hud.icon,
                          label: hud.label,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PortraitOverlay extends StatelessWidget {
  const _PortraitOverlay({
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
                  isCupertino
                      ? CupertinoIcons.back
                      : Icons.arrow_back_rounded,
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
                child: _PlayerScrubberRow(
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

class _LandscapeOverlay extends StatelessWidget {
  const _LandscapeOverlay({
    required this.status,
    required this.title,
    required this.queueLength,
    required this.currentIndex,
    required this.hasNext,
    required this.autoPlayNext,
    required this.qualityBadgeLabel,
    required this.speed,
    required this.isCupertino,
    required this.scrubValueMsNotifier,
    required this.onBackToPortrait,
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
  final bool isCupertino;
  final ValueNotifier<double?> scrubValueMsNotifier;
  final VoidCallback onBackToPortrait;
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
    final indexBadge =
        queueLength > 0 && currentIndex >= 0 ? '${currentIndex + 1}/$queueLength' : '';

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
                _PlayerScrubberRow(
                  scrubValueMsNotifier: scrubValueMsNotifier,
                  onScrubStart: onScrubStart,
                  onScrubUpdate: onScrubUpdate,
                  onScrubEnd: onScrubEnd,
                  boldTimestamps: false,
                ),
                const SizedBox(height: 2),
                Row(
                  children: <Widget>[
                    // Allow the left control cluster to scroll horizontally
                    // during brief portrait-to-landscape transition frames.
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
                              label: autoPlayNext
                                  ? '自动连播: 开'
                                  : '自动连播: 关',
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
                      label: '${speed}x',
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

/// Dedicated timeline widget isolating `position`, `bufferedPosition`, and
/// `duration` ticks (plus local scrub previews) from the rest of the player
/// chrome. Mounted only while playback controls are visible.
class _PlayerScrubberRow extends ConsumerWidget {
  const _PlayerScrubberRow({
    required this.scrubValueMsNotifier,
    required this.onScrubStart,
    required this.onScrubUpdate,
    required this.onScrubEnd,
    required this.boldTimestamps,
  });

  final ValueNotifier<double?> scrubValueMsNotifier;
  final ValueChanged<double> onScrubStart;
  final ValueChanged<double> onScrubUpdate;
  final ValueChanged<double> onScrubEnd;
  final bool boldTimestamps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timeline = ref.watch(
      sctvPlaybackControllerProvider.select(
        (s) => (
          position: s.position,
          bufferedPosition: s.bufferedPosition,
          duration: s.duration,
        ),
      ),
    );
    final weight = boldTimestamps ? FontWeight.w500 : null;

    return ValueListenableBuilder<double?>(
      valueListenable: scrubValueMsNotifier,
      builder: (context, scrubMs, _) {
        final effectivePos = scrubMs != null
            ? Duration(milliseconds: scrubMs.round())
            : timeline.position;

        return Row(
          children: <Widget>[
            Text(
              formatPlaybackDuration(effectivePos),
              style: TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: weight,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactScrubber(
                position: effectivePos,
                duration: timeline.duration,
                onScrubStart: onScrubStart,
                onScrubUpdate: onScrubUpdate,
                onScrubEnd: onScrubEnd,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatPlaybackDuration(timeline.duration),
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11.5,
                fontWeight: weight,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LockedControlsOverlay extends StatelessWidget {
  const _LockedControlsOverlay({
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
    return Positioned(
      left: 20,
      top: 0,
      bottom: 0,
      child: Center(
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

class _CompactScrubber extends StatelessWidget {
  const _CompactScrubber({
    required this.position,
    required this.duration,
    required this.onScrubStart,
    required this.onScrubUpdate,
    required this.onScrubEnd,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<double> onScrubStart;
  final ValueChanged<double> onScrubUpdate;
  final ValueChanged<double> onScrubEnd;

  @override
  Widget build(BuildContext context) {
    final hasDuration = duration.inMilliseconds > 0;
    final maxMs = hasDuration ? duration.inMilliseconds.toDouble() : 1.0;
    final clampedMs = hasDuration
        ? position.inMilliseconds.toDouble().clamp(0.0, maxMs)
        : 0.0;

    return SizedBox(
      height: 28,
      child: SliderTheme(
        data: SliderThemeData(
          trackHeight: 4.0,
          activeTrackColor: SctvColors.darkPrimary,
          inactiveTrackColor: Colors.white.withValues(alpha: 0.34),
          thumbColor: SctvColors.darkPrimary,
          overlayColor: SctvColors.darkPrimary.withValues(alpha: 0.22),
          trackShape: const _ExpressiveGapTrackShape(),
          thumbShape: const _VerticalBarThumbShape(),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
        ),
        child: Slider(
          key: const ValueKey<String>('player-scrubber'),
          value: clampedMs,
          min: 0.0,
          max: maxMs,
          onChangeStart: duration.inMilliseconds > 0 ? onScrubStart : null,
          onChanged: duration.inMilliseconds > 0 ? onScrubUpdate : null,
          onChangeEnd: duration.inMilliseconds > 0 ? onScrubEnd : null,
        ),
      ),
    );
  }
}

/// Custom Material 3 Expressive-inspired vertical bar thumb (`3.5 × 15`) matching
/// the restrained proportions tuned on the native Android player.
class _VerticalBarThumbShape extends SliderComponentShape {
  const _VerticalBarThumbShape();

  static const double _width = 3.5;
  static const double _height = 15.0;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size(_width, _height);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final paint = Paint()
      ..color = sliderTheme.thumbColor ?? SctvColors.darkPrimary
      ..style = PaintingStyle.fill;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: _width, height: _height),
      const Radius.circular(_width / 2),
    );
    context.canvas.drawRRect(rect, paint);
  }
}

/// Rounded track shape leaving a tight `3px` breathing gap on either side of the
/// vertical-bar thumb so current progress reads crisply over bright video frames.
class _ExpressiveGapTrackShape extends SliderTrackShape
    with BaseSliderTrackShape {
  const _ExpressiveGapTrackShape();

  static const double _thumbGap = 4.0;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 4.0;
    final trackLeft = offset.dx + 4.0;
    final trackTop =
        offset.dy + (parentBox.size.height - trackHeight) / 2.0;
    final trackWidth = (parentBox.size.width - 8.0).clamp(0.0, double.infinity);
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (trackRect.width <= 0) {
      return;
    }

    final radius = Radius.circular(trackRect.height / 2);
    final activePaint = Paint()
      ..color = sliderTheme.activeTrackColor ?? SctvColors.darkPrimary;
    final inactivePaint = Paint()
      ..color =
          sliderTheme.inactiveTrackColor ?? Colors.white.withValues(alpha: 0.34);

    final activeRight =
        (thumbCenter.dx - _thumbGap).clamp(trackRect.left, trackRect.right);
    if (activeRight - trackRect.left > 1.0) {
      context.canvas.drawRRect(
        RRect.fromLTRBR(
          trackRect.left,
          trackRect.top,
          activeRight,
          trackRect.bottom,
          radius,
        ),
        activePaint,
      );
    }

    final inactiveLeft =
        (thumbCenter.dx + _thumbGap).clamp(trackRect.left, trackRect.right);
    if (trackRect.right - inactiveLeft > 1.0) {
      context.canvas.drawRRect(
        RRect.fromLTRBR(
          inactiveLeft,
          trackRect.top,
          trackRect.right,
          trackRect.bottom,
          radius,
        ),
        inactivePaint,
      );
    }
  }
}

class _CenterPlayButton extends StatelessWidget {
  const _CenterPlayButton({
    required this.status,
    required this.onPressed,
  });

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

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({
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

class _ResumeHintBanner extends StatelessWidget {
  const _ResumeHintBanner({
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
          Text(
            hint,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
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

class _FastSpeedPill extends StatelessWidget {
  const _FastSpeedPill();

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

class _GestureHudPill extends StatelessWidget {
  const _GestureHudPill({
    required this.icon,
    required this.label,
  });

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
