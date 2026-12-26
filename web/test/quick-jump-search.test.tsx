import '@testing-library/jest-dom/vitest';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { BroadcastDate, Programme, ProgrammeContent } from '@sctv/core';
import { MemoryRouter, useLocation } from 'react-router';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { AppShell } from '../src/app/App.js';
import { scoreTextMatch } from '../src/features/search/pinyin-match.js';
import { parseSearchQuery } from '../src/features/search/query-parser.js';
import {
  buildQuickJumpGroups,
  type ActiveWatchContext,
  type CachedSearchClip,
} from '../src/features/search/quick-jump-engine.js';
import { QuickJumpDialog } from '../src/features/search/QuickJumpDialog.js';
import { programmeApi } from '../src/services/api/programme-api.js';
import type { SavedVideoEntry } from '../src/services/storage/saved-videos-store.js';
import type { WatchHistoryEntry } from '../src/services/storage/watch-history-store.js';

describe('parseSearchQuery', () => {
  const referenceDate = new Date(2026, 0, 10); // 2026-01-10

  it('parses relative Chinese date keywords with and without programme keywords', () => {
    expect(parseSearchQuery('今天', referenceDate)).toEqual({
      raw: '今天',
      keyword: '',
      dateIntent: { isoDate: '2026-01-10', label: '今天' },
    });

    expect(parseSearchQuery('昨天', referenceDate)).toEqual({
      raw: '昨天',
      keyword: '',
      dateIntent: { isoDate: '2026-01-09', label: '昨天' },
    });

    expect(parseSearchQuery('xwlb 前天', referenceDate)).toEqual({
      raw: 'xwlb 前天',
      keyword: 'xwlb',
      dateIntent: { isoDate: '2026-01-08', label: '前天' },
    });
  });

  it('parses full ISO, slash, dot, Chinese, and 8-digit compact dates', () => {
    expect(parseSearchQuery('2025-10-01', referenceDate).dateIntent).toEqual({
      isoDate: '2025-10-01',
      label: '2025-10-01',
    });

    expect(parseSearchQuery('2025/9/5', referenceDate).dateIntent).toEqual({
      isoDate: '2025-09-05',
      label: '2025-09-05',
    });

    expect(parseSearchQuery('新闻联播 2025.10.01', referenceDate)).toEqual({
      raw: '新闻联播 2025.10.01',
      keyword: '新闻联播',
      dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' },
    });

    expect(parseSearchQuery('2025年10月1日 超安逸', referenceDate)).toEqual({
      raw: '2025年10月1日 超安逸',
      keyword: '超安逸',
      dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' },
    });

    expect(parseSearchQuery('xwlb 20251001', referenceDate)).toEqual({
      raw: 'xwlb 20251001',
      keyword: 'xwlb',
      dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' },
    });
  });

  it('parses month-day tokens and rolls future dates back by one year', () => {
    // 2026-01-05 is on or before 2026-01-10 -> stays in 2026.
    expect(parseSearchQuery('1-5', referenceDate).dateIntent).toEqual({
      isoDate: '2026-01-05',
      label: '2026-01-05',
    });

    // 12-28 relative to 2026-01-10 would be in the future -> rolls back to 2025-12-28.
    expect(parseSearchQuery('新闻联播 12.28', referenceDate)).toEqual({
      raw: '新闻联播 12.28',
      keyword: '新闻联播',
      dateIntent: { isoDate: '2025-12-28', label: '2025-12-28' },
    });

    expect(parseSearchQuery('12月24日', referenceDate).dateIntent).toEqual({
      isoDate: '2025-12-24',
      label: '2025-12-24',
    });
  });

  it('rejects impossible calendar dates and leaves them as plain keywords', () => {
    expect(parseSearchQuery('2025-02-30', referenceDate)).toEqual({
      raw: '2025-02-30',
      keyword: '2025-02-30',
      dateIntent: null,
    });

    expect(parseSearchQuery('2025-13-01', referenceDate)).toEqual({
      raw: '2025-13-01',
      keyword: '2025-13-01',
      dateIntent: null,
    });

    expect(parseSearchQuery('99999999', referenceDate)).toEqual({
      raw: '99999999',
      keyword: '99999999',
      dateIntent: null,
    });
  });
});

