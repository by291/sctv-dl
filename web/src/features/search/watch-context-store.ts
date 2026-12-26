import { create } from 'zustand';

import type { ActiveWatchContext } from './quick-jump-engine.js';

/**
 * Ephemeral Zustand store holding the currently open `WatchView` edition and
 * clip list.
 *
 * Storing live watch context outside `AppShell` React state prevents clip
 * switches and edition loads from re-rendering the entire root shell, while
 * allowing an open `QuickJumpDialog` to subscribe on demand.
 */
export interface WatchContextState {
  context: ActiveWatchContext | null;
  setContext: (context: ActiveWatchContext | null) => void;
}

export const useWatchContextStore = create<WatchContextState>()((set) => ({
  context: null,
  setContext: (context) => set({ context }),
}));
