import 'package:flutter/widgets.dart';

/// Normalized lifecycle phase emitted by any [SctvVideoEngine] implementation.
enum SctvEnginePhase {
  /// No source has been loaded yet.
  idle,

  /// Native player is initializing or preparing the media source.
  loading,

  /// Media metadata is ready and playback can begin (or is paused before start).
  ready,

  /// Video is actively playing frames.
  playing,

  /// Playback is paused by the user, policy, or `autoPlay: false`.
  paused,

  /// Playback stalled temporarily while waiting for network or decoder buffers.
  buffering,

  /// Playback reached the end of the current clip naturally.
  completed,

  /// Playback encountered a fatal error described by [SctvEngineSnapshot.errorMessage].
  error,
}

/// Immutable state snapshot streamed from a [SctvVideoEngine].
final class SctvEngineSnapshot {
  /// Current normalized playback phase.
  final SctvEnginePhase phase;

  /// Current playback position.
  final Duration position;

  /// Total media duration ([Duration.zero] while unknown).
  final Duration duration;

  /// Furthest buffered position ahead of the playhead.
  final Duration bufferedPosition;

  /// Active playback rate multiplier.
  final double speed;

  /// Whether Picture-in-Picture can currently be launched on this platform/view.
  final bool isPipSupported;

  /// Whether Picture-in-Picture is currently active.
  final bool isPipActive;

  /// Localized error detail when [phase] is [SctvEnginePhase.error].
  final String? errorMessage;

  /// Creates an immutable [SctvEngineSnapshot].
  const SctvEngineSnapshot({
    required this.phase,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.speed = 1.0,
    this.isPipSupported = false,
    this.isPipActive = false,
    this.errorMessage,
  });

  /// Returns a copy with the provided fields replaced.
  SctvEngineSnapshot copyWith({
    SctvEnginePhase? phase,
    Duration? position,
    Duration? duration,
    Duration? bufferedPosition,
    double? speed,
    bool? isPipSupported,
    bool? isPipActive,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SctvEngineSnapshot(
      phase: phase ?? this.phase,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      speed: speed ?? this.speed,
      isPipSupported: isPipSupported ?? this.isPipSupported,
      isPipActive: isPipActive ?? this.isPipActive,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SctvEngineSnapshot &&
          other.phase == phase &&
          other.position == position &&
          other.duration == duration &&
          other.bufferedPosition == bufferedPosition &&
          other.speed == speed &&
          other.isPipSupported == isPipSupported &&
          other.isPipActive == isPipActive &&
          other.errorMessage == errorMessage;

  @override
  int get hashCode => Object.hash(
    phase,
    position,
    duration,
    bufferedPosition,
    speed,
    isPipSupported,
    isPipActive,
    errorMessage,
  );
}

/// Thin abstraction decoupling playback orchestration and UI from the concrete
/// video player plugin (`video_player`).
abstract interface class SctvVideoEngine {
  /// Loads a remote media stream using validated HTTP [headers] and an optional
  /// initial [startAt] seek offset.
  Future<void> loadNetwork({
    required String url,
    required Map<String, String> headers,
    Duration? startAt,
  });

  /// Loads a verified local video file or content URI with zero network access.
  Future<void> loadFile({required String path, Duration? startAt});

  /// Starts or resumes playback.
  Future<void> play();

  /// Pauses playback at the current position.
  Future<void> pause();

  /// Seeks to [position].
  Future<void> seekTo(Duration position);

  /// Sets the playback speed multiplier.
  Future<void> setSpeed(double speed);

  /// Queries whether native Picture-in-Picture is supported in the current state.
  Future<bool> isPictureInPictureSupported();

  /// Attempts to enter native Picture-in-Picture mode.
  Future<bool> enablePictureInPicture();

  /// Updates Android API 31+ automatic Picture-in-Picture entry on home-swipe.
  Future<bool> setPipAutoEnterEnabled(bool enabled);

  /// Releases the currently loaded native decoder while keeping the engine alive
  /// for subsequent Watch sessions.
  Future<void> releasePlayback();

  /// Builds the video rendering surface widget for placement inside the player frame.
  Widget buildView(BuildContext context, {BoxFit fit = BoxFit.contain});

  /// Broadcast stream of normalized engine snapshots.
  Stream<SctvEngineSnapshot> get stateStream;

  /// Broadcast stream emitting when the user explicitly dismisses Android PiP.
  Stream<void> get pipDismissedStream;

  /// Releases native player resources and closes streams.
  Future<void> dispose();
}