describe('scoreTextMatch', () => {
  it('ranks exact, prefix, and substring matches ahead of pinyin matches', () => {
    const exact = scoreTextMatch('四川新闻联播', '四川新闻联播');
    const prefix = scoreTextMatch('四川', '四川新闻联播');
    const substring = scoreTextMatch('新闻联播', '四川新闻联播');
    const initials = scoreTextMatch('scxwlb', '四川新闻联播');
    const partialInitials = scoreTextMatch('xwlb', '四川新闻联播');
    const fullPinyin = scoreTextMatch('xinwenlianbo', '四川新闻联播');

    expect(exact).toBeGreaterThan(prefix);
    expect(prefix).toBeGreaterThan(substring);
    expect(substring).toBeGreaterThan(initials);
    expect(initials).toBeGreaterThan(partialInitials);
    expect(partialInitials).toBeGreaterThan(0);
    expect(fullPinyin).toBeGreaterThan(0);
  });

  it('matches common Sichuan polyphones and multi-token queries', () => {
    expect(scoreTextMatch('cq', '聚焦重庆铁路新进展')).toBeGreaterThan(0);
    expect(scoreTextMatch('zq', '聚焦重庆铁路新进展')).toBeGreaterThan(0);
    expect(scoreTextMatch('chongqing', '聚焦重庆铁路新进展')).toBeGreaterThan(0);
    expect(scoreTextMatch('zhongqing', '聚焦重庆铁路新进展')).toBeGreaterThan(0);
    expect(scoreTextMatch('scxinwen', '四川新闻联播')).toBeGreaterThan(0);
    expect(scoreTextMatch('lvse', '绿色旅行')).toBeGreaterThan(0);
    expect(scoreTextMatch('luse', '绿色旅行')).toBeGreaterThan(0);
    expect(scoreTextMatch('zasc', '早安四川')).toBeGreaterThan(0);
    expect(scoreTextMatch('cay', '四川超安逸')).toBeGreaterThan(0);
    expect(scoreTextMatch('四川 联播', '四川新闻联播')).toBeGreaterThan(0);
    expect(scoreTextMatch('四川 体育', '四川新闻联播')).toBe(0);
    expect(scoreTextMatch('xyz', '四川新闻联播')).toBe(0);
    expect(scoreTextMatch('体育', '四川新闻联播')).toBe(0);
  });
});

const ENGINE_PROGRAMMES: Programme[] = [
  { id: '1', name: '四川新闻联播', coverUrl: 'https://kscgc.scgchc.com/p1.jpg' },
  { id: '2', name: '早安四川', coverUrl: 'https://kscgc.scgchc.com/p2.jpg' },
  { id: '3', name: '四川超安逸', coverUrl: 'https://kscgc.scgchc.com/p3.jpg' },
  { id: '4', name: '今日视点', coverUrl: null },
];

const ENGINE_WATCH_CONTENTS: ProgrammeContent[] = [
  {
    id: 'c1',
    title: '聚焦成都铁路枢纽扩能改造',
    coverUrl: 'https://kscgc.scgchc.com/c1.jpg',
    videoUrl: 'https://fscgc.scgchc.com/c1.mp4',
    standardVideoUrl: null,
    pubTime: '2026-12-24 19:05:00',
    playable: true,
  },
  {
    id: 'c2',
    title: '成都地铁新线开通试运营（失效源）',
    coverUrl: null,
    videoUrl: null,
    standardVideoUrl: null,
    pubTime: '2026-12-24 19:10:00',
    playable: false,
  },
];

const ENGINE_HISTORY: WatchHistoryEntry[] = [
  {
    programmeId: '1',
    programmeName: '四川新闻联播',
    dateId: 'd-1',
    date: '2026-12-24',
    contentId: 'c1',
    title: '聚焦成都铁路枢纽扩能改造',
    coverUrl: 'https://kscgc.scgchc.com/c1.jpg',
    videoUrl: 'https://fscgc.scgchc.com/c1.mp4',
    positionSeconds: 120,
    durationSeconds: 600,
    completed: false,
    watchedAt: 1_766_580_000_000,
  },
  {
    programmeId: '2',
    programmeName: '早安四川',
    dateId: 'd-2',
    date: '2026-12-23',
    contentId: 'h2',
    title: '成都冬季文旅活动全面启动',
    coverUrl: 'https://kscgc.scgchc.com/h2.jpg',
    videoUrl: 'https://fscgc.scgchc.com/h2.mp4',
    positionSeconds: 600,
    durationSeconds: 600,
    completed: true,
    watchedAt: 1_766_570_000_000,
  },
];

