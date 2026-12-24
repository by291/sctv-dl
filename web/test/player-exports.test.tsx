import '@testing-library/jest-dom/vitest';
import {
  act,
  cleanup,
  fireEvent,
  render,
  screen,
} from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { MEDIA_REFERER, sanitizeVideoFilename } from '@sctv/core';
import type { DownloadExportItem, ProgrammeContent } from '@sctv/core';

import { BatchActionPill } from '../src/features/downloads/BatchActionPill.js';
import { ExportCommandsDialog } from '../src/features/downloads/ExportCommandsDialog.js';
import { CinemaPlayer } from '../src/features/player/CinemaPlayer.js';
import type {
  CinemaPlayerFactory,
  CinemaPlayerInstance,
} from '../src/features/player/CinemaPlayer.js';
import { usePlayerShortcuts } from '../src/features/player/use-player-shortcuts.js';
import type { PlayerShortcutHandlers } from '../src/features/player/use-player-shortcuts.js';
import { usePreferencesStore } from '../src/services/storage/preferences-store.js';
import { useWatchHistoryStore } from '../src/services/storage/watch-history-store.js';
import { AppToaster } from '../src/ui/Toaster.js';

const HD_CONTENT: ProgrammeContent = {
  id: 'c-hd',
  title: '四川新闻联播: 测试/非法?字符',
  coverUrl: 'https://kscgc.scgchc.com/sctv/hd.jpg',
  videoUrl: 'https://fscgc.scgchc.com/NewsMedia/hd.mp4',
  standardVideoUrl: 'https://fscgc.scgchc.com/NewsMedia/sd.mp4',
  pubTime: '2026-12-24 19:30:00',
  playable: true,
};

const SINGLE_QUALITY_CONTENT: ProgrammeContent = {
  id: 'c-single',
  title: '单画质新闻片段',
  coverUrl: null,
  videoUrl: 'https://fscgc.scgchc.com/NewsMedia/single.mp4',
  standardVideoUrl: null,
  pubTime: '2026-12-24 19:10:00',
  playable: true,
};

const UNPLAYABLE_CONTENT: ProgrammeContent = {
  id: 'c-dead',
  title: '2017年历史过期视频',
  coverUrl: null,
  videoUrl: null,
  standardVideoUrl: null,
  pubTime: '2017-07-01 19:00:00',
  playable: false,
};

const EXPORT_ITEMS: DownloadExportItem[] = [
  {
    id: 'c-hd',
    title: HD_CONTENT.title,
    date: '2026-12-24',
    videoUrl: HD_CONTENT.videoUrl!,
  },
  {
    id: 'c-single',
    title: SINGLE_QUALITY_CONTENT.title,
    date: '2026-12-24',
    videoUrl: SINGLE_QUALITY_CONTENT.videoUrl!,
  },
];

interface FakePlayerHarness {
  factory: CinemaPlayerFactory;
  instances: Array<{
    video: HTMLVideoElement;
    url: string;
    switchedUrls: string[];
    emit: (event: string, ...args: unknown[]) => void;
    destroy: ReturnType<typeof vi.fn>;
  }>;
}

/**
 * Lightweight fake player adapter backed by a real `<video>` element so tests
 * can trigger native DOM `error`, `loadedmetadata`, and `ended` events without
 * jsdom canvas/media implementation noise from Artplayer internals.
 */
function createFakePlayerHarness(): FakePlayerHarness {
  const instances: FakePlayerHarness['instances'] = [];

  const factory: CinemaPlayerFactory = (option) => {
    const container = option.container as HTMLDivElement;
    const video = document.createElement('video');
    video.src = option.url;
    container.innerHTML = '';
    container.appendChild(video);

    const listeners = new Map<string, Array<(...args: unknown[]) => void>>();
    const destroy = vi.fn(() => {
      video.remove();
    });
    const record = {
      video,
      url: option.url,
      switchedUrls: [] as string[],
      emit(event: string, ...args: unknown[]) {
        for (const listener of listeners.get(event) ?? []) {
          listener(...args);
        }
      },
      destroy,
    };

    instances.push(record);

    let currentTime = 0;
    let duration = 600;
    let volume = 1;
    let muted = false;
    let playbackRate = 1;
    let fullscreen = false;

    Object.defineProperty(video, 'currentTime', {
      configurable: true,
      get: () => currentTime,
      set: (value: number) => {
        currentTime = value;
      },
    });
    Object.defineProperty(video, 'duration', {
      configurable: true,
      get: () => duration,
      set: (value: number) => {
        duration = value;
      },
    });

    const instance: CinemaPlayerInstance = {
      get video() {
        return video;
      },
      get currentTime() {
        return currentTime;
      },
      get duration() {
        return duration;
      },
      get volume() {
        return volume;
      },
      get muted() {
        return muted;
      },
      get playing() {
        return false;
      },
      get playbackRate() {
        return playbackRate;
      },
      set playbackRate(rate: number) {
        playbackRate = rate;
      },
      get fullscreen() {
        return fullscreen;
      },
      set fullscreen(next: boolean) {
        fullscreen = next;
      },
      setCurrentTime(seconds: number) {
        currentTime = seconds;
      },
      setVolume(next: number) {
        volume = Math.max(0, Math.min(1, next));
      },
      setMuted(next: boolean) {
        muted = next;
      },
      togglePlay: vi.fn(),
      toggleFullscreen() {
        fullscreen = !fullscreen;
      },
      switchQuality(nextUrl: string) {
        record.switchedUrls.push(nextUrl);
        record.url = nextUrl;
        video.src = nextUrl;
      },
      on(event: string, handler: (...args: unknown[]) => void) {
        const list = listeners.get(event) ?? [];
        list.push(handler);
        listeners.set(event, list);
      },
      destroy,
    };

    return instance;
  };

  return { factory, instances };
}

