import { z } from 'zod';
import { create } from 'zustand';
import { persist } from 'zustand/middleware';

import { createZodPersistStorage, registerCrossTabSync } from './persist';

/**
 * Versioned storage key for user theme and playback preferences.
 * Aligned with the pre-paint theme bootstrap script in `web/index.html`.
 */
export const PREFERENCES_STORAGE_KEY = 'sctv.preferences.v2';

const MINIMUM_PLAYBACK_RATE = 0.5;
const MAXIMUM_PLAYBACK_RATE = 4;

/** Supported color theme modes (`system` follows OS `prefers-color-scheme`). */
export type ThemePreference = 'system' | 'light' | 'dark';

/**
 * Persisted user preferences for theme and video playback ergonomics.
 */
export interface UserPreferences {
  theme: ThemePreference;
  playbackRate: number;
  autoPlay: boolean;
  autoPlayNext: boolean;
}

/**
 * Canonical fallback preferences used when storage is empty or corrupted.
 */
export const DEFAULT_PREFERENCES: Readonly<UserPreferences> = {
  theme: 'system',
  playbackRate: 1,
  autoPlay: true,
  autoPlayNext: true,
};

const themeSchema = z.enum(['system', 'light', 'dark']);
const playbackRateSchema = z
  .number()
  .finite()
  .min(MINIMUM_PLAYBACK_RATE)
  .max(MAXIMUM_PLAYBACK_RATE);

// Field-level `.catch(...)` ensures a single invalid or obsolete property in
// localStorage never wipes out the user's remaining healthy preferences.
const preferencesStateSchema: z.ZodType<UserPreferences> = z.object({
  theme: themeSchema.catch(DEFAULT_PREFERENCES.theme),
  playbackRate: playbackRateSchema.catch(DEFAULT_PREFERENCES.playbackRate),
  autoPlay: z.boolean().catch(DEFAULT_PREFERENCES.autoPlay),
  autoPlayNext: z.boolean().catch(DEFAULT_PREFERENCES.autoPlayNext),
});

/**
 * Flat Zustand state and actions exposed by {@link usePreferencesStore}.
 */
export interface PreferencesState extends UserPreferences {
  update: (patch: Partial<UserPreferences>) => void;
  reset: () => void;
}

/**
 * Shared Zustand store for theme and playback preferences persisted under
 * `sctv.preferences.v2`.
 */
export const usePreferencesStore = create<PreferencesState>()(
  persist(
    (set, get) => ({
      ...DEFAULT_PREFERENCES,

      update: (patch) => {
        const current = get();
        const candidate: UserPreferences = {
          theme: patch.theme !== undefined ? patch.theme : current.theme,
          playbackRate:
            patch.playbackRate !== undefined ? patch.playbackRate : current.playbackRate,
          autoPlay: patch.autoPlay !== undefined ? patch.autoPlay : current.autoPlay,
          autoPlayNext:
            patch.autoPlayNext !== undefined ? patch.autoPlayNext : current.autoPlayNext,
        };

        // Validate each updated field against the schema while keeping current
        // healthy values if a caller passes an out-of-range value.
        set({
          theme: themeSchema.safeParse(candidate.theme).success ? candidate.theme : current.theme,
          playbackRate: playbackRateSchema.safeParse(candidate.playbackRate).success
            ? candidate.playbackRate
            : current.playbackRate,
          autoPlay: typeof candidate.autoPlay === 'boolean' ? candidate.autoPlay : current.autoPlay,
          autoPlayNext:
            typeof candidate.autoPlayNext === 'boolean'
              ? candidate.autoPlayNext
              : current.autoPlayNext,
        });
      },

      reset: () => {
        set({ ...DEFAULT_PREFERENCES });
      },
    }),
    {
      name: PREFERENCES_STORAGE_KEY,
      storage: createZodPersistStorage(preferencesStateSchema),
      partialize: (state) => ({
        theme: state.theme,
        playbackRate: state.playbackRate,
        autoPlay: state.autoPlay,
        autoPlayNext: state.autoPlayNext,
      }),
    },
  ),
);

registerCrossTabSync(PREFERENCES_STORAGE_KEY, () => {
  void usePreferencesStore.persist.rehydrate();
});