const ENGINE_SAVED_VIDEOS: SavedVideoEntry[] = [
  {
    programmeId: '2',
    programmeName: '早安四川',
    dateId: 'd-2',
    date: '2026-12-23',
    contentId: 'h2',
    title: '成都冬季文旅活动全面启动',
    coverUrl: 'https://kscgc.scgchc.com/h2.jpg',
    savedAt: 1_766_590_000_000,
  },
  {
    programmeId: '4',
    programmeName: '今日视点',
    dateId: 'd-4',
    date: '2026-12-22',
    contentId: 's-only',
    title: '蓉城非遗手艺专题纪录',
    coverUrl: 'https://kscgc.scgchc.com/s-only.jpg',
    savedAt: 1_766_585_000_000,
  },
];

const ENGINE_CACHED_CLIPS: CachedSearchClip[] = [
  {
    programmeId: '2',
    programmeName: '早安四川',
    dateId: 'd-2',
    broadcastDate: '2026-12-23',
    content: {
      id: 'h2',
      title: '成都冬季文旅活动全面启动',
      coverUrl: 'https://kscgc.scgchc.com/h2.jpg',
      videoUrl: 'https://fscgc.scgchc.com/h2.mp4',
      standardVideoUrl: null,
      pubTime: '2026-12-23 07:30:00',
      playable: true,
    },
  },
  {
    programmeId: '3',
    programmeName: '四川超安逸',
    dateId: 'd-3',
    broadcastDate: '2026-12-24',
    content: {
      id: 'k3',
      title: '成都灯会亮点抢先看',
      coverUrl: 'https://kscgc.scgchc.com/k3.jpg',
      videoUrl: 'https://fscgc.scgchc.com/k3.mp4',
      standardVideoUrl: null,
      pubTime: '2026-12-24 18:00:00',
      playable: true,
    },
  },
];