function ShortcutHarness({
  handlers,
  enabled = true,
}: {
  handlers: PlayerShortcutHandlers;
  enabled?: boolean;
}) {
  usePlayerShortcuts(handlers, { enabled });

  return (
    <div>
      <input aria-label="测试输入框" />
      <textarea aria-label="测试文本框" />
      <select aria-label="测试下拉框">
        <option value="a">A</option>
      </select>
      <div contentEditable suppressContentEditableWarning aria-label="可编辑区域">
        editable
      </div>
    </div>
  );
}

describe('ExportCommandsDialog', () => {
  beforeEach(() => {
    Object.defineProperty(navigator, 'clipboard', {
      configurable: true,
      value: {
        writeText: vi.fn().mockResolvedValue(undefined),
      },
    });
  });

  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
  });

  it('switches between aria2c, curl, and raw URL tabs with Referer and sanitized filenames', async () => {
    const user = userEvent.setup();
    const expectedFilename = sanitizeVideoFilename(HD_CONTENT.title, '2026-12-24');

    render(
      <ExportCommandsDialog
        open
        onOpenChange={vi.fn()}
        items={EXPORT_ITEMS}
      />,
    );

    const aria2Tab = screen.getByRole('tab', { name: 'aria2c 批量文件' });
    const curlTab = screen.getByRole('tab', { name: 'curl 脚本' });
    const rawTab = screen.getByRole('tab', { name: '原始直链' });

    expect(aria2Tab).toHaveAttribute('aria-selected', 'true');
    const aria2Code =
      screen
        .getByRole('tabpanel', { name: 'aria2c 批量文件' })
        .querySelector('code')?.textContent ?? '';
    expect(aria2Code).toContain(`header=Referer: ${MEDIA_REFERER}`);
    expect(aria2Code).toContain(`out=${expectedFilename}`);
    expect(aria2Code).toContain(HD_CONTENT.videoUrl!);

    await user.click(curlTab);
    expect(curlTab).toHaveAttribute('aria-selected', 'true');
    const curlCode =
      screen
        .getByRole('tabpanel', { name: 'curl 脚本' })
        .querySelector('code')?.textContent ?? '';
    expect(curlCode).toContain('#!/usr/bin/env bash');
    expect(curlCode).toContain(`Referer: ${MEDIA_REFERER}`);
    expect(curlCode).toContain(expectedFilename);

    await user.click(rawTab);
    expect(rawTab).toHaveAttribute('aria-selected', 'true');
    const rawCode =
      screen
        .getByRole('tabpanel', { name: '原始直链' })
        .querySelector('code')?.textContent ?? '';
    expect(rawCode).toContain(HD_CONTENT.videoUrl!);
    expect(rawCode).toContain(SINGLE_QUALITY_CONTENT.videoUrl!);
    expect(rawCode).not.toContain('Referer:');
  });

  it('copies the active tab output to clipboard and triggers file save', async () => {
    const user = userEvent.setup();
    // Spy after `userEvent.setup()` because userEvent installs its own clipboard stub.
    const writeTextSpy = vi
      .spyOn(navigator.clipboard, 'writeText')
      .mockResolvedValue(undefined);
    const clickedAnchors: Array<{ download: string; href: string }> = [];
    const originalCreateObjectURL = URL.createObjectURL;
    const originalRevokeObjectURL = URL.revokeObjectURL;

    URL.createObjectURL = vi.fn(() => 'blob:sctv-export-test');
    URL.revokeObjectURL = vi.fn();

    const anchorClickSpy = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(function (this: HTMLAnchorElement) {
        clickedAnchors.push({ download: this.download, href: this.href });
      });

    try {
      render(
        <ExportCommandsDialog
          open
          onOpenChange={vi.fn()}
          items={EXPORT_ITEMS}
        />,
      );

      await user.click(screen.getByRole('button', { name: /复制/ }));
      expect(writeTextSpy).toHaveBeenCalledTimes(1);
      expect(writeTextSpy.mock.calls[0]?.[0]).toContain(
        `header=Referer: ${MEDIA_REFERER}`,
      );

      await user.click(screen.getByRole('tab', { name: 'curl 脚本' }));
      await user.click(screen.getByRole('button', { name: /保存/ }));

      expect(anchorClickSpy).toHaveBeenCalledTimes(1);
      expect(clickedAnchors[0]?.download).toMatch(/\.sh$/);
    } finally {
      URL.createObjectURL = originalCreateObjectURL;
      URL.revokeObjectURL = originalRevokeObjectURL;
    }
  });
});

