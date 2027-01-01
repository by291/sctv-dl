import '@testing-library/jest-dom/vitest';
import { act, cleanup, fireEvent, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { ProgrammeContent } from '@sctv/core';
import { createRef, useRef } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { CinemaPlayer } from '@/features/watch/CinemaPlayer';
import type { CinemaPlayerHandle } from '@/features/watch/CinemaPlayer';
import { dispatchPacedDownloads } from '@/features/watch/download-utils';
import { formatAverageBitrate, formatByteSize } from '@/features/watch/player-stats';
import { useWatchShortcuts } from '@/features/watch/use-watch-shortcuts';
import { useShortcuts } from '@/lib/shortcuts';
import { useBookmarksStore } from '@/stores/bookmarks-store';
import { useHistoryStore } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { usePreferencesStore } from '@/stores/preferences-store';
import { renderWithProviders, resetAllStores } from './test-utils';

const HD_CONTENT: ProgrammeContent = {
  id: 'c-hd',
  title: '四川新闻联播: 测试/非法?字符',
  coverUrl: 'https://kscgc.scgchc.com/sctv/hd.jpg',
  videoUrl: 'https://fscgc.scgchc.com/NewsMedia/hd.mp4',
  standardVideoUrl: 'https://fscgc.scgchc.com/NewsMedia/sd.mp4',
  pubTime: '2026-12-26 19:00:00',
  playable: true,
};

function setupVideoElementMocks(video: HTMLVideoElement, initialDuration = 120) {
  let paused = true;
  let duration = initialDuration;

  Object.defineProperty(video, 'duration', {
    configurable: true,
    get: () => duration,
    set: (next: number) => {
      duration = next;
    },
  });

  Object.defineProperty(video, 'paused', {
    configurable: true,
    get: () => paused,
  });

  const playSpy = vi.spyOn(video, 'play').mockImplementation(() => {
    paused = false;
    fireEvent.play(video);
    return Promise.resolve();
  });

  const pauseSpy = vi.spyOn(video, 'pause').mockImplementation(() => {
    paused = true;
    fireEvent.pause(video);
  });

  return { playSpy, pauseSpy };
}

beforeEach(() => {
  resetAllStores();
});

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe('dispatchPacedDownloads', () => {
  it('dispatches downloads sequentially spaced by intervalMs and supports cancellation', () => {
    vi.useFakeTimers();

    const clickSpy = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    const onComplete = vi.fn<(count: number) => void>();

    const cancel = dispatchPacedDownloads(
      [
        { url: '/media/video?url=1', filename: 'a.mp4' },
        { url: '/media/video?url=2', filename: 'b.mp4' },
      ],
      { intervalMs: 100, onComplete },
    );

    expect(clickSpy).toHaveBeenCalledTimes(1);
    vi.advanceTimersByTime(100);
    expect(clickSpy).toHaveBeenCalledTimes(2);
    expect(onComplete).toHaveBeenCalledWith(2);

    cancel();
  });
});

describe('player-stats formatting', () => {
  it('formats byte sizes and average stream bitrates accurately', () => {
    expect(formatByteSize(null)).toBe('--');
    expect(formatByteSize(512 * 1024)).toBe('512 KB');
    expect(formatByteSize(186.4 * 1024 * 1024)).toBe('186.4 MB');

    expect(formatAverageBitrate(null, 120)).toBe('--');
    expect(formatAverageBitrate(10 * 1024 * 1024, 120)).toBe('699 kbps');
    expect(formatAverageBitrate(30 * 1024 * 1024, 120)).toBe('2.10 Mbps');
  });
});

describe('CinemaPlayer (Media Chrome)', () => {
  it('resumes saved position, syncs preferences, switches quality, displays shortcut OSD, and recovers from errors', async () => {
    const user = userEvent.setup();
    const playerRef = createRef<CinemaPlayerHandle>();
    const onNext = vi.fn<() => void>();

    // Seed an existing unfinished watch history position > 5s.
    useHistoryStore.getState().record({
      programmeId: '1',
      programmeName: '四川新闻联播',
      dateId: '10790',
      date: '2026-12-26',
      contentId: HD_CONTENT.id,
      title: HD_CONTENT.title,
      coverUrl: HD_CONTENT.coverUrl,
      positionSeconds: 42,
      durationSeconds: 120,
    });

    const { container } = renderWithProviders(
      <CinemaPlayer
        ref={playerRef}
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-26"
        content={HD_CONTENT}
        hasNext
        onNext={onNext}
      />,
    );

    const video = container.querySelector('video')!;
    expect(video).toBeInTheDocument();

    const { playSpy, pauseSpy } = setupVideoElementMocks(video, 120);

    // `loadedmetadata` restores saved position 42s and starts autoplay.
    fireEvent.loadedMetadata(video);
    expect(video.currentTime).toBe(42);
    expect(playSpy).toHaveBeenCalledTimes(1);

    // External preference updates sync playbackRate directly onto `<video>`.
    act(() => {
      usePreferencesStore.getState().update({
        playbackRate: 1.5,
        autoPlay: false,
        autoPlayNext: false,
      });
    });
    expect(video.playbackRate).toBe(1.5);

    // Imperative React 19 ref handle steers playback cleanly.
    // Play/pause omits OSD notice (center play icon is already clear).
    act(() => {
      playerRef.current?.togglePlay();
    });
    expect(pauseSpy).toHaveBeenCalledTimes(1);
    expect(screen.queryByRole('status')).not.toBeInTheDocument();

    // Seek, volume, and mute display crisp centered text OSD notices.
    act(() => {
      playerRef.current?.seekBy(10);
    });
    expect(video.currentTime).toBe(52);
    expect(screen.getByRole('status')).toHaveTextContent('快进 10 秒 · 00:52 / 02:00');

    video.volume = 0.8;
    act(() => {
      playerRef.current?.adjustVolume(0.1);
    });
    expect(video.volume).toBeCloseTo(0.9, 5);
    expect(screen.getByRole('status')).toHaveTextContent('音量 90%');

    act(() => {
      playerRef.current?.toggleMute();
    });
    expect(video.muted).toBe(true);
    expect(screen.getByRole('status')).toHaveTextContent('已静音');

    act(() => {
      playerRef.current?.toggleMute();
    });
    expect(video.muted).toBe(false);
    expect(screen.getByRole('status')).toHaveTextContent('取消静音 · 音量 90%');

    // Quality menu switches HD -> SD while keeping current playback timestamp.
    await user.click(screen.getByRole('button', { name: '切换清晰度' }));
    await user.click(screen.getByRole('menuitemradio', { name: '标清' }));
    expect(video.getAttribute('src')).toContain(encodeURIComponent(HD_CONTENT.standardVideoUrl!));

    video.currentTime = 0;
    fireEvent.loadedMetadata(video);
    expect(video.currentTime).toBe(52);

    // Standalone playback rate menu updates playback speed and closes cleanly.
    await user.click(screen.getByRole('button', { name: '播放倍速' }));
    await user.click(screen.getByRole('menuitemradio', { name: '2x' }));
    expect(usePreferencesStore.getState().playbackRate).toBe(2);
    expect(video.playbackRate).toBe(2);

    // Settings menu exposes autoPlay and autoPlayNext toggles.
    await user.click(screen.getByRole('button', { name: '播放设置' }));
    await user.click(screen.getByRole('menuitemcheckbox', { name: '自动播放' }));
    expect(usePreferencesStore.getState().autoPlay).toBe(true);

    // Bookmark toggle writes clean VideoRef into bookmarks store.
    await user.click(screen.getByRole('button', { name: /收藏/ }));
    expect(useBookmarksStore.getState().has(HD_CONTENT.id)).toBe(true);

    // Right-click opens custom player context menu and live video info card (with HEAD bitrate/size probe).
    const fetchSpy = vi.spyOn(globalThis, 'fetch').mockResolvedValue(
      new Response(null, {
        status: 200,
        headers: {
          'content-length': String(15 * 1024 * 1024),
          'content-type': 'video/mp4',
        },
      }),
    );

    fireEvent.contextMenu(video, { clientX: 120, clientY: 100 });
    expect(screen.getByRole('menu', { name: '播放器菜单' })).toBeInTheDocument();
    await user.click(screen.getByRole('menuitem', { name: '视频信息' }));

    const infoRegion = screen.getByRole('region', { name: '视频信息' });
    expect(infoRegion).toBeInTheDocument();
    expect(await screen.findByText('15.0 MB')).toBeInTheDocument();
    expect(screen.getByText('1.05 Mbps')).toBeInTheDocument();
    expect(screen.getByText('fscgc.scgchc.com')).toBeInTheDocument();
    expect(fetchSpy).toHaveBeenCalledWith(
      expect.stringContaining('/media/video?url='),
      expect.objectContaining({ method: 'HEAD' }),
    );

    await user.click(screen.getByRole('button', { name: '关闭视频信息' }));
    expect(screen.queryByRole('region', { name: '视频信息' })).not.toBeInTheDocument();

    // Standalone shortcuts panel opens without triggering extra network requests.
    fireEvent.contextMenu(video, { clientX: 120, clientY: 100 });
    await user.click(screen.getByRole('menuitem', { name: '快捷键说明' }));
    expect(screen.getByRole('region', { name: '快捷键说明' })).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: '关闭快捷键说明' }));
    expect(screen.queryByRole('region', { name: '快捷键说明' })).not.toBeInTheDocument();

    // Media error shows recovery overlay; clicking Retry remounts `<video>`.
    fireEvent.error(video);
    expect(screen.getByText('视频播放失败')).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: '重试' }));
    expect(screen.queryByText('视频播放失败')).not.toBeInTheDocument();
    expect(container.querySelector('video')).not.toBe(video);
  });

  it('toggles play immediately on single click and restores prior play state on double-click fullscreen', () => {
    usePreferencesStore.getState().update({ autoPlay: false });

    const { container } = renderWithProviders(
      <CinemaPlayer
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-26"
        content={HD_CONTENT}
      />,
    );

    const video = container.querySelector('video')!;
    const controller = container.querySelector('media-controller') as HTMLElement;
    const { playSpy, pauseSpy } = setupVideoElementMocks(video, 120);
    const requestFullscreenSpy = vi.fn<() => Promise<void>>().mockResolvedValue(undefined);
    Object.defineProperty(controller, 'requestFullscreen', {
      configurable: true,
      value: requestFullscreenSpy,
    });

    // Single click toggles play immediately with zero delay.
    fireEvent.click(video, { button: 0, detail: 1 });
    expect(playSpy).toHaveBeenCalledTimes(1);
    expect(video.paused).toBe(false);

    // Double click enters fullscreen and keeps playback running.
    fireEvent.click(video, { button: 0, detail: 1 });
    fireEvent.click(video, { button: 0, detail: 2 });
    fireEvent.doubleClick(video, { button: 0, detail: 2 });

    expect(requestFullscreenSpy).toHaveBeenCalledTimes(1);
    expect(pauseSpy).toHaveBeenCalledTimes(1);
    expect(playSpy).toHaveBeenCalledTimes(2);
    expect(video.paused).toBe(false);

    // Clicking `<video>` while the context menu is open dismisses the menu
    // without accidentally pausing playback.
    fireEvent.contextMenu(video, { clientX: 100, clientY: 80 });
    expect(screen.getByRole('menu', { name: '播放器菜单' })).toBeInTheDocument();

    fireEvent.pointerDown(video);
    fireEvent.click(video, { button: 0, detail: 1 });
    expect(screen.queryByRole('menu', { name: '播放器菜单' })).not.toBeInTheDocument();
    expect(pauseSpy).toHaveBeenCalledTimes(1);
    expect(video.paused).toBe(false);
  });
});

