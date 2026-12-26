import { create } from 'zustand';

/** Mutually exclusive global overlays managed by `RootLayout`. */
export type ActiveOverlay = 'search' | 'saved' | 'history' | null;

/**
 * Ephemeral UI store coordinating global overlays (`QuickJumpDialog`,
 * `SavedVideosDrawer`, `WatchHistoryDrawer`) without prop-drilling callbacks
 * through `AppHeader` or route pages.
 */
export interface OverlayState {
  activeOverlay: ActiveOverlay;
  /** Tracks whether `QuickJumpDialog` has been opened at least once for lazy mounting. */
  searchMounted: boolean;
  /** Tracks whether `SavedVideosDrawer` has been opened at least once for lazy mounting. */
  savedMounted: boolean;
  /** Tracks whether `WatchHistoryDrawer` has been opened at least once for lazy mounting. */
  historyMounted: boolean;
  open: (overlay: Exclude<ActiveOverlay, null>) => void;
  close: () => void;
  toggle: (overlay: Exclude<ActiveOverlay, null>) => void;
  reset: () => void;
}

const INITIAL_OVERLAY_STATE = {
  activeOverlay: null as ActiveOverlay,
  searchMounted: false,
  savedMounted: false,
  historyMounted: false,
};

export const useOverlayStore = create<OverlayState>()((set, get) => ({
  ...INITIAL_OVERLAY_STATE,

  open: (overlay) => {
    set((state) => ({
      activeOverlay: overlay,
      searchMounted: state.searchMounted || overlay === 'search',
      savedMounted: state.savedMounted || overlay === 'saved',
      historyMounted: state.historyMounted || overlay === 'history',
    }));
  },

  close: () => {
    set({ activeOverlay: null });
  },

  toggle: (overlay) => {
    const isCurrentlyOpen = get().activeOverlay === overlay;

    set((state) => ({
      activeOverlay: isCurrentlyOpen ? null : overlay,
      searchMounted: state.searchMounted || overlay === 'search',
      savedMounted: state.savedMounted || overlay === 'saved',
      historyMounted: state.historyMounted || overlay === 'history',
    }));
  },

  reset: () => {
    set({ ...INITIAL_OVERLAY_STATE });
  },
}));
