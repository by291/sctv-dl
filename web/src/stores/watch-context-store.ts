import type { ProgrammeContent } from '@sctv/core';
import { create } from 'zustand';

/**
 * Active watch-page metadata exposed to Quick Jump so search prioritizes clips
 * in the currently open broadcast edition without lifting state into `App`.
 */
export interface ActiveWatchContext {
  programmeId: string;
  programmeName: string;
  dateId: string | null;
  broadcastDate: string | null;
  activeVideoId: string | null;
  contents: readonly ProgrammeContent[];
}

/**
 * Imperative control handle exposed by the active `CinemaPlayer` so global
 * keyboard shortcuts in `RootLayout` can control playback without prop-drilling.
 */
export interface WatchPlayerHandle {
  togglePlay: () => void;
  seekBy: (deltaSeconds: number) => void;
  adjustVolume: (delta: number) => void;
  toggleMute: () => void;
  toggleFullscreen: () => void;
}

export interface WatchContextState {
  context: ActiveWatchContext | null;
  playerHandle: WatchPlayerHandle | null;
  setContext: (context: ActiveWatchContext | null) => void;
  setPlayerHandle: (handle: WatchPlayerHandle | null) => void;
}

/**
 * Ephemeral Zustand store bridging `WatchPage` with `QuickJumpDialog` and
 * `RootLayout` global media shortcuts.
 */
export const useWatchContextStore = create<WatchContextState>()((set) => ({
  context: null,
  playerHandle: null,
  setContext: (context) => set({ context }),
  setPlayerHandle: (playerHandle) => set({ playerHandle }),
}));
