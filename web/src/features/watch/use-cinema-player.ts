import type { ProgrammeContent } from '@sctv/core';
import type { Option as ArtplayerOption } from 'artplayer';
import { useCallback, useEffect, useImperativeHandle, useMemo, useRef, useState } from 'react';
import type { Ref, RefObject } from 'react';

import { usePreferencesStore } from '@/stores/preferences-store';
import { appToaster } from '@/ui/Toaster';
import {
  PLAYBACK_THEME_ACCENT,
  SETTING_NAME_AUTO_PLAY,
  SETTING_NAME_AUTO_PLAY_NEXT,
  SWITCH_OFF_ICON,
  SWITCH_ON_ICON,
  defaultCreateArtplayer,
} from './artplayer-adapter';
import type {
  CinemaPlayerFactory,
  CinemaPlayerHandle,
  CinemaPlayerInstance,
  CinemaQuality,
} from './artplayer-adapter';
import { usePlaybackProgress } from './use-playback-progress';

function clamp(value: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, value));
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
  createPlayer?: CinemaPlayerFactory | undefined;
  handleRef?: Ref<CinemaPlayerHandle> | undefined;
}

export interface UseCinemaPlayerResult {
  containerRef: RefObject<HTMLDivElement | null>;
  isPlayable: boolean;
  mediaError: boolean;
  retryPlayback: () => void;
}

