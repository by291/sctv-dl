import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { formatOffsetIsoDate, formatPlaybackTime, formatPublishTime } from '@/lib/format-time';
import { getNextThemePreference, initThemeSync, resolveTheme } from '@/lib/theme';
import { usePreferencesStore } from '@/stores/preferences-store';

describe('format-time (dayjs)', () => {
  it('formats upstream publish timestamps across full, short, and time presets', () => {
    expect(formatPublishTime('2026-12-26 19:30:00', 'short')).toBe('12-26 19:30');
    expect(formatPublishTime('2026-12-26 19:30:00', 'time')).toBe('19:30');
    expect(formatPublishTime('  2026-12-26 19:30:00  ', 'full')).toBe('2026-12-26 19:30:00');
    expect(formatPublishTime(null)).toBeNull();
    expect(formatPublishTime('   ')).toBeNull();
  });

  it('formats playback durations as MM:SS or H:MM:SS', () => {
    expect(formatPlaybackTime(0)).toBe('00:00');
    expect(formatPlaybackTime(-5)).toBe('00:00');
    expect(formatPlaybackTime(75)).toBe('01:15');
    expect(formatPlaybackTime(3661)).toBe('1:01:01');
  });

  it('shifts calendar dates accurately across month/year boundaries', () => {
    expect(formatOffsetIsoDate(new Date(2026, 0, 1), -1)).toBe('2025-12-31');
    expect(formatOffsetIsoDate(new Date(2024, 2, 1), -1)).toBe('2024-02-29');
  });
});

describe('theme sync (system | light | dark)', () => {
  const originalMatchMedia = window.matchMedia;

  beforeEach(() => {
    window.localStorage.clear();
    usePreferencesStore.getState().reset();
    delete document.documentElement.dataset.theme;
  });

  afterEach(() => {
    window.matchMedia = originalMatchMedia;
  });

  it('cycles theme preferences system -> light -> dark -> system', () => {
    expect(getNextThemePreference('system')).toBe('light');
    expect(getNextThemePreference('light')).toBe('dark');
    expect(getNextThemePreference('dark')).toBe('system');
  });

  it('resolves system theme and reacts live to OS prefers-color-scheme changes', () => {
    let matchesDark = false;
    const listeners = new Set<() => void>();

    window.matchMedia = vi.fn<(query: string) => MediaQueryList>(
      (query) =>
        ({
          matches: query.includes('dark') ? matchesDark : false,
          media: query,
          onchange: null,
          addListener: vi.fn<() => void>(),
          removeListener: vi.fn<() => void>(),
          addEventListener: vi.fn<(_: string, cb: () => void) => void>((_event, cb) => {
            listeners.add(cb);
          }),
          removeEventListener: vi.fn<(_: string, cb: () => void) => void>((_event, cb) => {
            listeners.delete(cb);
          }),
          dispatchEvent: vi.fn<() => boolean>(() => false),
        }) as unknown as MediaQueryList,
    );

    const stop = initThemeSync();
    expect(document.documentElement.dataset.theme).toBe('light');
    expect(resolveTheme('system')).toBe('light');

    // Simulate OS switching to dark mode while preference is `system`.
    matchesDark = true;
    for (const listener of listeners) {
      listener();
    }
    expect(document.documentElement.dataset.theme).toBe('dark');

    // Explicit `light` preference overrides OS dark mode.
    usePreferencesStore.getState().update({ theme: 'light' });
    expect(document.documentElement.dataset.theme).toBe('light');

    stop();
  });
});
