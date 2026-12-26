import { z } from 'zod';
import { create } from 'zustand';
import { persist } from 'zustand/middleware';

import { createZodPersistStorage, registerCrossTabSync } from './persist';

/**
 * Versioned storage key for pinned/favorite programme IDs.
 */
export const FAVORITES_STORAGE_KEY = 'sctv.favorites.v2';

const favoritesStateSchema = z.object({
  ids: z.array(z.string().min(1)).transform((ids) => Array.from(new Set(ids))),
});

/**
 * State and actions exposed by {@link useFavoritesStore}.
 */
export interface FavoritesState {
  ids: string[];
  toggle: (id: string) => void;
  has: (id: string) => boolean;
  reset: () => void;
}

/**
 * Shared Zustand store for pinned programme IDs persisted under
 * `sctv.favorites.v2`.
 */
export const useFavoritesStore = create<FavoritesState>()(
  persist(
    (set, get) => ({
      ids: [],

      toggle: (id) => {
        if (id.length === 0) {
          return;
        }

        const current = get().ids;
        const next = current.includes(id)
          ? current.filter((existingId) => existingId !== id)
          : [...current, id];

        set({ ids: next });
      },

      has: (id) => get().ids.includes(id),

      reset: () => {
        set({ ids: [] });
      },
    }),
    {
      name: FAVORITES_STORAGE_KEY,
      storage: createZodPersistStorage(favoritesStateSchema),
      partialize: (state) => ({ ids: state.ids }),
    },
  ),
);

registerCrossTabSync(FAVORITES_STORAGE_KEY, () => {
  void useFavoritesStore.persist.rehydrate();
});
