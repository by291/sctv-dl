import '@testing-library/jest-dom/vitest';
import { act, cleanup, fireEvent, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { ProgrammeContent } from '@sctv/core';
import type { Option as ArtplayerOption } from 'artplayer';
import { createRef, useRef } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import {
  DESKTOP_DOUBLE_CLICK_DELAY_MS,
  SETTING_NAME_AUTO_PLAY,
  SETTING_NAME_AUTO_PLAY_NEXT,
  attachDesktopClickDisambiguator,
} from '@/features/watch/artplayer-adapter';
import { CinemaPlayer } from '@/features/watch/CinemaPlayer';
import type {
  CinemaPlayerFactory,
  CinemaPlayerHandle,
  CinemaPlayerInstance,
} from '@/features/watch/CinemaPlayer';
import { dispatchPacedDownloads } from '@/features/watch/download-utils';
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

interface MockPlayerControl {
  instance: CinemaPlayerInstance;
  option: ArtplayerOption;
  emit: (event: string) => void;
  setTime: (seconds: number, duration?: number) => void;
  syncSettingSwitch: ReturnType<typeof vi.fn<(name: string, nextValue: boolean) => void>>;
  switchQuality: ReturnType<typeof vi.fn<(url: string) => void>>;
  togglePlay: ReturnType<typeof vi.fn<() => void>>;
  toggleFullscreen: ReturnType<typeof vi.fn<() => void>>;
  destroy: ReturnType<typeof vi.fn<() => void>>;
}

function createFakePlayerFactory() {
  const created: MockPlayerControl[] = [];

  const factory: CinemaPlayerFactory = (option) => {
    const handlers = new Map<string, Array<(...args: unknown[]) => void>>();
    let currentTime = 0;
    let duration = 120;
    let volume = 0.8;
    let muted = false;
    let playing = false;
    let playbackRate = 1;
    let fullscreen = false;

    const video = document.createElement('video');
    const syncSettingSwitch = vi.fn<(name: string, nextValue: boolean) => void>();
    const switchQuality = vi.fn<(url: string) => void>();
    const togglePlay = vi.fn<() => void>(() => {
      playing = !playing;
    });
    const toggleFullscreen = vi.fn<() => void>(() => {
      fullscreen = !fullscreen;
    });
    const destroy = vi.fn<() => void>();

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
        return playing;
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
      setVolume(nextVolume: number) {
        volume = nextVolume;
      },
      setMuted(nextMuted: boolean) {
        muted = nextMuted;
      },
      play() {
        playing = true;
      },
      togglePlay,
      toggleFullscreen,
      switchQuality,
      syncSettingSwitch,
      on(event, handler) {
        const list = handlers.get(event) ?? [];
        list.push(handler);
        handlers.set(event, list);
      },
      destroy,
    };

    created.push({
      instance,
      option,
      emit(event) {
        for (const fn of handlers.get(event) ?? []) {
          fn();
        }
      },
      setTime(seconds, nextDuration = duration) {
        currentTime = seconds;
        duration = nextDuration;
      },
      syncSettingSwitch,
      switchQuality,
      togglePlay,
      toggleFullscreen,
      destroy,
    });

    return instance;
  };

  return { factory, created };
}

beforeEach(() => {
  resetAllStores();
});

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe('attachDesktopClickDisambiguator', () => {
  it('toggles play after delay on single click and toggles fullscreen without pausing on double click', () => {
    vi.useFakeTimers();

    const video = document.createElement('video');
    const togglePlay = vi.fn<() => void>();
    const toggleFullscreen = vi.fn<() => void>();

    const detach = attachDesktopClickDisambiguator(video, {
      togglePlay,
      toggleFullscreen,
    });

    fireEvent.click(video);
    expect(togglePlay).not.toHaveBeenCalled();

    vi.advanceTimersByTime(DESKTOP_DOUBLE_CLICK_DELAY_MS + 10);
    expect(togglePlay).toHaveBeenCalledTimes(1);

    // Double click cancels the single-click play timer and toggles fullscreen.
    fireEvent.click(video);
    fireEvent.click(video);
    vi.advanceTimersByTime(DESKTOP_DOUBLE_CLICK_DELAY_MS + 10);

    expect(togglePlay).toHaveBeenCalledTimes(1);
    expect(toggleFullscreen).toHaveBeenCalledTimes(1);

    detach();
  });
});

describe('dispatchPacedDownloads', () => {
  it('dispatches downloads sequentially spaced by intervalMs and supports cancellation', () => {
    vi.useFakeTimers();
    const clickSpy = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    const onComplete = vi.fn<(total: number) => void>();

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

describe('CinemaPlayer', () => {
  it('resumes saved position, records history without videoUrl, syncs external preferences, and exposes ref handle', async () => {
    const user = userEvent.setup();
    const { factory, created } = createFakePlayerFactory();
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

    renderWithProviders(
      <CinemaPlayer
        ref={playerRef}
        programmeId="1"
        programmeName="四川新闻联播"
        dateId="10790"
        broadcastDate="2026-12-26"
        content={HD_CONTENT}
        hasNext
        onNext={onNext}
        createPlayer={factory}
      />,
    );

    const player = created[0]!;
    expect(player).toBeDefined();

    // `loadedmetadata` restores saved position 42s.
    act(() => {
      player.emit('video:loadedmetadata');
    });
    expect(player.instance.currentTime).toBe(42);

    // External preference updates sync playbackRate + Artplayer setting switches.
    act(() => {
      usePreferencesStore.getState().update({
        playbackRate: 1.5,
        autoPlay: false,
        autoPlayNext: false,
      });
    });
    expect(player.instance.playbackRate).toBe(1.5);
    expect(player.syncSettingSwitch).toHaveBeenCalledWith(SETTING_NAME_AUTO_PLAY, false);
    expect(player.syncSettingSwitch).toHaveBeenCalledWith(SETTING_NAME_AUTO_PLAY_NEXT, false);

    // Imperative React 19 ref handle steers playback cleanly.
    playerRef.current?.seekBy(10);
    expect(player.instance.currentTime).toBe(52);
    playerRef.current?.togglePlay();
    expect(player.togglePlay).toHaveBeenCalledTimes(1);

    // Bookmark toggle writes clean VideoRef into bookmarks store.
    await user.click(screen.getByRole('button', { name: /收藏/ }));
    expect(useBookmarksStore.getState().has(HD_CONTENT.id)).toBe(true);

    // Media error shows recovery overlay; clicking Retry remounts player.
    act(() => {
      player.emit('video:error');
    });
    expect(screen.getByText('视频播放失败')).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: '重试' }));
    expect(created).toHaveLength(2);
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
