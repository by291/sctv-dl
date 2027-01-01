import { useQuery } from '@tanstack/react-query';
import { Suspense, lazy, useCallback, useEffect, useRef } from 'react';
import { Outlet, useLocation, useMatch } from 'react-router';

import { programmeApi } from '@/api/client';
import { programmeKeys } from '@/api/queries';
import { useShortcuts } from '@/lib/shortcuts';
import { initThemeSync } from '@/lib/theme';
import { useOverlayStore } from '@/stores/overlay-store';
import { subscribeCrossTabSync } from '@/stores/persist';
import { useWatchContextStore } from '@/stores/watch-context-store';
import { AppToaster } from '@/ui/Toaster';
import { AppHeader } from './AppHeader';
import { WATCH_ROUTE_PATTERN } from './routes';

const DEFAULT_SEEK_STEP_SECONDS = 10;
const DEFAULT_VOLUME_STEP = 0.1;

// Split overlays (which pull in Ark UI `Dialog`, `Combobox`, `focus-trap`, and
// `pinyin-pro`) out of the initial shell bundle and prefetch on hover/focus.
const loadQuickJumpDialog = () => import('@/features/search/QuickJumpDialog');
const loadSavedVideosDrawer = () => import('@/features/library/SavedVideosDrawer');
const loadWatchHistoryDrawer = () => import('@/features/library/WatchHistoryDrawer');

const LazyQuickJumpDialog = lazy(() =>
  loadQuickJumpDialog().then((module) => ({
    default: module.QuickJumpDialog,
  })),
);

const LazySavedVideosDrawer = lazy(() =>
  loadSavedVideosDrawer().then((module) => ({
    default: module.SavedVideosDrawer,
  })),
);

const LazyWatchHistoryDrawer = lazy(() =>
  loadWatchHistoryDrawer().then((module) => ({
    default: module.WatchHistoryDrawer,
  })),
);

function getActivePlayer() {
  return useWatchContextStore.getState().playerHandle;
}

/**
 * Shared route shell rendered across Home and Watch pages:
 * - Syncs persisted theme (`system | light | dark`) and cross-tab storage events
 * - Hosts `AppHeader`, `<Outlet />`, lazy `QuickJumpDialog`, library drawers, and `AppToaster`
 * - Binds declarative global shortcuts via `tinykeys` (`$mod+k`, `/`, and Watch playback keys)
 */
export function RootLayout() {
  const location = useLocation();
  const isWatchRoute = Boolean(useMatch(WATCH_ROUTE_PATTERN));

  const activeOverlay = useOverlayStore((state) => state.activeOverlay);
  const searchMounted = useOverlayStore((state) => state.searchMounted);
  const savedMounted = useOverlayStore((state) => state.savedMounted);
  const historyMounted = useOverlayStore((state) => state.historyMounted);
  const openOverlay = useOverlayStore((state) => state.open);
  const toggleOverlay = useOverlayStore((state) => state.toggle);

  // Consume initial `?refresh=1` once for the top-level programme catalogue.
  const initialRefreshRef = useRef<boolean>(
    new URLSearchParams(location.search).get('refresh') === '1',
  );

  const programmesQuery = useQuery({
    queryKey: programmeKeys.all,
    queryFn: ({ signal }) => {
      const refresh = initialRefreshRef.current;
      initialRefreshRef.current = false;
      return programmeApi.getProgrammes({ signal, refresh });
    },
  });

  const programmes = programmesQuery.data ?? [];

  // Keep `<html data-theme>`, cross-tab Zustand stores, and manual SPA scroll
  // restoration synchronized cleanly (preventing premature browser POP clamps).
  useEffect(() => {
    const stopTheme = initThemeSync();
    const stopCrossTab = subscribeCrossTabSync();

    const hasHistoryScrollRestoration =
      typeof window !== 'undefined' && 'scrollRestoration' in window.history;
    const previousScrollRestoration = hasHistoryScrollRestoration
      ? window.history.scrollRestoration
      : null;

    if (hasHistoryScrollRestoration) {
      window.history.scrollRestoration = 'manual';
    }

    return () => {
      stopTheme();
      stopCrossTab();
      if (hasHistoryScrollRestoration && previousScrollRestoration !== null) {
        window.history.scrollRestoration = previousScrollRestoration;
      }
    };
  }, []);

  // Warm up the lazy QuickJumpDialog + `pinyin-pro` chunk once idle.
  useEffect(() => {
    const timer = window.setTimeout(() => {
      void loadQuickJumpDialog();
    }, 1200);

    return () => {
      window.clearTimeout(timer);
    };
  }, []);

  const prefetchQuickJump = useCallback(() => {
    void loadQuickJumpDialog();
  }, []);

  const prefetchSavedDrawer = useCallback(() => {
    void loadSavedVideosDrawer();
  }, []);

  const prefetchHistoryDrawer = useCallback(() => {
    void loadWatchHistoryDrawer();
  }, []);

  const isOverlayOpen = activeOverlay !== null;
  const mediaEnabled = isWatchRoute && !isOverlayOpen;

  useShortcuts(
    {
      '$mod+k': {
        allowInEditable: true,
        handler: (event) => {
          event.preventDefault();
          toggleOverlay('search');
        },
      },
      '/': !isOverlayOpen
        ? {
            handler: (event) => {
              event.preventDefault();
              openOverlay('search');
            },
          }
        : null,
      Space: mediaEnabled
        ? {
            ignoreInteractiveSpace: true,
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.togglePlay();
              }
            },
          }
        : null,
      ArrowLeft: mediaEnabled
        ? {
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.seekBy(-DEFAULT_SEEK_STEP_SECONDS);
              }
            },
          }
        : null,
      ArrowRight: mediaEnabled
        ? {
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.seekBy(DEFAULT_SEEK_STEP_SECONDS);
              }
            },
          }
        : null,
      ArrowUp: mediaEnabled
        ? {
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.adjustVolume(DEFAULT_VOLUME_STEP);
              }
            },
          }
        : null,
      ArrowDown: mediaEnabled
        ? {
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.adjustVolume(-DEFAULT_VOLUME_STEP);
              }
            },
          }
        : null,
      m: mediaEnabled
        ? {
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.toggleMute();
              }
            },
          }
        : null,
      M: mediaEnabled
        ? {
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.toggleMute();
              }
            },
          }
        : null,
      f: mediaEnabled
        ? {
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.toggleFullscreen();
              }
            },
          }
        : null,
      F: mediaEnabled
        ? {
            handler: (event) => {
              const player = getActivePlayer();
              if (player) {
                event.preventDefault();
                player.toggleFullscreen();
              }
            },
          }
        : null,
    },
    true,
  );

  return (
    <>
      <AppHeader
        onPrefetchSearch={prefetchQuickJump}
        onPrefetchSaved={prefetchSavedDrawer}
        onPrefetchHistory={prefetchHistoryDrawer}
      />

      <Outlet />

      {searchMounted && (
        <Suspense fallback={null}>
          <LazyQuickJumpDialog programmes={programmes} />
        </Suspense>
      )}

      {savedMounted && (
        <Suspense fallback={null}>
          <LazySavedVideosDrawer />
        </Suspense>
      )}

      {historyMounted && (
        <Suspense fallback={null}>
          <LazyWatchHistoryDrawer />
        </Suspense>
      )}

      <AppToaster />
    </>
  );
}
