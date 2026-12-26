import { flushSync } from 'react-dom';

import { usePreferencesStore } from '@/stores/preferences-store';
import type { ThemePreference } from '@/stores/preferences-store';
import { prefersReducedMotion } from './motion';

/** Concrete color scheme applied to `<html data-theme="...">`. */
export type ResolvedTheme = 'light' | 'dark';

const DARK_MEDIA_QUERY = '(prefers-color-scheme: dark)';

/**
 * Resolves a stored {@link ThemePreference} (`system | light | dark`) into a
 * concrete `'light' | 'dark'` palette using the OS color-scheme preference.
 */
export function resolveTheme(preference: ThemePreference): ResolvedTheme {
  if (preference === 'light' || preference === 'dark') {
    return preference;
  }

  if (
    typeof window !== 'undefined' &&
    typeof window.matchMedia === 'function' &&
    window.matchMedia(DARK_MEDIA_QUERY).matches
  ) {
    return 'dark';
  }

  return 'light';
}

/**
 * Cycles through the three supported theme preferences in predictable order:
 * `system` -> `light` -> `dark` -> `system`.
 */
export function getNextThemePreference(current: ThemePreference): ThemePreference {
  switch (current) {
    case 'system':
      return 'light';
    case 'light':
      return 'dark';
    case 'dark':
      return 'system';
  }
}

/**
 * Writes the resolved color scheme onto `document.documentElement.dataset.theme`.
 * This module is the single owner of DOM theme mutations across the web app.
 */
export function syncDocumentTheme(preference: ThemePreference): ResolvedTheme {
  const resolved = resolveTheme(preference);

  if (typeof document !== 'undefined') {
    document.documentElement.dataset.theme = resolved;
  }

  return resolved;
}

/**
 * Updates the persisted theme preference and applies a subtle View Transition
 * cross-fade when supported and not disabled by `prefers-reduced-motion`.
 */
export function applyThemePreference(nextTheme: ThemePreference): void {
  const commit = () => {
    flushSync(() => {
      usePreferencesStore.getState().update({ theme: nextTheme });
    });
    syncDocumentTheme(nextTheme);
  };

  if (typeof document === 'undefined') {
    usePreferencesStore.getState().update({ theme: nextTheme });
    return;
  }

  const docWithTransition = document as Document & {
    startViewTransition?: (callback: () => void) => unknown;
  };

  if (!prefersReducedMotion() && typeof docWithTransition.startViewTransition === 'function') {
    docWithTransition.startViewTransition(commit);
    return;
  }

  usePreferencesStore.getState().update({ theme: nextTheme });
  syncDocumentTheme(nextTheme);
}

/**
 * Subscribes to both `usePreferencesStore` theme changes (including cross-tab
 * rehydration) and OS `prefers-color-scheme` media changes so `<html data-theme>`
 * always reflects the active preference immediately.
 */
export function initThemeSync(): () => void {
  syncDocumentTheme(usePreferencesStore.getState().theme);

  const unsubscribeStore = usePreferencesStore.subscribe((state, prevState) => {
    if (state.theme !== prevState.theme) {
      syncDocumentTheme(state.theme);
    }
  });

  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') {
    return unsubscribeStore;
  }

  const mediaQuery = window.matchMedia(DARK_MEDIA_QUERY);

  const handleMediaChange = () => {
    if (usePreferencesStore.getState().theme === 'system') {
      syncDocumentTheme('system');
    }
  };

  mediaQuery.addEventListener('change', handleMediaChange);

  return () => {
    unsubscribeStore();
    mediaQuery.removeEventListener('change', handleMediaChange);
  };
}