/**
 * Orchestrates the `Artplayer` mount lifecycle, quality switching (`原画 / 标清`),
 * playback-rate and preference sync, auto-play-next, error recovery, and
 * imperative keyboard-shortcut handle.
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
  createPlayer = defaultCreateArtplayer,
  handleRef,
}: UseCinemaPlayerParams): UseCinemaPlayerResult {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const playerRef = useRef<CinemaPlayerInstance | null>(null);
  const metadataLoadedRef = useRef<boolean>(false);
  const expectedRateRef = useRef<number | null>(null);
  const activeQualityRef = useRef<CinemaQuality>('hd');
  const mountedContentIdRef = useRef<string | null>(null);
  const autoAdvancePendingRef = useRef<boolean>(false);
  const retryAutoPlayPendingRef = useRef<boolean>(false);

  const playbackRate = usePreferencesStore((state) => state.playbackRate);
  const autoPlay = usePreferencesStore((state) => state.autoPlay);
  const autoPlayNext = usePreferencesStore((state) => state.autoPlayNext);
  const updatePreferences = usePreferencesStore((state) => state.update);

  const [errorContentKey, setErrorContentKey] = useState<string | null>(null);
  const [retryNonce, setRetryNonce] = useState<number>(0);

  const contentId = content?.id ?? null;
  const contentCoverUrl = content?.coverUrl ?? null;
  const contentVideoUrl = content?.videoUrl ?? null;
  const contentStandardVideoUrl = content?.standardVideoUrl ?? null;
  const isPlayable = Boolean(content?.playable && contentVideoUrl);

  const currentErrorKey = contentId ? `${contentId}:${retryNonce}` : null;
  const mediaError = currentErrorKey !== null && errorContentKey === currentErrorKey;

  const progress = usePlaybackProgress({
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    content,
  });

  // Keep latest mutable callbacks/preferences in a ref so preference changes
  // never tear down and recreate the active Artplayer instance.
  const latestRef = useRef({
    hasNext,
    onNext,
    playbackRate,
    autoPlay,
    autoPlayNext,
    updatePreferences,
  });

  useEffect(() => {
    latestRef.current = {
      hasNext,
      onNext,
      playbackRate,
      autoPlay,
      autoPlayNext,
      updatePreferences,
    };
  }, [hasNext, onNext, playbackRate, autoPlay, autoPlayNext, updatePreferences]);

  const hdStreamUrl = useMemo(
    () => (contentVideoUrl ? streamUrlBuilder(contentVideoUrl) : null),
    [contentVideoUrl, streamUrlBuilder],
  );

  const sdStreamUrl = useMemo(
    () => (contentStandardVideoUrl ? streamUrlBuilder(contentStandardVideoUrl) : null),
    [contentStandardVideoUrl, streamUrlBuilder],
  );

  const { resetSession, recordPosition, flushOnTeardown, restoreResumePosition } = progress;

  useEffect(() => {
    const container = containerRef.current;

    if (!container || !contentId || !isPlayable || !hdStreamUrl) {
      mountedContentIdRef.current = null;
      activeQualityRef.current = 'hd';
      playerRef.current = null;
      return;
    }

    if (mountedContentIdRef.current !== contentId) {
      mountedContentIdRef.current = contentId;
      activeQualityRef.current = 'hd';
    }

    const initialUrl = activeQualityRef.current === 'sd' && sdStreamUrl ? sdStreamUrl : hdStreamUrl;

    resetSession();
    metadataLoadedRef.current = false;
    expectedRateRef.current = null;

    const shouldAutoPlay =
      latestRef.current.autoPlay ||
      autoAdvancePendingRef.current ||
      retryAutoPlayPendingRef.current;
    autoAdvancePendingRef.current = false;
    retryAutoPlayPendingRef.current = false;

    let activeInstance: CinemaPlayerInstance | null = null;

    const qualityControls: NonNullable<ArtplayerOption['controls']> = sdStreamUrl
      ? [
          {
            name: 'quality',
            position: 'right',
            index: 10,
            html: activeQualityRef.current === 'sd' ? '标清' : '原画',
            selector: [
              {
                default: activeQualityRef.current === 'hd',
                html: '原画',
                value: 'hd',
              },
              {
                default: activeQualityRef.current === 'sd',
                html: '标清',
                value: 'sd',
              },
            ],
            onSelect(selector) {
              const nextQuality: CinemaQuality = selector.value === 'sd' ? 'sd' : 'hd';

              if (nextQuality === activeQualityRef.current) {
                return selector.html;
              }

              const targetUrl = nextQuality === 'sd' ? sdStreamUrl : hdStreamUrl;
              if (!targetUrl) {
                return selector.html;
              }

              activeQualityRef.current = nextQuality;
              setErrorContentKey(null);
              metadataLoadedRef.current = false;
              activeInstance?.switchQuality(targetUrl);
              appToaster.create({
                type: 'info',
                title: nextQuality === 'sd' ? '已切换至标清画质' : '已切换至原画画质',
              });

              return selector.html;
            },
          },
        ]
      : [];

    const option: ArtplayerOption = {
      container,
      url: initialUrl,
      ...(contentCoverUrl ? { poster: contentCoverUrl } : {}),
      autoplay: shouldAutoPlay,
      lang: 'zh-cn',
      theme: PLAYBACK_THEME_ACCENT,
      pip: true,
      fullscreen: true,
      fullscreenWeb: true,
      miniProgressBar: true,
      setting: true,
      playbackRate: true,
      hotkey: false,
      playsInline: true,
      mutex: true,
      backdrop: true,
      icons: {
        switchOn: SWITCH_ON_ICON,
        switchOff: SWITCH_OFF_ICON,
      },
      controls: qualityControls,
      settings: [
        {
          name: SETTING_NAME_AUTO_PLAY,
          html: '自动播放',
          switch: latestRef.current.autoPlay,
          onSwitch(item) {
            const nextValue = !item.switch;
            latestRef.current.updatePreferences({ autoPlay: nextValue });
            return nextValue;
          },
        },
        {
          name: SETTING_NAME_AUTO_PLAY_NEXT,
          html: '自动连播',
          switch: latestRef.current.autoPlayNext,
          onSwitch(item) {
            const nextValue = !item.switch;
            latestRef.current.updatePreferences({ autoPlayNext: nextValue });
            return nextValue;
          },
        },
      ],
    };

    const instance = createPlayer(option);
    activeInstance = instance;
    playerRef.current = instance;

    const applySavedPlaybackRate = () => {
      const savedRate = latestRef.current.playbackRate;
      if (instance.playbackRate !== savedRate) {
        expectedRateRef.current = savedRate;
        instance.playbackRate = savedRate;
      }
    };

    applySavedPlaybackRate();

    const handleLoadedMetadata = () => {
      metadataLoadedRef.current = true;
      applySavedPlaybackRate();
      restoreResumePosition(instance, contentId);

      if (shouldAutoPlay && !instance.playing) {
        instance.play();
      }
    };

    const handleTimeUpdate = () => {
      recordPosition(instance.currentTime, instance.duration, false);
    };

    const handlePause = () => {
      recordPosition(instance.currentTime, instance.duration, true);
    };

    const handleEnded = () => {
      const duration = Math.max(instance.duration, instance.currentTime);
      recordPosition(duration, duration, true);

      const snapshot = latestRef.current;
      if (snapshot.autoPlayNext && snapshot.hasNext && snapshot.onNext) {
        autoAdvancePendingRef.current = true;
        snapshot.onNext();
      }
    };

    const handleRateChange = () => {
      if (!metadataLoadedRef.current) {
        return;
      }

      const nextRate = instance.playbackRate;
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
    };

    const handleError = () => {
      setErrorContentKey(currentErrorKey);
    };

    instance.on('video:loadedmetadata', handleLoadedMetadata);
    instance.on('video:timeupdate', handleTimeUpdate);
    instance.on('video:pause', handlePause);
    instance.on('video:ended', handleEnded);
    instance.on('video:ratechange', handleRateChange);
    instance.on('video:error', handleError);

    const videoEl = instance.video;
    if (videoEl) {
      videoEl.addEventListener('error', handleError);
    }

    return () => {
      if (videoEl) {
        videoEl.removeEventListener('error', handleError);
      }

      flushOnTeardown();
      instance.destroy();
      playerRef.current = null;
    };
  }, [
    contentId,
    contentCoverUrl,
    currentErrorKey,
    isPlayable,
    hdStreamUrl,
    sdStreamUrl,
    createPlayer,
    resetSession,
    recordPosition,
    flushOnTeardown,
    restoreResumePosition,
  ]);

  // Sync external preference updates (including cross-tab storage sync) onto
  // the live player instance without rebuilding it.
  useEffect(() => {
    const instance = playerRef.current;

    if (!instance) {
      return;
    }

    if (instance.playbackRate !== playbackRate) {
      expectedRateRef.current = playbackRate;
      instance.playbackRate = playbackRate;
    }

    instance.syncSettingSwitch?.(SETTING_NAME_AUTO_PLAY, autoPlay);
    instance.syncSettingSwitch?.(SETTING_NAME_AUTO_PLAY_NEXT, autoPlayNext);
  }, [playbackRate, autoPlay, autoPlayNext]);

  useImperativeHandle(
    handleRef,
    () => ({
      togglePlay() {
        playerRef.current?.togglePlay();
      },
      seekBy(deltaSeconds: number) {
        const instance = playerRef.current;
        if (!instance) {
          return;
        }
        const duration = instance.duration;
        const target =
          duration > 0
            ? clamp(instance.currentTime + deltaSeconds, 0, duration)
            : Math.max(0, instance.currentTime + deltaSeconds);
        instance.setCurrentTime(target);
      },
      adjustVolume(delta: number) {
        const instance = playerRef.current;
        if (!instance) {
          return;
        }
        const nextVolume = clamp(instance.volume + delta, 0, 1);
        instance.setVolume(nextVolume);
        if (nextVolume > 0 && instance.muted) {
          instance.setMuted(false);
        }
      },
      toggleMute() {
        const instance = playerRef.current;
        if (!instance) {
          return;
        }
        instance.setMuted(!instance.muted);
      },
      toggleFullscreen() {
        playerRef.current?.toggleFullscreen();
      },
    }),
    [],
  );

  const retryPlayback = useCallback(() => {
    retryAutoPlayPendingRef.current = true;
    setErrorContentKey(null);
    setRetryNonce((prev) => prev + 1);
  }, []);

  return {
    containerRef,
    isPlayable,
    mediaError,
    retryPlayback,
  };
}
