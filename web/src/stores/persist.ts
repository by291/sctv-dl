import { createJSONStorage } from 'zustand/middleware';
import type { StateStorage, StorageValue } from 'zustand/middleware';
import type { z } from 'zod';

/**
 * Minimal storage interface used by persisted Zustand stores so browser
 * `localStorage` errors (private browsing, `QuotaExceededError`) degrade
 * gracefully and tests can inject isolated in-memory storage if needed.
 */
export type StorageLike = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>;

/**
 * Returns `window.localStorage` when accessible, or `null` when running without
 * a DOM or blocked by browser privacy restrictions.
 */
export function resolveBrowserStorage(): StorageLike | null {
  if (typeof window === 'undefined') {
    return null;
  }

  try {
    return window.localStorage;
  } catch {
    return null;
  }
}

/**
 * Wraps a `StorageLike` target so every read/write/remove catches storage
 * exceptions (such as `QuotaExceededError` or `SecurityError`) without crashing
 * React rendering.
 */
function createSafeStateStorage(storage?: StorageLike | null): StateStorage {
  const resolveTarget = () => (storage === undefined ? resolveBrowserStorage() : storage);

  return {
    getItem(name) {
      const target = resolveTarget();

      if (!target) {
        return null;
      }

      try {
        return target.getItem(name);
      } catch {
        return null;
      }
    },
    setItem(name, value) {
      const target = resolveTarget();

      if (!target) {
        return;
      }

      try {
        target.setItem(name, value);
      } catch {
        // Ignore quota or privacy-mode storage failures cleanly.
      }
    },
    removeItem(name) {
      const target = resolveTarget();

      if (!target) {
        return;
      }

      try {
        target.removeItem(name);
      } catch {
        // Ignore privacy-mode storage failures cleanly.
      }
    },
  };
}

/**
 * Builds a Zod-validated Zustand `persist` JSON storage adapter.
 *
 * When persisted JSON is corrupted or fails schema validation, `getItem`
 * returns `null` so Zustand cleanly initializes from the store's defaults.
 */
export function createZodPersistStorage<State>(
  schema: z.ZodType<State>,
  storage?: StorageLike | null,
) {
  const safeStorage = createSafeStateStorage(storage);
  const baseStorage = createJSONStorage<State>(() => safeStorage);

  return {
    getItem(name: string): StorageValue<State> | null {
      const raw = baseStorage?.getItem(name) as StorageValue<unknown> | null;

      if (!raw || typeof raw !== 'object' || !('state' in raw)) {
        return null;
      }

      const parsed = schema.safeParse(raw.state);

      if (!parsed.success) {
        return null;
      }

      return {
        state: parsed.data,
        ...(raw.version !== undefined ? { version: raw.version } : {}),
      };
    },
    setItem(name: string, value: StorageValue<State>): void {
      baseStorage?.setItem(name, value);
    },
    removeItem(name: string): void {
      baseStorage?.removeItem(name);
    },
  };
}

const crossTabHandlers = new Map<string, () => void>();

/**
 * Registers a persisted store key so cross-tab `window` `storage` events
 * automatically trigger `store.persist.rehydrate()`.
 */
export function registerCrossTabSync(key: string, rehydrate: () => void): void {
  crossTabHandlers.set(key, rehydrate);
}

function handleCrossTabStorageEvent(event: StorageEvent): void {
  if (event.key === null) {
    for (const rehydrate of crossTabHandlers.values()) {
      rehydrate();
    }
    return;
  }

  crossTabHandlers.get(event.key)?.();
}

/**
 * Attaches a single global `window` `storage` listener that rehydrates every
 * registered Zustand store when another tab updates its key.
 */
export function subscribeCrossTabSync(): () => void {
  if (typeof window === 'undefined') {
    return () => {};
  }

  window.addEventListener('storage', handleCrossTabStorageEvent);
  return () => {
    window.removeEventListener('storage', handleCrossTabStorageEvent);
  };
}
