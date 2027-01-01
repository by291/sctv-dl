import Artplayer from 'artplayer';
import type { Option as ArtplayerOption } from 'artplayer';

export const PLAYBACK_THEME_ACCENT = '#d92d3b';
export const DESKTOP_DOUBLE_CLICK_DELAY_MS = 220;

export const SETTING_NAME_AUTO_PLAY = 'sctv-auto-play';
export const SETTING_NAME_AUTO_PLAY_NEXT = 'sctv-auto-play-next';

const SETTING_LABELS: Record<string, string> = {
  [SETTING_NAME_AUTO_PLAY]: '自动播放',
  [SETTING_NAME_AUTO_PLAY_NEXT]: '自动连播',
};

// Solid-thumb toggle icons supplied through Artplayer's official `icons` option
// instead of brittle internal CSS overrides.
export const SWITCH_ON_ICON =
  '<svg width="28" height="16" viewBox="0 0 28 16" fill="none" xmlns="http://www.w3.org/2000/svg">' +
  `<rect width="28" height="16" rx="8" fill="${PLAYBACK_THEME_ACCENT}"/>` +
  '<circle cx="20" cy="8" r="6" fill="#ffffff"/>' +
  '</svg>';

export const SWITCH_OFF_ICON =
  '<svg width="28" height="16" viewBox="0 0 28 16" fill="none" xmlns="http://www.w3.org/2000/svg">' +
  '<rect width="28" height="16" rx="8" fill="rgba(255,255,255,0.28)"/>' +
  '<circle cx="8" cy="8" r="6" fill="#ffffff"/>' +
  '</svg>';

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
  play: () => void;
  togglePlay: () => void;
  toggleFullscreen: () => void;
  switchQuality: (url: string) => void;
  /** Syncs a named Artplayer settings toggle when preferences update externally. */
  syncSettingSwitch?: (name: string, nextValue: boolean) => void;
  on: (event: string, handler: (...args: unknown[]) => void) => void;
  destroy: () => void;
}

export type CinemaPlayerFactory = (option: ArtplayerOption) => CinemaPlayerInstance;

export interface VideoClickController {
  togglePlay: () => void;
  toggleFullscreen: () => void;
  dismissTransientMenus?: (() => boolean) | undefined;
}

function isTouchPointerEvent(event: MouseEvent): boolean {
  const pointerType = (event as PointerEvent).pointerType;
  if (pointerType === 'touch') {
    return true;
  }

  if (typeof navigator !== 'undefined') {
    return /Android|iPhone|iPad|iPod/i.test(navigator.userAgent);
  }

  return false;
}

/**
 * Intercepts desktop primary clicks on `<video>` in capture phase so
 * double-clicking fullscreen never triggers Artplayer's click-1 pause.
 */
export function attachDesktopClickDisambiguator(
  video: HTMLElement,
  controller: VideoClickController,
  delayMs: number = DESKTOP_DOUBLE_CLICK_DELAY_MS,
): () => void {
  let pendingClickTimer: ReturnType<typeof setTimeout> | null = null;

  const clearPendingTimer = () => {
    if (pendingClickTimer !== null) {
      clearTimeout(pendingClickTimer);
      pendingClickTimer = null;
    }
  };

  const handleVideoClick = (event: MouseEvent) => {
    if (event.button !== 0 || isTouchPointerEvent(event)) {
      return;
    }

    event.stopImmediatePropagation();

    if (controller.dismissTransientMenus?.()) {
      clearPendingTimer();
      return;
    }

    if (pendingClickTimer !== null) {
      clearPendingTimer();
      controller.toggleFullscreen();
      return;
    }

    pendingClickTimer = setTimeout(() => {
      pendingClickTimer = null;
      controller.togglePlay();
    }, delayMs);
  };

  video.addEventListener('click', handleVideoClick, true);

  return () => {
    clearPendingTimer();
    video.removeEventListener('click', handleVideoClick, true);
  };
}

/**
 * Wraps the real `Artplayer` instance behind {@link CinemaPlayerInstance}.
 */
export function defaultCreateArtplayer(option: ArtplayerOption): CinemaPlayerInstance {
  const art = new Artplayer(option);
  const detachClickDisambiguator = art.video
    ? attachDesktopClickDisambiguator(art.video, {
        togglePlay: () => {
          art.toggle();
        },
        toggleFullscreen: () => {
          art.fullscreen = !art.fullscreen;
        },
        dismissTransientMenus: () => {
          const hadOpenMenu = Boolean(art.setting.show || art.contextmenu.show);
          if (art.setting.show) {
            art.setting.show = false;
          }
          if (art.contextmenu.show) {
            art.contextmenu.show = false;
          }
          art.controls.show = true;
          return hadOpenMenu;
        },
      })
    : null;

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
    play() {
      void art.play().catch(() => {});
    },
    togglePlay() {
      art.toggle();
    },
    toggleFullscreen() {
      art.fullscreen = !art.fullscreen;
    },
    switchQuality(url: string) {
      void art.switchQuality(url).catch(() => {});
    },
    syncSettingSwitch(name: string, nextValue: boolean) {
      try {
        art.setting.update({
          name,
          html: SETTING_LABELS[name] ?? name,
          switch: nextValue,
        });
      } catch {
        // Ignore if the setting item has not mounted yet.
      }
    },
    on(event: string, handler: (...args: unknown[]) => void) {
      art.on(event, handler);
    },
    destroy() {
      detachClickDisambiguator?.();
      art.destroy(true);
    },
  };
}
