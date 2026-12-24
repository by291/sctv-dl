import '@testing-library/jest-dom/vitest';
import { act, cleanup, render, renderHook, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createRef } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { Programme } from '@sctv/core';

import { AppHeader } from '../src/app/AppHeader.js';
import {
  parseRouteState,
  serializeRouteState,
  useUrlState,
} from '../src/app/use-url-state.js';
import { WatchHistoryDrawer } from '../src/features/history/WatchHistoryDrawer.js';
import { HomeView } from '../src/features/home/HomeView.js';
import { useFavoritesStore } from '../src/services/storage/favorites-store.js';
import { usePreferencesStore } from '../src/services/storage/preferences-store.js';
import {
  MAX_WATCH_HISTORY_ENTRIES,
  useWatchHistoryStore,
} from '../src/services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../src/services/storage/watch-history-store.js';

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
  {
    id: '3',
    name: '黄金三十分',
    coverUrl: null,
  },
  {
    id: '4',
    name: '新闻现场',
    coverUrl: 'https://kscgc.scgchc.com/sctv/live.jpg',
  },
];

function createHistoryEntry(
  overrides: Partial<WatchHistoryEntry> = {},
): WatchHistoryEntry {
  return {
    programmeId: '1',
    programmeName: '四川新闻联播',
    dateId: '10790',
    date: '2026-12-24',
    contentId: 'v1',
    title: '2026年12月24日 完整版',
    coverUrl: 'https://kscgc.scgchc.com/sctv/news.jpg',
    videoUrl: 'https://fscgc.scgchc.com/NewsMedia/v1.mp4',
    positionSeconds: 300,
    durationSeconds: 1800,
    completed: false,
    watchedAt: 1_766_580_000_000,
    ...overrides,
  };
}

describe('route state serialization and URL sync', () => {
  beforeEach(() => {
    window.history.replaceState(null, '', '/');
  });

  afterEach(() => {
    window.history.replaceState(null, '', '/');
  });

  it('parses watch routes with dateId and video ID', () => {
    expect(parseRouteState('?programme=1&dateId=10790&video=v1')).toEqual({
      view: 'watch',
      programmeId: '1',
      dateId: '10790',
      dateFallback: null,
      videoId: 'v1',
    });
  });

  it('parses watch routes with legacy date fallback when dateId is absent', () => {
    expect(parseRouteState('?programme=1&date=2026-12-24')).toEqual({
      view: 'watch',
      programmeId: '1',
      dateId: null,
      dateFallback: '2026-12-24',
      videoId: null,
    });
  });

  it('prefers dateId when both dateId and date are present', () => {
    expect(parseRouteState('?programme=1&dateId=10790&date=2026-12-24')).toEqual({
      view: 'watch',
      programmeId: '1',
      dateId: '10790',
      dateFallback: null,
      videoId: null,
    });
  });

  it('defaults to home route when programme parameter is absent or empty', () => {
    expect(parseRouteState('')).toEqual({
      view: 'home',
      programmeId: null,
      dateId: null,
      dateFallback: null,
      videoId: null,
    });

    expect(parseRouteState('?dateId=10790&video=v1')).toEqual({
      view: 'home',
      programmeId: null,
      dateId: null,
      dateFallback: null,
      videoId: null,
    });
  });

  it('serializes home and watch states deterministically', () => {
    expect(
      serializeRouteState({
        view: 'home',
        programmeId: null,
        dateId: null,
        dateFallback: null,
        videoId: null,
      }),
    ).toBe('');

    expect(
      serializeRouteState({
        view: 'watch',
        programmeId: '1',
        dateId: '10790',
        dateFallback: null,
        videoId: 'v1',
      }),
    ).toBe('?programme=1&dateId=10790&video=v1');

    expect(
      serializeRouteState({
        view: 'watch',
        programmeId: '1',
        dateId: null,
        dateFallback: '2026-12-24',
        videoId: null,
      }),
    ).toBe('?programme=1&date=2026-12-24');
  });

  it('syncs openWatch, updateWatch, goHome, and popstate with browser history', () => {
    window.history.replaceState(null, '', '/?programme=1&date=2026-12-24');

    const { result } = renderHook(() => useUrlState());

    expect(result.current.route).toEqual({
      view: 'watch',
      programmeId: '1',
      dateId: null,
      dateFallback: '2026-12-24',
      videoId: null,
    });

    const initialLength = window.history.length;

    act(() => {
      result.current.updateWatch({ dateId: '10790', videoId: 'v1' });
    });

    expect(window.location.search).toBe('?programme=1&dateId=10790&video=v1');
    expect(window.history.length).toBe(initialLength);
    expect(result.current.route.dateFallback).toBeNull();

    act(() => {
      result.current.openWatch({ programmeId: '2', dateId: '20001' });
    });

    expect(window.location.search).toBe('?programme=2&dateId=20001');
    expect(window.history.length).toBe(initialLength + 1);

    act(() => {
      result.current.goHome();
    });

    expect(window.location.search).toBe('');
    expect(result.current.route.view).toBe('home');

    act(() => {
      window.history.replaceState(null, '', '/?programme=3&dateId=30001&video=v9');
      window.dispatchEvent(new PopStateEvent('popstate'));
    });

    expect(result.current.route).toEqual({
      view: 'watch',
      programmeId: '3',
      dateId: '30001',
      dateFallback: null,
      videoId: 'v9',
    });
  });
});

