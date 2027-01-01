import type { ProgrammeContent } from '@sctv/core';
import { useCallback, useEffect, useImperativeHandle, useMemo, useRef, useState } from 'react';
import type { MouseEvent as ReactMouseEvent, Ref, RefObject } from 'react';

import { formatPlaybackTime } from '@/lib/format-time';
import { usePreferencesStore } from '@/stores/preferences-store';
import { appToaster } from '@/ui/Toaster';
import { usePlaybackProgress } from './use-playback-progress';
import { usePlayerOverlays } from './use-player-overlays';
import type { UsePlayerOverlaysResult } from './use-player-overlays';

export const PLAYER_OSD_DURATION_MS = 1200;
export const PLAYBACK_RATE_OPTIONS = [2, 1.5, 1.25, 1, 0.75, 0.5] as const;

export type CinemaQuality = 'hd' | 'sd';

/**
 * Imperative control handle exposed by `CinemaPlayer` via React 19 `ref`
 * for watch-page keyboard shortcuts and programmatic playback tests.
 */
export interface CinemaPlayerHandle {
  togglePlay: () => void;
  seekBy: (deltaSeconds: number) => void;
  adjustVolume: (delta: number) => void;
  toggleMute: () => void;
  toggleFullscreen: () => void;
}

function clamp(value: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, value));
}

function isTouchPointerEvent(event: ReactMouseEvent<HTMLElement>): boolean {
  const nativeEvent = event.nativeEvent as PointerEvent | MouseEvent;
  if ('pointerType' in nativeEvent && nativeEvent.pointerType === 'touch') {
    return true;
  }

  if (typeof navigator !== 'undefined') {
    return /Android|iPhone|iPad|iPod/i.test(navigator.userAgent);
  }

  return false;
}

export interface UseCinemaPlayerParams {
  programmeId: string;
  programmeName: string;
  dateId: string;
  broadcastDate: string | null;
  content: ProgrammeContent | null;
  hasNext: boolean;
  onNext?: (() => void) | undefined;
  streamUrlBuilder: (videoUrl: string) => string;
  handleRef?: Ref<CinemaPlayerHandle> | undefined;
}

export interface UseCinemaPlayerResult {
  setControllerEl: (node: HTMLElement | null) => void;
  videoRef: RefObject<HTMLVideoElement | null>;
  videoKey: string | null;
  activeSrc: string | null;
  activeQuality: CinemaQuality;
  hasSdQuality: boolean;
  isPlayable: boolean;
  isPaused: boolean;
  isMuted: boolean;
  isFullscreen: boolean;
  isBuffering: boolean;
  mediaError: boolean;
  notice: string | null;
  playbackRate: number;
  autoPlay: boolean;
  autoPlayNext: boolean;
  overlays: UsePlayerOverlaysResult;
  switchQuality: (nextQuality: CinemaQuality) => void;
  selectPlaybackRate: (rate: number) => void;
  toggleAutoPlay: () => void;
  toggleAutoPlayNext: () => void;
  togglePlay: () => void;
  toggleMute: () => void;
  toggleFullscreen: () => void;
  retryPlayback: () => void;
  handleVideoClick: (event: ReactMouseEvent<HTMLVideoElement>) => void;
  handleVideoDoubleClick: (event: ReactMouseEvent<HTMLVideoElement>) => void;
  handleCenterPlayClick: () => void;
  handleLoadedMetadata: () => void;
  handleTimeUpdate: () => void;
  handlePlay: () => void;
  handlePause: () => void;
  handleVolumeChange: () => void;
  handleWaiting: () => void;
  handlePlaying: () => void;
  handleCanPlay: () => void;
  handleEnded: () => void;
  handleRateChange: () => void;
  handleError: () => void;
}

/**
 * Orchestrates HTML5 `<video>` playback inside Media Chrome:
 * - Quality switching (`原画 / 标清`) with seamless timestamp & play-state preservation
 * - Bidirectional `playbackRate`, `autoPlay`, and `autoPlayNext` preference sync
 * - Watch-history persistence, auto-play-next, and error recovery
 * - Centered text-only OSD notices for keyboard shortcuts (`M`, `↑/↓`, `←/→`)
 * - 0ms instant single-click play/pause with double-click fullscreen state restoration
 */
