import Artplayer from 'artplayer';
import type { Option as ArtplayerOption } from 'artplayer';

export const PLAYBACK_THEME_ACCENT = '#d92d3b';

/**
 * Single-click debounce window on desktop `<video>` surfaces so double-clicking
 * fullscreen never triggers a spurious pause before the second click arrives.
 */
export const DESKTOP_DOUBLE_CLICK_DELAY_MS = 220;

// Clean solid-thumb toggle icons supplied through Artplayer's official `icons`
// option instead of brittle internal CSS overrides (Artplayer's built-in
// switchOn icon hardcodes blue #648FFC with a hollow thumb cutout).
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
  play: () => void;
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
 * Minimal control surface required by {@link attachDesktopClickDisambiguator}.
 */
export interface VideoClickController {
  togglePlay: () => void;
  toggleFullscreen: () => void;
  /**
   * Closes any open transient overlay (settings panel or context menu).
   * Returns `true` when an overlay was open and dismissed so the click does
   * not also toggle video playback.
   */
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
 * Intercepts desktop primary clicks on the `<video>` surface in the capture
 * phase so double-clicking to enter or exit fullscreen never triggers
 * Artplayer's synchronous click-1 `toggle()` pause.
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
    // Keep Artplayer's native touch gestures untouched on mobile/touch inputs.
    if (event.button !== 0 || isTouchPointerEvent(event)) {
      return;
    }

    // Stop Artplayer's target/bubble `$video` click handler from pausing on click #1.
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
export function defaultCreateArtplayer(
  option: ArtplayerOption,
): CinemaPlayerInstance {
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
      // Swallow browser autoplay policy rejections (`NotAllowedError`) cleanly
      // so direct deep-links fall back to a ready paused frame without errors.
      void art.play().catch(() => {});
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
      detachClickDisambiguator?.();
      art.destroy(true);
    },
  };
}