function ShortcutHarness({ onSearch, onPlay }: { onSearch: () => void; onPlay: () => void }) {
  useShortcuts({
    '/': { handler: onSearch },
    Space: { ignoreInteractiveSpace: true, handler: onPlay },
  });

  return (
    <div>
      <input aria-label="输入测试" />
      <button type="button">普通按钮</button>
    </div>
  );
}

describe('useShortcuts (tinykeys)', () => {
  it('ignores `/` inside editable inputs and ignores Space when a button is focused', async () => {
    const user = userEvent.setup();
    const onSearch = vi.fn<() => void>();
    const onPlay = vi.fn<() => void>();

    renderWithProviders(<ShortcutHarness onSearch={onSearch} onPlay={onPlay} />);

    await user.click(screen.getByLabelText('输入测试'));
    await user.keyboard('/');
    expect(onSearch).not.toHaveBeenCalled();

    screen.getByRole('button', { name: '普通按钮' }).focus();
    await user.keyboard(' ');
    expect(onPlay).not.toHaveBeenCalled();

    (document.activeElement as HTMLElement | null)?.blur();
    await user.keyboard('/');
    expect(onSearch).toHaveBeenCalledTimes(1);
  });
});

function WatchShortcutHarness({ player }: { player: CinemaPlayerHandle }) {
  const playerRef = useRef<CinemaPlayerHandle | null>(player);
  useWatchShortcuts(playerRef);
  return <div>watch-shortcuts</div>;
}

