import { beforeEach, describe, expect, it, vi } from 'vitest';

import {
  FAVORITES_STORAGE_KEY,
  favoritesStore,
} from '../src/services/storage/favorites-store.js';
import {
  DEFAULT_PREFERENCES,
  PREFERENCES_STORAGE_KEY,
  preferencesStore,
} from '../src/services/storage/preferences-store.js';
import {
  MAX_WATCH_HISTORY_ENTRIES,
  WATCH_HISTORY_STORAGE_KEY,
  watchHistoryStore,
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

describe('favoritesStore', () => {
  beforeEach(() => {
    window.localStorage.clear();
  });

  it('starts empty and toggles programme IDs under sctv.favorites.v1', () => {
    expect(favoritesStore.load()).toEqual([]);
    expect(favoritesStore.has('prog-1')).toBe(false);

    expect(favoritesStore.toggle('prog-1')).toEqual(['prog-1']);
    expect(favoritesStore.has('prog-1')).toBe(true);
    expect(window.localStorage.getItem(FAVORITES_STORAGE_KEY)).toBe(
      JSON.stringify(['prog-1']),
    );

    expect(favoritesStore.toggle('prog-2')).toEqual(['prog-1', 'prog-2']);
    expect(favoritesStore.toggle('prog-1')).toEqual(['prog-2']);
    expect(favoritesStore.has('prog-1')).toBe(false);
    expect(favoritesStore.has('prog-2')).toBe(true);
  });

  it('recovers cleanly to an empty list when localStorage contains corrupted JSON or wrong shape', () => {
    window.localStorage.setItem(FAVORITES_STORAGE_KEY, '{not-json');
    expect(favoritesStore.load()).toEqual([]);

    window.localStorage.setItem(FAVORITES_STORAGE_KEY, JSON.stringify({ id: 'prog-1' }));
    expect(favoritesStore.load()).toEqual([]);

    window.localStorage.setItem(FAVORITES_STORAGE_KEY, JSON.stringify([123, null]));
    expect(favoritesStore.load()).toEqual([]);
  });

  it('deduplicates repeated persisted IDs while ignoring empty strings on toggle', () => {
    window.localStorage.setItem(
      FAVORITES_STORAGE_KEY,
      JSON.stringify(['prog-1', 'prog-2', 'prog-1']),
    );
    expect(favoritesStore.load()).toEqual(['prog-1', 'prog-2']);
    expect(favoritesStore.toggle('')).toEqual(['prog-1', 'prog-2']);
  });
});

describe('watchHistoryStore', () => {
  beforeEach(() => {
    window.localStorage.clear();
    vi.restoreAllMocks();
  });

  it('upserts by contentId, sorts newest first, and persists under sctv.watchHistory.v1', () => {
    const nowSpy = vi.spyOn(Date, 'now');
    nowSpy.mockReturnValueOnce(1000);
    watchHistoryStore.record(createHistoryInput({ contentId: 'c1', title: '第一条' }));

    nowSpy.mockReturnValueOnce(2000);
    watchHistoryStore.record(createHistoryInput({ contentId: 'c2', title: '第二条' }));

    nowSpy.mockReturnValueOnce(3000);
    const updated = watchHistoryStore.record(
      createHistoryInput({ contentId: 'c1', title: '第一条', positionSeconds: 600 }),
    );

    expect(updated).toHaveLength(2);
    expect(updated[0]?.contentId).toBe('c1');
    expect(updated[0]?.positionSeconds).toBe(600);
    expect(updated[0]?.watchedAt).toBe(3000);
    expect(updated[1]?.contentId).toBe('c2');
    expect(updated[1]?.watchedAt).toBe(2000);

    const persisted = JSON.parse(
      window.localStorage.getItem(WATCH_HISTORY_STORAGE_KEY) ?? 'null',
    );
    expect(persisted).toEqual(updated);
  });

  it('marks entries completed only when duration > 0 and progress is at least 95%', () => {
    const nowSpy = vi.spyOn(Date, 'now');
    nowSpy.mockReturnValueOnce(1000);
    const belowThreshold = watchHistoryStore.record(
      createHistoryInput({ contentId: 'c1', positionSeconds: 94.9, durationSeconds: 100 }),
    );
    expect(belowThreshold[0]?.completed).toBe(false);

    nowSpy.mockReturnValueOnce(2000);
    const atThreshold = watchHistoryStore.record(
      createHistoryInput({ contentId: 'c2', positionSeconds: 95, durationSeconds: 100 }),
    );
    expect(atThreshold[0]?.completed).toBe(true);

    nowSpy.mockReturnValueOnce(3000);
    const zeroDuration = watchHistoryStore.record(
      createHistoryInput({ contentId: 'c3', positionSeconds: 100, durationSeconds: 0 }),
    );
    expect(zeroDuration[0]?.completed).toBe(false);
  });

  it('caps history strictly at 100 entries keeping the newest items', () => {
    const nowSpy = vi.spyOn(Date, 'now');

    for (let i = 1; i <= MAX_WATCH_HISTORY_ENTRIES + 15; i += 1) {
      nowSpy.mockReturnValueOnce(i * 100);
      watchHistoryStore.record(
        createHistoryInput({ contentId: `c-${i}`, title: `视频 ${i}` }),
      );
    }

    const loaded = watchHistoryStore.load();
    expect(loaded).toHaveLength(MAX_WATCH_HISTORY_ENTRIES);
    expect(loaded[0]?.contentId).toBe(`c-${MAX_WATCH_HISTORY_ENTRIES + 15}`);
    expect(loaded[MAX_WATCH_HISTORY_ENTRIES - 1]?.contentId).toBe('c-16');
  });

  it('supports remove and clear operations', () => {
    const nowSpy = vi.spyOn(Date, 'now');
    nowSpy.mockReturnValueOnce(1000);
    watchHistoryStore.record(createHistoryInput({ contentId: 'c1' }));
    nowSpy.mockReturnValueOnce(2000);
    watchHistoryStore.record(createHistoryInput({ contentId: 'c2' }));

    expect(watchHistoryStore.remove('c1').map((entry) => entry.contentId)).toEqual(['c2']);
    expect(watchHistoryStore.clear()).toEqual([]);
    expect(watchHistoryStore.load()).toEqual([]);
  });

  it('recovers cleanly from corrupted JSON and drops malformed entries', () => {
    window.localStorage.setItem(WATCH_HISTORY_STORAGE_KEY, '{broken');
    expect(watchHistoryStore.load()).toEqual([]);

    const validEntry = {
      ...createHistoryInput({ contentId: 'valid-1' }),
      completed: false,
      watchedAt: 5000,
    };
    window.localStorage.setItem(
      WATCH_HISTORY_STORAGE_KEY,
      JSON.stringify([validEntry, { contentId: 42 }, null]),
    );
    expect(watchHistoryStore.load()).toEqual([validEntry]);
  });
});

describe('preferencesStore', () => {
  beforeEach(() => {
    window.localStorage.clear();
  });

  it('returns default preferences when nothing is persisted', () => {
    expect(preferencesStore.load()).toEqual(DEFAULT_PREFERENCES);
    expect(DEFAULT_PREFERENCES).toEqual({
      theme: 'light',
      playbackRate: 1,
      watchLayout: 'side',
      autoPlayNext: true,
    });
  });

  it('merges partial updates and persists under sctv.preferences.v1', () => {
    const afterTheme = preferencesStore.update({ theme: 'dark', playbackRate: 1.5 });
    expect(afterTheme).toEqual({
      theme: 'dark',
      playbackRate: 1.5,
      watchLayout: 'side',
      autoPlayNext: true,
    });

    const afterLayout = preferencesStore.update({
      watchLayout: 'cinema',
      autoPlayNext: false,
    });
    expect(afterLayout).toEqual({
      theme: 'dark',
      playbackRate: 1.5,
      watchLayout: 'cinema',
      autoPlayNext: false,
    });
    expect(
      JSON.parse(window.localStorage.getItem(PREFERENCES_STORAGE_KEY) ?? 'null'),
    ).toEqual(afterLayout);
  });

  it('ignores invalid persisted values and recovers from corrupted JSON', () => {
    window.localStorage.setItem(PREFERENCES_STORAGE_KEY, 'not json');
    expect(preferencesStore.load()).toEqual(DEFAULT_PREFERENCES);

    window.localStorage.setItem(
      PREFERENCES_STORAGE_KEY,
      JSON.stringify({
        theme: 'midnight',
        playbackRate: 99,
        watchLayout: 'cinema',
        autoPlayNext: 'yes',
      }),
    );
    expect(preferencesStore.load()).toEqual({
      theme: 'light',
      playbackRate: 1,
      watchLayout: 'cinema',
      autoPlayNext: true,
    });
  });
});
