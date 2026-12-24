import { sanitizeVideoFilename } from '@sctv/core';
import type { ProgrammeContent } from '@sctv/core';
import Artplayer from 'artplayer';
import type { Option as ArtplayerOption } from 'artplayer';
import {
  AlertCircle,
  Check,
  Download,
  Film,
  Link2,
  RotateCcw,
  SkipForward,
} from 'lucide-react';
import {
  forwardRef,
  useCallback,
  useEffect,
  useImperativeHandle,
  useMemo,
  useRef,
  useState,
} from 'react';

import { programmeApi } from '../../services/api/programme-api.js';
import { usePreferencesStore } from '../../services/storage/preferences-store.js';
import { useWatchHistoryStore } from '../../services/storage/watch-history-store.js';
import { Button } from '../../ui/Button.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { appToaster } from '../../ui/Toaster.js';
import { triggerBrowserDownload } from '../downloads/download-utils.js';
import { formatPlaybackTime } from '../history/watch-progress.js';
import styles from './CinemaPlayer.module.css';

const PROGRESS_SAVE_INTERVAL_MS = 4_000;
const MINIMUM_RESUME_SECONDS = 5;
const PLAYBACK_THEME_ACCENT = '#d92d3b';

// Clean solid-thumb toggle icons supplied through Artplayer's official `icons`
// option instead of brittle internal CSS overrides (Artplayer's built-in
// switchOn icon hardcodes blue #648FFC with a hollow thumb cutout).
const SWITCH_ON_ICON =
  '<svg width="28" height="16" viewBox="0 0 28 16" fill="none" xmlns="http://www.w3.org/2000/svg">' +
  `<rect width="28" height="16" rx="8" fill="${PLAYBACK_THEME_ACCENT}"/>` +
  '<circle cx="20" cy="8" r="6" fill="#ffffff"/>' +
  '</svg>';

const SWITCH_OFF_ICON =
  '<svg width="28" height="16" viewBox="0 0 28 16" fill="none" xmlns="http://www.w3.org/2000/svg">' +
  '<rect width="28" height="16" rx="8" fill="rgba(255,255,255,0.28)"/>' +
  '<circle cx="8" cy="8" r="6" fill="#ffffff"/>' +
  '</svg>';

/** Supported stream quality keys. */
export type CinemaQuality = 'hd' | 'sd';

/**
 * Minimal adapter over an underlying player instance (Artplayer in production,
 * lightweight `<video>` wrapper in jsdom unit tests).
 */
export interface CinemaPlayerInstance {
  readonly video: HTMLVideoElement | null;
  readonly currentTime: number;
  readonly duration: number;
  readonly volume: number;
  readonly muted: boolean;
  readonly playing: boolean;
  playbackRate: number;
  fullscreen: boolean;
  setCurrentTime: (seconds: number) => void;
  setVolume: (volume: number) => void;
  setMuted: (muted: boolean) => void;
  togglePlay: () => void;
  toggleFullscreen: () => void;
  switchQuality: (url: string) => void;
  on: (event: string, handler: (...args: unknown[]) => void) => void;
  destroy: () => void;
}

/** Factory signature for constructing a {@link CinemaPlayerInstance}. */
export type CinemaPlayerFactory = (
  option: ArtplayerOption,
) => CinemaPlayerInstance;

/**
 * Imperative control handle exposed via `ref` so app-level keyboard shortcuts
 * can steer playback without re-rendering the player tree.
 */
export interface CinemaPlayerHandle {
  togglePlay: () => void;
  seekBy: (deltaSeconds: number) => void;
  adjustVolume: (delta: number) => void;
  toggleMute: () => void;
  toggleFullscreen: () => void;
}

/**
 * Props accepted by {@link CinemaPlayer}.
 */
