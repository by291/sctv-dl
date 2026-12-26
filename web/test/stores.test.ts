import { act, renderHook } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';

import {
  FAVORITES_STORAGE_KEY,
  createFavoritesStore,
  useFavoritesStore,
} from '../src/services/storage/favorites-store.js';
import {
  DEFAULT_PREFERENCES,
  PREFERENCES_STORAGE_KEY,
  createPreferencesStore,
  usePreferencesStore,
} from '../src/services/storage/preferences-store.js';
import {
  MAX_SAVED_VIDEOS,
  SAVED_VIDEOS_STORAGE_KEY,
  createSavedVideosStore,
  useSavedVideosStore,
} from '../src/services/storage/saved-videos-store.js';
import type { SavedVideoInput } from '../src/services/storage/saved-videos-store.js';
import type { StorageLike } from '../src/services/storage/storage-utils.js';
import {
  MAX_WATCH_HISTORY_ENTRIES,
  WATCH_HISTORY_STORAGE_KEY,
  createWatchHistoryStore,
  useWatchHistoryStore,
} from '../src/services/storage/watch-history-store.js';

function createHistoryInput(overrides: Partial<{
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
}> = {}) {
  return {
    programmeId: 'prog-1',
    programmeName: '四川新闻联播',
    dateId: 'date-1',
    date: '2026-12-24',
    contentId: 'content-1',
    title: '完整版',
    coverUrl: 'https://kscgc.scgchc.com/sctv/a.jpg',
    videoUrl: 'https://fscgc.scgchc.com/NewsMedia/a.mp4',
    positionSeconds: 120,
    durationSeconds: 1800,
    ...overrides,
  };
}

function createThrowingStorage(): StorageLike {
  return {
    getItem: () => {
      throw new Error('storage blocked');
    },
    setItem: () => {
      throw new Error('quota exceeded');
    },
    removeItem: () => {
      throw new Error('storage blocked');
    },
  };
}

describe('useFavoritesStore', () => {
  beforeEach(() => {
    window.localStorage.clear();
    useFavoritesStore.getState().hydrate();
  });

  it('starts empty, toggles programme IDs, notifies subscribers, and persists under sctv.favorites.v1', () => {
    const listener = vi.fn();
    const unsubscribe = useFavoritesStore.subscribe(listener);

    expect(useFavoritesStore.getState().ids).toEqual([]);
    expect(useFavoritesStore.getState().has('prog-1')).toBe(false);

    useFavoritesStore.getState().toggle('prog-1');
    expect(useFavoritesStore.getState().ids).toEqual(['prog-1']);
    expect(useFavoritesStore.getState().has('prog-1')).toBe(true);
    expect(window.localStorage.getItem(FAVORITES_STORAGE_KEY)).toBe(
      JSON.stringify(['prog-1']),
    );

    useFavoritesStore.getState().toggle('prog-2');
    useFavoritesStore.getState().toggle('prog-1');
    expect(useFavoritesStore.getState().ids).toEqual(['prog-2']);
    expect(useFavoritesStore.getState().has('prog-1')).toBe(false);
    expect(useFavoritesStore.getState().has('prog-2')).toBe(true);
    expect(listener).toHaveBeenCalledTimes(3);

    unsubscribe();
  });

  it('updates React selector consumers reactively when toggled', () => {
    const { result } = renderHook(() =>
      useFavoritesStore((state) => state.ids),
    );
    expect(result.current).toEqual([]);

    act(() => {
      useFavoritesStore.getState().toggle('prog-9');
    });
    expect(result.current).toEqual(['prog-9']);
  });

  it('recovers cleanly to an empty list when localStorage contains corrupted JSON or wrong shape', () => {
    window.localStorage.setItem(FAVORITES_STORAGE_KEY, '{not-json');
    useFavoritesStore.getState().hydrate();
    expect(useFavoritesStore.getState().ids).toEqual([]);

    window.localStorage.setItem(
      FAVORITES_STORAGE_KEY,
      JSON.stringify({ id: 'prog-1' }),
    );
    useFavoritesStore.getState().hydrate();
    expect(useFavoritesStore.getState().ids).toEqual([]);

    window.localStorage.setItem(
      FAVORITES_STORAGE_KEY,
      JSON.stringify([123, null]),
    );
    useFavoritesStore.getState().hydrate();
    expect(useFavoritesStore.getState().ids).toEqual([]);
  });

  it('deduplicates repeated persisted IDs, ignores empty strings, and survives throwing storage', () => {
    window.localStorage.setItem(
      FAVORITES_STORAGE_KEY,
      JSON.stringify(['prog-1', 'prog-2', 'prog-1']),
    );
    useFavoritesStore.getState().hydrate();
    expect(useFavoritesStore.getState().ids).toEqual(['prog-1', 'prog-2']);

    useFavoritesStore.getState().toggle('');
    expect(useFavoritesStore.getState().ids).toEqual(['prog-1', 'prog-2']);

    const isolatedStore = createFavoritesStore(createThrowingStorage());
    expect(isolatedStore.getState().ids).toEqual([]);
    expect(() => isolatedStore.getState().toggle('prog-x')).not.toThrow();
    expect(isolatedStore.getState().ids).toEqual(['prog-x']);
  });
});

