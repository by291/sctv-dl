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
 * Public API exposed by {@link favoritesStore}.
 */
export interface FavoritesStore {
  load(): string[];
  toggle(id: string): string[];
  has(id: string): boolean;
}

function parseFavorites(raw: unknown): string[] | null {
  // Reject non-arrays or arrays containing non-string/empty elements as wrong shape.
  if (!Array.isArray(raw) || !raw.every(isNonEmptyString)) {
    return null;
  }

  return Array.from(new Set(raw));
}

/**
 * Creates a favorites store bound to the provided storage backend
 * (defaults to `window.localStorage`).
 */
export function createFavoritesStore(storage?: StorageLike | null): FavoritesStore {
  const load = (): string[] =>
    readStorageJson<string[]>(FAVORITES_STORAGE_KEY, [], parseFavorites, storage);

  const toggle = (id: string): string[] => {
    const current = load();

    if (id.length === 0) {
      return current;
    }

    const next = current.includes(id)
      ? current.filter((existingId) => existingId !== id)
      : [...current, id];

    writeStorageJson(FAVORITES_STORAGE_KEY, next, storage);
    return next;
  };

  const has = (id: string): boolean => load().includes(id);

  return { load, toggle, has };
}

/**
 * Default browser-backed store for favorite programme IDs.
 */
export const favoritesStore = createFavoritesStore();