export interface CinemaPlayerProps {
  /** Active programme ID stored alongside watch history records. */
  programmeId: string;
  /** Active programme title shown in history entries. */
  programmeName: string;
  /** Active broadcast edition ID stored alongside watch history records. */
  dateId: string;
  /** Calendar date (`YYYY-MM-DD`) used for sanitized download filenames and history. */
  broadcastDate: string | null;
  /** Active clip or full episode to render, or `null` when none is selected. */
  content: ProgrammeContent | null;
  /** True while the active date or episode list is fetching so the stage & info bar keep steady dimensions. */
  loading?: boolean | undefined;
  /** Whether a subsequent playable episode exists for `下一条` / auto-play-next. */
  hasNext?: boolean | undefined;
  /** Advances playback to the next playable episode. */
  onNext?: (() => void) | undefined;
  /** When true, omits the title/timestamp block (used when WatchView renders it above the player). */
  hideTitle?: boolean | undefined;
  /** Optional retry hook invoked when retrying an upstream-unplayable entry. */
  onRetry?: (() => void) | undefined;
  /** Optional callback overriding the default single-file browser download. */
  onDownloadSingle?:
    | ((content: ProgrammeContent, filename: string) => void)
    | undefined;
  /** Optional stream URL builder override (defaults to `programmeApi.buildVideoStreamUrl`). */
  streamUrlBuilder?: ((videoUrl: string) => string) | undefined;
  /** Optional download URL builder override (defaults to `programmeApi.buildVideoDownloadUrl`). */
  downloadUrlBuilder?: ((videoUrl: string, filename: string) => string) | undefined;
  /** Optional player factory for testing without Artplayer canvas/media side effects. */
  createPlayer?: CinemaPlayerFactory | undefined;
  /** Extra CSS class appended to the player root element. */
  className?: string | undefined;
}

/**
 * Wraps the real `Artplayer` instance behind {@link CinemaPlayerInstance}.
 */
function defaultCreateArtplayer(option: ArtplayerOption): CinemaPlayerInstance {
  const art = new Artplayer(option);

  return {
    get video() {
      return art.video ?? null;
    },
    get currentTime() {
      return Number.isFinite(art.currentTime) ? art.currentTime : 0;
    },
    get duration() {
      return Number.isFinite(art.duration) ? art.duration : 0;
    },
    get volume() {
      return Number.isFinite(art.volume) ? art.volume : 1;
    },
    get muted() {
      return Boolean(art.muted);
    },
    get playing() {
      return Boolean(art.playing);
    },
    get playbackRate() {
      return art.playbackRate;
    },
    set playbackRate(rate: number) {
      art.playbackRate = rate;
    },
    get fullscreen() {
      return Boolean(art.fullscreen);
    },
    set fullscreen(next: boolean) {
      art.fullscreen = next;
    },
    setCurrentTime(seconds: number) {
      art.currentTime = Math.max(0, seconds);
    },
    setVolume(volume: number) {
      art.volume = Math.max(0, Math.min(1, volume));
    },
    setMuted(muted: boolean) {
      art.muted = muted;
    },
    togglePlay() {
      art.toggle();
    },
    toggleFullscreen() {
      art.fullscreen = !art.fullscreen;
    },
    switchQuality(url: string) {
      // Swallow rejected quality-switch promises (e.g. 404 SD stream) so they do
      // not emit `unhandledrejection`; `video:error` drives the recovery overlay.
      void art.switchQuality(url).catch(() => {});
    },
    on(event: string, handler: (...args: unknown[]) => void) {
      art.on(event, handler);
    },
    destroy() {
      art.destroy(true);
    },
  };
}

function clamp(value: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, value));
}

function formatMetadataTime(pubTime: string | null): string | null {
  if (!pubTime) {
    return null;
  }

  const trimmed = pubTime.trim();
  return trimmed.length > 0 ? trimmed : null;
}

/**
 * Dark 16:9 cinema stage powered by `artplayer` with quality switching
 * (`原画 / 标清`), playback-rate persistence, auto-resume with toast notice,
 * throttled watch-history saving, auto-play-next, inline error recovery, and
 * consumer download/export action pills.
 */
