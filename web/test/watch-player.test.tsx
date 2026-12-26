import '@testing-library/jest-dom/vitest';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import {
  act,
  cleanup,
  fireEvent,
  render,
  screen,
  waitFor,
  within,
} from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createRef } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { sanitizeVideoFilename } from '@sctv/core';
import type { ProgrammeContent } from '@sctv/core';

import { WatchView } from '../src/app/WatchView.js';
import { dispatchPacedDownloads } from '../src/features/downloads/download-utils.js';
import {
  DESKTOP_DOUBLE_CLICK_DELAY_MS,
  attachDesktopClickDisambiguator,
} from '../src/features/player/artplayer-adapter.js';
import { CinemaPlayer } from '../src/features/player/CinemaPlayer.js';
import type {
  CinemaPlayerFactory,
  CinemaPlayerHandle,
  CinemaPlayerInstance,
} from '../src/features/player/CinemaPlayer.js';
import { usePlayerShortcuts } from '../src/features/player/use-player-shortcuts.js';
import type { PlayerShortcutHandlers } from '../src/features/player/use-player-shortcuts.js';
import { programmeApi } from '../src/services/api/programme-api.js';
import { usePreferencesStore } from '../src/services/storage/preferences-store.js';
import { useSavedVideosStore } from '../src/services/storage/saved-videos-store.js';
import { useWatchHistoryStore } from '../src/services/storage/watch-history-store.js';
import { AppToaster, appToaster } from '../src/ui/Toaster.js';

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

interface FakePlayerHarness {
  factory: CinemaPlayerFactory;
  instances: Array<{
    video: HTMLVideoElement;
    option: Parameters<CinemaPlayerFactory>[0];
    url: string;
    switchedUrls: string[];
    readonly playbackRate: number;
    setPlaybackRate: (rate: number) => void;
    emit: (event: string, ...args: unknown[]) => void;
    play: ReturnType<typeof vi.fn>;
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
    const play = vi.fn();
    const destroy = vi.fn(() => {
      video.remove();
    });
    let currentTime = 0;
    let duration = 600;
    let volume = 1;
    let muted = false;
    let playbackRate = 1;
    let fullscreen = false;

    const record = {
      video,
      option,
      url: option.url,
      switchedUrls: [] as string[],
      get playbackRate() {
        return playbackRate;
      },
      setPlaybackRate(rate: number) {
        playbackRate = rate;
      },
      emit(event: string, ...args: unknown[]) {
        for (const listener of listeners.get(event) ?? []) {
          listener(...args);
        }
      },
      play,
      destroy,
    };

    instances.push(record);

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
      play,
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
  mediaEnabled = true,
  searchEnabled = true,
}: {
  handlers: PlayerShortcutHandlers;
  enabled?: boolean;
  mediaEnabled?: boolean;
  searchEnabled?: boolean;
}) {
  usePlayerShortcuts(handlers, { enabled, mediaEnabled, searchEnabled });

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

describe('download utilities', () => {
  afterEach(() => {
    cleanup();
    vi.useRealTimers();
    vi.restoreAllMocks();
  });

  it('paces sequential downloads at 350ms intervals and supports cancellation', () => {
    vi.useFakeTimers();

    const clickedDownloads: string[] = [];
    vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(function (
      this: HTMLAnchorElement,
    ) {
      clickedDownloads.push(this.href);
    });
    const onComplete = vi.fn();

    const cancel = dispatchPacedDownloads(
      [
        { url: 'https://example.com/a.mp4', filename: 'a.mp4' },
        { url: 'https://example.com/b.mp4', filename: 'b.mp4' },
      ],
      { onComplete },
    );

    expect(clickedDownloads).toHaveLength(1);

    act(() => {
      vi.advanceTimersByTime(349);
    });
    expect(clickedDownloads).toHaveLength(1);

    act(() => {
      vi.advanceTimersByTime(1);
    });
    expect(clickedDownloads).toHaveLength(2);
    expect(onComplete).toHaveBeenCalledWith(2);

    // Cancelling stops queued items before they fire.
    clickedDownloads.length = 0;
    const cancelPending = dispatchPacedDownloads([
      { url: 'https://example.com/c.mp4', filename: 'c.mp4' },
      { url: 'https://example.com/d.mp4', filename: 'd.mp4' },
    ]);
    expect(clickedDownloads).toHaveLength(1);
    cancelPending();
    act(() => {
      vi.advanceTimersByTime(500);
    });
    expect(clickedDownloads).toHaveLength(1);
    cancel();
  });
});

describe('attachDesktopClickDisambiguator', () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it('toggles fullscreen on double-click without invoking play/pause and debounces single-click', () => {
    vi.useFakeTimers();

    const video = document.createElement('video');
    const artplayerBubbleSpy = vi.fn();
    video.addEventListener('click', artplayerBubbleSpy);

    const togglePlay = vi.fn();
    const toggleFullscreen = vi.fn();
    const detach = attachDesktopClickDisambiguator(video, {
      togglePlay,
      toggleFullscreen,
    });

    // Double-click within the debounce window enters/exits fullscreen cleanly without pausing.
    fireEvent.click(video);
    act(() => {
      vi.advanceTimersByTime(DESKTOP_DOUBLE_CLICK_DELAY_MS - 40);
    });
    fireEvent.click(video);
    act(() => {
      vi.advanceTimersByTime(DESKTOP_DOUBLE_CLICK_DELAY_MS + 50);
    });

    expect(toggleFullscreen).toHaveBeenCalledTimes(1);
    expect(togglePlay).not.toHaveBeenCalled();
    expect(artplayerBubbleSpy).not.toHaveBeenCalled();

    // Single click waits for the debounce window then toggles playback once.
    fireEvent.click(video);
    act(() => {
      vi.advanceTimersByTime(DESKTOP_DOUBLE_CLICK_DELAY_MS - 1);
    });
    expect(togglePlay).not.toHaveBeenCalled();

    act(() => {
      vi.advanceTimersByTime(1);
    });
    expect(togglePlay).toHaveBeenCalledTimes(1);
    expect(toggleFullscreen).toHaveBeenCalledTimes(1);

    detach();
  });

  it('dismisses open transient menus without toggling playback and cleans up pending timers on detach', () => {
    vi.useFakeTimers();

    const video = document.createElement('video');
    const togglePlay = vi.fn();
    const toggleFullscreen = vi.fn();
    let menuOpen = true;

    const detach = attachDesktopClickDisambiguator(video, {
      togglePlay,
      toggleFullscreen,
      dismissTransientMenus: () => {
        if (!menuOpen) {
          return false;
        }
        menuOpen = false;
        return true;
      },
    });

    // Click while menu is open only closes the menu.
    fireEvent.click(video);
    act(() => {
      vi.advanceTimersByTime(DESKTOP_DOUBLE_CLICK_DELAY_MS + 50);
    });
    expect(menuOpen).toBe(false);
    expect(togglePlay).not.toHaveBeenCalled();

    // Detaching cancels any in-flight click timer so destroyed players never fire.
    fireEvent.click(video);
    detach();
    act(() => {
      vi.advanceTimersByTime(DESKTOP_DOUBLE_CLICK_DELAY_MS + 50);
    });
    expect(togglePlay).not.toHaveBeenCalled();
  });
});

