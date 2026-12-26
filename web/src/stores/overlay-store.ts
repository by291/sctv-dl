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
  open: (overlay: Exclude<ActiveOverlay, null>) => void;
  close: () => void;
  toggle: (overlay: Exclude<ActiveOverlay, null>) => void;
}

export const useOverlayStore = create<OverlayState>()((set, get) => ({
  activeOverlay: null,
  searchMounted: false,

  open: (overlay) => {
    set((state) => ({
      activeOverlay: overlay,
      searchMounted: state.searchMounted || overlay === 'search',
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
    }));
  },
}));
