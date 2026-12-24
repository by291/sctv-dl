import { create } from 'zustand';
import type { StoreApi, UseBoundStore } from 'zustand';

import {
  isNonEmptyString,
  readStorageJson,
  writeStorageJson,
} from './storage-utils.js';
import type { StorageLike } from './storage-utils.js';

/**
 * Versioned storage key for pinned/favorite programme IDs (`string[]`).
 * Bump the `.vN` suffix if the persisted schema changes incompatibly.
 */
export const FAVORITES_STORAGE_KEY = 'sctv.favorites.v1';

/**
 * State and actions exposed by {@link useFavoritesStore}.
 */
export interface FavoritesState {
  ids: string[];
  toggle: (id: string) => void;
  has: (id: string) => boolean;
  /** Reloads persisted IDs from storage (used for cross-tab sync and tests). */
  hydrate: () => void;
}

function parseFavorites(raw: unknown): string[] | null {
  // Reject non-arrays or arrays containing non-string/empty elements as wrong shape.
  if (!Array.isArray(raw) || !raw.every(isNonEmptyString)) {
    return null;
  }

  return Array.from(new Set(raw));
}

function loadFavoritesFromStorage(storage?: StorageLike | null): string[] {
  return readStorageJson<string[]>(
    FAVORITES_STORAGE_KEY,
    [],
    parseFavorites,
    storage,
  );
}

/**
 * Creates a Zustand favorites store backed by the provided storage engine
 * (defaults to `window.localStorage`). Use this factory when an isolated
 * store instance is needed in unit tests.
 */
export function createFavoritesStore(
  storage?: StorageLike | null,
): UseBoundStore<StoreApi<FavoritesState>> {
  return create<FavoritesState>()((set, get) => ({
    ids: loadFavoritesFromStorage(storage),

    toggle: (id: string) => {
      if (id.length === 0) {
        return;
      }

      const current = get().ids;
      const next = current.includes(id)
        ? current.filter((existingId) => existingId !== id)
        : [...current, id];

      writeStorageJson(FAVORITES_STORAGE_KEY, next, storage);
      set({ ids: next });
    },

    has: (id: string) => get().ids.includes(id),

    hydrate: () => {
      set({ ids: loadFavoritesFromStorage(storage) });
    },
  }));
}

/**
 * Shared Zustand store for favorite programme IDs persisted under
 * `sctv.favorites.v1`.
 */
export const useFavoritesStore = createFavoritesStore();
