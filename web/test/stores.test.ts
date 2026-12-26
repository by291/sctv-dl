import { beforeEach, describe, expect, it, vi } from 'vitest';

import {
  BOOKMARKS_STORAGE_KEY,
  MAX_SAVED_VIDEOS,
  useBookmarksStore,
} from '@/stores/bookmarks-store';
import type { SavedVideoInput } from '@/stores/bookmarks-store';
import { FAVORITES_STORAGE_KEY, useFavoritesStore } from '@/stores/favorites-store';
import {
  HISTORY_STORAGE_KEY,
  MAX_WATCH_HISTORY_ENTRIES,
  useHistoryStore,
} from '@/stores/history-store';
import type { WatchHistoryInput } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { subscribeCrossTabSync } from '@/stores/persist';
import {
  DEFAULT_PREFERENCES,
  PREFERENCES_STORAGE_KEY,
  usePreferencesStore,
} from '@/stores/preferences-store';

function createBookmarkInput(overrides: Partial<SavedVideoInput> = {}): SavedVideoInput {
  return {
    programmeId: '1',
    programmeName: '四川新闻联播',
    dateId: '10790',
    date: '2026-12-26',
    contentId: 'c-1',
    title: '完整版新闻',
    coverUrl: 'https://kscgc.scgchc.com/c-1.jpg',
    ...overrides,
  };
}

function createHistoryInput(overrides: Partial<WatchHistoryInput> = {}): WatchHistoryInput {
  return {
    ...createBookmarkInput(),
    positionSeconds: 30,
    durationSeconds: 120,
    ...overrides,
  };
}

beforeEach(() => {
  window.localStorage.clear();
  usePreferencesStore.getState().reset();
  useFavoritesStore.getState().reset();
  useBookmarksStore.getState().clear();
  useHistoryStore.getState().clear();
  useOverlayStore.setState({ activeOverlay: null, searchMounted: false });
});

describe('usePreferencesStore', () => {
  it('defaults to system theme, persists updates, and rejects out-of-range playbackRate', () => {
    expect(usePreferencesStore.getState().theme).toBe('system');
    expect(usePreferencesStore.getState().playbackRate).toBe(1);

    usePreferencesStore.getState().update({ theme: 'dark', playbackRate: 1.5 });
    expect(usePreferencesStore.getState().theme).toBe('dark');
    expect(usePreferencesStore.getState().playbackRate).toBe(1.5);

    // Invalid playbackRate keeps existing valid value intact.
    usePreferencesStore.getState().update({ playbackRate: 99 });
    expect(usePreferencesStore.getState().playbackRate).toBe(1.5);

    const persisted = JSON.parse(window.localStorage.getItem(PREFERENCES_STORAGE_KEY) ?? '{}') as {
      state?: { theme?: string; playbackRate?: number };
    };
    expect(persisted.state?.theme).toBe('dark');
    expect(persisted.state?.playbackRate).toBe(1.5);
  });

  it('recovers field-by-field when persisted preferences are partially corrupted', async () => {
    window.localStorage.setItem(
      PREFERENCES_STORAGE_KEY,
      JSON.stringify({
        state: {
          theme: 'dark',
          playbackRate: 'invalid',
          autoPlay: false,
          autoPlayNext: 123,
        },
        version: 0,
      }),
    );

    await usePreferencesStore.persist.rehydrate();

    const state = usePreferencesStore.getState();
    expect(state.theme).toBe('dark');
    expect(state.playbackRate).toBe(DEFAULT_PREFERENCES.playbackRate);
    expect(state.autoPlay).toBe(false);
    expect(state.autoPlayNext).toBe(DEFAULT_PREFERENCES.autoPlayNext);
  });

  it('degrades gracefully when localStorage contains malformed JSON or throws on setItem', async () => {
    window.localStorage.setItem(PREFERENCES_STORAGE_KEY, '{not-json');
    await usePreferencesStore.persist.rehydrate();
    expect(usePreferencesStore.getState().theme).toBe('system');

    const setItemSpy = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new DOMException('QuotaExceededError', 'QuotaExceededError');
    });

    expect(() => usePreferencesStore.getState().update({ theme: 'light' })).not.toThrow();
    expect(usePreferencesStore.getState().theme).toBe('light');

    setItemSpy.mockRestore();
  });
});

describe('useFavoritesStore', () => {
  it('toggles pinned IDs cleanly and deduplicates corrupted storage payloads', async () => {
    useFavoritesStore.getState().toggle('p1');
    useFavoritesStore.getState().toggle('p2');
    expect(useFavoritesStore.getState().ids).toEqual(['p1', 'p2']);
    expect(useFavoritesStore.getState().has('p1')).toBe(true);

    useFavoritesStore.getState().toggle('p1');
    expect(useFavoritesStore.getState().ids).toEqual(['p2']);

    window.localStorage.setItem(
      FAVORITES_STORAGE_KEY,
      JSON.stringify({ state: { ids: ['p3', 'p3', 'p4'] }, version: 0 }),
    );
    await useFavoritesStore.persist.rehydrate();
    expect(useFavoritesStore.getState().ids).toEqual(['p3', 'p4']);
  });
});