describe('buildQuickJumpGroups', () => {
  const referenceDate = new Date(2026, 11, 25);

  it('builds a zero-query default view with pinned programmes first and up to 3 recent history entries', () => {
    const groups = buildQuickJumpGroups({
      query: '',
      programmes: ENGINE_PROGRAMMES,
      pinnedIds: ['3'],
      historyEntries: ENGINE_HISTORY,
      cachedClips: ENGINE_CACHED_CLIPS,
      watchContext: null,
      referenceDate,
    });

    expect(groups.map((group) => group.id)).toEqual(['programmes', 'history']);
    expect(groups[0]?.items[0]?.title).toBe('四川超安逸');
    expect(groups[0]?.items[0]?.badge).toBe('置顶');
    expect(groups[1]?.items).toHaveLength(2);
  });

  it('prioritizes current programme for pure date queries on WatchView', () => {
    const watchContext: ActiveWatchContext = {
      programmeId: '3',
      programmeName: '四川超安逸',
      dateId: 'd-3',
      broadcastDate: '2026-12-24',
      activeVideoId: 'k3',
      contents: ENGINE_WATCH_CONTENTS,
    };

    const groups = buildQuickJumpGroups({
      query: '2025-10-01',
      programmes: ENGINE_PROGRAMMES,
      pinnedIds: ['1'],
      historyEntries: [],
      cachedClips: [],
      watchContext,
      referenceDate,
    });

    expect(groups).toHaveLength(1);
    expect(groups[0]?.id).toBe('date-jump');
    expect(groups[0]?.items[0]).toMatchObject({
      kind: 'date-jump',
      title: '四川超安逸 · 2025-10-01',
      badge: '当前节目',
      action: {
        type: 'open-date',
        programmeId: '3',
        isoDate: '2025-10-01',
      },
    });
  });

  it('combines pinyin programme queries with dates into direct date-jump actions', () => {
    const groups = buildQuickJumpGroups({
      query: 'xwlb 20251001',
      programmes: ENGINE_PROGRAMMES,
      pinnedIds: [],
      historyEntries: [],
      cachedClips: [],
      watchContext: null,
      referenceDate,
    });

    expect(groups.map((group) => group.id)).toEqual(['date-jump', 'programmes']);
    expect(groups[0]?.items[0]).toMatchObject({
      title: '四川新闻联播 · 2025-10-01',
      action: {
        type: 'open-date',
        programmeId: '1',
        isoDate: '2025-10-01',
      },
    });
    expect(groups[1]?.items[0]?.title).toBe('四川新闻联播');
  });

  it('prioritizes current-edition clips on WatchView, marks unplayable clips disabled, and deduplicates across history and cached clips', () => {
    const watchContext: ActiveWatchContext = {
      programmeId: '1',
      programmeName: '四川新闻联播',
      dateId: 'd-1',
      broadcastDate: '2026-12-24',
      activeVideoId: 'c1',
      contents: ENGINE_WATCH_CONTENTS,
    };

    const groups = buildQuickJumpGroups({
      query: '成都',
      programmes: ENGINE_PROGRAMMES,
      pinnedIds: [],
      historyEntries: ENGINE_HISTORY,
      cachedClips: ENGINE_CACHED_CLIPS,
      watchContext,
      referenceDate,
    });

    expect(groups.map((group) => group.id)).toEqual([
      'current-clips',
      'history',
      'cached-clips',
    ]);

    const currentGroup = groups[0]!;
    expect(currentGroup.items).toHaveLength(2);
    expect(currentGroup.items[0]).toMatchObject({
      title: '聚焦成都铁路枢纽扩能改造',
      badge: '播放中',
      disabled: false,
    });
    expect(currentGroup.items[1]).toMatchObject({
      title: '成都地铁新线开通试运营（失效源）',
      badge: '暂无视频',
      disabled: true,
    });

    // `c1` is already in current-clips so history only shows `h2`.
    expect(groups[1]?.items.map((item) => item.title)).toEqual([
      '成都冬季文旅活动全面启动',
    ]);

    // `h2` is already in history so cached-clips only shows `k3`.
    expect(groups[2]?.items.map((item) => item.title)).toEqual([
      '成都灯会亮点抢先看',
    ]);
  });

  it('surfaces saved videos in zero-query and keyword search while deduplicating against history and cached clips', () => {
    // Zero-query view shows saved videos before recent history and drops duplicates from history.
    const defaultGroups = buildQuickJumpGroups({
      query: '',
      programmes: ENGINE_PROGRAMMES,
      pinnedIds: ['3'],
      savedVideos: ENGINE_SAVED_VIDEOS,
      historyEntries: ENGINE_HISTORY,
      cachedClips: ENGINE_CACHED_CLIPS,
      watchContext: null,
      referenceDate,
    });

    expect(defaultGroups.map((group) => group.id)).toEqual([
      'programmes',
      'saved',
      'history',
    ]);
    expect(defaultGroups[1]?.items.map((item) => item.title)).toEqual([
      '成都冬季文旅活动全面启动',
      '蓉城非遗手艺专题纪录',
    ]);
    expect(defaultGroups[1]?.items[0]?.badge).toBe('已收藏');
    // `h2` is already in `saved`, so default `history` only keeps `c1`.
    expect(defaultGroups[2]?.items.map((item) => item.title)).toEqual([
      '聚焦成都铁路枢纽扩能改造',
    ]);

    // Keyword query matches saved videos by Chinese/pinyin and deduplicates downstream groups.
    const keywordGroups = buildQuickJumpGroups({
      query: 'cd',
      programmes: ENGINE_PROGRAMMES,
      pinnedIds: [],
      savedVideos: ENGINE_SAVED_VIDEOS,
      historyEntries: ENGINE_HISTORY,
      cachedClips: ENGINE_CACHED_CLIPS,
      watchContext: null,
      referenceDate,
    });

    expect(keywordGroups.map((group) => group.id)).toEqual([
      'saved',
      'history',
      'cached-clips',
    ]);
    expect(keywordGroups[0]?.items[0]).toMatchObject({
      kind: 'saved',
      title: '成都冬季文旅活动全面启动',
      badge: '已收藏',
      action: {
        type: 'play-clip',
        programmeId: '2',
        dateId: 'd-2',
        videoId: 'h2',
      },
    });
    expect(keywordGroups[1]?.items.map((item) => item.title)).toEqual([
      '聚焦成都铁路枢纽扩能改造',
    ]);
    expect(keywordGroups[2]?.items.map((item) => item.title)).toEqual([
      '成都灯会亮点抢先看',
    ]);
  });
});

