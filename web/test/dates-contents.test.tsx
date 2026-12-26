import '@testing-library/jest-dom/vitest';
import { cleanup, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { BroadcastDate, ProgrammeContent } from '@sctv/core';

import { EpisodesSection } from '../src/features/contents/EpisodesSection.js';
import {
  buildDateIndex,
  findClosestBroadcastDate,
} from '../src/features/dates/date-index.js';
import { DateNavigator } from '../src/features/dates/DateNavigator.js';
import { useSavedVideosStore } from '../src/services/storage/saved-videos-store.js';
import { useWatchHistoryStore } from '../src/services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../src/services/storage/watch-history-store.js';

const MULTI_EDITION_DATES: BroadcastDate[] = [
  { id: '10790', date: '2021-06-08' },
  { id: '10789', date: '2021-06-08' },
  { id: '1', date: '2017-07-01' },
];

const SAMPLE_CONTENTS: ProgrammeContent[] = [
  {
    id: 'c1',
    title: '2026年12月24日 四川新闻联播 完整版 超长标题用于验证悬浮提示显示效果',
    coverUrl: 'https://kscgc.scgchc.com/sctv/c1.jpg',
    videoUrl: 'https://fscgc.scgchc.com/NewsMedia/c1.mp4',
    standardVideoUrl: null,
    pubTime: '2026-12-24 19:30:00',
    playable: true,
  },
  {
    id: 'c2',
    title: '聚焦成渝地区双城经济圈建设新进展',
    coverUrl: null,
    videoUrl: 'https://fscgc.scgchc.com/NewsMedia/c2.mp4',
    standardVideoUrl: null,
    pubTime: '2026-12-24 19:15:00',
    playable: true,
  },
  {
    id: 'c3',
    title: '历史失效片段: 测试/非法?字符',
    coverUrl: null,
    videoUrl: null,
    standardVideoUrl: null,
    pubTime: '2026-12-24 19:00:00',
    playable: false,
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
    contentId: 'c1',
    title: SAMPLE_CONTENTS[0]!.title,
    coverUrl: SAMPLE_CONTENTS[0]!.coverUrl,
    videoUrl: SAMPLE_CONTENTS[0]!.videoUrl!,
    positionSeconds: 900,
    durationSeconds: 1800,
    completed: false,
    watchedAt: 1_766_580_000_000,
    ...overrides,
  };
}

describe('buildDateIndex', () => {
  it('groups multi-edition dates and exposes O(1) availability lookups', () => {
    const index = buildDateIndex(MULTI_EDITION_DATES);

    expect(index.byDate.get('2021-06-08')).toEqual([
      { id: '10790', date: '2021-06-08' },
      { id: '10789', date: '2021-06-08' },
    ]);
    expect(index.byId.get('10789')).toEqual({ id: '10789', date: '2021-06-08' });
    expect(index.availableDateSet.has('2021-06-08')).toBe(true);
    expect(index.availableDateSet.has('2017-07-01')).toBe(true);
    expect(index.availableDateSet.has('2021-06-09')).toBe(false);
    expect(index.uniqueDates).toEqual(['2021-06-08', '2017-07-01']);
    expect(index.years).toEqual([2021, 2017]);
    expect(index.latestDate).toBe('2021-06-08');
    expect(index.earliestDate).toBe('2017-07-01');
  });

  it('handles 3,400+ broadcast dates deterministically', () => {
    const manyDates: BroadcastDate[] = [];
    const startUtc = Date.UTC(2017, 6, 1);

    for (let i = 0; i < 3450; i += 1) {
      const current = new Date(startUtc + i * 86_400_000);
      const iso = current.toISOString().slice(0, 10);
      manyDates.push({ id: String(100000 + i), date: iso });
    }

    const index = buildDateIndex(manyDates);

    expect(index.uniqueDates).toHaveLength(3450);
    expect(index.availableDateSet.size).toBe(3450);
    expect(index.earliestDate).toBe('2017-07-01');
    expect(index.years[0]).toBeGreaterThanOrEqual(2026);
    expect(index.years[index.years.length - 1]).toBe(2017);
  });

  it('resolves exact or closest earlier broadcast date via findClosestBroadcastDate', () => {
    const index = buildDateIndex([
      { id: 'd3', date: '2026-12-24' },
      { id: 'd2', date: '2026-12-20' },
      { id: 'd1', date: '2026-12-10' },
    ]);

    expect(findClosestBroadcastDate(index, '2026-12-20')).toEqual({
      id: 'd2',
      date: '2026-12-20',
    });

    // Gap date snaps to the nearest earlier broadcast (`2026-12-20`).
    expect(findClosestBroadcastDate(index, '2026-12-22')).toEqual({
      id: 'd2',
      date: '2026-12-20',
    });

    // Future date snaps to the latest broadcast (`2026-12-24`).
    expect(findClosestBroadcastDate(index, '2026-12-30')).toEqual({
      id: 'd3',
      date: '2026-12-24',
    });

    // Date older than the archive snaps to the earliest broadcast (`2026-12-10`).
    expect(findClosestBroadcastDate(index, '2020-01-01')).toEqual({
      id: 'd1',
      date: '2026-12-10',
    });

    expect(findClosestBroadcastDate(buildDateIndex([]), '2026-12-20')).toBeNull();
  });
});

describe('DateNavigator and HistoricalCalendarPopover', () => {
  afterEach(() => {
    cleanup();
  });

  it('renders multi-edition switching pills for 2021-06-08 and invokes onSelectDateId', async () => {
    const user = userEvent.setup();
    const onSelectDateId = vi.fn();

    render(
      <DateNavigator
        dates={MULTI_EDITION_DATES}
        activeDateId="10790"
        onSelectDateId={onSelectDateId}
      />,
    );

    const editionGroup = screen.getByRole('group', { name: '同日多档期' });
    const firstEdition = within(editionGroup).getByRole('button', { name: '第 1 档' });
    const secondEdition = within(editionGroup).getByRole('button', { name: '第 2 档' });

    expect(firstEdition).toHaveAttribute('aria-pressed', 'true');
    expect(secondEdition).toHaveAttribute('aria-pressed', 'false');

    await user.click(secondEdition);
    expect(onSelectDateId).toHaveBeenCalledWith('10789');
  });

  it('hides multi-edition pills for single-edition dates and supports day stepping', async () => {
    const user = userEvent.setup();
    const onSelectDateId = vi.fn();

    const { rerender } = render(
      <DateNavigator
        dates={MULTI_EDITION_DATES}
        activeDateId="1"
        onSelectDateId={onSelectDateId}
      />,
    );

    expect(
      screen.queryByRole('group', { name: '同日多档期' }),
    ).not.toBeInTheDocument();

    // At earliest date (2017-07-01), older button is disabled and newer steps to 2021-06-08.
    expect(screen.getByRole('button', { name: '前一天' })).toBeDisabled();
    await user.click(screen.getByRole('button', { name: '后一天' }));
    expect(onSelectDateId).toHaveBeenCalledWith('10790');

    // Jump-to-latest lives inside the calendar popover footer so the bar width never shifts.
    await user.click(screen.getByRole('button', { name: '选择播出日期' }));
    const historyDialog = await screen.findByRole('dialog');
    const jumpLatestButton = within(historyDialog).getByRole('button', {
      name: /回到最新/,
    });
    expect(jumpLatestButton).not.toBeDisabled();
    await user.click(jumpLatestButton);
    expect(onSelectDateId).toHaveBeenLastCalledWith('10790');

    rerender(
      <DateNavigator
        dates={MULTI_EDITION_DATES}
        activeDateId="10790"
        onSelectDateId={onSelectDateId}
      />,
    );

    expect(screen.getByRole('button', { name: '后一天' })).toBeDisabled();
    await user.click(screen.getByRole('button', { name: '选择播出日期' }));
    const latestDialog = await screen.findByRole('dialog');
    expect(
      within(latestDialog).getByRole('button', { name: /回到最新/ }),
    ).toBeDisabled();
    await user.keyboard('{Escape}');

    await user.click(screen.getByRole('button', { name: '前一天' }));
    expect(onSelectDateId).toHaveBeenLastCalledWith('1');
  });

  it('opens the Ark UI historical calendar popover with unavailable dates disabled', async () => {
    const user = userEvent.setup();
    const onSelectDateId = vi.fn();

    const dates: BroadcastDate[] = [
      { id: '201', date: '2021-06-08' },
      { id: '200', date: '2021-06-05' },
    ];

    render(
      <DateNavigator
        dates={dates}
        activeDateId="201"
        onSelectDateId={onSelectDateId}
      />,
    );

    await user.click(screen.getByRole('button', { name: '选择播出日期' }));

    const dialog = await screen.findByRole('dialog');
    expect(dialog).toBeInTheDocument();

    // Unavailable date 2021-06-09 must carry disabled & unavailable states.
    const unavailableTrigger = dialog.querySelector(
      '[role="button"][data-value="2021-06-09"]',
    );
    expect(unavailableTrigger).not.toBeNull();
    expect(unavailableTrigger).toHaveAttribute('data-disabled');
    expect(unavailableTrigger).toHaveAttribute('data-unavailable');
    expect(unavailableTrigger).toHaveAttribute('aria-disabled', 'true');

    // Selecting available date 2021-06-05 selects its edition and closes popover.
    const availableTrigger = dialog.querySelector(
      '[role="button"][data-value="2021-06-05"]',
    ) as HTMLElement | null;
    expect(availableTrigger).not.toBeNull();
    await user.click(availableTrigger!);

    expect(onSelectDateId).toHaveBeenCalledWith('200');
    await waitFor(() => {
      expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    });
  });

  it('allows jumping across historical years via Ark UI month/year drill-down views', async () => {
    const user = userEvent.setup();
    const onSelectDateId = vi.fn();

    render(
      <DateNavigator
        dates={MULTI_EDITION_DATES}
        activeDateId="10790"
        onSelectDateId={onSelectDateId}
      />,
    );

    await user.click(screen.getByRole('button', { name: '选择播出日期' }));
    const dialog = await screen.findByRole('dialog');

    // Day view -> Month view -> Year view inside Ark UI DatePicker (no native <select>).
    await user.click(within(dialog).getByRole('button', { name: '2021年6月' }));
    await user.click(within(dialog).getByRole('button', { name: '2021年' }));

    // If 2017 is in the previous decade grid, step back one decade.
    if (!within(dialog).queryByRole('button', { name: /2017/ })) {
      await user.click(within(dialog).getByRole('button', { name: '上一年代' }));
    }

    await user.click(within(dialog).getByRole('button', { name: /2017/ }));
    await user.click(within(dialog).getByRole('button', { name: /7月/ }));

    const targetTrigger = dialog.querySelector(
      '[role="button"][data-value="2017-07-01"]',
    ) as HTMLElement | null;
    expect(targetTrigger).not.toBeNull();
    expect(targetTrigger).not.toHaveAttribute('data-disabled');

    await user.click(targetTrigger!);
    expect(onSelectDateId).toHaveBeenCalledWith('1');
  });
});

describe('EpisodesSection', () => {
  beforeEach(() => {
    window.localStorage.clear();
    useSavedVideosStore.getState().hydrate();
    useWatchHistoryStore.getState().hydrate();
  });

  afterEach(() => {
    cleanup();
  });

  it('renders no checkboxes by default and reveals Ark UI checkboxes + 全选 in batch mode', async () => {
    const user = userEvent.setup();
    const onPlay = vi.fn();
    const onBatchDownload = vi.fn();

    render(
      <EpisodesSection
        contents={SAMPLE_CONTENTS}
        broadcastDate="2026-12-24"
        historyEntries={[createHistoryEntry()]}
        onPlay={onPlay}
        onBatchDownload={onBatchDownload}
      />,
    );

    // Default mode must remain completely free of checkboxes.
    expect(screen.queryAllByRole('checkbox')).toHaveLength(0);
    expect(screen.getByText('暂不可用')).toBeInTheDocument();
    expect(screen.getByText('完整版')).toBeInTheDocument();
    expect(screen.getByText('15:00 / 30:00')).toBeInTheDocument();

    // Enter batch mode.
    await user.click(screen.getByRole('button', { name: '批量下载' }));

    const checkboxes = screen.getAllByRole('checkbox');
    expect(checkboxes).toHaveLength(3);

    // Unplayable item checkbox must be disabled.
    expect(checkboxes[2]).toBeDisabled();

    // Select all selects only playable items (2 of 3).
    await user.click(screen.getByRole('button', { name: '全选' }));
    expect(checkboxes[0]).toBeChecked();
    expect(checkboxes[1]).toBeChecked();
    expect(checkboxes[2]).not.toBeChecked();

    await user.click(screen.getByRole('button', { name: /下载已选/ }));
    expect(onBatchDownload).toHaveBeenCalledWith([
      SAMPLE_CONTENTS[0],
      SAMPLE_CONTENTS[1],
    ]);

    // Toggle select-all off.
    await user.click(screen.getByRole('button', { name: '取消全选' }));
    expect(checkboxes[0]).not.toBeChecked();
    expect(checkboxes[1]).not.toBeChecked();

    // Exit batch mode hides checkboxes again.
    await user.click(screen.getByRole('button', { name: '取消' }));
    expect(screen.queryAllByRole('checkbox')).toHaveLength(0);
  });

  it('renders episode rows without nested buttons and triggers play and single download', async () => {
    const user = userEvent.setup();
    const onPlay = vi.fn();
    const onDownloadSingle = vi.fn();

    const { container } = render(
      <EpisodesSection
        contents={SAMPLE_CONTENTS}
        broadcastDate="2026-12-24"
        historyEntries={[]}
        onPlay={onPlay}
        onDownloadSingle={onDownloadSingle}
      />,
    );

    expect(container.querySelectorAll('button button')).toHaveLength(0);

    // Single download icon button sits as a sibling and supplies sanitized filename.
    await user.click(
      screen.getByRole('button', { name: `下载 ${SAMPLE_CONTENTS[1]!.title}` }),
    );
    expect(onDownloadSingle).toHaveBeenCalledWith(
      SAMPLE_CONTENTS[1],
      '2026-12-24_聚焦成渝地区双城经济圈建设新进展.mp4',
    );
    expect(onPlay).not.toHaveBeenCalled();

    // Unplayable row has no download button.
    expect(
      screen.queryByRole('button', { name: `下载 ${SAMPLE_CONTENTS[2]!.title}` }),
    ).not.toBeInTheDocument();

    await user.click(
      screen.getByRole('button', { name: `播放 ${SAMPLE_CONTENTS[1]!.title}` }),
    );
    expect(onPlay).toHaveBeenCalledWith(SAMPLE_CONTENTS[1]);
  });

  it('renders sibling bookmark action on playable rows, indicates saved rows, and hides actions in batch mode', async () => {
    const user = userEvent.setup();
    const onPlay = vi.fn();
    const onToggleBookmark = vi.fn();

    const { container } = render(
      <EpisodesSection
        contents={SAMPLE_CONTENTS}
        broadcastDate="2026-12-24"
        historyEntries={[]}
        savedContentIds={new Set(['c1'])}
        onPlay={onPlay}
        onToggleBookmark={onToggleBookmark}
      />,
    );

    expect(container.querySelectorAll('button button')).toHaveLength(0);

    // Saved row shows persistent saved indicator and unbookmark button.
    const savedButton = screen.getByRole('button', {
      name: `取消收藏 ${SAMPLE_CONTENTS[0]!.title}`,
    });
    expect(savedButton).toHaveAttribute('aria-pressed', 'true');
    expect(screen.getByLabelText('已收藏')).toBeInTheDocument();

    // Unsaved playable row triggers bookmark toggle without starting playback.
    const saveButton = screen.getByRole('button', {
      name: `收藏 ${SAMPLE_CONTENTS[1]!.title}`,
    });
    expect(saveButton).toHaveAttribute('aria-pressed', 'false');
    await user.click(saveButton);
    expect(onToggleBookmark).toHaveBeenCalledWith(SAMPLE_CONTENTS[1]);
    expect(onPlay).not.toHaveBeenCalled();

    // Unplayable row has no bookmark button.
    expect(
      screen.queryByRole('button', {
        name: `收藏 ${SAMPLE_CONTENTS[2]!.title}`,
      }),
    ).not.toBeInTheDocument();

    // Entering batch mode hides inline bookmark/download buttons cleanly.
    await user.click(screen.getByRole('button', { name: '批量下载' }));
    expect(
      screen.queryByRole('button', {
        name: `收藏 ${SAMPLE_CONTENTS[1]!.title}`,
      }),
    ).not.toBeInTheDocument();
  });

  it('opens tooltips on keyboard focus and hover for long playable and unplayable titles', async () => {
    const user = userEvent.setup();
    const longPlayableTitle = '2026年12月24日 四川新闻联播 完整版 超长标题用于验证聚焦和悬浮提示';
    const longUnavailableTitle = '2021年06月08日 历史失效节目 超长标题用于验证不可播放悬浮提示';

    const tooltipContents: ProgrammeContent[] = [
      {
        id: 't1',
        title: longPlayableTitle,
        coverUrl: null,
        videoUrl: 'https://fscgc.scgchc.com/NewsMedia/t1.mp4',
        standardVideoUrl: null,
        pubTime: '2026-12-24 19:30:00',
        playable: true,
      },
      {
        id: 't2',
        title: longUnavailableTitle,
        coverUrl: null,
        videoUrl: null,
        standardVideoUrl: null,
        pubTime: '2021-06-08 19:30:00',
        playable: false,
      },
    ];

    const { container } = render(
      <EpisodesSection
        contents={tooltipContents}
        broadcastDate="2026-12-24"
        historyEntries={[]}
        onPlay={vi.fn()}
      />,
    );

    const playableButton = screen.getByRole('button', {
      name: `播放 ${longPlayableTitle}`,
    });

    // Keyboard tab lands on the playable <button>, which is now the Tooltip.Trigger.
    await user.tab(); // 批量下载 button
    await user.tab(); // playable episode button
    expect(playableButton).toHaveFocus();

    await waitFor(() => {
      expect(screen.getByRole('tooltip')).toHaveTextContent(longPlayableTitle);
    });

    // Hovering out closes the first tooltip before testing the unplayable row.
    await user.tab(); // download sibling button
    await waitFor(() => {
      expect(screen.queryByRole('tooltip')).not.toBeInTheDocument();
    });

    // Hovering the playable button also opens the tooltip.
    await user.hover(playableButton);
    await waitFor(
      () => {
        expect(screen.getByRole('tooltip')).toHaveTextContent(longPlayableTitle);
      },
      { timeout: 1500 },
    );

    await user.unhover(playableButton);
    await waitFor(() => {
      expect(screen.queryByRole('tooltip')).not.toBeInTheDocument();
    });

    // Unplayable row attaches Tooltip.Trigger to a non-disabled wrapper around <button disabled>.
    const unavailableItem = container.querySelector('[data-playable="false"]');
    const unavailableHost = unavailableItem?.firstElementChild as HTMLElement | null;
    expect(unavailableHost).not.toBeNull();
    expect(unavailableHost).not.toHaveAttribute('disabled');

    await user.hover(unavailableHost!);
    await waitFor(
      () => {
        expect(screen.getByRole('tooltip')).toHaveTextContent(longUnavailableTitle);
      },
      { timeout: 1500 },
    );
  });

  it('renders loading, error retry, and empty states cleanly', async () => {
    const user = userEvent.setup();
    const onRetry = vi.fn();

    const { rerender } = render(
      <EpisodesSection
        contents={[]}
        loading
        historyEntries={[]}
        onPlay={vi.fn()}
      />,
    );

    expect(screen.getByRole('status', { name: '正在加载节目内容' })).toBeInTheDocument();

    rerender(
      <EpisodesSection
        contents={[]}
        error="上游接口超时"
        onRetry={onRetry}
        historyEntries={[]}
        onPlay={vi.fn()}
      />,
    );

    expect(screen.getByRole('alert')).toHaveTextContent('上游接口超时');
    await user.click(screen.getByRole('button', { name: '重新加载' }));
    expect(onRetry).toHaveBeenCalledTimes(1);

    rerender(
      <EpisodesSection
        contents={[]}
        historyEntries={[]}
        onPlay={vi.fn()}
      />,
    );

    expect(screen.getByText('当日暂无节目内容')).toBeInTheDocument();
  });
});
