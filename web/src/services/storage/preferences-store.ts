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
 * Public API exposed by {@link preferencesStore}.
 */
export interface PreferencesStore {
  load(): UserPreferences;
  update(patch: Partial<UserPreferences>): UserPreferences;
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

/**
 * Creates a preferences store bound to the provided storage backend
 * (defaults to `window.localStorage`).
 */
export function createPreferencesStore(
  storage?: StorageLike | null,
): PreferencesStore {
  const load = (): UserPreferences =>
    readStorageJson<UserPreferences>(
      PREFERENCES_STORAGE_KEY,
      { ...DEFAULT_PREFERENCES },
      (raw) => mergeValidPreferences({ ...DEFAULT_PREFERENCES }, raw),
      storage,
    );

  const update = (patch: Partial<UserPreferences>): UserPreferences => {
    const next = mergeValidPreferences(load(), patch);
    writeStorageJson(PREFERENCES_STORAGE_KEY, next, storage);
    return next;
  };

  return { load, update };
}

/**
 * Default browser-backed preferences store.
 */
export const preferencesStore = createPreferencesStore();
