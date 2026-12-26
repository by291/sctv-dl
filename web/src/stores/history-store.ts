import { z } from 'zod';
import { create } from 'zustand';
import { persist } from 'zustand/middleware';

import { videoRefSchema } from './bookmarks-store';
import type { VideoRef } from './bookmarks-store';
import { createZodPersistStorage, registerCrossTabSync } from './persist';

/**
 * Versioned storage key for recent watch history.
 */
export const HISTORY_STORAGE_KEY = 'sctv.history.v2';

/** Maximum number of watch history records retained locally. */
export const MAX_WATCH_HISTORY_ENTRIES = 100;

/** Playback progress ratio at or above which an item counts as finished. */
export const WATCH_COMPLETION_RATIO = 0.95;

/**
 * Single persisted resume/history record for a watched episode or clip.
 * Shares {@link VideoRef} with bookmarks (no ephemeral `videoUrl` is persisted).
 */
export const watchHistoryEntrySchema = videoRefSchema.extend({
  positionSeconds: z
    .number()
    .finite()
    .transform((n) => Math.max(0, n)),
  durationSeconds: z
    .number()
    .finite()
    .transform((n) => Math.max(0, n)),
  completed: z.boolean(),
  watchedAt: z.number().finite(),
});

export type WatchHistoryEntry = z.infer<typeof watchHistoryEntrySchema>;

/**
 * Input passed to {@link HistoryState.record}; `completed` and `watchedAt` are
 * derived centrally so completion rules and ordering stay deterministic.
 */
export type WatchHistoryInput = VideoRef & {
  positionSeconds: number;
  durationSeconds: number;
};

function normalizeNonNegativeNumber(value: number): number {
  return Number.isFinite(value) && value > 0 ? value : 0;
}

function normalizeEntries(entries: readonly WatchHistoryEntry[]): WatchHistoryEntry[] {
  const sorted = entries.toSorted((a, b) => b.watchedAt - a.watchedAt);
  const seen = new Set<string>();
  const deduped: WatchHistoryEntry[] = [];

  for (const entry of sorted) {
    if (seen.has(entry.contentId)) {
      continue;
    }

    seen.add(entry.contentId);
    deduped.push(entry);

    if (deduped.length >= MAX_WATCH_HISTORY_ENTRIES) {
      break;
    }
  }

  return deduped;
}

const historyStateSchema = z.object({
  entries: z.array(z.unknown()).transform((rawItems) => {
    const valid: WatchHistoryEntry[] = [];

    for (const candidate of rawItems) {
      const parsed = watchHistoryEntrySchema.safeParse(candidate);
      if (parsed.success) {
        valid.push(parsed.data);
      }
    }

    return normalizeEntries(valid);
  }),
});

/**
 * State and actions exposed by {@link useHistoryStore}.
 */
export interface HistoryState {
  entries: WatchHistoryEntry[];
  record: (entry: WatchHistoryInput) => void;
  remove: (contentId: string) => void;
  clear: () => void;
}

/**
 * Shared Zustand store for recent watch history persisted under
 * `sctv.history.v2`.
 */
export const useHistoryStore = create<HistoryState>()(
  persist(
    (set, get) => ({
      entries: [],

      record: (entry) => {
        if (!entry.programmeId || !entry.dateId || !entry.contentId) {
          return;
        }

        const positionSeconds = normalizeNonNegativeNumber(entry.positionSeconds);
        const durationSeconds = normalizeNonNegativeNumber(entry.durationSeconds);
        const completed =
          durationSeconds > 0 && positionSeconds / durationSeconds >= WATCH_COMPLETION_RATIO;

        const currentEntries = get().entries;
        const top = currentEntries[0];

        // Avoid redundant state notifications and synchronous localStorage writes
        // on 4-second playback ticks when the top video's whole-second progress
        // and completion flag have not changed.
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
          programmeId: entry.programmeId,
          programmeName: entry.programmeName,
          dateId: entry.dateId,
          date: entry.date,
          contentId: entry.contentId,
          title: entry.title,
          coverUrl: entry.coverUrl,
          positionSeconds,
          durationSeconds,
          completed,
          watchedAt: Date.now(),
        };

        // Prepend directly without re-sorting up to 100 entries on every tick.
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

        set({ entries: next });
      },

      remove: (contentId) => {
        set({
          entries: get().entries.filter((entry) => entry.contentId !== contentId),
        });
      },

      clear: () => {
        set({ entries: [] });
      },
    }),
    {
      name: HISTORY_STORAGE_KEY,
      storage: createZodPersistStorage(historyStateSchema),
      partialize: (state) => ({ entries: state.entries }),
    },
  ),
);

registerCrossTabSync(HISTORY_STORAGE_KEY, () => {
  void useHistoryStore.persist.rehydrate();
});
