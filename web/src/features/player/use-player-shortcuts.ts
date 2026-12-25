import { useEffect, useRef } from 'react';

const DEFAULT_SEEK_STEP_SECONDS = 10;
const DEFAULT_VOLUME_STEP = 0.1;

/**
 * Callbacks invoked by global player keyboard shortcuts.
 */
export interface PlayerShortcutHandlers {
  /** Toggle play/pause (`Space`). */
  onTogglePlay?: (() => void) | undefined;
  /** Seek backward by `seconds` (`ArrowLeft`). */
  onSeekBackward?: ((seconds: number) => void) | undefined;
  /** Seek forward by `seconds` (`ArrowRight`). */
  onSeekForward?: ((seconds: number) => void) | undefined;
  /** Adjust volume by signed delta in `[-1, 1]` (`ArrowUp` / `ArrowDown`). */
  onVolumeChange?: ((delta: number) => void) | undefined;
  /** Toggle mute state (`m` / `M`). */
  onToggleMute?: (() => void) | undefined;
  /** Toggle fullscreen playback (`f` / `F`). */
  onToggleFullscreen?: (() => void) | undefined;
  /** Focus or open global search (`/`). */
  onFocusSearch?: (() => void) | undefined;
  /** Toggle global Quick Jump command palette (`Cmd+K` / `Ctrl+K`). */
  onToggleSearch?: (() => void) | undefined;
  /** Dismiss transient modes such as batch selection (`Escape`). */
  onEscape?: (() => void) | undefined;
}

/**
 * Optional configuration for {@link usePlayerShortcuts}.
 */
export interface UsePlayerShortcutsOptions {
  /** When false, disables all shortcuts except Escape-free suppression. Defaults to `true`. */
  enabled?: boolean | undefined;
  /** Disable media playback shortcuts (e.g. while a modal dialog or drawer is open). */
  mediaEnabled?: boolean | undefined;
  /** Disable `/` search focus shortcut (e.g. while a modal dialog or drawer is open). */
  searchEnabled?: boolean | undefined;
}

/**
 * Returns `true` when keyboard input targets a form control or editable region
 * so global shortcuts never intercept normal typing or selection changes.
 */
function isEditableTarget(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) {
    return false;
  }

  const { tagName } = target;
  if (tagName === 'INPUT' || tagName === 'TEXTAREA' || tagName === 'SELECT') {
    return true;
  }

  if (target.isContentEditable) {
    return true;
  }

  // Fallback for `contenteditable` attribute values (also covers jsdom, which
  // does not implement `HTMLElement.prototype.isContentEditable`).
  const attr = target.getAttribute('contenteditable');
  if (attr === 'false') {
    return false;
  }
  if (attr === '' || attr === 'true' || attr === 'plaintext-only') {
    return true;
  }

  return (
    target.closest(
      '[contenteditable=""], [contenteditable="true"], [contenteditable="plaintext-only"]',
    ) !== null
  );
}

/**
 * Returns `true` for interactive elements where the browser already binds
 * `Space` to click/activate the control, avoiding double-toggling playback.
 */
function isSpaceInteractiveTarget(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) {
    return false;
  }

  const { tagName } = target;
  if (tagName === 'BUTTON' || tagName === 'A' || tagName === 'SUMMARY') {
    return true;
  }

  const role = target.getAttribute('role');
  return role === 'button' || role === 'link' || role === 'tab' || role === 'checkbox';
}

/**
 * Attaches a single global `keydown` listener handling player controls,
 * `/` search focus, and `Escape` dismissal while safely ignoring text inputs
 * and modified key chords (`Cmd`/`Ctrl`/`Alt`).
 */
export function usePlayerShortcuts(
  handlers: PlayerShortcutHandlers,
  options: UsePlayerShortcutsOptions = {},
): void {
  const { enabled = true, mediaEnabled = true, searchEnabled = true } = options;

  // Store latest handlers in a ref so the window listener attaches only once.
  const handlersRef = useRef<PlayerShortcutHandlers>(handlers);
  const mediaEnabledRef = useRef<boolean>(mediaEnabled);
  const searchEnabledRef = useRef<boolean>(searchEnabled);

  useEffect(() => {
    handlersRef.current = handlers;
  }, [handlers]);

  useEffect(() => {
    mediaEnabledRef.current = mediaEnabled;
  }, [mediaEnabled]);

  useEffect(() => {
    searchEnabledRef.current = searchEnabled;
  }, [searchEnabled]);

  useEffect(() => {
    if (!enabled) {
      return;
    }

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.defaultPrevented) {
        return;
      }

      const activeHandlers = handlersRef.current;

      // Support `Cmd+K` (macOS) and `Ctrl+K` (Windows/Linux) globally to toggle
      // the Quick Jump command palette even when focus is inside a control.
      const isCommandK =
        (event.metaKey || event.ctrlKey) &&
        !event.altKey &&
        event.key.toLowerCase() === 'k';

      if (isCommandK) {
        if (activeHandlers.onToggleSearch) {
          event.preventDefault();
          activeHandlers.onToggleSearch();
        } else if (searchEnabledRef.current && activeHandlers.onFocusSearch) {
          event.preventDefault();
          activeHandlers.onFocusSearch();
        }
        return;
      }

      if (event.metaKey || event.ctrlKey || event.altKey) {
        return;
      }

      if (isEditableTarget(event.target)) {
        return;
      }

      if (event.key === 'Escape') {
        activeHandlers.onEscape?.();
        return;
      }

      if (event.key === '/') {
        if (searchEnabledRef.current && activeHandlers.onFocusSearch) {
          event.preventDefault();
          activeHandlers.onFocusSearch();
        }
        return;
      }

      if (!mediaEnabledRef.current) {
        return;
      }

      if (event.code === 'Space' || event.key === ' ') {
        if (isSpaceInteractiveTarget(event.target)) {
          return;
        }
        if (activeHandlers.onTogglePlay) {
          event.preventDefault();
          activeHandlers.onTogglePlay();
        }
        return;
      }

      switch (event.key) {
        case 'ArrowLeft':
          if (activeHandlers.onSeekBackward) {
            event.preventDefault();
            activeHandlers.onSeekBackward(DEFAULT_SEEK_STEP_SECONDS);
          }
          break;
        case 'ArrowRight':
          if (activeHandlers.onSeekForward) {
            event.preventDefault();
            activeHandlers.onSeekForward(DEFAULT_SEEK_STEP_SECONDS);
          }
          break;
        case 'ArrowUp':
          if (activeHandlers.onVolumeChange) {
            event.preventDefault();
            activeHandlers.onVolumeChange(DEFAULT_VOLUME_STEP);
          }
          break;
        case 'ArrowDown':
          if (activeHandlers.onVolumeChange) {
            event.preventDefault();
            activeHandlers.onVolumeChange(-DEFAULT_VOLUME_STEP);
          }
          break;
        case 'm':
        case 'M':
          if (activeHandlers.onToggleMute) {
            event.preventDefault();
            activeHandlers.onToggleMute();
          }
          break;
        case 'f':
        case 'F':
          if (activeHandlers.onToggleFullscreen) {
            event.preventDefault();
            activeHandlers.onToggleFullscreen();
          }
          break;
        default:
          break;
      }
    };

    window.addEventListener('keydown', handleKeyDown);
    return () => {
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [enabled]);
}