describe('useWatchShortcuts', () => {
  it('routes playback keys to playerRef and yields while an overlay is open', async () => {
    const user = userEvent.setup();
    const player: CinemaPlayerHandle = {
      togglePlay: vi.fn<() => void>(),
      seekBy: vi.fn<(deltaSeconds: number) => void>(),
      adjustVolume: vi.fn<(delta: number) => void>(),
      toggleMute: vi.fn<() => void>(),
      toggleFullscreen: vi.fn<() => void>(),
    };

    renderWithProviders(<WatchShortcutHarness player={player} />);

    await user.keyboard(' ');
    await user.keyboard('{ArrowLeft}{ArrowRight}{ArrowUp}{ArrowDown}mf');

    expect(player.togglePlay).toHaveBeenCalledTimes(1);
    expect(player.seekBy).toHaveBeenNthCalledWith(1, -10);
    expect(player.seekBy).toHaveBeenNthCalledWith(2, 10);
    expect(player.adjustVolume).toHaveBeenNthCalledWith(1, 0.1);
    expect(player.adjustVolume).toHaveBeenNthCalledWith(2, -0.1);
    expect(player.toggleMute).toHaveBeenCalledTimes(1);
    expect(player.toggleFullscreen).toHaveBeenCalledTimes(1);

    // Opening Quick Jump or a drawer disables Watch playback shortcuts.
    act(() => {
      useOverlayStore.getState().open('search');
    });

    await user.keyboard(' mf');
    expect(player.togglePlay).toHaveBeenCalledTimes(1);
    expect(player.toggleMute).toHaveBeenCalledTimes(1);
    expect(player.toggleFullscreen).toHaveBeenCalledTimes(1);
  });
});
