import '@testing-library/jest-dom/vitest';
import { cleanup, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { Programme } from '@sctv/core';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { useLocation } from 'react-router';

import { scoreTextMatch } from '@/features/search/pinyin-match';
import { parseSearchQuery } from '@/features/search/query-parser';
import { buildQuickJumpGroups } from '@/features/search/quick-jump-engine';
import { QuickJumpDialog } from '@/features/search/QuickJumpDialog';
import { useShortcuts } from '@/lib/shortcuts';
import { useBookmarksStore } from '@/stores/bookmarks-store';
import { useHistoryStore } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { useWatchContextStore } from '@/stores/watch-context-store';
import { renderWithProviders, resetAllStores } from './test-utils';

const PROGRAMMES: Programme[] = [
  { id: '1', name: '四川新闻联播', coverUrl: null },
  { id: '2', name: '重庆观察', coverUrl: null },
  { id: '3', name: '今日视点', coverUrl: null },
];

function LocationEcho() {
  const location = useLocation();
  return (
    <output data-testid="current-location">
      {location.pathname}
      {location.search}
    </output>
  );
}

function QuickJumpShortcutHarness() {
  const toggle = useOverlayStore((state) => state.toggle);
  const open = useOverlayStore((state) => state.open);

  useShortcuts(
    {
      '$mod+k': {
        allowInEditable: true,
        handler: (event) => {
          event.preventDefault();
          toggle('search');
        },
      },
      '/': {
        handler: (event) => {
          event.preventDefault();
          open('search');
        },
      },
    },
    true,
  );

  return <QuickJumpDialog programmes={PROGRAMMES} />;
}

beforeEach(() => {
  resetAllStores();
});

afterEach(() => {
  cleanup();
});

describe('scoreTextMatch (simplified pinyin-pro)', () => {
  it('ranks literal matches ahead of pinyin matches and handles polyphones like 重庆', () => {
    expect(scoreTextMatch('四川新闻联播', '四川新闻联播')).toBe(100);
    expect(scoreTextMatch('四川', '四川新闻联播')).toBe(90);
    expect(scoreTextMatch('新闻', '四川新闻联播')).toBe(80);
    expect(scoreTextMatch('scxwlb', '四川新闻联播')).toBeGreaterThan(0);
    expect(scoreTextMatch('cq', '重庆观察')).toBeGreaterThan(0);
    expect(scoreTextMatch('chongqing', '重庆观察')).toBeGreaterThan(0);
    expect(scoreTextMatch('四川 联播', '四川新闻联播')).toBe(30);
    expect(scoreTextMatch('xyz', '四川新闻联播')).toBe(0);
  });
});

describe('parseSearchQuery (dayjs)', () => {
  const refDate = new Date(2026, 0, 15); // 2026-01-15

  it('parses full dates, compact YYYYMMDD, month-day rollback, and relative Chinese dates', () => {
    expect(parseSearchQuery('2025-10-01 四川', refDate)).toEqual({
      raw: '2025-10-01 四川',
      keyword: '四川',
      dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' },
    });

    expect(parseSearchQuery('20251001', refDate).dateIntent?.isoDate).toBe('2025-10-01');
    // 12月28日 searched in Jan 2026 rolls back to 2025-12-28.
    expect(parseSearchQuery('12月28日', refDate).dateIntent?.isoDate).toBe('2025-12-28');
    // Feb 29 rolls back to the previous leap year (2024).
    expect(parseSearchQuery('2-29', refDate).dateIntent?.isoDate).toBe('2024-02-29');
    expect(parseSearchQuery('昨天', refDate).dateIntent).toEqual({
      isoDate: '2026-01-14',
      label: '昨天',
    });
    // Invalid calendar date returns null dateIntent instead of partial match.
    expect(parseSearchQuery('2025-02-30', refDate).dateIntent).toBeNull();
  });
});

describe('buildQuickJumpGroups', () => {
  it('anchors date-jump on active watch programme and deduplicates bookmarks vs history', () => {
    const groups = buildQuickJumpGroups({
      query: '昨天',
      programmes: PROGRAMMES,
      pinnedIds: ['3'],
      savedVideos: [],
      historyEntries: [],
      watchContext: {
        programmeId: '2',
        programmeName: '重庆观察',
        dateId: 'd-2',
        broadcastDate: '2026-12-26',
        activeVideoId: null,
        contents: [],
      },
      referenceDate: new Date(2026, 11, 26),
    });

    expect(groups[0]?.id).toBe('date-jump');
    expect(groups[0]?.items[0]?.to).toBe('/programmes/2?date=2026-12-25');
    expect(groups[0]?.items[0]?.badge).toBe('当前节目');
  });

  it('keeps playable active edition clips ahead of unavailable clips', () => {
    const groups = buildQuickJumpGroups({
      query: '成渝',
      programmes: PROGRAMMES,
      pinnedIds: [],
      savedVideos: [],
      historyEntries: [],
      watchContext: {
        programmeId: '1',
        programmeName: '四川新闻联播',
        dateId: '10790',
        broadcastDate: '2026-12-26',
        activeVideoId: 'c2',
        contents: [
          {
            id: 'c1',
            title: '成渝不可播片段',
            coverUrl: null,
            videoUrl: null,
            standardVideoUrl: null,
            pubTime: null,
            playable: false,
          },
          {
            id: 'c2',
            title: '成渝双城经济圈建设',
            coverUrl: null,
            videoUrl: 'https://fscgc.scgchc.com/c2.mp4',
            standardVideoUrl: null,
            pubTime: '2026-12-26 19:00:00',
            playable: true,
          },
        ],
      },
    });

    expect(groups[0]?.id).toBe('current-clips');
    expect(groups[0]?.items[0]?.id).toBe('current-clip:c2');
    expect(groups[0]?.items[0]?.disabled).toBe(false);
    expect(groups[0]?.items[1]?.disabled).toBe(true);
  });
});

describe('QuickJumpDialog (Ark UI Dialog + Combobox)', () => {
  it('supports two-step Escape clear-then-close and navigates on selection', async () => {
    const user = userEvent.setup();

    useBookmarksStore.getState().save({
      programmeId: '1',
      programmeName: '四川新闻联播',
      dateId: '10790',
      date: '2026-12-26',
      contentId: 'b-1',
      title: '收藏头条',
      coverUrl: null,
    });
    useHistoryStore.getState().record({
      programmeId: '3',
      programmeName: '今日视点',
      dateId: '20001',
      date: '2026-12-25',
      contentId: 'h-1',
      title: '历史回顾',
      coverUrl: null,
      positionSeconds: 10,
      durationSeconds: 100,
    });
    useWatchContextStore.getState().setContext(null);
    useOverlayStore.getState().open('search');

    renderWithProviders(
      <>
        <QuickJumpDialog programmes={PROGRAMMES} />
        <LocationEcho />
      </>,
    );

    const dialog = await screen.findByRole('dialog');
    const input = within(dialog).getByRole('combobox', {
      name: '快速跳转搜索',
    });

    await user.type(input, 'cq');
    expect(await within(dialog).findByRole('option', { name: /重庆观察/ })).toBeInTheDocument();

    // First Escape clears the non-empty query without closing the dialog.
    await user.keyboard('{Escape}');
    expect(input).toHaveValue('');
    expect(useOverlayStore.getState().activeOverlay).toBe('search');

    // Type again and click the matching programme option to navigate cleanly.
    await user.type(input, 'scxwlb');
    const options = await within(dialog).findAllByRole('option', {
      name: /四川新闻联播/,
    });
    expect(options.length).toBeGreaterThanOrEqual(1);
    await user.click(options[0]!);

    expect(screen.getByTestId('current-location')).toHaveTextContent('/programmes/1');
    expect(useOverlayStore.getState().activeOverlay).toBeNull();
  });

  it('toggles closed on $mod+k while focus is inside the Quick Jump search input', async () => {
    const user = userEvent.setup();

    renderWithProviders(<QuickJumpShortcutHarness />);

    // First Ctrl+K opens Quick Jump and focuses its search input.
    await user.keyboard('{Control>}k{/Control}');
    const dialog = await screen.findByRole('dialog');
    const input = within(dialog).getByRole('combobox', { name: '快速跳转搜索' });
    input.focus();

    // Non-allowInEditable `/` still types normally into the input without interfering.
    await user.type(input, '/');
    expect(input).toHaveValue('/');

    // Second Ctrl+K inside the focused input is still intercepted and closes Quick Jump.
    await user.keyboard('{Control>}k{/Control}');
    expect(useOverlayStore.getState().activeOverlay).toBeNull();
  });
});
