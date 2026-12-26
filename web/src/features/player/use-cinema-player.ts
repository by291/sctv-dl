import type { ProgrammeContent } from '@sctv/core';
import type { Option as ArtplayerOption } from 'artplayer';
import {
  useCallback,
  useEffect,
  useImperativeHandle,
  useMemo,
  useRef,
  useState,
} from 'react';
import type { ForwardedRef, RefObject } from 'react';

import { usePreferencesStore } from '../../services/storage/preferences-store.js';
import { useWatchHistoryStore } from '../../services/storage/watch-history-store.js';
import { appToaster } from '../../ui/Toaster.js';
import { formatPlaybackTime } from '../history/watch-progress.js';
import {
  PLAYBACK_THEME_ACCENT,
  SWITCH_OFF_ICON,
  SWITCH_ON_ICON,
  defaultCreateArtplayer,
} from './artplayer-adapter.js';
import type {
  CinemaPlayerFactory,
  CinemaPlayerHandle,
  CinemaPlayerInstance,
  CinemaQuality,
} from './artplayer-adapter.js';

const PROGRESS_SAVE_INTERVAL_MS = 4_000;
const MINIMUM_RESUME_SECONDS = 5;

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
  handleRef: ForwardedRef<CinemaPlayerHandle>;
}

export interface UseCinemaPlayerResult {
  containerRef: RefObject<HTMLDivElement | null>;
  isPlayable: boolean;
  mediaError: boolean;
  retryPlayback: () => void;
}

