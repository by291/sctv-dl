import { z } from 'zod';
import { create } from 'zustand';
import { persist } from 'zustand/middleware';

import { createZodPersistStorage, registerCrossTabSync } from './persist';

/**
 * Versioned storage key for bookmarked single videos.
 */
export const BOOKMARKS_STORAGE_KEY = 'sctv.bookmarks.v2';

/**
 * Upper bound for locally bookmarked videos protecting browser storage quotas.
 */
export const MAX_SAVED_VIDEOS = 500;

/**
 * Canonical navigation and display metadata shared by both saved bookmarks and
 * watch history entries. Intentionally omits signed/ephemeral `videoUrl` fields
 * so reopening a saved or historical clip always resolves a fresh playable URL.
 */
export const videoRefSchema = z.object({
  programmeId: z.string().min(1),
  programmeName: z.string(),
  dateId: z.string().min(1),
  date: z.string(),
  contentId: z.string().min(1),
  title: z.string(),
  coverUrl: z.string().nullable(),
});

export type VideoRef = z.infer<typeof videoRefSchema>;

/**
 * Persisted bookmark record for a saved episode or clip.
 */
export const savedVideoEntrySchema = videoRefSchema.extend({
  savedAt: z.number().finite(),
});

export type SavedVideoEntry = z.infer<typeof savedVideoEntrySchema>;

/**
 * Input accepted by {@link BookmarksState.save} and {@link BookmarksState.toggle}.
 */
export type SavedVideoInput = VideoRef;

function normalizeEntries(entries: readonly SavedVideoEntry[]): SavedVideoEntry[] {
  const sorted = entries.toSorted((a, b) => b.savedAt - a.savedAt);
  const seen = new Set<string>();
  const deduped: SavedVideoEntry[] = [];

  for (const entry of sorted) {
    if (seen.has(entry.contentId)) {
      continue;
    }

    seen.add(entry.contentId);
    deduped.push(entry);

    if (deduped.length >= MAX_SAVED_VIDEOS) {
      break;
    }
  }

  return deduped;
}

const bookmarksStateSchema = z.object({
  entries: z.array(z.unknown()).transform((rawItems) => {
    const valid: SavedVideoEntry[] = [];

    for (const candidate of rawItems) {
      const parsed = savedVideoEntrySchema.safeParse(candidate);
      if (parsed.success) {
        valid.push(parsed.data);
      }
    }

    return normalizeEntries(valid);
  }),
});

function hasValidRoutingKeys(entry: SavedVideoInput): boolean {
  return entry.programmeId.length > 0 && entry.dateId.length > 0 && entry.contentId.length > 0;
}

/**
 * State and actions exposed by {@link useBookmarksStore}.
 */
export interface BookmarksState {
  entries: SavedVideoEntry[];
  /** Adds or refreshes a bookmarked video and moves it to the top. */
  save: (entry: SavedVideoInput) => void;
  /** Toggles bookmark membership; returns `true` when now saved. */
  toggle: (entry: SavedVideoInput) => boolean;
  /** Removes a single bookmark by `contentId`. */
  remove: (contentId: string) => void;
  /** Checks whether `contentId` is currently bookmarked. */
  has: (contentId: string) => boolean;
  /** Clears all saved bookmarks. */
  clear: () => void;
}

/**
 * Shared Zustand store for bookmarked videos persisted under
 * `sctv.bookmarks.v2`.
 */
export const useBookmarksStore = create<BookmarksState>()(
  persist(
    (set, get) => ({
      entries: [],

      save: (entry) => {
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
        set({ entries: normalizeEntries([nextEntry, ...withoutDuplicate]) });
      },

      toggle: (entry) => {
        if (!hasValidRoutingKeys(entry)) {
          return false;
        }

        const current = get().entries;
        const alreadySaved = current.some((existing) => existing.contentId === entry.contentId);

        if (alreadySaved) {
          set({
            entries: current.filter((existing) => existing.contentId !== entry.contentId),
          });
          return false;
        }

        const nextEntry: SavedVideoEntry = {
          ...entry,
          savedAt: Date.now(),
        };
        set({ entries: normalizeEntries([nextEntry, ...current]) });
        return true;
      },

      remove: (contentId) => {
        set({
          entries: get().entries.filter((entry) => entry.contentId !== contentId),
        });
      },

      has: (contentId) => get().entries.some((entry) => entry.contentId === contentId),

      clear: () => {
        set({ entries: [] });
      },
    }),
    {
      name: BOOKMARKS_STORAGE_KEY,
      storage: createZodPersistStorage(bookmarksStateSchema),
      partialize: (state) => ({ entries: state.entries }),
    },
  ),
);

registerCrossTabSync(BOOKMARKS_STORAGE_KEY, () => {
  void useBookmarksStore.persist.rehydrate();
});