describe('useWatchHistoryStore', () => {
  beforeEach(() => {
    window.localStorage.clear();
    useWatchHistoryStore.getState().hydrate();
    vi.restoreAllMocks();
  });

  it('upserts by contentId, sorts newest first, and persists under sctv.watchHistory.v1', () => {
    const nowSpy = vi.spyOn(Date, 'now');
    nowSpy.mockReturnValueOnce(1000);
    useWatchHistoryStore
      .getState()
      .record(createHistoryInput({ contentId: 'c1', title: '第一条' }));

    nowSpy.mockReturnValueOnce(2000);
    useWatchHistoryStore
      .getState()
      .record(createHistoryInput({ contentId: 'c2', title: '第二条' }));

    nowSpy.mockReturnValueOnce(3000);
    useWatchHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c1',
        title: '第一条',
        positionSeconds: 600,
      }),
    );

    const entries = useWatchHistoryStore.getState().entries;
    expect(entries).toHaveLength(2);
    expect(entries[0]?.contentId).toBe('c1');
    expect(entries[0]?.positionSeconds).toBe(600);
    expect(entries[0]?.watchedAt).toBe(3000);
    expect(entries[1]?.contentId).toBe('c2');
    expect(entries[1]?.watchedAt).toBe(2000);

    const persisted = JSON.parse(
      window.localStorage.getItem(WATCH_HISTORY_STORAGE_KEY) ?? 'null',
    );
    expect(persisted).toEqual(entries);
  });

  it('marks entries completed only when duration > 0 and progress is at least 95%', () => {
    const nowSpy = vi.spyOn(Date, 'now');
    nowSpy.mockReturnValueOnce(1000);
    useWatchHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c1',
        positionSeconds: 94.9,
        durationSeconds: 100,
      }),
    );
    expect(useWatchHistoryStore.getState().entries[0]?.completed).toBe(false);

    nowSpy.mockReturnValueOnce(2000);
    useWatchHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c2',
        positionSeconds: 95,
        durationSeconds: 100,
      }),
    );
    expect(useWatchHistoryStore.getState().entries[0]?.completed).toBe(true);

    nowSpy.mockReturnValueOnce(3000);
    useWatchHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c3',
        positionSeconds: 100,
        durationSeconds: 0,
      }),
    );
    expect(useWatchHistoryStore.getState().entries[0]?.completed).toBe(false);
  });

  it('caps history strictly at 100 entries keeping the newest items', () => {
    const nowSpy = vi.spyOn(Date, 'now');

    for (let i = 1; i <= MAX_WATCH_HISTORY_ENTRIES + 15; i += 1) {
      nowSpy.mockReturnValueOnce(i * 100);
      useWatchHistoryStore
        .getState()
        .record(createHistoryInput({ contentId: `c-${i}`, title: `视频 ${i}` }));
    }

    const entries = useWatchHistoryStore.getState().entries;
    expect(entries).toHaveLength(MAX_WATCH_HISTORY_ENTRIES);
    expect(entries[0]?.contentId).toBe(`c-${MAX_WATCH_HISTORY_ENTRIES + 15}`);
    expect(entries[MAX_WATCH_HISTORY_ENTRIES - 1]?.contentId).toBe('c-16');
  });

  it('skips redundant state updates and storage writes when top entry whole-second progress is unchanged unless completed flips', () => {
    const setItemSpy = vi.spyOn(Storage.prototype, 'setItem');
    const listener = vi.fn();
    const unsubscribe = useWatchHistoryStore.subscribe(listener);

    useWatchHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c-active',
        positionSeconds: 9.1,
        durationSeconds: 10.2,
      }),
    );
    expect(listener).toHaveBeenCalledTimes(1);
    expect(setItemSpy).toHaveBeenCalledTimes(1);

    // Same floored second (9s / 10s) and still incomplete -> no state update or write.
    useWatchHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c-active',
        positionSeconds: 9.4,
        durationSeconds: 10.8,
      }),
    );
    expect(listener).toHaveBeenCalledTimes(1);
    expect(setItemSpy).toHaveBeenCalledTimes(1);

    // Still floored to 9s / 10s, but 9.6 / 10 >= 0.95 flips `completed` to true -> must update!
    useWatchHistoryStore.getState().record(
      createHistoryInput({
        contentId: 'c-active',
        positionSeconds: 9.6,
        durationSeconds: 10,
      }),
    );
    expect(listener).toHaveBeenCalledTimes(2);
    expect(setItemSpy).toHaveBeenCalledTimes(2);
    expect(useWatchHistoryStore.getState().entries[0]?.completed).toBe(true);

    unsubscribe();
  });

  it('supports remove, clear, and React selector reactivity', () => {
    const { result } = renderHook(() =>
      useWatchHistoryStore((state) => state.entries),
    );
    const nowSpy = vi.spyOn(Date, 'now');

    act(() => {
      nowSpy.mockReturnValueOnce(1000);
      useWatchHistoryStore.getState().record(createHistoryInput({ contentId: 'c1' }));
      nowSpy.mockReturnValueOnce(2000);
      useWatchHistoryStore.getState().record(createHistoryInput({ contentId: 'c2' }));
    });
    expect(result.current.map((entry) => entry.contentId)).toEqual(['c2', 'c1']);

    act(() => {
      useWatchHistoryStore.getState().remove('c1');
    });
    expect(result.current.map((entry) => entry.contentId)).toEqual(['c2']);

    act(() => {
      useWatchHistoryStore.getState().clear();
    });
    expect(result.current).toEqual([]);
  });

  it('recovers cleanly from corrupted JSON, drops malformed entries, and handles throwing storage', () => {
    window.localStorage.setItem(WATCH_HISTORY_STORAGE_KEY, '{broken');
    useWatchHistoryStore.getState().hydrate();
    expect(useWatchHistoryStore.getState().entries).toEqual([]);

    const validEntry = {
      ...createHistoryInput({ contentId: 'valid-1' }),
      completed: false,
      watchedAt: 5000,
    };
    window.localStorage.setItem(
      WATCH_HISTORY_STORAGE_KEY,
      JSON.stringify([validEntry, { contentId: 42 }, null]),
    );
    useWatchHistoryStore.getState().hydrate();
    expect(useWatchHistoryStore.getState().entries).toEqual([validEntry]);

    const isolatedStore = createWatchHistoryStore(createThrowingStorage());
    expect(isolatedStore.getState().entries).toEqual([]);
    expect(() =>
      isolatedStore.getState().record(createHistoryInput({ contentId: 'mem-1' })),
    ).not.toThrow();
    expect(isolatedStore.getState().entries).toHaveLength(1);
  });
});

