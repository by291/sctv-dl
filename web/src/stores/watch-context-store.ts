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

export interface WatchContextState {
  context: ActiveWatchContext | null;
  setContext: (context: ActiveWatchContext | null) => void;
}

/**
 * Ephemeral Zustand store bridging `WatchPage` broadcast metadata with
 * `QuickJumpDialog` so search prioritizes clips in the active edition.
 */
export const useWatchContextStore = create<WatchContextState>()((set) => ({
  context: null,
  setContext: (context) => set({ context }),
}));