describe('AppHeader', () => {
  beforeEach(() => {
    window.localStorage.clear();
    delete document.documentElement.dataset.theme;
    usePreferencesStore.getState().hydrate();
    useWatchHistoryStore.getState().hydrate();
  });

  afterEach(() => {
    cleanup();
  });

  it('exposes search input ref, updates search query, triggers navigation/history, and toggles theme', async () => {
    const user = userEvent.setup();
    const searchRef = createRef<HTMLInputElement>();
    const onSelectView = vi.fn();
    const onSearchChange = vi.fn();
    const onOpenHistory = vi.fn();

    render(
      <AppHeader
        ref={searchRef}
        activeView="home"
        canOpenWatch
        searchQuery="新闻"
        historyCount={3}
        onSelectView={onSelectView}
        onSearchChange={onSearchChange}
        onOpenHistory={onOpenHistory}
      />,
    );

    expect(searchRef.current).toBeInstanceOf(HTMLInputElement);
    expect(searchRef.current).toHaveValue('新闻');

    await user.click(screen.getByRole('button', { name: '正在观看' }));
    expect(onSelectView).toHaveBeenCalledWith('watch');

    await user.click(screen.getByRole('button', { name: /观看历史/ }));
    expect(onOpenHistory).toHaveBeenCalledTimes(1);
    expect(screen.getByText('3')).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: '清空搜索' }));
    expect(onSearchChange).toHaveBeenCalledWith('');

    await user.click(screen.getByRole('button', { name: '切换深色模式' }));
    expect(usePreferencesStore.getState().theme).toBe('dark');
    expect(document.documentElement.dataset.theme).toBe('dark');
    expect(screen.getByRole('button', { name: '切换浅色模式' })).toBeInTheDocument();
  });
});

describe('HomeView', () => {
  beforeEach(() => {
    window.localStorage.clear();
    useFavoritesStore.getState().hydrate();
    useWatchHistoryStore.getState().hydrate();
  });

  afterEach(() => {
    cleanup();
  });

  it('renders 继续观看 cards when history exists and calls onResumeHistory on click', async () => {
    const user = userEvent.setup();
    const entry = createHistoryEntry();
    const onResumeHistory = vi.fn();

    render(
      <HomeView
        programmes={SAMPLE_PROGRAMMES}
        searchQuery=""
        historyEntries={[entry]}
        favoriteIds={[]}
        onSelectProgramme={vi.fn()}
        onResumeHistory={onResumeHistory}
      />,
    );

    expect(screen.getByRole('heading', { name: '继续观看' })).toBeInTheDocument();
    const resumeButton = screen.getByRole('button', {
      name: /2026年12月24日 完整版/,
    });
    expect(resumeButton).toBeInTheDocument();

    await user.click(resumeButton);
    expect(onResumeHistory).toHaveBeenCalledWith(entry);
  });

  it('hides 继续观看 during search and filters programmes by query', () => {
    const onSelectProgramme = vi.fn();

    render(
      <HomeView
        programmes={SAMPLE_PROGRAMMES}
        searchQuery="黄金"
        historyEntries={[createHistoryEntry()]}
        favoriteIds={[]}
        onSelectProgramme={onSelectProgramme}
        onResumeHistory={vi.fn()}
      />,
    );

    expect(screen.queryByRole('heading', { name: '继续观看' })).not.toBeInTheDocument();
    expect(screen.getByRole('heading', { name: '黄金三十分' })).toBeInTheDocument();
    expect(screen.queryByRole('heading', { name: '四川新闻联播' })).not.toBeInTheDocument();
    expect(screen.queryByRole('heading', { name: '今日视点' })).not.toBeInTheDocument();
  });

  it('sorts favorited programmes first, filters to 我的收藏, and handles favorite toggle and card click', async () => {
    const user = userEvent.setup();
    const onSelectProgramme = vi.fn();
    const onToggleFavorite = vi.fn();

    render(
      <HomeView
        programmes={SAMPLE_PROGRAMMES}
        searchQuery=""
        historyEntries={[]}
        favoriteIds={['4', '2']}
        onToggleFavorite={onToggleFavorite}
        onSelectProgramme={onSelectProgramme}
        onResumeHistory={vi.fn()}
      />,
    );

    const gallery = screen.getByRole('region', { name: '节目广场' });
    const cards = within(gallery).getAllByRole('article');

    // Favorites preserve relative catalogue order (`今日视点` then `新闻现场`).
    expect(cards.map((card) => card.dataset.programmeId)).toEqual(['2', '4', '1', '3']);

    await user.click(screen.getByRole('button', { name: '收藏 四川新闻联播' }));
    expect(onToggleFavorite).toHaveBeenCalledWith('1');

    await user.click(screen.getByRole('button', { name: '观看 今日视点' }));
    expect(onSelectProgramme).toHaveBeenCalledWith(SAMPLE_PROGRAMMES[1]);

    await user.click(screen.getByRole('button', { name: /我的收藏/ }));
    const filteredCards = within(gallery).getAllByRole('article');
    expect(filteredCards.map((card) => card.dataset.programmeId)).toEqual(['2', '4']);
  });

  it('renders loading skeletons and error retry state', async () => {
    const user = userEvent.setup();
    const onRetry = vi.fn();

    const { rerender } = render(
      <HomeView
        programmes={[]}
        loading
        searchQuery=""
        historyEntries={[]}
        favoriteIds={[]}
        onSelectProgramme={vi.fn()}
        onResumeHistory={vi.fn()}
      />,
    );

    expect(screen.getByRole('status', { name: '正在加载节目列表' })).toBeInTheDocument();

    rerender(
      <HomeView
        programmes={[]}
        error="网络超时"
        onRetry={onRetry}
        searchQuery=""
        historyEntries={[]}
        favoriteIds={[]}
        onSelectProgramme={vi.fn()}
        onResumeHistory={vi.fn()}
      />,
    );

    expect(screen.getByRole('alert')).toHaveTextContent('网络超时');
    await user.click(screen.getByRole('button', { name: '重新加载' }));
    expect(onRetry).toHaveBeenCalledTimes(1);
  });
});

