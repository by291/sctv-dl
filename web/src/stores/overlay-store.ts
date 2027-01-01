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
  open: (overlay: Exclude<ActiveOverlay, null>) => void;
  close: () => void;
  toggle: (overlay: Exclude<ActiveOverlay, null>) => void;
  reset: () => void;
}

export const useOverlayStore = create<OverlayState>()((set, get) => ({
  activeOverlay: null,

  open: (overlay) => {
    set({ activeOverlay: overlay });
  },

  close: () => {
    set({ activeOverlay: null });
  },

  toggle: (overlay) => {
    const isCurrentlyOpen = get().activeOverlay === overlay;
    set({ activeOverlay: isCurrentlyOpen ? null : overlay });
  },

  reset: () => {
    set({ activeOverlay: null });
  },
}));