describe('usePreferencesStore', () => {
  beforeEach(() => {
    window.localStorage.clear();
    delete document.documentElement.dataset.theme;
    usePreferencesStore.getState().hydrate();
  });

  it('returns default preferences when nothing is persisted and syncs document theme on hydrate', () => {
    const state = usePreferencesStore.getState();
    expect({
      theme: state.theme,
      playbackRate: state.playbackRate,
      autoPlay: state.autoPlay,
      autoPlayNext: state.autoPlayNext,
    }).toEqual(DEFAULT_PREFERENCES);
    expect(DEFAULT_PREFERENCES).toEqual({
      theme: 'light',
      playbackRate: 1,
      autoPlay: true,
      autoPlayNext: true,
    });
    expect(document.documentElement.dataset.theme).toBe('light');
  });

  it('merges partial updates, syncs dataset.theme, updates React selectors, and persists under sctv.preferences.v1', () => {
    const { result } = renderHook(() => ({
      theme: usePreferencesStore((state) => state.theme),
      playbackRate: usePreferencesStore((state) => state.playbackRate),
      autoPlay: usePreferencesStore((state) => state.autoPlay),
      autoPlayNext: usePreferencesStore((state) => state.autoPlayNext),
    }));

    act(() => {
      usePreferencesStore.getState().update({ theme: 'dark', playbackRate: 1.5 });
    });
    expect(result.current).toEqual({
      theme: 'dark',
      playbackRate: 1.5,
      autoPlay: true,
      autoPlayNext: true,
    });
    expect(document.documentElement.dataset.theme).toBe('dark');

    act(() => {
      usePreferencesStore.getState().update({
        autoPlay: false,
        autoPlayNext: false,
      });
    });
    expect(result.current).toEqual({
      theme: 'dark',
      playbackRate: 1.5,
      autoPlay: false,
      autoPlayNext: false,
    });
    expect(
      JSON.parse(window.localStorage.getItem(PREFERENCES_STORAGE_KEY) ?? 'null'),
    ).toEqual(result.current);
  });

  it('ignores invalid or legacy persisted values and invalid runtime patches, and isolates custom-storage DOM writes', () => {
    window.localStorage.setItem(PREFERENCES_STORAGE_KEY, 'not json');
    usePreferencesStore.getState().hydrate();
    expect(usePreferencesStore.getState().theme).toBe('light');
    expect(usePreferencesStore.getState().playbackRate).toBe(1);

    window.localStorage.setItem(
      PREFERENCES_STORAGE_KEY,
      JSON.stringify({
        theme: 'midnight',
        playbackRate: 99,
        watchLayout: 'cinema',
        autoPlay: 'no',
        autoPlayNext: 'yes',
      }),
    );
    usePreferencesStore.getState().hydrate();
    expect({
      theme: usePreferencesStore.getState().theme,
      playbackRate: usePreferencesStore.getState().playbackRate,
      autoPlay: usePreferencesStore.getState().autoPlay,
      autoPlayNext: usePreferencesStore.getState().autoPlayNext,
    }).toEqual({
      theme: 'light',
      playbackRate: 1,
      autoPlay: true,
      autoPlayNext: true,
    });

    usePreferencesStore.getState().update({
      theme: 'sepia' as 'light',
      playbackRate: -2,
    });
    expect(usePreferencesStore.getState().theme).toBe('light');
    expect(usePreferencesStore.getState().playbackRate).toBe(1);

    const isolatedStore = createPreferencesStore(createThrowingStorage());
    isolatedStore.getState().update({ theme: 'dark' });
    expect(isolatedStore.getState().theme).toBe('dark');
    expect(document.documentElement.dataset.theme).toBe('light');
  });
});