describe('WatchHistoryDrawer', () => {
  afterEach(() => {
    cleanup();
  });

  it('renders entries, triggers onResume on click, and calls onRemove / onClear', async () => {
    const user = userEvent.setup();
    const entry1 = createHistoryEntry({
      contentId: 'v1',
      title: '完整版 第一期',
      positionSeconds: 900,
      durationSeconds: 1800,
      completed: false,
    });
    const entry2 = createHistoryEntry({
      contentId: 'v2',
      programmeId: '2',
      programmeName: '今日视点',
      title: '专题报道 第二期',
      positionSeconds: 600,
      durationSeconds: 600,
      completed: true,
    });

    const onOpenChange = vi.fn();
    const onResume = vi.fn();
    const onRemove = vi.fn();
    const onClear = vi.fn();

    render(
      <WatchHistoryDrawer
        open
        entries={[entry1, entry2]}
        onOpenChange={onOpenChange}
        onResume={onResume}
        onRemove={onRemove}
        onClear={onClear}
      />,
    );

    expect(screen.getByRole('dialog')).toBeInTheDocument();
    expect(screen.getByText('完整版 第一期')).toBeInTheDocument();
    expect(screen.getByText('专题报道 第二期')).toBeInTheDocument();
    expect(screen.getByText(/已看完/)).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: '继续观看 完整版 第一期' }));
    expect(onResume).toHaveBeenCalledWith(entry1);
    expect(onOpenChange).toHaveBeenCalledWith(false);

    await user.click(screen.getByRole('button', { name: '移除 专题报道 第二期' }));
    expect(onRemove).toHaveBeenCalledWith('v2');

    await user.click(screen.getByRole('button', { name: '清空全部' }));
    expect(onClear).toHaveBeenCalledTimes(1);
  });

  it('caps rendered watch history items at 100 and shows empty state when cleared', () => {
    const manyEntries = Array.from({ length: MAX_WATCH_HISTORY_ENTRIES + 12 }, (_, idx) =>
      createHistoryEntry({
        contentId: `clip-${idx}`,
        title: `节目片段 ${idx}`,
      }),
    );

    const { rerender } = render(
      <WatchHistoryDrawer
        open
        entries={manyEntries}
        onOpenChange={vi.fn()}
        onResume={vi.fn()}
        onRemove={vi.fn()}
        onClear={vi.fn()}
      />,
    );

    const items = within(screen.getByRole('dialog')).getAllByRole('listitem');
    expect(items).toHaveLength(MAX_WATCH_HISTORY_ENTRIES);

    rerender(
      <WatchHistoryDrawer
        open
        entries={[]}
        onOpenChange={vi.fn()}
        onResume={vi.fn()}
        onRemove={vi.fn()}
        onClear={vi.fn()}
      />,
    );

    expect(screen.getByText('暂无观看历史')).toBeInTheDocument();
  });
});
