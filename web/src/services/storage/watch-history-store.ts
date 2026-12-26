import { create } from 'zustand';
import type { StoreApi, UseBoundStore } from 'zustand';

import {
  isNonEmptyString,
  isPlainRecord,
  readStorageJson,
  writeStorageJson,
} from './storage-utils.js';
import type { StorageLike } from './storage-utils.js';

/**
 * Versioned storage key for recent watch history (`WatchHistoryEntry[]`).
 * Bump the `.vN` suffix if the persisted schema changes incompatibly.
 */
export const WATCH_HISTORY_STORAGE_KEY = 'sctv.watchHistory.v1';

/** Maximum number of watch history records retained locally. */
export const MAX_WATCH_HISTORY_ENTRIES = 100;

/** Playback progress ratio at or above which an item counts as finished. */
export const WATCH_COMPLETION_RATIO = 0.95;

/**
 * Single persisted resume/history record for a watched episode or clip.
 */
export interface WatchHistoryEntry {
  programmeId: string;
  programmeName: string;
  dateId: string;
  date: string;
  contentId: string;
  title: string;
  coverUrl: string | null;
  videoUrl: string;
  positionSeconds: number;
  durationSeconds: number;
  completed: boolean;
  watchedAt: number;
}

/**
 * Input passed to {@link WatchHistoryState.record}; `completed` and `watchedAt`
 * are derived centrally so completion rules and ordering stay consistent.
 */
export type WatchHistoryInput = Omit<WatchHistoryEntry, 'completed' | 'watchedAt'>;

/**
 * State and actions exposed by {@link useWatchHistoryStore}.
 */
export interface WatchHistoryState {
  entries: WatchHistoryEntry[];
  record: (entry: WatchHistoryInput) => void;
  remove: (contentId: string) => void;
  clear: () => void;
  /** Reloads persisted history from storage (used for cross-tab sync and tests). */
  hydrate: () => void;
}

function normalizeNonNegativeNumber(value: unknown): number {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0) {
    return 0;
  }

  return value;
}

function parseEntry(raw: unknown): WatchHistoryEntry | null {
  if (!isPlainRecord(raw)) {
    return null;
  }

  const {
    programmeId,
    programmeName,
    dateId,
    date,
    contentId,
    title,
    coverUrl,
    videoUrl,
    positionSeconds,
    durationSeconds,
    completed,
    watchedAt,
  } = raw;

  if (
    !isNonEmptyString(programmeId) ||
    typeof programmeName !== 'string' ||
    !isNonEmptyString(dateId) ||
    typeof date !== 'string' ||
    !isNonEmptyString(contentId) ||
    typeof title !== 'string' ||
    !(coverUrl === null || typeof coverUrl === 'string') ||
    !isNonEmptyString(videoUrl) ||
    typeof positionSeconds !== 'number' ||
    !Number.isFinite(positionSeconds) ||
    typeof durationSeconds !== 'number' ||
    !Number.isFinite(durationSeconds) ||
    typeof completed !== 'boolean' ||
    typeof watchedAt !== 'number' ||
    !Number.isFinite(watchedAt)
  ) {
    return null;
  }

  return {
    programmeId,
    programmeName,
    dateId,
    date,
    contentId,
    title,
    coverUrl,
    videoUrl,
    positionSeconds: Math.max(0, positionSeconds),
    durationSeconds: Math.max(0, durationSeconds),
    completed,
    watchedAt,
  };
}

function normalizeEntries(entries: WatchHistoryEntry[]): WatchHistoryEntry[] {
  const sorted = [...entries].sort((a, b) => b.watchedAt - a.watchedAt);
  const seenContentIds = new Set<string>();
  const deduped: WatchHistoryEntry[] = [];

  for (const entry of sorted) {
    if (seenContentIds.has(entry.contentId)) {
      continue;
    }

    seenContentIds.add(entry.contentId);
    deduped.push(entry);

    if (deduped.length >= MAX_WATCH_HISTORY_ENTRIES) {
      break;
    }
  }

  return deduped;
}