export const CinemaPlayer = forwardRef<CinemaPlayerHandle, CinemaPlayerProps>(
  function CinemaPlayer(
    {
      programmeId,
      programmeName,
      dateId,
      broadcastDate,
      content,
      loading = false,
      hasNext = false,
      onNext,
      hideTitle = false,
      onRetry,
      onDownloadSingle,
      streamUrlBuilder = (url) => programmeApi.buildVideoStreamUrl(url),
      downloadUrlBuilder = (url, filename) =>
        programmeApi.buildVideoDownloadUrl(url, filename),
      createPlayer = defaultCreateArtplayer,
      className,
    },
    ref,
  ) {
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

    // Select primitive preference fields so React 19 + Zustand v5 stay stable.
    const playbackRate = usePreferencesStore((state) => state.playbackRate);
    const autoPlayNext = usePreferencesStore((state) => state.autoPlayNext);
    const updatePreferences = usePreferencesStore((state) => state.update);

    const [mediaError, setMediaError] = useState<boolean>(false);
    const [retryNonce, setRetryNonce] = useState<number>(0);
    const [linkCopied, setLinkCopied] = useState<boolean>(false);
    const copyTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
    const [trackedContentId, setTrackedContentId] = useState<string | null>(
      content?.id ?? null,
    );

    useEffect(() => {
      return () => {
        if (copyTimerRef.current !== null) {
          clearTimeout(copyTimerRef.current);
        }
      };
    }, []);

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

    const filenamePreview = useMemo(() => {
      if (!content) {
        return null;
      }
      return sanitizeVideoFilename(content.title, broadcastDate);
    }, [content, broadcastDate]);

    const persistProgress = useCallback(
      (timeSeconds: number, durationSeconds: number, force: boolean) => {
        const snapshot = latestRef.current;
        const activeContent = snapshot.content;
        if (!activeContent || !activeContent.videoUrl) {
          return;
        }

        const safeTime = Number.isFinite(timeSeconds) ? Math.max(0, timeSeconds) : 0;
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

      // Mount playback controls (`原画 / 标清` quality selector in the control bar,
      // `自动连播` toggle in the gear menu) natively inside Artplayer so the page
      // below stays compact and focused on title + download actions.
      let activeInstance: CinemaPlayerInstance | null = null;

      const qualityControls: NonNullable<ArtplayerOption['controls']> = sdStreamUrl
        ? [
            {
              name: 'quality',
              position: 'right',
              index: 10,
              html: activeQualityRef.current === 'sd' ? '标清' : '原画',
              tooltip: '画质',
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
          const maxSeek = duration > 0 ? Math.max(0, duration - 1) : savedEntry.positionSeconds;
          const targetSeconds = Math.min(savedEntry.positionSeconds, maxSeek);
          instance.setCurrentTime(targetSeconds);
          lastPositionRef.current.time = targetSeconds;

          appToaster.create({
            type: 'info',
            title: `已恢复至 ${formatPlaybackTime(targetSeconds)}`,
          });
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
      ref,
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

    const handleRetryClick = () => {
      if (!isPlayable) {
        onRetry?.();
        return;
      }

      setMediaError(false);
      setRetryNonce((prev) => prev + 1);
    };

    const handleDownloadVideo = () => {
      if (!content || !content.videoUrl || !filenamePreview) {
        return;
      }

      if (onDownloadSingle) {
        onDownloadSingle(content, filenamePreview);
        return;
      }

      const downloadUrl = downloadUrlBuilder(content.videoUrl, filenamePreview);
      triggerBrowserDownload(downloadUrl, filenamePreview);
      appToaster.create({
        type: 'success',
        title: '已开始下载视频',
        description: filenamePreview,
      });
    };

    const handleCopyPageLink = async () => {
      if (typeof window === 'undefined') {
        return;
      }

      try {
        await navigator.clipboard.writeText(window.location.href);
        setLinkCopied(true);
        appToaster.create({
          type: 'success',
          title: '已复制播放链接',
        });

        if (copyTimerRef.current !== null) {
          clearTimeout(copyTimerRef.current);
        }
        copyTimerRef.current = setTimeout(() => {
          setLinkCopied(false);
        }, 2000);
      } catch {
        appToaster.create({
          type: 'error',
          title: '复制链接失败',
        });
      }
    };

    const formattedPubTime = formatMetadataTime(content?.pubTime ?? null);
    const showUnavailableOverlay = Boolean(content && !isPlayable);
    const showErrorOverlay = Boolean(content && isPlayable && mediaError);

    return (
      <div className={[styles.root, className].filter(Boolean).join(' ')}>
        <div className={styles.stage}>
          {content && isPlayable && (
            <div ref={containerRef} className={styles.playerMount} />
          )}

          {!content && !loading && (
            <div className={styles.emptyStage}>
              <div className={styles.emptyIcon}>
                <Film size={28} aria-hidden="true" />
              </div>
              <p className={styles.emptyTitle}>暂无播放内容</p>
            </div>
          )}

          {(showUnavailableOverlay || showErrorOverlay) && (
            <div className={styles.overlay} role="alert">
              <div className={styles.overlayIcon}>
                <AlertCircle size={28} aria-hidden="true" />
              </div>
              <h2 className={styles.overlayTitle}>
                {showUnavailableOverlay ? '该视频暂不可播放' : '视频播放失败'}
              </h2>
              <p className={styles.overlayDesc}>
                {showUnavailableOverlay
                  ? '该条历史视频缺少有效地址或已下线。'
                  : '视频地址可能已过期或暂时无法连接。'}
              </p>

              <div className={styles.overlayActions}>
                <Button
                  variant="primary"
                  pill
                  size="sm"
                  leftIcon={<RotateCcw size={15} aria-hidden="true" />}
                  onClick={handleRetryClick}
                >
                  重试
                </Button>

                {hasNext && onNext && (
                  <Button
                    variant="secondary"
                    pill
                    size="sm"
                    className={styles.overlaySecondaryBtn}
                    leftIcon={<SkipForward size={15} aria-hidden="true" />}
                    onClick={onNext}
                  >
                    下一条
                  </Button>
                )}
              </div>
            </div>
          )}
        </div>

        {/* Keep the info & action card mounted with steady height while loading
         * new broadcast dates so neither the left nor right column jumps. */}
        {(content || loading) && (
          <div className={styles.toolbar}>
            {!hideTitle && (
              <div className={styles.titleBlock}>
                {content ? (
                  <>
                    <h1 className={styles.title} title={content.title}>
                      {content.title}
                    </h1>
                    <span className={styles.metaItem}>
                      {formattedPubTime ?? '\u00A0'}
                    </span>
                  </>
                ) : (
                  <>
                    <Skeleton width="62%" height={24} radius="sm" />
                    <Skeleton width={132} height={14} radius="sm" />
                  </>
                )}
              </div>
            )}

            <div className={styles.toolbarRow}>
              <div className={styles.primaryActions}>
                <Button
                  variant="primary"
                  pill
                  size="sm"
                  disabled={!isPlayable}
                  leftIcon={<Download size={15} aria-hidden="true" />}
                  onClick={handleDownloadVideo}
                >
                  下载视频
                </Button>

                <Button
                  variant="ghost"
                  pill
                  size="sm"
                  disabled={!content}
                  leftIcon={
                    linkCopied ? (
                      <Check size={15} aria-hidden="true" />
                    ) : (
                      <Link2 size={15} aria-hidden="true" />
                    )
                  }
                  onClick={() => void handleCopyPageLink()}
                >
                  {linkCopied ? '已复制' : '复制链接'}
                </Button>
              </div>
            </div>
          </div>
        )}
      </div>
    );
  },
);