describe('CinemaPlayer', () => {
  beforeEach(() => {
    window.localStorage.clear();
    usePreferencesStore.getState().hydrate();
    useWatchHistoryStore.getState().hydrate();
  });

  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
  });

  it('shows unavailable overlay with retry and next buttons when content is unplayable', async () => {
    const user = userEvent.setup();
    const harness = createFakePlayerHarness();
    const onNext = vi.fn();
    const onRetry = vi.fn();

    render(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2017-07-01"
        content={UNPLAYABLE_CONTENT}
        hasNext
        onNext={onNext}
        onRetry={onRetry}
        createPlayer={harness.factory}
      />,
    );

    expect(harness.instances).toHaveLength(0);
    expect(screen.getByRole('alert')).toBeInTheDocument();
    expect(screen.getByText(/暂不可播放/)).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: '重试' }));
    expect(onRetry).toHaveBeenCalledTimes(1);

    await user.click(screen.getByRole('button', { name: '下一条' }));
    expect(onNext).toHaveBeenCalledTimes(1);
  });

  it('shows error recovery overlay when video element emits error and recovers on retry', async () => {
    const user = userEvent.setup();
    const harness = createFakePlayerHarness();
    const onNext = vi.fn();

    render(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-24"
        content={HD_CONTENT}
        hasNext
        onNext={onNext}
        createPlayer={harness.factory}
      />,
    );

    expect(harness.instances).toHaveLength(1);
    const firstVideo = harness.instances[0]!.video;

    act(() => {
      fireEvent.error(firstVideo);
    });

    expect(screen.getByRole('alert')).toBeInTheDocument();
    expect(screen.getByText(/播放失败/)).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: '重试' }));
    expect(harness.instances).toHaveLength(2);
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
  });

  it('shows 原画 / 标清 switcher only when standardVideoUrl is non-null', async () => {
    const user = userEvent.setup();
    const harness = createFakePlayerHarness();

    const { rerender } = render(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-24"
        content={HD_CONTENT}
        createPlayer={harness.factory}
      />,
    );

    expect(screen.getByRole('button', { name: '原画' })).toBeInTheDocument();
    const sdButton = screen.getByRole('button', { name: '标清' });
    expect(sdButton).toBeInTheDocument();

    await user.click(sdButton);
    expect(harness.instances[0]!.switchedUrls).toEqual([
      `/media/video?url=${encodeURIComponent(HD_CONTENT.standardVideoUrl!)}`,
    ]);

    rerender(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-24"
        content={SINGLE_QUALITY_CONTENT}
        createPlayer={harness.factory}
      />,
    );

    expect(screen.queryByRole('button', { name: '原画' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: '标清' })).not.toBeInTheDocument();
  });

  it('auto-resumes from watch history on loadedmetadata and auto-plays next on ended', () => {
    const harness = createFakePlayerHarness();
    const onNext = vi.fn();

    useWatchHistoryStore.getState().record({
      programmeId: '1',
      programmeName: '四川新闻联播',
      dateId: '10790',
      date: '2026-12-24',
      contentId: HD_CONTENT.id,
      title: HD_CONTENT.title,
      coverUrl: HD_CONTENT.coverUrl,
      videoUrl: HD_CONTENT.videoUrl!,
      positionSeconds: 120,
      durationSeconds: 600,
    });
    usePreferencesStore.getState().update({ autoPlayNext: true });

    render(
      <>
        <AppToaster />
        <CinemaPlayer
          programmeId="1"
          programmeName="四川新闻联播"
          dateId="10790"
          broadcastDate="2026-12-24"
          content={HD_CONTENT}
          hasNext
          onNext={onNext}
          createPlayer={harness.factory}
        />
      </>,
    );

    const playerRecord = harness.instances[0]!;
    act(() => {
      playerRecord.emit('video:loadedmetadata');
    });

    expect(playerRecord.video.currentTime).toBe(120);

    act(() => {
      playerRecord.emit('video:ended');
    });

    expect(onNext).toHaveBeenCalledTimes(1);
  });
});