function createSavedVideoInput(
  overrides: Partial<SavedVideoInput> = {},
): SavedVideoInput {
  return {
    programmeId: 'prog-1',
    programmeName: '四川新闻联播',
    dateId: 'date-1',
    date: '2026-12-24',
    contentId: 'content-1',
    title: '2026年12月24日 完整版',
    coverUrl: 'https://kscgc.scgchc.com/sctv/a.jpg',
    ...overrides,
  };
}

describe('useSavedVideosStore', () => {
  beforeEach(() => {
    window.localStorage.clear();
    useSavedVideosStore.getState().hydrate();
    vi.restoreAllMocks();
  });

  it('toggles saved videos, returns new state, sorts newest first, and persists under sctv.savedVideos.v1', () => {
    const nowSpy = vi.spyOn(Date, 'now');

    expect(useSavedVideosStore.getState().entries).toEqual([]);
    expect(useSavedVideosStore.getState().has('c1')).toBe(false);

    nowSpy.mockReturnValueOnce(1000);
    const addedFirst = useSavedVideosStore
      .getState()
      .toggle(createSavedVideoInput({ contentId: 'c1', title: '第一条' }));
    expect(addedFirst).toBe(true);

    nowSpy.mockReturnValueOnce(2000);
    const addedSecond = useSavedVideosStore
      .getState()
      .toggle(createSavedVideoInput({ contentId: 'c2', title: '第二条' }));
    expect(addedSecond).toBe(true);

    expect(useSavedVideosStore.getState().has('c1')).toBe(true);
    expect(useSavedVideosStore.getState().entries.map((item) => item.contentId)).toEqual([
      'c2',
      'c1',
    ]);

    const persisted = JSON.parse(
      window.localStorage.getItem(SAVED_VIDEOS_STORAGE_KEY) ?? 'null',
    );
    expect(persisted).toEqual(useSavedVideosStore.getState().entries);

    // Toggling an existing video removes it and returns false.
    const removedFirst = useSavedVideosStore
      .getState()
      .toggle(createSavedVideoInput({ contentId: 'c1', title: '第一条' }));
    expect(removedFirst).toBe(false);
    expect(useSavedVideosStore.getState().has('c1')).toBe(false);
    expect(useSavedVideosStore.getState().entries.map((item) => item.contentId)).toEqual([
      'c2',
    ]);
  });

  it('upserts on save, ignores incomplete keys, and caps entries at 500 keeping the newest', () => {
    const nowSpy = vi.spyOn(Date, 'now');

    // Missing required routing IDs must be ignored rather than creating broken bookmarks.
    useSavedVideosStore.getState().save(createSavedVideoInput({ contentId: '' }));
    useSavedVideosStore.getState().save(createSavedVideoInput({ dateId: '' }));
    useSavedVideosStore.getState().save(createSavedVideoInput({ programmeId: '' }));
    expect(useSavedVideosStore.getState().entries).toEqual([]);

    nowSpy.mockReturnValueOnce(1000);
    useSavedVideosStore
      .getState()
      .save(createSavedVideoInput({ contentId: 'dup', title: '旧标题' }));
    nowSpy.mockReturnValueOnce(2000);
    useSavedVideosStore
      .getState()
      .save(createSavedVideoInput({ contentId: 'other', title: '其他' }));
    nowSpy.mockReturnValueOnce(3000);
    useSavedVideosStore
      .getState()
      .save(createSavedVideoInput({ contentId: 'dup', title: '新标题' }));

    expect(useSavedVideosStore.getState().entries).toHaveLength(2);
    expect(useSavedVideosStore.getState().entries[0]).toMatchObject({
      contentId: 'dup',
      title: '新标题',
      savedAt: 3000,
    });

    useSavedVideosStore.getState().clear();
    for (let i = 1; i <= MAX_SAVED_VIDEOS + 10; i += 1) {
      nowSpy.mockReturnValueOnce(i * 100);
      useSavedVideosStore
        .getState()
        .save(createSavedVideoInput({ contentId: `s-${i}`, title: `收藏 ${i}` }));
    }

    const entries = useSavedVideosStore.getState().entries;
    expect(entries).toHaveLength(MAX_SAVED_VIDEOS);
    expect(entries[0]?.contentId).toBe(`s-${MAX_SAVED_VIDEOS + 10}`);
    expect(entries[MAX_SAVED_VIDEOS - 1]?.contentId).toBe('s-11');
  });

  it('supports remove, clear, React selector reactivity, corrupted data recovery, and throwing storage', () => {
    const { result } = renderHook(() =>
      useSavedVideosStore((state) => state.entries),
    );
    const nowSpy = vi.spyOn(Date, 'now');

    act(() => {
      nowSpy.mockReturnValueOnce(1000);
      useSavedVideosStore
        .getState()
        .save(createSavedVideoInput({ contentId: 'c1' }));
      nowSpy.mockReturnValueOnce(2000);
      useSavedVideosStore
        .getState()
        .save(createSavedVideoInput({ contentId: 'c2' }));
    });
    expect(result.current.map((entry) => entry.contentId)).toEqual(['c2', 'c1']);

    act(() => {
      useSavedVideosStore.getState().remove('c1');
    });
    expect(result.current.map((entry) => entry.contentId)).toEqual(['c2']);

    act(() => {
      useSavedVideosStore.getState().clear();
    });
    expect(result.current).toEqual([]);

    // Corrupted JSON falls back cleanly to an empty list.
    window.localStorage.setItem(SAVED_VIDEOS_STORAGE_KEY, '{broken-json');
    useSavedVideosStore.getState().hydrate();
    expect(useSavedVideosStore.getState().entries).toEqual([]);

    // Valid records are retained while malformed entries are discarded.
    const validEntry = {
      ...createSavedVideoInput({ contentId: 'valid-1' }),
      savedAt: 5000,
    };
    window.localStorage.setItem(
      SAVED_VIDEOS_STORAGE_KEY,
      JSON.stringify([
        validEntry,
        { contentId: 'missing-date', programmeId: 'p1' },
        { ...validEntry, savedAt: Number.NaN },
        null,
      ]),
    );
    useSavedVideosStore.getState().hydrate();
    expect(useSavedVideosStore.getState().entries).toEqual([validEntry]);

    const isolatedStore = createSavedVideosStore(createThrowingStorage());
    expect(isolatedStore.getState().entries).toEqual([]);
    expect(() =>
      isolatedStore.getState().toggle(createSavedVideoInput({ contentId: 'mem-1' })),
    ).not.toThrow();
    expect(isolatedStore.getState().entries).toHaveLength(1);
  });
});