describe('QuickJumpDialog', () => {
  afterEach(() => {
    cleanup();
  });

  function renderPalette(
    overrides: Partial<React.ComponentProps<typeof QuickJumpDialog>> = {},
    queryClient = new QueryClient({ defaultOptions: { queries: { retry: false } } }),
  ) {
    const onOpenChange = overrides.onOpenChange ?? vi.fn();
    const onSelectAction = overrides.onSelectAction ?? vi.fn();

    const utils = render(
      <QueryClientProvider client={queryClient}>
        <QuickJumpDialog
          open={overrides.open ?? true}
          onOpenChange={onOpenChange}
          programmes={overrides.programmes ?? ENGINE_PROGRAMMES}
          pinnedIds={overrides.pinnedIds ?? ['3']}
          savedVideos={overrides.savedVideos ?? []}
          historyEntries={overrides.historyEntries ?? ENGINE_HISTORY}
          watchContext={overrides.watchContext ?? null}
          onSelectAction={onSelectAction}
        />
      </QueryClientProvider>,
    );

    return { ...utils, onOpenChange, onSelectAction, queryClient };
  }

  it('shows default groups when empty, navigates pinyin+date results with Enter, and closes', async () => {
    const user = userEvent.setup();
    const { onOpenChange, onSelectAction } = renderPalette();

    const dialog = screen.getByRole('dialog');
    const input = within(dialog).getByRole('combobox');

    expect(within(dialog).getByText('四川超安逸')).toBeInTheDocument();
    expect(within(dialog).getByText('最近观看')).toBeInTheDocument();

    await user.type(input, 'xwlb 20251001');
    expect(
      within(dialog).getByText('四川新闻联播 · 2025-10-01'),
    ).toBeInTheDocument();

    await user.keyboard('{Enter}');
    expect(onSelectAction).toHaveBeenCalledWith({
      type: 'open-date',
      programmeId: '1',
      isoDate: '2025-10-01',
    });
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });

  it('uses two-stage Escape (clear query first, then close when empty)', async () => {
    const user = userEvent.setup();
    const { onOpenChange } = renderPalette();

    const input = screen.getByRole('combobox');
    await user.type(input, '超安逸');
    expect(input).toHaveValue('超安逸');

    // First Escape clears the query without closing the dialog.
    await user.keyboard('{Escape}');
    expect(input).toHaveValue('');
    expect(onOpenChange).not.toHaveBeenCalledWith(false);

    // Second Escape on an empty query closes the dialog.
    await user.keyboard('{Escape}');
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });

  it('skips disabled unplayable clips during keyboard navigation and ignores clicks on them', async () => {
    const user = userEvent.setup();
    const watchContext: ActiveWatchContext = {
      programmeId: '1',
      programmeName: '四川新闻联播',
      dateId: 'd-1',
      broadcastDate: '2026-12-24',
      activeVideoId: 'c1',
      contents: ENGINE_WATCH_CONTENTS,
    };

    const { onSelectAction } = renderPalette({
      watchContext,
      historyEntries: [],
    });

    const input = screen.getByRole('combobox');
    await user.type(input, '成都');

    const unavailableOption = screen.getByRole('option', {
      name: /成都地铁新线开通试运营（失效源）/,
    });
    expect(unavailableOption).toHaveAttribute('aria-disabled', 'true');

    await user.click(unavailableOption);
    expect(onSelectAction).not.toHaveBeenCalled();

    // ArrowDown wraps back to the only enabled option (`c1`), skipping `c2`.
    await user.keyboard('{ArrowDown}{Enter}');
    expect(onSelectAction).toHaveBeenCalledWith({
      type: 'play-clip',
      programmeId: '1',
      dateId: 'd-1',
      videoId: 'c1',
    });
  });

  it('surfaces cached clips from TanStack Query without triggering network requests', async () => {
    const user = userEvent.setup();
    const queryClient = new QueryClient({
      defaultOptions: { queries: { retry: false } },
    });

    queryClient.setQueryData<BroadcastDate[]>(['dates', '3', 'limit', 1], [
      { id: 'd-3', date: '2026-12-24' },
    ]);
    queryClient.setQueryData<ProgrammeContent[]>(['contents', '3', 'd-3'], [
      {
        id: 'cached-1',
        title: '天府冰雪嘉年华开幕',
        coverUrl: 'https://kscgc.scgchc.com/ice.jpg',
        videoUrl: 'https://fscgc.scgchc.com/ice.mp4',
        standardVideoUrl: null,
        pubTime: '2026-12-24 18:10:00',
        playable: true,
      },
    ]);

    const { onSelectAction } = renderPalette(
      { historyEntries: [] },
      queryClient,
    );

    const input = screen.getByRole('combobox');
    await user.type(input, '冰雪');

    expect(screen.getByText('最新播出')).toBeInTheDocument();
    expect(screen.getByText('天府冰雪嘉年华开幕')).toBeInTheDocument();

    await user.keyboard('{Enter}');
    expect(onSelectAction).toHaveBeenCalledWith({
      type: 'play-clip',
      programmeId: '3',
      dateId: 'd-3',
      videoId: 'cached-1',
    });
  });

  it('finds saved videos via keyword search in QuickJumpDialog and plays on Enter', async () => {
    const user = userEvent.setup();
    const { onSelectAction } = renderPalette({
      savedVideos: ENGINE_SAVED_VIDEOS,
      historyEntries: [],
    });

    const input = screen.getByRole('combobox');
    await user.type(input, '非遗');

    expect(screen.getByText('我的收藏')).toBeInTheDocument();
    expect(screen.getByText('蓉城非遗手艺专题纪录')).toBeInTheDocument();

    await user.keyboard('{Enter}');
    expect(onSelectAction).toHaveBeenCalledWith({
      type: 'play-clip',
      programmeId: '4',
      dateId: 'd-4',
      videoId: 's-only',
    });
  });
});

