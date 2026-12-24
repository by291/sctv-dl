import { create } from 'zustand';
import type { StoreApi, UseBoundStore } from 'zustand';

import {
  isPlainRecord,
  readStorageJson,
  writeStorageJson,
} from './storage-utils.js';
import type { StorageLike } from './storage-utils.js';

/**
 * Versioned storage key for user UI & playback preferences.
 * Kept aligned with the pre-paint theme bootstrap script in `index.html`.
 */
export const PREFERENCES_STORAGE_KEY = 'sctv.preferences.v1';

const MINIMUM_PLAYBACK_RATE = 0.5;
const MAXIMUM_PLAYBACK_RATE = 4;

/** Supported color theme modes. */
export type UserTheme = 'light' | 'dark';

/** Supported watch-view layouts. */
export type WatchLayout = 'side' | 'cinema';

/**
 * Persisted user preferences for theme and video playback ergonomics.
 */
export interface UserPreferences {
  theme: UserTheme;
  playbackRate: number;
  watchLayout: WatchLayout;
  autoPlayNext: boolean;
}

/**
 * Canonical fallback preferences returned when storage is empty or corrupted.
 */
export const DEFAULT_PREFERENCES: Readonly<UserPreferences> = {
  theme: 'light',
  playbackRate: 1,
  watchLayout: 'side',
  autoPlayNext: true,
};

/**
 * Flat state and actions exposed by {@link usePreferencesStore}.
 * Flat fields allow fine-grained Zustand subscriptions such as
 * `usePreferencesStore((state) => state.theme)`.
 */
export interface PreferencesState extends UserPreferences {
  update: (patch: Partial<UserPreferences>) => void;
  /** Reloads persisted preferences from storage (used for cross-tab sync and tests). */
  hydrate: () => void;
}

function isValidTheme(value: unknown): value is UserTheme {
  return value === 'light' || value === 'dark';
}

function isValidWatchLayout(value: unknown): value is WatchLayout {
  return value === 'side' || value === 'cinema';
}

function isValidPlaybackRate(value: unknown): value is number {
  return (
    typeof value === 'number' &&
    Number.isFinite(value) &&
    value >= MINIMUM_PLAYBACK_RATE &&
    value <= MAXIMUM_PLAYBACK_RATE
  );
}

/**
 * Merges only individually valid fields from an untrusted record onto `base`,
 * so a single corrupted or obsolete property never resets healthy preferences.
 */
function mergeValidPreferences(
  base: UserPreferences,
  candidate: unknown,
): UserPreferences {
  if (!isPlainRecord(candidate)) {
    return { ...base };
  }

  return {
    theme: isValidTheme(candidate.theme) ? candidate.theme : base.theme,
    playbackRate: isValidPlaybackRate(candidate.playbackRate)
      ? candidate.playbackRate
      : base.playbackRate,
    watchLayout: isValidWatchLayout(candidate.watchLayout)
      ? candidate.watchLayout
      : base.watchLayout,
    autoPlayNext:
      typeof candidate.autoPlayNext === 'boolean'
        ? candidate.autoPlayNext
        : base.autoPlayNext,
  };
}

function loadPreferencesFromStorage(
  storage?: StorageLike | null,
): UserPreferences {
  return readStorageJson<UserPreferences>(
    PREFERENCES_STORAGE_KEY,
    { ...DEFAULT_PREFERENCES },
    (raw) => mergeValidPreferences({ ...DEFAULT_PREFERENCES }, raw),
    storage,
  );
}

function syncDocumentTheme(theme: UserTheme): void {
  if (typeof document !== 'undefined') {
    document.documentElement.dataset.theme = theme;
  }
}

/**
 * Creates a Zustand preferences store backed by the provided storage engine
 * (defaults to `window.localStorage`). Only the default browser-backed store
 * mutates `document.documentElement.dataset.theme` so isolated test stores
 * never leak global DOM state.
 */
export function createPreferencesStore(
  storage?: StorageLike | null,
): UseBoundStore<StoreApi<PreferencesState>> {
  const shouldSyncDom = storage === undefined;

  return create<PreferencesState>()((set, get) => ({
    ...loadPreferencesFromStorage(storage),

    update: (patch: Partial<UserPreferences>) => {
      const current = get();
      const next = mergeValidPreferences(
        {
          theme: current.theme,
          playbackRate: current.playbackRate,
          watchLayout: current.watchLayout,
          autoPlayNext: current.autoPlayNext,
        },
        patch,
      );

      writeStorageJson(PREFERENCES_STORAGE_KEY, next, storage);
      set(next);

      if (shouldSyncDom && patch.theme !== undefined) {
        syncDocumentTheme(next.theme);
      }
    },

    hydrate: () => {
      const next = loadPreferencesFromStorage(storage);
      set(next);

      if (shouldSyncDom) {
        syncDocumentTheme(next.theme);
      }
    },
  }));
}

/**
 * Shared Zustand store for theme and playback preferences persisted under
 * `sctv.preferences.v1`.
 */
export const usePreferencesStore = createPreferencesStore();
