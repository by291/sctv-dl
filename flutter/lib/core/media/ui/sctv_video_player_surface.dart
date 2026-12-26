import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:sctv_mobile/core/ui/ui.dart';

import '../sctv_playback_controller.dart';
import '../sctv_playback_state.dart';
import 'playback_settings_sheet.dart';
import 'player_controls_overlay.dart';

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
      await ScreenBrightness.instance.setApplicationScreenBrightness(
        brightness.clamp(0.0, 1.0),
      );
    } catch (_) {}
  }
}

class _PlatformVolumeAdapter implements SctvVolumeAdapter {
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

enum _DragGestureMode { none, brightness, volume, seek }

/// Adaptive video player surface hosting portrait chrome, landscape immersive
/// fullscreen chrome + gesture suite, and chrome-less Picture-in-Picture mode.
class SctvVideoPlayerSurface extends ConsumerStatefulWidget {
  /// Creates an [SctvVideoPlayerSurface].
  const SctvVideoPlayerSurface({
    super.key,
    required this.isFullscreen,
    required this.onBack,
    required this.onToggleFullscreen,
    this.isPipMode = false,
    this.onDownloadCurrent,
    this.onOpenEpisodesDrawer,
  });

  /// Whether the player is rendered in immersive landscape fullscreen mode.
  final bool isFullscreen;

  /// Forces chrome-less full-bleed rendering when Picture-in-Picture is active.
  final bool isPipMode;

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
  int _verticalDragToken = 0;
  bool _verticalDragReady = false;
  double _dragStartValue = 0.5;
  double _dragDelta = 0.0;
  double? _lastAppliedDragValue;
  Duration _dragStartPosition = Duration.zero;
  Duration? _dragSeekTarget;

  final ValueNotifier<({IconData icon, String label})?> _hudNotifier =
      ValueNotifier<({IconData icon, String label})?>(null);
  final ValueNotifier<double?> _scrubValueMsNotifier = ValueNotifier<double?>(
    null,
  );
  final ValueNotifier<bool> _longPressSpeedNotifier = ValueNotifier<bool>(
    false,
  );
  // Preserves the underlying video texture host across PiP <-> normal layout switches.
  final GlobalKey _videoViewKey = GlobalKey();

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
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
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
    // Clear orientation constraints rather than locking to portraitUp so
    // tablets and iPads can rotate freely after exiting fullscreen.
    unawaited(
      SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]),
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
        unawaited(
          ref.read(sctvPlaybackControllerProvider.notifier).togglePlayPause(),
        );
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
      setState(() => _controlsVisible = true);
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

    // Hold updates until the async initial brightness/volume read resolves so
    // immediate drag frames cannot jump from a stale 0.5 baseline.
    final token = ++_verticalDragToken;
    _dragDelta = 0.0;
    _verticalDragReady = false;
    final isLeftHalf = details.localPosition.dx < width / 2;
    final requestedMode = isLeftHalf
        ? _DragGestureMode.brightness
        : _DragGestureMode.volume;
    _dragMode = requestedMode;

    final initialValue = isLeftHalf
        ? await ref.read(sctvBrightnessAdapterProvider).getBrightness()
        : await ref.read(sctvVolumeAdapterProvider).getVolume();
    if (!mounted ||
        _isScreenLocked ||
        token != _verticalDragToken ||
        _dragMode != requestedMode) {
      return;
    }

    _dragStartValue = initialValue.clamp(0.0, 1.0);
    _lastAppliedDragValue = _dragStartValue;
    _verticalDragReady = true;
    if (_dragDelta != 0.0) {
      _applyVerticalDragValue();
    }
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    if (!widget.isFullscreen || _isScreenLocked) {
      return;
    }
    if (_dragMode != _DragGestureMode.brightness &&
        _dragMode != _DragGestureMode.volume) {
      return;
    }

    // Accumulate delta even while waiting for the initial read; apply once ready.
    _dragDelta -= details.delta.dy;
    if (!_verticalDragReady) {
      return;
    }

