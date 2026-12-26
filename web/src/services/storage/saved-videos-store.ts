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
 * Versioned storage key for bookmarked single videos (`SavedVideoEntry[]`).
 * Bump the `.vN` suffix if the persisted schema changes incompatibly.
 */
export const SAVED_VIDEOS_STORAGE_KEY = 'sctv.savedVideos.v1';

/**
 * Generous upper bound for locally bookmarked videos so normal usage never
 * loses saved clips while protecting browser `localStorage` quotas.
 */
export const MAX_SAVED_VIDEOS = 500;

/**
 * Single persisted bookmark record for a saved episode or clip.
 *
 * Intentionally omits signed/ephemeral `videoUrl` fields: opening a saved
 * entry navigates via `programmeId + dateId + contentId` so the watch page
 * always resolves a fresh playable media URL.
 */
export interface SavedVideoEntry {
  programmeId: string;
  programmeName: string;
  dateId: string;
  date: string;
  contentId: string;
  title: string;
  coverUrl: string | null;
  savedAt: number;
}

/**
 * Payload accepted by {@link SavedVideosState.save} and
 * {@link SavedVideosState.toggle}; `savedAt` is assigned centrally so ordering
 * stays deterministic across call sites.
 */
export type SavedVideoInput = Omit<SavedVideoEntry, 'savedAt'>;

/**
 * State and actions exposed by {@link useSavedVideosStore}.
 */
export interface SavedVideosState {
  entries: SavedVideoEntry[];
  /** Adds or refreshes a bookmarked video and moves it to the top. */
  save: (entry: SavedVideoInput) => void;
  /**
   * Toggles bookmark membership for a single video.
   * Returns `true` when the video is now saved, or `false` when removed or ignored.
   */
  toggle: (entry: SavedVideoInput) => boolean;
  /** Removes a single bookmark by `contentId`. */
  remove: (contentId: string) => void;
  /** Checks whether a video `contentId` is currently bookmarked. */
  has: (contentId: string) => boolean;
  /** Clears every bookmarked video. */
  clear: () => void;
  /** Reloads persisted bookmarks from storage (used for cross-tab sync and tests). */
  hydrate: () => void;
}

function hasValidRoutingKeys(entry: SavedVideoInput): boolean {
  return (
    isNonEmptyString(entry.programmeId) &&
    isNonEmptyString(entry.dateId) &&
    isNonEmptyString(entry.contentId)
  );
}

function parseEntry(raw: unknown): SavedVideoEntry | null {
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
    savedAt,
  } = raw;

  if (
    !isNonEmptyString(programmeId) ||
    typeof programmeName !== 'string' ||
    !isNonEmptyString(dateId) ||
    typeof date !== 'string' ||
    !isNonEmptyString(contentId) ||
    typeof title !== 'string' ||
    !(coverUrl === null || typeof coverUrl === 'string') ||
    typeof savedAt !== 'number' ||
    !Number.isFinite(savedAt)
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
    savedAt,
  };
}

function normalizeEntries(entries: SavedVideoEntry[]): SavedVideoEntry[] {
  // Keep the most recently saved video first and deduplicate by `contentId`.
  const sorted = [...entries].sort((a, b) => b.savedAt - a.savedAt);
  const seenContentIds = new Set<string>();
  const deduped: SavedVideoEntry[] = [];

  for (const entry of sorted) {
    if (seenContentIds.has(entry.contentId)) {
      continue;
    }

    seenContentIds.add(entry.contentId);
    deduped.push(entry);

    if (deduped.length >= MAX_SAVED_VIDEOS) {
      break;
    }
  }

  return deduped;
}

function parseSavedVideos(raw: unknown): SavedVideoEntry[] | null {
  if (!Array.isArray(raw)) {
    return null;
  }

  const validEntries: SavedVideoEntry[] = [];

  for (const candidate of raw) {
    const entry = parseEntry(candidate);
    if (entry !== null) {
      validEntries.push(entry);
    }
  }

  return normalizeEntries(validEntries);
}

function loadSavedVideosFromStorage(
  storage?: StorageLike | null,
): SavedVideoEntry[] {
  return readStorageJson<SavedVideoEntry[]>(
    SAVED_VIDEOS_STORAGE_KEY,
    [],
    parseSavedVideos,
    storage,
  );
}

/**
 * Creates a Zustand saved-videos store backed by the provided storage engine
 * (defaults to `window.localStorage`). Use this factory when an isolated
 * store instance is needed in unit tests.
 */
export function createSavedVideosStore(
  storage?: StorageLike | null,
): UseBoundStore<StoreApi<SavedVideosState>> {
  return create<SavedVideosState>()((set, get) => ({
    entries: loadSavedVideosFromStorage(storage),

    save: (entry: SavedVideoInput) => {
      if (!hasValidRoutingKeys(entry)) {
        return;
      }

      const nextEntry: SavedVideoEntry = {
        ...entry,
        savedAt: Date.now(),
      };

      const withoutDuplicate = get().entries.filter(
        (existing) => existing.contentId !== nextEntry.contentId,
      );
      const next = normalizeEntries([nextEntry, ...withoutDuplicate]);

      writeStorageJson(SAVED_VIDEOS_STORAGE_KEY, next, storage);
      set({ entries: next });
    },

    toggle: (entry: SavedVideoInput) => {
      if (!hasValidRoutingKeys(entry)) {
        return false;
      }

      const current = get().entries;
      const alreadySaved = current.some(
        (existing) => existing.contentId === entry.contentId,
      );

      if (alreadySaved) {
        const next = current.filter(
          (existing) => existing.contentId !== entry.contentId,
        );
        writeStorageJson(SAVED_VIDEOS_STORAGE_KEY, next, storage);
        set({ entries: next });
        return false;
      }

      const nextEntry: SavedVideoEntry = {
        ...entry,
        savedAt: Date.now(),
      };
      const next = normalizeEntries([nextEntry, ...current]);

      writeStorageJson(SAVED_VIDEOS_STORAGE_KEY, next, storage);
      set({ entries: next });
      return true;
    },

    remove: (contentId: string) => {
      const next = get().entries.filter(
        (entry) => entry.contentId !== contentId,
      );
      writeStorageJson(SAVED_VIDEOS_STORAGE_KEY, next, storage);
      set({ entries: next });
    },

    has: (contentId: string) =>
      get().entries.some((entry) => entry.contentId === contentId),

    clear: () => {
      writeStorageJson(SAVED_VIDEOS_STORAGE_KEY, [], storage);
      set({ entries: [] });
    },

    hydrate: () => {
      set({ entries: loadSavedVideosFromStorage(storage) });
    },
  }));
}

/**
 * Shared Zustand store for bookmarked videos persisted under
 * `sctv.savedVideos.v1`.
 */
export const useSavedVideosStore = createSavedVideosStore();