function parseWatchHistory(raw: unknown): WatchHistoryEntry[] | null {
  if (!Array.isArray(raw)) {
    return null;
  }

  const validEntries: WatchHistoryEntry[] = [];

  for (const candidate of raw) {
    const entry = parseEntry(candidate);
    if (entry !== null) {
      validEntries.push(entry);
    }
  }

  return normalizeEntries(validEntries);
}

function loadWatchHistoryFromStorage(
  storage?: StorageLike | null,
): WatchHistoryEntry[] {
  return readStorageJson<WatchHistoryEntry[]>(
    WATCH_HISTORY_STORAGE_KEY,
    [],
    parseWatchHistory,
    storage,
  );
}

/**
 * Creates a Zustand watch history store backed by the provided storage engine
 * (defaults to `window.localStorage`). Use this factory when an isolated
 * store instance is needed in unit tests.
 */
export function createWatchHistoryStore(
  storage?: StorageLike | null,
): UseBoundStore<StoreApi<WatchHistoryState>> {
  return create<WatchHistoryState>()((set, get) => ({
    entries: loadWatchHistoryFromStorage(storage),

    record: (entry: WatchHistoryInput) => {
      const positionSeconds = normalizeNonNegativeNumber(entry.positionSeconds);
      const durationSeconds = normalizeNonNegativeNumber(entry.durationSeconds);
      const completed =
        durationSeconds > 0 &&
        positionSeconds / durationSeconds >= WATCH_COMPLETION_RATIO;

      const currentEntries = get().entries;
      const top = currentEntries[0];

      // Avoid redundant Zustand state updates and synchronous `localStorage.setItem`
      // serialization on 4-second playback ticks when the active top video's
      // whole-second progress and completion flag have not changed.
      if (
        top !== undefined &&
        top.contentId === entry.contentId &&
        Math.floor(top.positionSeconds) === Math.floor(positionSeconds) &&
        Math.floor(top.durationSeconds) === Math.floor(durationSeconds) &&
        top.completed === completed
      ) {
        return;
      }

      const nextEntry: WatchHistoryEntry = {
        ...entry,
        positionSeconds,
        durationSeconds,
        completed,
        watchedAt: Date.now(),
      };

      // Existing entries are already sorted descending by `watchedAt`, deduplicated,
      // and capped at `MAX_WATCH_HISTORY_ENTRIES`. Prepending directly avoids
      // cloning and re-sorting up to 100 entries on every 4-second progress tick.
      let next: WatchHistoryEntry[];
      if (top !== undefined && top.contentId === nextEntry.contentId) {
        next = [nextEntry, ...currentEntries.slice(1)];
      } else {
        next = [nextEntry];
        for (const existing of currentEntries) {
          if (existing.contentId === nextEntry.contentId) {
            continue;
          }

          next.push(existing);
          if (next.length >= MAX_WATCH_HISTORY_ENTRIES) {
            break;
          }
        }
      }

      writeStorageJson(WATCH_HISTORY_STORAGE_KEY, next, storage);
      set({ entries: next });
    },

    remove: (contentId: string) => {
      const next = get().entries.filter(
        (entry) => entry.contentId !== contentId,
      );
      writeStorageJson(WATCH_HISTORY_STORAGE_KEY, next, storage);
      set({ entries: next });
    },

    clear: () => {
      writeStorageJson(WATCH_HISTORY_STORAGE_KEY, [], storage);
      set({ entries: [] });
    },

    hydrate: () => {
      set({ entries: loadWatchHistoryFromStorage(storage) });
    },
  }));
}

/**
 * Shared Zustand store for recent watch history persisted under
 * `sctv.watchHistory.v1`.
 */
export const useWatchHistoryStore = createWatchHistoryStore();