    _applyVerticalDragValue();
  }

  void _applyVerticalDragValue() {
    final nextValue = (_dragStartValue + _dragDelta / _dragSensitivityPx).clamp(
      0.0,
      1.0,
    );
    final percent = (nextValue * 100).round();

    final hitBoundary =
        (nextValue == 0.0 || nextValue == 1.0) &&
        _lastAppliedDragValue != nextValue;
    final exceedsDelta =
        _lastAppliedDragValue == null ||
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
      _verticalDragToken++;
      _verticalDragReady = false;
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

  void _handleHorizontalDragUpdate(DragUpdateDetails details, double width) {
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
    final deltaMs = (_dragDelta / width.clamp(200.0, 1200.0) * maxSeekSpanMs)
        .round();
    final targetMs = (_dragStartPosition.inMilliseconds + deltaMs).clamp(
      0,
      state.duration.inMilliseconds,
    );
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
      unawaited(
        ref.read(sctvPlaybackControllerProvider.notifier).seekTo(target),
      );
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
    final chromeState = ref.watch(
      sctvPlaybackControllerProvider.select(
        (s) => (
          hasError: s.hasError,
          errorMessage: s.errorMessage,
          hasNext: s.hasNext,
          status: s.status,
          isPipSupported: s.isPipSupported,
          isPipActive: s.isPipActive,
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
    final effectivePipMode = widget.isPipMode || chromeState.isPipActive;

    // In Picture-in-Picture mode, render pure full-bleed video with zero chrome
    // or gesture overlays so the tiny floating window stays clean.
    if (effectivePipMode) {
      return ColoredBox(
        key: const ValueKey<String>('player-pip-surface'),
        color: SctvColors.cinemaBlack,
        child: IgnorePointer(
          key: _videoViewKey,
          child: engine.buildView(context),
        ),
      );
    }

    final controller = ref.read(sctvPlaybackControllerProvider.notifier);
    final isCupertino = isCupertinoPlatform(context);

    final Widget activeOverlay;
    if (chromeState.hasError) {
      activeOverlay = ErrorPlayerOverlay(
        key: const ValueKey<String>('overlay-error'),
        message: chromeState.errorMessage ?? '视频加载失败，请重试',
        hasNext: chromeState.hasNext,
        onRetry: () => unawaited(controller.retryCurrent()),
        onNext: () => unawaited(controller.playNext()),
      );
    } else if (_isScreenLocked && widget.isFullscreen) {
      activeOverlay = LockedPlayerOverlay(
        key: const ValueKey<String>('overlay-locked'),
        visible: _controlsVisible,
        onUnlock: () {
          setState(() {
            _isScreenLocked = false;
            _controlsVisible = true;
          });
          _scheduleAutoHide();
        },
      );
    } else if (_controlsVisible) {
      activeOverlay = widget.isFullscreen
          ? LandscapePlayerOverlay(
              key: const ValueKey<String>('overlay-landscape'),
              status: chromeState.status,
              title: chromeState.title,
              queueLength: chromeState.queueLength,
              currentIndex: chromeState.currentIndex,
              hasNext: chromeState.hasNext,
              autoPlayNext: chromeState.autoPlayNext,
              qualityBadgeLabel: chromeState.qualityBadgeLabel,
              speed: chromeState.speed,
              isPipSupported: chromeState.isPipSupported,
              isCupertino: isCupertino,
              scrubValueMsNotifier: _scrubValueMsNotifier,
              onBackToPortrait: widget.onToggleFullscreen,
              onEnterPip: () => unawaited(controller.enterPictureInPicture()),
              onDownloadCurrent: widget.onDownloadCurrent,
              onToggleLock: () {
                setState(() {
                  _isScreenLocked = true;
                  _controlsVisible = true;
                });
              },
              onTogglePlayPause: () => unawaited(controller.togglePlayPause()),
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
                _openFullscreenDrawer(() => showFullscreenSpeedDrawer(context)),
              ),
              onOpenEpisodesDrawer: widget.onOpenEpisodesDrawer,
              onScrubStart: _handleScrubStart,
              onScrubUpdate: _handleScrubUpdate,
              onScrubEnd: _handleScrubEnd,
              onExitFullscreen: widget.onToggleFullscreen,
            )
          : PortraitPlayerOverlay(
              key: const ValueKey<String>('overlay-portrait'),
              status: chromeState.status,
              isPipSupported: chromeState.isPipSupported,
              isCupertino: isCupertino,
              scrubValueMsNotifier: _scrubValueMsNotifier,
              onBack: widget.onBack,
              onEnterPip: () => unawaited(controller.enterPictureInPicture()),
              onOpenSettings: () =>
                  unawaited(showPlaybackSettingsSheet(context)),
              onTogglePlayPause: () => unawaited(controller.togglePlayPause()),
              onScrubStart: _handleScrubStart,
              onScrubUpdate: _handleScrubUpdate,
              onScrubEnd: _handleScrubEnd,
              onEnterFullscreen: widget.onToggleFullscreen,
            );
    } else {
      activeOverlay = const SizedBox.shrink(
        key: ValueKey<String>('overlay-hidden'),
      );
    }

    return ColoredBox(
      color: SctvColors.cinemaBlack,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth > 0 ? constraints.maxWidth : 390.0;
          return GestureDetector(
            key: const ValueKey<String>('player-gesture-layer'),
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: widget.isFullscreen
                ? (details) =>
                      unawaited(_handleVerticalDragStart(details, width))
                : null,
            onVerticalDragUpdate: widget.isFullscreen
                ? _handleVerticalDragUpdate
                : null,
            onVerticalDragEnd: widget.isFullscreen
                ? _handleVerticalDragEnd
                : null,
            onHorizontalDragStart: widget.isFullscreen
                ? _handleHorizontalDragStart
                : null,
            onHorizontalDragUpdate: widget.isFullscreen
                ? (details) => _handleHorizontalDragUpdate(details, width)
                : null,
            onHorizontalDragEnd: widget.isFullscreen
                ? _handleHorizontalDragEnd
                : null,
            onLongPressStart: widget.isFullscreen
                ? _handleLongPressStart
                : null,
            onLongPressEnd: widget.isFullscreen
                ? (_) => _handleLongPressFinish()
                : null,
            onLongPressCancel: widget.isFullscreen
                ? _handleLongPressFinish
                : null,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                IgnorePointer(
                  key: _videoViewKey,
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
                AnimatedSwitcher(
                  duration: SctvMotion.normal,
                  child: activeOverlay,
                ),
                if (chromeState.resumeHint != null && !chromeState.hasError)
                  Positioned(
                    left: 12,
                    bottom: widget.isFullscreen ? 66 : 46,
                    child: ResumeHintBanner(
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
                      return const Center(child: FastSpeedPill());
                    },
                  ),
                ),
                IgnorePointer(
                  child: Center(
                    child:
                        ValueListenableBuilder<
                          ({IconData icon, String label})?
                        >(
                          valueListenable: _hudNotifier,
                          builder: (context, hud, _) {
                            if (hud == null) {
                              return const SizedBox.shrink();
                            }
                            return GestureHudPill(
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
