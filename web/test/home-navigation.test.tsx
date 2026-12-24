import '@testing-library/jest-dom/vitest';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createRef } from 'react';
import { MemoryRouter, useLocation } from 'react-router';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { Programme } from '@sctv/core';

import { AppHeader } from '../src/app/AppHeader.js';
import { AppShell } from '../src/app/App.js';
import {
  buildWatchPath,
  buildWatchSearchString,
  parseLegacyRootWatchRedirect,
  parseWatchSearchParams,
} from '../src/app/routes.js';
import { WatchHistoryDrawer } from '../src/features/history/WatchHistoryDrawer.js';
import { HomeView } from '../src/features/home/HomeView.js';
import { programmeApi } from '../src/services/api/programme-api.js';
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

function LocationProbe() {
  const location = useLocation();
  return (
    <output data-testid="location-probe">
      {`${location.pathname}${location.search}`}
    </output>
  );
}

describe('react-router route helpers and AppShell navigation', () => {
  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
  });

  it('parses watch search params with dateId precedence over legacy date', () => {
    expect(parseWatchSearchParams('?dateId=10790&video=v1')).toEqual({
      dateId: '10790',
      dateFallback: null,
      videoId: 'v1',
    });

    expect(parseWatchSearchParams('?date=2026-12-24')).toEqual({
      dateId: null,
      dateFallback: '2026-12-24',
      videoId: null,
    });

    expect(parseWatchSearchParams('?dateId=10790&date=2026-12-24')).toEqual({
      dateId: '10790',
      dateFallback: null,
      videoId: null,
    });
  });

  it('builds canonical /programmes/:programmeId paths and search strings', () => {
    expect(buildWatchSearchString({})).toBe('');
    expect(
      buildWatchSearchString({ dateId: '10790', videoId: 'v1' }),
    ).toBe('?dateId=10790&video=v1');
    expect(
      buildWatchSearchString({ dateFallback: '2026-12-24' }),
    ).toBe('?date=2026-12-24');

    expect(
      buildWatchPath({ programmeId: '1', dateId: '10790', videoId: 'v1' }),
    ).toBe('/programmes/1?dateId=10790&video=v1');
    expect(buildWatchPath({ programmeId: '   ' })).toBe('/');
  });

  it('translates legacy /?programme=... query URLs into /programmes/:id redirects', () => {
    expect(parseLegacyRootWatchRedirect('')).toBeNull();
    expect(
      parseLegacyRootWatchRedirect('?programme=1&date=2026-12-24&refresh=1'),
    ).toBe('/programmes/1?date=2026-12-24&refresh=1');
    expect(
      parseLegacyRootWatchRedirect('?programme=1&dateId=10790&date=2026-12-24&video=v1'),
    ).toBe('/programmes/1?dateId=10790&video=v1');
  });

  it('navigates between / and /programmes/:programmeId via react-router and redirects legacy links', async () => {
    const user = userEvent.setup();
    vi.spyOn(programmeApi, 'getProgrammes').mockResolvedValue(SAMPLE_PROGRAMMES);
    vi.spyOn(programmeApi, 'getDates').mockResolvedValue([
      { id: '10790', date: '2026-12-24' },
    ]);
    vi.spyOn(programmeApi, 'getContents').mockResolvedValue([
      {
        id: 'v1',
        title: '2026年12月24日 完整版',
        coverUrl: null,
        videoUrl: null,
        standardVideoUrl: null,
        pubTime: '2026-12-24 18:30:00',
        playable: false,
      },
    ]);

    const queryClient = new QueryClient({
      defaultOptions: { queries: { retry: false } },
    });

    render(
      <QueryClientProvider client={queryClient}>
        <MemoryRouter initialEntries={['/?programme=1&date=2026-12-24']}>
          <AppShell />
          <LocationProbe />
        </MemoryRouter>
      </QueryClientProvider>,
    );

    // Legacy /?programme=1&date=2026-12-24 redirects to /programmes/1 and resolves dateId.
    await waitFor(() => {
      expect(screen.getByTestId('location-probe')).toHaveTextContent(
        '/programmes/1?dateId=10790&video=v1',
      );
    });

    // Clicking the brand logo in the header navigates back to `/`.
    const header = screen.getByRole('banner');
    await user.click(within(header).getByRole('button', { name: '返回四川观察首页' }));
    expect(screen.getByTestId('location-probe')).toHaveTextContent(/^\/$/);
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

  it('exposes search input ref, updates search query, triggers home/history, and toggles theme', async () => {
    const user = userEvent.setup();
    const searchRef = createRef<HTMLInputElement>();
    const onGoHome = vi.fn();
    const onSearchChange = vi.fn();
    const onOpenHistory = vi.fn();

    render(
      <AppHeader
        ref={searchRef}
        searchQuery="新闻"
        historyCount={3}
        onGoHome={onGoHome}
        onSearchChange={onSearchChange}
        onOpenHistory={onOpenHistory}
      />,
    );

    expect(searchRef.current).toBeInstanceOf(HTMLInputElement);
    expect(searchRef.current).toHaveValue('新闻');

    await user.click(screen.getByRole('button', { name: '返回四川观察首页' }));
    expect(onGoHome).toHaveBeenCalledTimes(1);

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

  it('pins starred programmes first without a separate favorites tab and handles pin toggle and card click', async () => {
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

    // Pinned programmes preserve relative catalogue order (`今日视点` then `新闻现场`).
    expect(cards.map((card) => card.dataset.programmeId)).toEqual(['2', '4', '1', '3']);
    expect(screen.queryByRole('button', { name: /我的收藏/ })).not.toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: '置顶 四川新闻联播' }));
    expect(onToggleFavorite).toHaveBeenCalledWith('1');

    await user.click(screen.getByRole('button', { name: '观看 今日视点' }));
    expect(onSelectProgramme).toHaveBeenCalledWith(SAMPLE_PROGRAMMES[1]);
  });

  it('renders 最新播出 carousel with real latest broadcast clips and jumps directly on click', async () => {
    const user = userEvent.setup();
    const onPlayContent = vi.fn();

    vi.spyOn(programmeApi, 'getDates').mockImplementation(async (programmeId) => [
      { id: `d-${programmeId}`, date: '2026-12-24' },
    ]);
    vi.spyOn(programmeApi, 'getContents').mockImplementation(
      async (programmeId, dateId) => [
        {
          id: `v-${programmeId}-1`,
          title: `节目 ${programmeId} 头条视频`,
          coverUrl: 'https://kscgc.scgchc.com/sctv/lead.jpg',
          videoUrl: `https://fscgc.scgchc.com/NewsMedia/${dateId}-1.mp4`,
          standardVideoUrl: null,
          pubTime: '2026-12-24 18:11:15',
          playable: true,
        },
        {
          id: `v-${programmeId}-2`,
          title: `节目 ${programmeId} 第二条视频`,
          coverUrl: 'https://kscgc.scgchc.com/sctv/second.jpg',
          videoUrl: `https://fscgc.scgchc.com/NewsMedia/${dateId}-2.mp4`,
          standardVideoUrl: null,
          pubTime: '2026-12-24 18:15:00',
          playable: true,
        },
      ],
    );

    const queryClient = new QueryClient({
      defaultOptions: { queries: { retry: false } },
    });

    render(
      <QueryClientProvider client={queryClient}>
        <HomeView
          programmes={SAMPLE_PROGRAMMES.slice(0, 2)}
          searchQuery=""
          historyEntries={[]}
          favoriteIds={['2']}
          onSelectProgramme={vi.fn()}
          onPlayContent={onPlayContent}
          onResumeHistory={vi.fn()}
        />
      </QueryClientProvider>,
    );

    // Pinned programme (`2`, 今日视点) is featured as the lead slide.
    const carousel = await screen.findByRole('region', { name: '最新播出' });
    await waitFor(() => {
      expect(
        within(carousel).getByRole('heading', { name: '节目 2 头条视频' }),
      ).toBeInTheDocument();
    });

    await user.click(
      within(carousel).getByRole('button', { name: '立即观看 节目 2 头条视频' }),
    );
    expect(onPlayContent).toHaveBeenCalledWith({
      programmeId: '2',
      dateId: 'd-2',
      videoId: 'v-2-1',
    });

    // Clicking indicator dots switches slides cleanly without duplicate arrows.
    await user.click(
      within(carousel).getByRole('tab', { name: '切换到 四川新闻联播' }),
    );
    expect(
      within(carousel).getByRole('button', { name: '立即观看 节目 1 头条视频' }),
    ).toBeInTheDocument();
    await user.click(
      within(carousel).getByRole('tab', { name: '切换到 今日视点' }),
    );
    expect(
      within(carousel).getByRole('button', { name: '立即观看 节目 2 头条视频' }),
    ).toBeInTheDocument();

    vi.restoreAllMocks();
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