function LocationProbe() {
  const location = useLocation();
  return (
    <output data-testid="quick-jump-location">
      {`${location.pathname}${location.search}`}
    </output>
  );
}

describe('AppShell Quick Jump integration', () => {
  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
  });

  it('opens Quick Jump with Cmd+K on WatchView without interrupting playback while typing, then jumps to date', async () => {
    const user = userEvent.setup();
    vi.spyOn(programmeApi, 'getProgrammes').mockResolvedValue(ENGINE_PROGRAMMES);
    vi.spyOn(programmeApi, 'getDates').mockResolvedValue([
      { id: 'd-24', date: '2026-12-24' },
      { id: 'd-20', date: '2026-12-20' },
    ]);
    vi.spyOn(programmeApi, 'getContents').mockImplementation(async (_pid, dateId) => [
      {
        id: `clip-${dateId}`,
        title: `成都新闻 ${dateId}`,
        coverUrl: null,
        videoUrl: null,
        standardVideoUrl: null,
        pubTime: '2026-12-24 19:00:00',
        playable: false,
      },
    ]);

    const queryClient = new QueryClient({
      defaultOptions: { queries: { retry: false } },
    });

    render(
      <QueryClientProvider client={queryClient}>
        <MemoryRouter initialEntries={['/programmes/1?dateId=d-24']}>
          <AppShell />
          <LocationProbe />
        </MemoryRouter>
      </QueryClientProvider>,
    );

    await waitFor(() => {
      expect(screen.getByTestId('quick-jump-location')).toHaveTextContent(
        '/programmes/1?dateId=d-24&video=clip-d-24',
      );
    });

    // Open palette via Cmd+K while watching.
    await user.keyboard('{Meta>}k{/Meta}');
    const dialog = await screen.findByRole('dialog');
    const input = within(dialog).getByRole('combobox');

    // Typing a date does NOT leave WatchView before confirmation.
    await user.type(input, '2026-12-22');
    expect(screen.getByTestId('quick-jump-location')).toHaveTextContent(
      '/programmes/1?dateId=d-24&video=clip-d-24',
    );
    expect(
      within(dialog).getByText('四川新闻联播 · 2026-12-22'),
    ).toBeInTheDocument();

    // Confirming snaps missing date `2026-12-22` to closest earlier broadcast `2026-12-20`.
    await user.keyboard('{Enter}');
    await waitFor(() => {
      expect(screen.getByTestId('quick-jump-location')).toHaveTextContent(
        '/programmes/1?dateId=d-20&video=clip-d-20',
      );
    });
  });
});
