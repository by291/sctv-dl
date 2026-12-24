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
 * Input passed to {@link WatchHistoryStore.record}; `completed` and `watchedAt`
 * are derived centrally so completion rules and ordering stay consistent.
 */
export type WatchHistoryInput = Omit<WatchHistoryEntry, 'completed' | 'watchedAt'>;

/**
 * Public API exposed by {@link watchHistoryStore}.
 */
export interface WatchHistoryStore {
  load(): WatchHistoryEntry[];
  record(entry: WatchHistoryInput): WatchHistoryEntry[];
  remove(contentId: string): WatchHistoryEntry[];
  clear(): WatchHistoryEntry[];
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

/**
 * Creates a watch history store bound to the provided storage backend
 * (defaults to `window.localStorage`).
 */
export function createWatchHistoryStore(
  storage?: StorageLike | null,
): WatchHistoryStore {
  const load = (): WatchHistoryEntry[] =>
    readStorageJson<WatchHistoryEntry[]>(
      WATCH_HISTORY_STORAGE_KEY,
      [],
      parseWatchHistory,
      storage,
    );

  const record = (entry: WatchHistoryInput): WatchHistoryEntry[] => {
    const positionSeconds = normalizeNonNegativeNumber(entry.positionSeconds);
    const durationSeconds = normalizeNonNegativeNumber(entry.durationSeconds);
    const completed =
      durationSeconds > 0 && positionSeconds / durationSeconds >= WATCH_COMPLETION_RATIO;

    const nextEntry: WatchHistoryEntry = {
      ...entry,
      positionSeconds,
      durationSeconds,
      completed,
      watchedAt: Date.now(),
    };

    const withoutDuplicate = load().filter(
      (existing) => existing.contentId !== nextEntry.contentId,
    );
    const next = normalizeEntries([nextEntry, ...withoutDuplicate]);

    writeStorageJson(WATCH_HISTORY_STORAGE_KEY, next, storage);
    return next;
  };

  const remove = (contentId: string): WatchHistoryEntry[] => {
    const next = load().filter((entry) => entry.contentId !== contentId);
    writeStorageJson(WATCH_HISTORY_STORAGE_KEY, next, storage);
    return next;
  };

  const clear = (): WatchHistoryEntry[] => {
    writeStorageJson(WATCH_HISTORY_STORAGE_KEY, [], storage);
    return [];
  };

  return { load, record, remove, clear };
}

/**
 * Default browser-backed watch history store.
 */
export const watchHistoryStore = createWatchHistoryStore();