export function useCinemaPlayer({
  programmeId,
  programmeName,
  dateId,
  broadcastDate,
  content,
  hasNext,
  onNext,
  streamUrlBuilder,
  handleRef,
}: UseCinemaPlayerParams): UseCinemaPlayerResult {
  const controllerRef = useRef<HTMLElement | null>(null);
  const videoRef = useRef<HTMLVideoElement | null>(null);

  const setControllerEl = useCallback((node: HTMLElement | null) => {
    controllerRef.current = node;
  }, []);

  const metadataLoadedRef = useRef<boolean>(false);
  const expectedRateRef = useRef<number | null>(null);
  const autoAdvancePendingRef = useRef<boolean>(false);
  const retryAutoPlayPendingRef = useRef<boolean>(false);
  const shouldAutoPlaySessionRef = useRef<boolean>(false);
  const pendingQualityRestoreRef = useRef<{ time: number; shouldResume: boolean } | null>(null);
  const preClickPausedRef = useRef<boolean | null>(null);
  const noticeTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  const playbackRate = usePreferencesStore((state) => state.playbackRate);
  const autoPlay = usePreferencesStore((state) => state.autoPlay);
  const autoPlayNext = usePreferencesStore((state) => state.autoPlayNext);
  const updatePreferences = usePreferencesStore((state) => state.update);

  const contentId = content?.id ?? null;
  const contentVideoUrl = content?.videoUrl ?? null;
  const contentStandardVideoUrl = content?.standardVideoUrl ?? null;
  const isPlayable = Boolean(content?.playable && contentVideoUrl);

  const [qualityState, setQualityState] = useState<{
    contentId: string | null;
    quality: CinemaQuality;
  }>({ contentId, quality: 'hd' });
  const [errorKey, setErrorKey] = useState<string | null>(null);
  const [retryNonce, setRetryNonce] = useState<number>(0);
  const [isPaused, setIsPaused] = useState<boolean>(true);
  const [isMuted, setIsMuted] = useState<boolean>(false);
  const [isFullscreen, setIsFullscreen] = useState<boolean>(false);
  const [isBuffering, setIsBuffering] = useState<boolean>(false);
  const [notice, setNotice] = useState<string | null>(null);

  const activeQuality: CinemaQuality =
    qualityState.contentId === contentId ? qualityState.quality : 'hd';
  const qualityLabel = activeQuality === 'sd' ? '标清' : '原画';

  const hdStreamUrl = useMemo(
    () => (contentVideoUrl ? streamUrlBuilder(contentVideoUrl) : null),
    [contentVideoUrl, streamUrlBuilder],
  );

  const sdStreamUrl = useMemo(
    () => (contentStandardVideoUrl ? streamUrlBuilder(contentStandardVideoUrl) : null),
    [contentStandardVideoUrl, streamUrlBuilder],
  );

  const hasSdQuality = Boolean(sdStreamUrl);
  const activeRawMediaUrl =
    activeQuality === 'sd' && contentStandardVideoUrl ? contentStandardVideoUrl : contentVideoUrl;
  const activeSrc =
    isPlayable && hdStreamUrl
      ? activeQuality === 'sd' && sdStreamUrl
        ? sdStreamUrl
        : hdStreamUrl
      : null;

  const videoKey = contentId && isPlayable ? `${contentId}:${retryNonce}` : null;
  const mediaError = videoKey !== null && errorKey === videoKey;

  const overlays = usePlayerOverlays({
    controllerRef,
    videoRef,
    activeSrc,
    activeRawMediaUrl,
    qualityLabel,
    playbackRate,
  });

  const { closeAll: closeAllOverlays, consumeDismissedPointerClick } = overlays;

  const progress = usePlaybackProgress({
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    content,
  });

  const { resetSession, recordPosition, flushOnTeardown, restoreResumePosition } = progress;

  const latestRef = useRef({
    hasNext,
    onNext,
    playbackRate,
    autoPlay,
    autoPlayNext,
    hasActiveOverlay: overlays.hasActiveOverlay,
    updatePreferences,
  });

  useEffect(() => {
    latestRef.current = {
      hasNext,
      onNext,
      playbackRate,
      autoPlay,
      autoPlayNext,
      hasActiveOverlay: overlays.hasActiveOverlay,
      updatePreferences,
    };
  }, [
    hasNext,
    onNext,
    playbackRate,
    autoPlay,
    autoPlayNext,
    overlays.hasActiveOverlay,
    updatePreferences,
  ]);

  const showNotice = useCallback((message: string) => {
    setNotice(message);
    if (noticeTimerRef.current !== null) {
      clearTimeout(noticeTimerRef.current);
    }
    noticeTimerRef.current = setTimeout(() => {
      noticeTimerRef.current = null;
      setNotice(null);
    }, PLAYER_OSD_DURATION_MS);
  }, []);

  // Reset per-video playback session cleanly whenever the active video changes
  // or the user retries after an error, flushing any unsaved progress on teardown.
  useEffect(() => {
    if (!videoKey) {
      return;
    }

    resetSession();
    metadataLoadedRef.current = false;
    expectedRateRef.current = null;
    pendingQualityRestoreRef.current = null;
    preClickPausedRef.current = null;

    shouldAutoPlaySessionRef.current =
      latestRef.current.autoPlay ||
      autoAdvancePendingRef.current ||
      retryAutoPlayPendingRef.current;
    autoAdvancePendingRef.current = false;
    retryAutoPlayPendingRef.current = false;

    const video = videoRef.current;
    if (video) {
      const savedRate = latestRef.current.playbackRate;
      if (video.playbackRate !== savedRate) {
        expectedRateRef.current = savedRate;
        video.playbackRate = savedRate;
      }
    }

    return () => {
      preClickPausedRef.current = null;
      flushOnTeardown();
    };
  }, [videoKey, resetSession, flushOnTeardown]);

  // Clear pending OSD timer on unmount.
  useEffect(() => {
    return () => {
      if (noticeTimerRef.current !== null) {
        clearTimeout(noticeTimerRef.current);
        noticeTimerRef.current = null;
      }
    };
  }, []);

  // Sync external preference updates (including cross-tab storage sync) onto the
  // live `<video>` element without remounting playback.
  useEffect(() => {
    const video = videoRef.current;
    if (!video) {
      return;
    }

    if (video.playbackRate !== playbackRate) {
      expectedRateRef.current = playbackRate;
      video.playbackRate = playbackRate;
    }
  }, [playbackRate]);

  // Track fullscreen state so context-menu labels stay accurate.
  useEffect(() => {
    if (typeof document === 'undefined') {
      return;
    }

    const handleFullscreenChange = () => {
      setIsFullscreen(Boolean(document.fullscreenElement));
    };

    document.addEventListener('fullscreenchange', handleFullscreenChange);
    return () => {
      document.removeEventListener('fullscreenchange', handleFullscreenChange);
    };
  }, []);

  const togglePlay = useCallback(() => {
    const video = videoRef.current;
    if (!video) {
      return;
    }

    if (video.paused || video.ended) {
      void video.play().catch(() => {});
    } else {
      video.pause();
    }
  }, []);

  const toggleFullscreen = useCallback(() => {
    if (typeof document === 'undefined') {
      return;
    }

    const host = controllerRef.current ?? videoRef.current;
    if (!host) {
      return;
    }

    if (document.fullscreenElement) {
      void document.exitFullscreen?.().catch(() => {});
    } else {
      void host.requestFullscreen?.().catch(() => {});
    }
  }, []);

  const toggleMute = useCallback(() => {
    const video = videoRef.current;
    if (!video) {
      return;
    }

    const nextMuted = !video.muted;
    video.muted = nextMuted;
    setIsMuted(nextMuted);
    const percent = Math.round((Number.isFinite(video.volume) ? video.volume : 1) * 100);
    showNotice(nextMuted ? '已静音' : `取消静音 · 音量 ${percent}%`);
  }, [showNotice]);

  useImperativeHandle(
    handleRef,
    () => ({
      togglePlay,
      seekBy(deltaSeconds: number) {
        const video = videoRef.current;
        if (!video) {
          return;
        }

        const duration = Number.isFinite(video.duration) ? video.duration : 0;
        const current = Number.isFinite(video.currentTime) ? video.currentTime : 0;
        const target =
          duration > 0
            ? clamp(current + deltaSeconds, 0, duration)
            : Math.max(0, current + deltaSeconds);
        video.currentTime = target;

        const step = Math.abs(Math.round(deltaSeconds));
        const direction = deltaSeconds >= 0 ? '快进' : '快退';
        const position =
          duration > 0
            ? `${formatPlaybackTime(target)} / ${formatPlaybackTime(duration)}`
            : formatPlaybackTime(target);
        showNotice(`${direction} ${step} 秒 · ${position}`);
      },
      adjustVolume(delta: number) {
        const video = videoRef.current;
        if (!video) {
          return;
        }

        const currentVolume = Number.isFinite(video.volume) ? video.volume : 1;
        const nextVolume = clamp(currentVolume + delta, 0, 1);
        video.volume = nextVolume;
        if (nextVolume > 0 && video.muted) {
          video.muted = false;
          setIsMuted(false);
        }
        showNotice(`音量 ${Math.round(nextVolume * 100)}%`);
      },
      toggleMute,
      toggleFullscreen,
    }),
    [togglePlay, toggleMute, toggleFullscreen, showNotice],
  );

  const switchQuality = useCallback(
    (nextQuality: CinemaQuality) => {
      closeAllOverlays();

      if (nextQuality === activeQuality || !contentId) {
        return;
      }
      if (nextQuality === 'sd' && !sdStreamUrl) {
        return;
      }

      const video = videoRef.current;
      if (video) {
        pendingQualityRestoreRef.current = {
          time: Number.isFinite(video.currentTime) ? video.currentTime : 0,
          shouldResume: !video.paused && !video.ended,
        };
      }

      metadataLoadedRef.current = false;
      setErrorKey(null);
      setQualityState({ contentId, quality: nextQuality });
      appToaster.create({
        type: 'info',
        title: nextQuality === 'sd' ? '已切换至标清画质' : '已切换至原画画质',
      });
    },
    [activeQuality, contentId, sdStreamUrl, closeAllOverlays],
  );

  const selectPlaybackRate = useCallback(
    (rate: number) => {
      closeAllOverlays();
      updatePreferences({ playbackRate: rate });
      showNotice(`倍速 ${rate}x`);
    },
    [closeAllOverlays, updatePreferences, showNotice],
  );

  const toggleAutoPlay = useCallback(() => {
    updatePreferences({ autoPlay: !latestRef.current.autoPlay });
  }, [updatePreferences]);

  const toggleAutoPlayNext = useCallback(() => {
    updatePreferences({ autoPlayNext: !latestRef.current.autoPlayNext });
  }, [updatePreferences]);

  const retryPlayback = useCallback(() => {
    retryAutoPlayPendingRef.current = true;
    closeAllOverlays();
    setErrorKey(null);
    setIsBuffering(false);
    setIsPaused(true);
    setRetryNonce((prev) => prev + 1);
  }, [closeAllOverlays]);

  const handleVideoClick = useCallback(
    (event: ReactMouseEvent<HTMLVideoElement>) => {
      if (event.button !== 0 || isTouchPointerEvent(event)) {
        return;
      }

      // If this click just dismissed an open player menu/panel on pointerdown,
      // absorb the click so closing a menu never accidentally pauses playback.
      if (consumeDismissedPointerClick() || latestRef.current.hasActiveOverlay) {
        preClickPausedRef.current = null;
        closeAllOverlays();
        return;
      }

      const video = videoRef.current;
      if (!video) {
        return;
      }

      // Respond immediately on the first click (0ms lag like Space/YouTube) and
      // remember the prior play state so a follow-up `dblclick` can restore it.
      if (event.detail <= 1) {
        preClickPausedRef.current = video.paused || video.ended;
        togglePlay();
      }
    },
    [consumeDismissedPointerClick, closeAllOverlays, togglePlay],
  );

  const handleVideoDoubleClick = useCallback(
    (event: ReactMouseEvent<HTMLVideoElement>) => {
      if (event.button !== 0 || isTouchPointerEvent(event)) {
        return;
      }

      const video = videoRef.current;
      const wasPausedBeforeClick = preClickPausedRef.current;
      preClickPausedRef.current = null;

      toggleFullscreen();

      if (video && wasPausedBeforeClick !== null) {
        if (wasPausedBeforeClick && !video.paused) {
          video.pause();
        } else if (!wasPausedBeforeClick && video.paused) {
          void video.play().catch(() => {});
        }
      }
    },
    [toggleFullscreen],
  );

  const handleCenterPlayClick = useCallback(() => {
    if (consumeDismissedPointerClick() || latestRef.current.hasActiveOverlay) {
      closeAllOverlays();
      return;
    }

    togglePlay();
  }, [consumeDismissedPointerClick, closeAllOverlays, togglePlay]);

  const handleLoadedMetadata = useCallback(() => {
    const video = videoRef.current;
    if (!video || !contentId) {
      return;
    }

    metadataLoadedRef.current = true;

    const savedRate = latestRef.current.playbackRate;
    if (video.playbackRate !== savedRate) {
      expectedRateRef.current = savedRate;
      video.playbackRate = savedRate;
    }

    const pendingQualityRestore = pendingQualityRestoreRef.current;
    if (pendingQualityRestore !== null) {
      pendingQualityRestoreRef.current = null;
      const duration = Number.isFinite(video.duration) ? video.duration : 0;
      const clampedTime =
        duration > 0
          ? clamp(pendingQualityRestore.time, 0, Math.max(0, duration - 0.5))
          : Math.max(0, pendingQualityRestore.time);
      video.currentTime = clampedTime;

      if (pendingQualityRestore.shouldResume && video.paused) {
        void video.play().catch(() => {});
      }
      return;
    }

    restoreResumePosition(video, contentId);

    if (shouldAutoPlaySessionRef.current && video.paused) {
      void video.play().catch(() => {});
    }
  }, [contentId, restoreResumePosition]);

  const handleTimeUpdate = useCallback(() => {
    const video = videoRef.current;
    if (!video) {
      return;
    }
    recordPosition(video.currentTime, video.duration, false);
  }, [recordPosition]);

  const handlePlay = useCallback(() => {
    setIsPaused(false);
  }, []);

  const handlePause = useCallback(() => {
    setIsPaused(true);
    setIsBuffering(false);
    const video = videoRef.current;
    if (video) {
      recordPosition(video.currentTime, video.duration, true);
    }
  }, [recordPosition]);

  const handleVolumeChange = useCallback(() => {
    const video = videoRef.current;
    if (video) {
      setIsMuted(Boolean(video.muted || video.volume === 0));
    }
  }, []);

  const handleWaiting = useCallback(() => {
    setIsBuffering(true);
  }, []);

  const handlePlaying = useCallback(() => {
    setIsPaused(false);
    setIsBuffering(false);
  }, []);

  const handleCanPlay = useCallback(() => {
    setIsBuffering(false);
  }, []);

  const handleEnded = useCallback(() => {
    setIsPaused(true);
    setIsBuffering(false);

    const video = videoRef.current;
    if (video) {
      const duration = Math.max(
        Number.isFinite(video.duration) ? video.duration : 0,
        Number.isFinite(video.currentTime) ? video.currentTime : 0,
      );
      recordPosition(duration, duration, true);
    }

    const snapshot = latestRef.current;
    if (snapshot.autoPlayNext && snapshot.hasNext && snapshot.onNext) {
      autoAdvancePendingRef.current = true;
      snapshot.onNext();
    }
  }, [recordPosition]);

  const handleRateChange = useCallback(() => {
    const video = videoRef.current;
    if (!video || !metadataLoadedRef.current) {
      return;
    }

    const nextRate = video.playbackRate;
    if (expectedRateRef.current !== null && nextRate === expectedRateRef.current) {
      expectedRateRef.current = null;
      return;
    }
    expectedRateRef.current = null;

    if (
      Number.isFinite(nextRate) &&
      nextRate >= 0.5 &&
      nextRate <= 4 &&
      nextRate !== latestRef.current.playbackRate
    ) {
      latestRef.current.updatePreferences({ playbackRate: nextRate });
    }
  }, []);

  const handleError = useCallback(() => {
    setIsBuffering(false);
    setIsPaused(true);
    if (videoKey !== null) {
      setErrorKey(videoKey);
    }
  }, [videoKey]);

  return {
    setControllerEl,
    videoRef,
    videoKey,
    activeSrc,
    activeQuality,
    hasSdQuality,
    isPlayable,
    isPaused,
    isMuted,
    isFullscreen,
    isBuffering,
    mediaError,
    notice,
    playbackRate,
    autoPlay,
    autoPlayNext,
    overlays,
    switchQuality,
    selectPlaybackRate,
    toggleAutoPlay,
    toggleAutoPlayNext,
    togglePlay,
    toggleMute,
    toggleFullscreen,
    retryPlayback,
    handleVideoClick,
    handleVideoDoubleClick,
    handleCenterPlayClick,
    handleLoadedMetadata,
    handleTimeUpdate,
    handlePlay,
    handlePause,
    handleVolumeChange,
    handleWaiting,
    handlePlaying,
    handleCanPlay,
    handleEnded,
    handleRateChange,
    handleError,
  };
}
