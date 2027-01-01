import '@testing-library/jest-dom/vitest';
import { cleanup, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { BroadcastDate, ProgrammeContent } from '@sctv/core';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import {
  buildDateIndex,
  findAdjacentBroadcastDate,
  findClosestBroadcastDate,
  findLatestBroadcastDate,
} from '@/features/watch/date-index';
import { DateNavigator } from '@/features/watch/DateNavigator';
import { EpisodesSection } from '@/features/watch/EpisodesSection';
import { useHistoryStore } from '@/stores/history-store';
import { renderWithProviders, resetAllStores } from './test-utils';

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
    title: '失效历史条目',
    coverUrl: null,
    videoUrl: null,
    standardVideoUrl: null,
    pubTime: null,
    playable: false,
  },
];

beforeEach(() => {
  resetAllStores();
});

afterEach(() => {
  cleanup();
});

describe('date-index utilities', () => {
  it('indexes duplicate calendar dates, steps adjacent days, and snaps closest earlier dates', () => {
    const index = buildDateIndex(MULTI_EDITION_DATES);

    expect(index.latestDate).toBe('2021-06-08');
    expect(index.earliestDate).toBe('2017-07-01');
    expect(index.byDate.get('2021-06-08')?.map((d) => d.id)).toEqual(['10790', '10789']);

    expect(findLatestBroadcastDate(MULTI_EDITION_DATES)?.id).toBe('10790');
    expect(findAdjacentBroadcastDate(index, '2021-06-08', 'older')?.id).toBe('1');
    expect(findAdjacentBroadcastDate(index, '2021-06-08', 'newer')).toBeNull();
    expect(findClosestBroadcastDate(index, '2021-06-05')?.id).toBe('1');
    expect(findClosestBroadcastDate(index, '2016-01-01')?.id).toBe('1');
  });
});

describe('DateNavigator', () => {
  it('steps between broadcast days and switches multi-edition pills', async () => {
    const user = userEvent.setup();
    const onSelectDateId = vi.fn<(id: string) => void>();

    renderWithProviders(
      <DateNavigator
        dates={MULTI_EDITION_DATES}
        activeDateId="10790"
        onSelectDateId={onSelectDateId}
      />,
    );

    expect(screen.getByRole('button', { name: '后一天' })).toBeDisabled();
    await user.click(screen.getByRole('button', { name: '前一天' }));
    expect(onSelectDateId).toHaveBeenCalledWith('1');

    await user.click(screen.getByRole('button', { name: '第 2 档' }));
    expect(onSelectDateId).toHaveBeenCalledWith('10789');
  });
});

describe('EpisodesSection', () => {
  it('renders native Links in normal mode, manages batch selection internally, and exits batch mode on Escape', async () => {
    const user = userEvent.setup();
    const onBatchDownload = vi.fn<(items: ProgrammeContent[]) => void>();

    useHistoryStore.getState().record({
      programmeId: '1',
      programmeName: '四川新闻联播',
      dateId: '10790',
      date: '2026-12-24',
      contentId: 'c2',
      title: SAMPLE_CONTENTS[1]!.title,
      coverUrl: null,
      positionSeconds: 30,
      durationSeconds: 120,
    });

    const { rerender } = renderWithProviders(
      <EpisodesSection
        programmeId="1"
        dateId="10790"
        contents={SAMPLE_CONTENTS}
        activeContentId="c1"
        onBatchDownload={onBatchDownload}
      />,
    );

    // Playable episodes render as native `<Link>` elements in normal mode.
    expect(screen.getByRole('link', { name: `播放 ${SAMPLE_CONTENTS[1]!.title}` })).toHaveAttribute(
      'href',
      '/programmes/1?dateId=10790&video=c2',
    );
    expect(screen.getByText('播放中')).toBeInTheDocument();
    expect(screen.getByText('00:30 / 02:00')).toBeInTheDocument();
    expect(screen.getByText('暂不可用')).toBeInTheDocument();

    const coverImgBefore = screen.getByRole('img', { name: SAMPLE_CONTENTS[0]!.title });

    // Enter batch mode -> select all playable -> dispatch batch download.
    await user.click(screen.getByRole('button', { name: '批量下载' }));
    // Toggling batch mode must not remount episode thumbnails (prevents cover flash).
    expect(screen.getByRole('img', { name: SAMPLE_CONTENTS[0]!.title })).toBe(coverImgBefore);

    await user.click(screen.getByRole('button', { name: '全选' }));
    await user.click(screen.getByRole('button', { name: '下载已选 (2)' }));

    expect(onBatchDownload).toHaveBeenCalledTimes(1);
    expect(onBatchDownload.mock.calls[0]?.[0].map((item) => item.id)).toEqual(['c1', 'c2']);

    // Exits batch mode automatically after confirming download without remounting thumbnails.
    expect(screen.getByRole('button', { name: '批量下载' })).toBeInTheDocument();
    expect(screen.getByRole('img', { name: SAMPLE_CONTENTS[0]!.title })).toBe(coverImgBefore);

    // Re-enter batch mode and press Escape to exit cleanly.
    await user.click(screen.getByRole('button', { name: '批量下载' }));
    expect(screen.getByRole('button', { name: '全选' })).toBeInTheDocument();

    await user.keyboard('{Escape}');
    expect(screen.getByRole('button', { name: '批量下载' })).toBeInTheDocument();

    // Switching edition dateId resets batch mode synchronously without effects.
    await user.click(screen.getByRole('button', { name: '批量下载' }));
    rerender(
      <EpisodesSection
        programmeId="1"
        dateId="10789"
        contents={SAMPLE_CONTENTS}
        activeContentId="c1"
        onBatchDownload={onBatchDownload}
      />,
    );
    expect(screen.getByRole('button', { name: '批量下载' })).toBeInTheDocument();
  });
});