describe('usePlayerShortcuts', () => {
  afterEach(() => {
    cleanup();
  });

  it('invokes shortcut handlers on body focus and ignores editable targets', () => {
    const handlers = {
      onTogglePlay: vi.fn(),
      onSeekBackward: vi.fn(),
      onSeekForward: vi.fn(),
      onVolumeChange: vi.fn(),
      onToggleMute: vi.fn(),
      onToggleFullscreen: vi.fn(),
      onFocusSearch: vi.fn(),
      onEscape: vi.fn(),
    };

    render(<ShortcutHarness handlers={handlers} />);

    fireEvent.keyDown(document.body, { key: ' ', code: 'Space' });
    expect(handlers.onTogglePlay).toHaveBeenCalledTimes(1);

    fireEvent.keyDown(document.body, { key: 'ArrowLeft' });
    expect(handlers.onSeekBackward).toHaveBeenCalledWith(10);

    fireEvent.keyDown(document.body, { key: 'ArrowRight' });
    expect(handlers.onSeekForward).toHaveBeenCalledWith(10);

    fireEvent.keyDown(document.body, { key: 'ArrowUp' });
    expect(handlers.onVolumeChange).toHaveBeenCalledWith(0.1);

    fireEvent.keyDown(document.body, { key: 'ArrowDown' });
    expect(handlers.onVolumeChange).toHaveBeenCalledWith(-0.1);

    fireEvent.keyDown(document.body, { key: 'm' });
    expect(handlers.onToggleMute).toHaveBeenCalledTimes(1);

    fireEvent.keyDown(document.body, { key: 'f' });
    expect(handlers.onToggleFullscreen).toHaveBeenCalledTimes(1);

    fireEvent.keyDown(document.body, { key: '/' });
    expect(handlers.onFocusSearch).toHaveBeenCalledTimes(1);

    fireEvent.keyDown(document.body, { key: 'Escape' });
    expect(handlers.onEscape).toHaveBeenCalledTimes(1);

    const input = screen.getByLabelText('测试输入框');
    const textarea = screen.getByLabelText('测试文本框');
    const select = screen.getByLabelText('测试下拉框');
    const editable = screen.getByLabelText('可编辑区域');

    fireEvent.keyDown(input, { key: ' ', code: 'Space' });
    fireEvent.keyDown(textarea, { key: ' ', code: 'Space' });
    fireEvent.keyDown(select, { key: 'm' });
    fireEvent.keyDown(editable, { key: 'f' });

    expect(handlers.onTogglePlay).toHaveBeenCalledTimes(1);
    expect(handlers.onToggleMute).toHaveBeenCalledTimes(1);
    expect(handlers.onToggleFullscreen).toHaveBeenCalledTimes(1);
  });
});

describe('BatchActionPill', () => {
  afterEach(() => {
    cleanup();
    vi.useRealTimers();
    vi.restoreAllMocks();
  });

  it('paces sequential downloads at 350ms intervals, opens export modal, and exits batch mode', () => {
    vi.useFakeTimers();

    const clickedDownloads: string[] = [];
    vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(function (
      this: HTMLAnchorElement,
    ) {
      clickedDownloads.push(this.href);
    });

    const onExport = vi.fn();
    const onExit = vi.fn();

    render(
      <BatchActionPill
        visible
        items={[HD_CONTENT, SINGLE_QUALITY_CONTENT]}
        broadcastDate="2026-12-24"
        onExport={onExport}
        onExit={onExit}
      />,
    );

    expect(screen.getByText(/已选 2 项/)).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: /逐个下载/ }));
    expect(clickedDownloads).toHaveLength(1);

    act(() => {
      vi.advanceTimersByTime(349);
    });
    expect(clickedDownloads).toHaveLength(1);

    act(() => {
      vi.advanceTimersByTime(1);
    });
    expect(clickedDownloads).toHaveLength(2);

    fireEvent.click(screen.getByRole('button', { name: /导出 aria2c/ }));
    expect(onExport).toHaveBeenCalledTimes(1);

    fireEvent.click(screen.getByRole('button', { name: '退出' }));
    expect(onExit).toHaveBeenCalledTimes(1);
  });
});