describe('useBookmarksStore', () => {
  it('toggles, deduplicates, removes, clears, and caps entries at MAX_SAVED_VIDEOS', () => {
    const saved = useBookmarksStore.getState().toggle(createBookmarkInput());
    expect(saved).toBe(true);
    expect(useBookmarksStore.getState().has('c-1')).toBe(true);

    const unsaved = useBookmarksStore.getState().toggle(createBookmarkInput());
    expect(unsaved).toBe(false);
    expect(useBookmarksStore.getState().entries).toHaveLength(0);

    // Ignores entries with empty routing keys.
    expect(useBookmarksStore.getState().toggle(createBookmarkInput({ dateId: '' }))).toBe(false);

    for (let i = 0; i < MAX_SAVED_VIDEOS + 5; i += 1) {
      useBookmarksStore.getState().save(createBookmarkInput({ contentId: `c-${i}` }));
    }

    expect(useBookmarksStore.getState().entries).toHaveLength(MAX_SAVED_VIDEOS);

    useBookmarksStore.getState().remove(`c-${MAX_SAVED_VIDEOS + 4}`);
    expect(useBookmarksStore.getState().has(`c-${MAX_SAVED_VIDEOS + 4}`)).toBe(false);

    useBookmarksStore.getState().clear();
    expect(useBookmarksStore.getState().entries).toEqual([]);
  });

  it('drops corrupted items during rehydration while preserving valid bookmarks', async () => {
    window.localStorage.setItem(
      BOOKMARKS_STORAGE_KEY,
      JSON.stringify({
        state: {
          entries: [
            { invalid: true },
            { ...createBookmarkInput({ contentId: 'valid-1' }), savedAt: 200 },
          ],
        },
        version: 0,
      }),
    );

    await useBookmarksStore.persist.rehydrate();
    expect(useBookmarksStore.getState().entries.map((e) => e.contentId)).toEqual(['valid-1']);
  });
});

describe('useHistoryStore', () => {
  it('records VideoRef progress without videoUrl, marks >=95% completed, skips same-second ticks, and caps at 100', () => {
    useHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c-1',
        positionSeconds: 95,
        durationSeconds: 100,
      }),
    );

    const first = useHistoryStore.getState().entries[0];
    expect(first?.completed).toBe(true);
    expect('videoUrl' in (first ?? {})).toBe(false);

    // Same whole-second tick should not allocate a new entries array.
    const prevRef = useHistoryStore.getState().entries;
    useHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c-1',
        positionSeconds: 95.4,
        durationSeconds: 100,
      }),
    );
    expect(useHistoryStore.getState().entries).toBe(prevRef);

    for (let i = 0; i < MAX_WATCH_HISTORY_ENTRIES + 5; i += 1) {
      useHistoryStore.getState().record(
        createHistoryInput({
          contentId: `h-${i}`,
          positionSeconds: 10,
          durationSeconds: 100,
        }),
      );
    }

    expect(useHistoryStore.getState().entries).toHaveLength(MAX_WATCH_HISTORY_ENTRIES);
  });
});

describe('cross-tab sync & overlay store', () => {
  it('rehydrates registered stores on window storage events', async () => {
    const unsubscribe = subscribeCrossTabSync();

    window.localStorage.setItem(
      HISTORY_STORAGE_KEY,
      JSON.stringify({
        state: {
          entries: [
            {
              ...createBookmarkInput({ contentId: 'tab-2' }),
              positionSeconds: 12,
              durationSeconds: 60,
              completed: false,
              watchedAt: 500,
            },
          ],
        },
        version: 0,
      }),
    );

    window.dispatchEvent(new StorageEvent('storage', { key: HISTORY_STORAGE_KEY }));

    await vi.waitFor(() => {
      expect(useHistoryStore.getState().entries[0]?.contentId).toBe('tab-2');
    });

    unsubscribe();
  });

  it('keeps overlays mutually exclusive in useOverlayStore', () => {
    useOverlayStore.getState().open('saved');
    expect(useOverlayStore.getState().activeOverlay).toBe('saved');

    useOverlayStore.getState().open('history');
    expect(useOverlayStore.getState().activeOverlay).toBe('history');

    useOverlayStore.getState().toggle('search');
    expect(useOverlayStore.getState().activeOverlay).toBe('search');
    expect(useOverlayStore.getState().searchMounted).toBe(true);

    useOverlayStore.getState().toggle('search');
    expect(useOverlayStore.getState().activeOverlay).toBeNull();
  });
});