describe('CinemaPlayer', () => {
  beforeEach(() => {
    window.localStorage.clear();
    usePreferencesStore.getState().hydrate();
    useSavedVideosStore.getState().hydrate();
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

    const alertOverlay = screen.getByRole('alert');
    await user.click(within(alertOverlay).getByRole('button', { name: '重试' }));
    expect(onRetry).toHaveBeenCalledTimes(1);

    await user.click(within(alertOverlay).getByRole('button', { name: '下一条' }));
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

  it('mounts 原画 / 标清 quality control and 自动连播 setting inside Artplayer only when applicable', () => {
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

    // No external quality/autoplay pills or redundant filename chip cluttering the page.
    expect(screen.queryByRole('button', { name: '原画' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: '标清' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: '自动连播' })).not.toBeInTheDocument();
    expect(screen.queryByText(/\.mp4$/)).not.toBeInTheDocument();

    const firstOption = harness.instances[0]!.option;
    const qualityControl = firstOption.controls?.find((c) => c.name === 'quality');
    expect(qualityControl).toBeDefined();
    expect(qualityControl?.selector?.map((s) => s.html)).toEqual(['原画', '标清']);

    const autoPlaySetting = firstOption.settings?.find((s) => s.html === '自动播放');
    expect(autoPlaySetting).toBeDefined();
    expect(autoPlaySetting?.switch).toBe(true);

    const autoPlayNextSetting = firstOption.settings?.find((s) => s.html === '自动连播');
    expect(autoPlayNextSetting).toBeDefined();

    // Selecting `标清` via the in-player control switches stream URL cleanly.
    const sdSelector = qualityControl!.selector![1]!;
    act(() => {
      qualityControl!.onSelect?.call(
        {} as never,
        sdSelector,
        document.createElement('div'),
        new Event('click'),
      );
    });
    expect(harness.instances[0]!.switchedUrls).toEqual([
      `/media/video?url=${encodeURIComponent(HD_CONTENT.standardVideoUrl!)}`,
    ]);

    // Switching to single-quality content removes the in-player quality control.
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

    expect(
      harness.instances[1]!.option.controls?.find((c) => c.name === 'quality'),
    ).toBeUndefined();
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

  it('guards saved playbackRate against pre-metadata browser resets and persists user changes', () => {
    const harness = createFakePlayerHarness();
    usePreferencesStore.getState().update({ playbackRate: 1.5 });

    render(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-24"
        content={HD_CONTENT}
        createPlayer={harness.factory}
      />,
    );

    const playerRecord = harness.instances[0]!;
    // Simulate a browser resetting playbackRate to 1x during initialization before loadedmetadata.
    act(() => {
      playerRecord.setPlaybackRate(1);
      playerRecord.emit('video:ratechange');
    });
    expect(usePreferencesStore.getState().playbackRate).toBe(1.5);

    // Once metadata loads, saved 1.5x speed is re-applied without clobbering.
    act(() => {
      playerRecord.emit('video:loadedmetadata');
    });
    expect(usePreferencesStore.getState().playbackRate).toBe(1.5);

    // Programmatic ratechange echo matching the saved 1.5x rate is absorbed cleanly.
    const updateSpy = vi.spyOn(usePreferencesStore.getState(), 'update');
    act(() => {
      playerRecord.emit('video:ratechange');
    });
    expect(updateSpy).not.toHaveBeenCalled();

    // Real user rate change after metadata loads persists to store.
    act(() => {
      playerRecord.setPlaybackRate(2);
      playerRecord.emit('video:ratechange');
    });
    expect(usePreferencesStore.getState().playbackRate).toBe(2);
  });

  it('preserves persisted playbackRate across quality switch resets before loadedmetadata', () => {
    const harness = createFakePlayerHarness();
    usePreferencesStore.getState().update({ playbackRate: 1.5 });

    render(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-24"
        content={HD_CONTENT}
        createPlayer={harness.factory}
      />,
    );

    const playerRecord = harness.instances[0]!;
    act(() => {
      playerRecord.emit('video:loadedmetadata');
    });
    expect(playerRecord.playbackRate).toBe(1.5);

    const qualityControl = playerRecord.option.controls!.find(
      (c) => c.name === 'quality',
    )!;
    act(() => {
      qualityControl.onSelect?.call(
        {} as never,
        qualityControl.selector![1]!,
        document.createElement('div'),
        new Event('click'),
      );
    });

    // Simulate the browser resetting rate to 1x during stream swap before new metadata arrives.
    act(() => {
      playerRecord.setPlaybackRate(1);
      playerRecord.emit('video:ratechange');
    });
    expect(usePreferencesStore.getState().playbackRate).toBe(1.5);

    // Once the swapped stream loads metadata, 1.5x is re-applied without overwriting storage.
    act(() => {
      playerRecord.emit('video:loadedmetadata');
    });
    expect(playerRecord.playbackRate).toBe(1.5);
    expect(usePreferencesStore.getState().playbackRate).toBe(1.5);
  });

  it('remounts the SD stream when retrying in 标清 and resets to HD on episode switch', async () => {
    const user = userEvent.setup();
    const harness = createFakePlayerHarness();
    const expectedHdUrl = `/media/video?url=${encodeURIComponent(HD_CONTENT.videoUrl!)}`;
    const expectedSdUrl = `/media/video?url=${encodeURIComponent(HD_CONTENT.standardVideoUrl!)}`;
    const nextEpisode: ProgrammeContent = {
      ...HD_CONTENT,
      id: 'c-hd-2',
      title: '第二条双画质节目',
      videoUrl: 'https://fscgc.scgchc.com/NewsMedia/hd-2.mp4',
      standardVideoUrl: 'https://fscgc.scgchc.com/NewsMedia/sd-2.mp4',
    };
    const expectedNextHdUrl = `/media/video?url=${encodeURIComponent(nextEpisode.videoUrl!)}`;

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

    expect(harness.instances[0]!.option.url).toBe(expectedHdUrl);

    const qualityControl = harness.instances[0]!.option.controls!.find(
      (c) => c.name === 'quality',
    )!;
    act(() => {
      qualityControl.onSelect?.call(
        {} as never,
        qualityControl.selector![1]!,
        document.createElement('div'),
        new Event('click'),
      );
    });

    act(() => {
      fireEvent.error(harness.instances[0]!.video);
    });
    expect(screen.getByRole('alert')).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: '重试' }));
    expect(harness.instances).toHaveLength(2);
    expect(harness.instances[1]!.option.url).toBe(expectedSdUrl);
    expect(
      harness.instances[1]!.option.controls?.find((c) => c.name === 'quality')
        ?.html,
    ).toBe('标清');

    rerender(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-24"
        content={nextEpisode}
        createPlayer={harness.factory}
      />,
    );
    expect(harness.instances).toHaveLength(3);
    expect(harness.instances[2]!.option.url).toBe(expectedNextHdUrl);
    expect(
      harness.instances[2]!.option.controls?.find((c) => c.name === 'quality')
        ?.html,
    ).toBe('原画');
  });

  it('toggles video bookmark in the toolbar and disables bookmarking for unplayable or unresolved editions', async () => {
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

    const bookmarkBtn = screen.getByRole('button', { name: '收藏' });
    expect(bookmarkBtn).toHaveAttribute('aria-pressed', 'false');
    expect(bookmarkBtn).not.toBeDisabled();

    await user.click(bookmarkBtn);
    expect(useSavedVideosStore.getState().has(HD_CONTENT.id)).toBe(true);
    expect(screen.getByRole('button', { name: '已收藏' })).toHaveAttribute(
      'aria-pressed',
      'true',
    );

    await user.click(screen.getByRole('button', { name: '已收藏' }));
    expect(useSavedVideosStore.getState().has(HD_CONTENT.id)).toBe(false);
    expect(screen.getByRole('button', { name: '收藏' })).toHaveAttribute(
      'aria-pressed',
      'false',
    );

    // Unplayable video cannot be bookmarked.
    rerender(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2017-07-01"
        content={UNPLAYABLE_CONTENT}
        createPlayer={harness.factory}
      />,
    );
    expect(screen.getByRole('button', { name: '收藏' })).toBeDisabled();

    // Missing resolved dateId disables bookmarking so broken routes are never saved.
    rerender(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId=""
        broadcastDate="2026-12-24"
        content={HD_CONTENT}
        createPlayer={harness.factory}
      />,
    );
    expect(screen.getByRole('button', { name: '收藏' })).toBeDisabled();
  });

  it('respects persisted autoPlay preference and still auto-plays when advancing via autoPlayNext', () => {
    const harness = createFakePlayerHarness();
    usePreferencesStore.getState().update({ autoPlay: false, autoPlayNext: true });

    const { rerender } = render(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-24"
        content={HD_CONTENT}
        hasNext
        onNext={vi.fn()}
        createPlayer={harness.factory}
      />,
    );

    const first = harness.instances[0]!;
    expect(first.option.autoplay).toBe(false);
    act(() => {
      first.emit('video:loadedmetadata');
    });
    expect(first.play).not.toHaveBeenCalled();

    // Toggling `自动播放` inside Artplayer settings updates preferences store.
    const autoPlaySetting = first.option.settings!.find((s) => s.html === '自动播放')!;
    const toggled = autoPlaySetting.onSwitch?.call(
      {} as never,
      autoPlaySetting as never,
      document.createElement('div'),
      new Event('click'),
    );
    expect(toggled).toBe(true);
    expect(usePreferencesStore.getState().autoPlay).toBe(true);

    // Turn autoPlay back off, then simulate episode end triggering autoPlayNext.
    usePreferencesStore.getState().update({ autoPlay: false });
    act(() => {
      first.emit('video:ended');
    });

    rerender(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-24"
        content={SINGLE_QUALITY_CONTENT}
        hasNext={false}
        createPlayer={harness.factory}
      />,
    );

    const nextInstance = harness.instances[1]!;
    expect(nextInstance.option.autoplay).toBe(true);
    act(() => {
      nextInstance.emit('video:loadedmetadata');
    });
    expect(nextInstance.play).toHaveBeenCalledTimes(1);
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

  it('suppresses / search shortcut when searchEnabled is false (modal/drawer open)', () => {
    const handlers = {
      onFocusSearch: vi.fn(),
      onTogglePlay: vi.fn(),
    };

    render(
      <ShortcutHarness
        handlers={handlers}
        mediaEnabled={false}
        searchEnabled={false}
      />,
    );

    fireEvent.keyDown(document.body, { key: '/' });
    fireEvent.keyDown(document.body, { key: ' ', code: 'Space' });

    expect(handlers.onFocusSearch).not.toHaveBeenCalled();
    expect(handlers.onTogglePlay).not.toHaveBeenCalled();
  });
});

describe('WatchView refresh bypass lifecycle', () => {
  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
  });

  it('consumes initialRefresh once and resets cache bypass for subsequent date switches', async () => {
    const user = userEvent.setup();
    const datesRefreshFlags: Array<boolean | undefined> = [];
    const contentsRefreshFlags: Array<{ dateId: string; refresh: boolean | undefined }> = [];
    const onInitialRefreshConsumed = vi.fn();

    vi.spyOn(programmeApi, 'getDates').mockImplementation(async (_programmeId, opts) => {
      datesRefreshFlags.push(opts?.refresh);
      return [
        { id: 'd1', date: '2026-12-24' },
        { id: 'd2', date: '2026-12-23' },
      ];
    });
    vi.spyOn(programmeApi, 'getContents').mockImplementation(
      async (_programmeId, dateId, opts) => {
        contentsRefreshFlags.push({ dateId, refresh: opts?.refresh });
        return [
          {
            ...UNPLAYABLE_CONTENT,
            id: `c-${dateId}`,
            title: `期次 ${dateId} 节目`,
          },
        ];
      },
    );

    const queryClient = new QueryClient({
      defaultOptions: { queries: { retry: false } },
    });
    const playerRef = createRef<CinemaPlayerHandle | null>();

    const { rerender } = render(
      <QueryClientProvider client={queryClient}>
        <WatchView
          programme={{ id: '1', name: '四川新闻联播', coverUrl: null }}
          programmeId="1"
          dateId="d1"
          dateFallback={null}
          videoId={null}
          playerRef={playerRef}
          initialRefresh
          onInitialRefreshConsumed={onInitialRefreshConsumed}
          onGoHome={vi.fn()}
          onUpdateWatch={vi.fn()}
          batchMode={false}
          onBatchModeChange={vi.fn()}
          selectedIds={new Set()}
          onSelectedIdsChange={vi.fn()}
        />
      </QueryClientProvider>,
    );

    await waitFor(() => {
      expect(contentsRefreshFlags).toHaveLength(1);
    });
    expect(datesRefreshFlags).toEqual([true]);
    expect(contentsRefreshFlags[0]).toEqual({ dateId: 'd1', refresh: true });
    expect(onInitialRefreshConsumed).toHaveBeenCalledTimes(1);

    // Switching to another date must NOT reuse `refresh: true`.
    rerender(
      <QueryClientProvider client={queryClient}>
        <WatchView
          programme={{ id: '1', name: '四川新闻联播', coverUrl: null }}
          programmeId="1"
          dateId="d2"
          dateFallback={null}
          videoId={null}
          playerRef={playerRef}
          initialRefresh={false}
          onInitialRefreshConsumed={onInitialRefreshConsumed}
          onGoHome={vi.fn()}
          onUpdateWatch={vi.fn()}
          batchMode={false}
          onBatchModeChange={vi.fn()}
          selectedIds={new Set()}
          onSelectedIdsChange={vi.fn()}
        />
      </QueryClientProvider>,
    );

    await waitFor(() => {
      expect(contentsRefreshFlags).toHaveLength(2);
    });
    expect(contentsRefreshFlags[1]).toEqual({ dateId: 'd2', refresh: false });

    // Manual refresh button triggers one-shot `refresh: true` for both queries
    // without duplicating archive date entries in TanStack Query's cache.
    await user.click(screen.getByRole('button', { name: '刷新节目数据' }));
    await waitFor(() => {
      expect(datesRefreshFlags).toHaveLength(2);
      expect(contentsRefreshFlags).toHaveLength(3);
    });
    expect(datesRefreshFlags[1]).toBe(true);
    expect(contentsRefreshFlags[2]).toEqual({ dateId: 'd2', refresh: true });
    expect(queryClient.getQueriesData({ queryKey: ['dates'] })).toHaveLength(1);

    // Switching back to a previously uncached dateId uses normal cache (`refresh: false`).
    rerender(
      <QueryClientProvider client={queryClient}>
        <WatchView
          programme={{ id: '1', name: '四川新闻联播', coverUrl: null }}
          programmeId="1"
          dateId="d1"
          dateFallback={null}
          videoId={null}
          playerRef={playerRef}
          initialRefresh={false}
          onInitialRefreshConsumed={onInitialRefreshConsumed}
          onGoHome={vi.fn()}
          onUpdateWatch={vi.fn()}
          batchMode={false}
          onBatchModeChange={vi.fn()}
          selectedIds={new Set()}
          onSelectedIdsChange={vi.fn()}
        />
      </QueryClientProvider>,
    );

    await waitFor(() => {
      expect(contentsRefreshFlags).toHaveLength(4);
    });
    expect(contentsRefreshFlags[3]).toEqual({ dateId: 'd1', refresh: false });
  });
});
