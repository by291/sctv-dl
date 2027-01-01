import '@testing-library/jest-dom/vitest';
import { cleanup, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { Programme, SpotlightSlide } from '@sctv/core';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { programmeApi } from '@/api/client';
import { AppShell } from '@/app/App';
import { AppHeader } from '@/app/AppHeader';
import { buildWatchPath, buildWatchSearchString, parseWatchSearchParams } from '@/app/routes';
import { getSavedHomeScrollY } from '@/lib/scroll-memory';
import { SavedVideosDrawer } from '@/features/library/SavedVideosDrawer';
import { WatchHistoryDrawer } from '@/features/library/WatchHistoryDrawer';
import { useBookmarksStore } from '@/stores/bookmarks-store';
import { useFavoritesStore } from '@/stores/favorites-store';
import { useHistoryStore } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { usePreferencesStore } from '@/stores/preferences-store';
import { renderWithProviders, resetAllStores } from './test-utils';

const SAMPLE_PROGRAMMES: Programme[] = [
  {
    id: '1',
    name: '四川新闻联播',
    coverUrl: 'https://kscgc.scgchc.com/sctv/news.jpg',
  },
  {
    id: '2',
    name: '今日视点',
    coverUrl: 'https://kscgc.scgchc.com/sctv/focus.jpg',
  },
];

const SAMPLE_SPOTLIGHT: SpotlightSlide[] = [
  {
    programme: SAMPLE_PROGRAMMES[0]!,
    dateId: '10790',
    broadcastDate: '2026-12-26',
    totalCount: 4,
    lead: {
      id: 'c-lead',
      title: '2026年12月26日 四川新闻联播 完整版',
      coverUrl: 'https://kscgc.scgchc.com/sctv/lead.jpg',
      videoUrl: 'https://fscgc.scgchc.com/lead.mp4',
      standardVideoUrl: null,
      pubTime: '2026-12-26 19:00:00',
      playable: true,
    },
    sideClips: [
      {
        id: 'c-side',
        title: '成渝双城经济圈新进展',
        coverUrl: null,
        videoUrl: 'https://fscgc.scgchc.com/side.mp4',
        standardVideoUrl: null,
        pubTime: '2026-12-26 19:10:00',
        playable: true,
      },
    ],
  },
];

beforeEach(() => {
  resetAllStores();
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe('routes helpers', () => {
  it('builds and parses canonical watch paths with dateId precedence over date', () => {
    expect(buildWatchPath({ programmeId: '1' })).toBe('/programmes/1');
    expect(buildWatchPath({ programmeId: '1', dateId: '10790', videoId: 'v-1' })).toBe(
      '/programmes/1?dateId=10790&video=v-1',
    );
    expect(buildWatchPath({ programmeId: '1', date: '2026-12-26' })).toBe(
      '/programmes/1?date=2026-12-26',
    );
    expect(buildWatchPath({ programmeId: '  ' })).toBe('/');
    expect(buildWatchSearchString({})).toBe('');

    expect(parseWatchSearchParams('?dateId=10790&date=2026-12-26&video=v-1')).toEqual({
      dateId: '10790',
      date: null,
      videoId: 'v-1',
    });
    expect(parseWatchSearchParams('?date=2026-12-26')).toEqual({
      dateId: null,
      date: '2026-12-26',
      videoId: null,
    });
  });
});

function getThemeButton() {
  return screen.getByRole('button', { name: /外观：/ });
}

describe('AppHeader', () => {
  it('renders native home link, opens overlays, and cycles system -> light -> dark -> system theme', async () => {
    const user = userEvent.setup();
    renderWithProviders(<AppHeader />);

    const homeLink = screen.getByRole('link', { name: '返回观察四川首页' });
    expect(homeLink).toHaveAttribute('href', '/');

    await user.click(screen.getByRole('button', { name: '我的收藏' }));
    expect(useOverlayStore.getState().activeOverlay).toBe('saved');

    await user.click(screen.getByRole('button', { name: '观看历史' }));
    expect(useOverlayStore.getState().activeOverlay).toBe('history');

    // Default theme is `system`; cycling moves system -> light -> dark -> system.
    expect(usePreferencesStore.getState().theme).toBe('system');

    await user.click(getThemeButton());
    expect(usePreferencesStore.getState().theme).toBe('light');

    await user.click(getThemeButton());
    expect(usePreferencesStore.getState().theme).toBe('dark');

    await user.click(getThemeButton());
    expect(usePreferencesStore.getState().theme).toBe('system');
  });
});

describe('HomePage & parallel spotlight', () => {
  it('fetches programmes and spotlight in parallel, renders native Links, and reorders pinned programmes', async () => {
    const user = userEvent.setup();
    const getProgrammesSpy = vi
      .spyOn(programmeApi, 'getProgrammes')
      .mockResolvedValue(SAMPLE_PROGRAMMES);
    const getSpotlightSpy = vi
      .spyOn(programmeApi, 'getSpotlight')
      .mockResolvedValue(SAMPLE_SPOTLIGHT);

    useHistoryStore.getState().record({
      programmeId: '1',
      programmeName: '四川新闻联播',
      dateId: '10790',
      date: '2026-12-26',
      contentId: 'c-hist',
      title: '昨晚回看新闻',
      coverUrl: null,
      positionSeconds: 45,
      durationSeconds: 180,
    });

    renderWithProviders(<AppShell />, { route: '/' });

    await waitFor(() => {
      expect(screen.getByRole('heading', { name: '四川新闻联播' })).toBeInTheDocument();
      expect(screen.getByText('2026年12月26日 四川新闻联播 完整版')).toBeInTheDocument();
    });

    expect(getProgrammesSpy).toHaveBeenCalled();
    expect(getSpotlightSpy).toHaveBeenCalledWith(
      [],
      expect.objectContaining({ signal: expect.any(AbortSignal) }),
    );

    // Native `<Link>` hrefs on Spotlight, Continue Watching, and Programme Gallery.
    expect(screen.getByRole('link', { name: /立即观看 2026年12月26日/ })).toHaveAttribute(
      'href',
      '/programmes/1?dateId=10790&video=c-lead',
    );
    expect(screen.getByRole('link', { name: /昨晚回看新闻/ })).toHaveAttribute(
      'href',
      '/programmes/1?dateId=10790&video=c-hist',
    );
    expect(screen.getByRole('link', { name: '观看 今日视点' })).toHaveAttribute(
      'href',
      '/programmes/2',
    );

    // Pinning programme #2 moves it to the top of the gallery.
    await user.click(screen.getByRole('button', { name: '置顶 今日视点' }));
    expect(useFavoritesStore.getState().ids).toEqual(['2']);

    const cards = screen.getAllByRole('article');
    expect(cards[0]).toHaveAttribute('data-programme-id', '2');
  });

  it('restores Home scroll position when returning from WatchPage and scrolls to top on header brand click', async () => {
    const user = userEvent.setup();
    vi.spyOn(programmeApi, 'getProgrammes').mockResolvedValue(SAMPLE_PROGRAMMES);
    vi.spyOn(programmeApi, 'getSpotlight').mockResolvedValue(SAMPLE_SPOTLIGHT);
    vi.spyOn(programmeApi, 'getDates').mockResolvedValue([]);

    let mockScrollY = 0;
    const originalScrollY = Object.getOwnPropertyDescriptor(window, 'scrollY');
    Object.defineProperty(window, 'scrollY', {
      configurable: true,
      get: () => mockScrollY,
    });

    const scrollToSpy = vi.spyOn(window, 'scrollTo').mockImplementation((arg1?: unknown) => {
      if (typeof arg1 === 'object' && arg1 !== null && 'top' in arg1) {
        mockScrollY = Number((arg1 as ScrollToOptions).top ?? 0);
      }
    });

    try {
      renderWithProviders(<AppShell />, { route: '/' });

      await waitFor(() => {
        expect(screen.getByRole('link', { name: '观看 今日视点' })).toBeInTheDocument();
      });

      // Scroll down on HomePage and verify scroll memory records the offset.
      mockScrollY = 640;
      fireEvent.scroll(window);
      expect(getSavedHomeScrollY()).toBe(640);

      // Enter WatchPage -> WatchPage scrolls cleanly to top (0) without clobbering saved Home scroll.
      await user.click(screen.getByRole('link', { name: '观看 今日视点' }));
      await waitFor(() => {
        expect(screen.getByRole('link', { name: '返回' })).toBeInTheDocument();
      });
      expect(scrollToSpy).toHaveBeenLastCalledWith({ top: 0, left: 0, behavior: 'instant' });
      expect(getSavedHomeScrollY()).toBe(640);

      // Return to HomePage via WatchPage back link -> restores saved scroll position (640).
      await user.click(screen.getByRole('link', { name: '返回' }));
      await waitFor(() => {
        expect(screen.getByRole('link', { name: '观看 今日视点' })).toBeInTheDocument();
      });
      expect(scrollToSpy).toHaveBeenLastCalledWith({ top: 640, left: 0, behavior: 'instant' });

      // Clicking brand logo while already on Home scrolls smoothly back to top and resets memory.
      await user.click(screen.getByRole('link', { name: '返回观察四川首页' }));
      expect(scrollToSpy).toHaveBeenLastCalledWith({ top: 0, left: 0, behavior: 'smooth' });
      expect(getSavedHomeScrollY()).toBe(0);
    } finally {
      if (originalScrollY) {
        Object.defineProperty(window, 'scrollY', originalScrollY);
      }
    }
  });
});

describe('Library drawers (unified two-step clear confirmation)', () => {
  it('requires two-step confirmation before clearing Saved Videos and renders native Link items', async () => {
    const user = userEvent.setup();

    useBookmarksStore.getState().save({
      programmeId: '1',
      programmeName: '四川新闻联播',
      dateId: '10790',
      date: '2026-12-26',
      contentId: 'c-1',
      title: '收藏新闻一',
      coverUrl: null,
    });
    useOverlayStore.getState().open('saved');

    renderWithProviders(<SavedVideosDrawer />);

    const dialog = await screen.findByRole('dialog');
    expect(within(dialog).getByRole('link', { name: '播放 收藏新闻一' })).toHaveAttribute(
      'href',
      '/programmes/1?dateId=10790&video=c-1',
    );

    // First click reveals confirm/cancel without wiping immediately.
    await user.click(within(dialog).getByRole('button', { name: '清空全部' }));
    expect(useBookmarksStore.getState().entries).toHaveLength(1);

    await user.click(within(dialog).getByRole('button', { name: '确认清空' }));
    expect(useBookmarksStore.getState().entries).toHaveLength(0);
  });

  it('requires two-step confirmation before clearing Watch History too', async () => {
    const user = userEvent.setup();

    useHistoryStore.getState().record({
      programmeId: '2',
      programmeName: '今日视点',
      dateId: '20001',
      date: '2026-12-25',
      contentId: 'c-2',
      title: '历史新闻二',
      coverUrl: null,
      positionSeconds: 20,
      durationSeconds: 100,
    });
    useOverlayStore.getState().open('history');

    renderWithProviders(<WatchHistoryDrawer />);

    const dialog = await screen.findByRole('dialog');
    expect(within(dialog).getByRole('link', { name: '继续观看 历史新闻二' })).toHaveAttribute(
      'href',
      '/programmes/2?dateId=20001&video=c-2',
    );

    await user.click(within(dialog).getByRole('button', { name: '清空全部' }));
    expect(useHistoryStore.getState().entries).toHaveLength(1);

    await user.click(within(dialog).getByRole('button', { name: '取消' }));
    expect(useHistoryStore.getState().entries).toHaveLength(1);

    await user.click(within(dialog).getByRole('button', { name: '清空全部' }));
    await user.click(within(dialog).getByRole('button', { name: '确认清空' }));
    expect(useHistoryStore.getState().entries).toHaveLength(0);
  });
});