/**
 * Encapsulates the full `Artplayer` lifecycle: mounting, quality switching
 * (`原画 / 标清`), playback-rate persistence, auto-resume with toast notice,
 * throttled watch-history recording, auto-play-next, error recovery, and
 * imperative keyboard-shortcut handle wiring.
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
  const lastSavedAtRef = useRef<number>(0);
  const lastPositionRef = useRef<{ time: number; duration: number }>({
    time: 0,
    duration: 0,
  });
  const hasResumedRef = useRef<boolean>(false);
  const metadataLoadedRef = useRef<boolean>(false);
  const expectedRateRef = useRef<number | null>(null);
  const activeQualityRef = useRef<CinemaQuality>('hd');
  const mountedContentIdRef = useRef<string | null>(null);
  const autoAdvancePendingRef = useRef<boolean>(false);
  const retryAutoPlayPendingRef = useRef<boolean>(false);

  // Select primitive preference fields so React 19 + Zustand v5 stay stable.
  const playbackRate = usePreferencesStore((state) => state.playbackRate);
  const autoPlay = usePreferencesStore((state) => state.autoPlay);
  const autoPlayNext = usePreferencesStore((state) => state.autoPlayNext);
  const updatePreferences = usePreferencesStore((state) => state.update);

  const [mediaError, setMediaError] = useState<boolean>(false);
  const [retryNonce, setRetryNonce] = useState<number>(0);
  const [trackedContentId, setTrackedContentId] = useState<string | null>(
    content?.id ?? null,
  );

  // Reset error state synchronously when switching episodes so the new video
  // never flashes a stale error overlay for a single frame.
  const nextContentId = content?.id ?? null;
  if (nextContentId !== trackedContentId) {
    setTrackedContentId(nextContentId);
    setMediaError(false);
  }

  // Keep latest callbacks/preferences in refs so Artplayer listeners never
  // trigger unnecessary player teardown/re-creation.
  const latestRef = useRef({
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    content,
    hasNext,
    onNext,
    playbackRate,
    autoPlay,
    autoPlayNext,
    updatePreferences,
  });

  useEffect(() => {
    latestRef.current = {
      programmeId,
      programmeName,
      dateId,
      broadcastDate,
      content,
      hasNext,
      onNext,
      playbackRate,
      autoPlay,
      autoPlayNext,
      updatePreferences,
    };
  }, [
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    content,
    hasNext,
    onNext,
    playbackRate,
    autoPlay,
    autoPlayNext,
    updatePreferences,
  ]);

  const isPlayable = Boolean(content && content.playable && content.videoUrl);

  const hdStreamUrl = useMemo(() => {
    if (!content?.videoUrl) {
      return null;
    }
    return streamUrlBuilder(content.videoUrl);
  }, [content?.videoUrl, streamUrlBuilder]);

  const sdStreamUrl = useMemo(() => {
    if (!content?.standardVideoUrl) {
      return null;
    }
    return streamUrlBuilder(content.standardVideoUrl);
  }, [content?.standardVideoUrl, streamUrlBuilder]);

  const persistProgress = useCallback(
    (timeSeconds: number, durationSeconds: number, force: boolean) => {
      const snapshot = latestRef.current;
      const activeContent = snapshot.content;
      if (!activeContent || !activeContent.videoUrl) {
        return;
      }

      const safeTime = Number.isFinite(timeSeconds)
        ? Math.max(0, timeSeconds)
        : 0;
      const safeDuration = Number.isFinite(durationSeconds)
        ? Math.max(0, durationSeconds)
        : 0;

      if (safeTime <= 0 && safeDuration <= 0) {
        return;
      }

      const now = Date.now();
      if (!force && now - lastSavedAtRef.current < PROGRESS_SAVE_INTERVAL_MS) {
        return;
      }

      lastSavedAtRef.current = now;
      useWatchHistoryStore.getState().record({
        programmeId: snapshot.programmeId,
        programmeName: snapshot.programmeName,
        dateId: snapshot.dateId,
        date: snapshot.broadcastDate ?? '',
        contentId: activeContent.id,
        title: activeContent.title,
        coverUrl: activeContent.coverUrl,
        videoUrl: activeContent.videoUrl,
        positionSeconds: safeTime,
        durationSeconds: safeDuration,
      });
    },
    [],
  );

  // Mount and tear down Artplayer cleanly whenever the active playable item
  // or retry nonce changes. Quality switches use `switchQuality()` in-place.
  useEffect(() => {
    const container = containerRef.current;
    if (!container || !content || !isPlayable || !hdStreamUrl) {
      mountedContentIdRef.current = null;
      activeQualityRef.current = 'hd';
      playerRef.current = null;
      return;
    }

    if (mountedContentIdRef.current !== content.id) {
      mountedContentIdRef.current = content.id;
      activeQualityRef.current = 'hd';
    }

    const initialUrl =
      activeQualityRef.current === 'sd' && sdStreamUrl
        ? sdStreamUrl
        : hdStreamUrl;

    hasResumedRef.current = false;
    metadataLoadedRef.current = false;
    expectedRateRef.current = null;
    lastSavedAtRef.current = 0;
    lastPositionRef.current = { time: 0, duration: 0 };

    // Honour the user's `autoPlay` preference on open/switch, while still
    // starting playback automatically after `自动连播` advance or error retry.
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
              const nextQuality: CinemaQuality =
                selector.value === 'sd' ? 'sd' : 'hd';
              if (nextQuality === activeQualityRef.current) {
                return selector.html;
              }

              const targetUrl =
                nextQuality === 'sd' ? sdStreamUrl : hdStreamUrl;
              if (!targetUrl) {
                return selector.html;
              }

              activeQualityRef.current = nextQuality;
              setMediaError(false);
              // Reset before swapping streams so any browser-emitted `ratechange`
              // to 1x during reload cannot overwrite the persisted playbackRate.
              metadataLoadedRef.current = false;
              activeInstance?.switchQuality(targetUrl);
              appToaster.create({
                type: 'info',
                title:
                  nextQuality === 'sd'
                    ? '已切换至标清画质'
                    : '已切换至原画画质',
              });

              return selector.html;
            },
          },
        ]
      : [];

    const option: ArtplayerOption = {
      container,
      url: initialUrl,
      ...(content.coverUrl ? { poster: content.coverUrl } : {}),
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
          html: '自动播放',
          switch: latestRef.current.autoPlay,
          onSwitch(item) {
            const nextValue = !item.switch;
            latestRef.current.updatePreferences({ autoPlay: nextValue });
            return nextValue;
          },
        },
        {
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

    // Apply persisted speed preference defensively before and after metadata
    // load; guard programmatic assignments so they do not echo back into storage.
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

      const duration = instance.duration;
      lastPositionRef.current.duration = duration;

      if (hasResumedRef.current) {
        return;
      }
      hasResumedRef.current = true;

      const savedEntry = useWatchHistoryStore
        .getState()
        .entries.find((entry) => entry.contentId === content.id);

      if (
        savedEntry &&
        savedEntry.positionSeconds > MINIMUM_RESUME_SECONDS &&
        !savedEntry.completed
      ) {
        const maxSeek =
          duration > 0
            ? Math.max(0, duration - 1)
            : savedEntry.positionSeconds;
        const targetSeconds = Math.min(savedEntry.positionSeconds, maxSeek);
        instance.setCurrentTime(targetSeconds);
        lastPositionRef.current.time = targetSeconds;

        appToaster.create({
          type: 'info',
          title: `已恢复至 ${formatPlaybackTime(targetSeconds)}`,
        });
      }

      if (shouldAutoPlay && !instance.playing) {
        instance.play();
      }
    };

    const handleTimeUpdate = () => {
      const time = instance.currentTime;
      const duration = instance.duration;
      lastPositionRef.current = { time, duration };
      persistProgress(time, duration, false);
    };

    const handlePause = () => {
      const time = instance.currentTime;
      const duration = instance.duration;
      lastPositionRef.current = { time, duration };
      persistProgress(time, duration, true);
    };

    const handleEnded = () => {
      const duration = Math.max(instance.duration, instance.currentTime);
      lastPositionRef.current = { time: duration, duration };
      persistProgress(duration, duration, true);

      const snapshot = latestRef.current;
      if (snapshot.autoPlayNext && snapshot.hasNext && snapshot.onNext) {
        autoAdvancePendingRef.current = true;
        snapshot.onNext();
      }
    };

    const handleRateChange = () => {
      // Ignore browser resets fired before metadata is ready (e.g. reverting to 1x
      // during media initialization) so persisted user speed is never clobbered.
      if (!metadataLoadedRef.current) {
        return;
      }

      const nextRate = instance.playbackRate;
      if (
        expectedRateRef.current !== null &&
        nextRate === expectedRateRef.current
      ) {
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
      setMediaError(true);
    };

    instance.on('video:loadedmetadata', handleLoadedMetadata);
    instance.on('video:timeupdate', handleTimeUpdate);
    instance.on('video:pause', handlePause);
    instance.on('video:ended', handleEnded);
    instance.on('video:ratechange', handleRateChange);
    instance.on('video:error', handleError);

    // Listen directly on the underlying `<video>` node so native media errors
    // (including 404/expired CDN streams and test-dispatched events) always
    // trigger the recovery overlay immediately without reconnect delay.
    const videoEl = instance.video;
    if (videoEl) {
      videoEl.addEventListener('error', handleError);
    }

    return () => {
      if (videoEl) {
        videoEl.removeEventListener('error', handleError);
      }

      if (lastPositionRef.current.time > 0) {
        persistProgress(
          lastPositionRef.current.time,
          lastPositionRef.current.duration,
          true,
        );
      }

      instance.destroy();
      playerRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [
    content?.id,
    isPlayable,
    hdStreamUrl,
    sdStreamUrl,
    retryNonce,
    createPlayer,
    persistProgress,
  ]);

  // Push external preference changes (e.g. cross-tab sync) onto the active player.
  useEffect(() => {
    const instance = playerRef.current;
    if (instance && instance.playbackRate !== playbackRate) {
      expectedRateRef.current = playbackRate;
      instance.playbackRate = playbackRate;
    }
  }, [playbackRate]);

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
    setMediaError(false);
    setRetryNonce((prev) => prev + 1);
  }, []);

  return {
    containerRef,
    isPlayable,
    mediaError,
    retryPlayback,
  };
}
