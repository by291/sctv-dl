import { useQuery } from '@tanstack/react-query';
import { Suspense, lazy, useCallback, useEffect, useRef } from 'react';
import { Outlet, useLocation, useMatch } from 'react-router';

import { programmeApi } from '@/api/client';
import { programmeKeys } from '@/api/queries';
import { SavedVideosDrawer } from '@/features/library/SavedVideosDrawer';
import { WatchHistoryDrawer } from '@/features/library/WatchHistoryDrawer';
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

// Split QuickJumpDialog (which pulls in `pinyin-pro`) out of the initial Home
// bundle and warm it up once idle or on hover/focus so `⌘K` opens instantly.
const loadQuickJumpDialog = () => import('@/features/search/QuickJumpDialog');

const LazyQuickJumpDialog = lazy(() =>
  loadQuickJumpDialog().then((module) => ({
    default: module.QuickJumpDialog,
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

  // Keep `<html data-theme>` and cross-tab Zustand stores synchronized cleanly.
  useEffect(() => {
    const stopTheme = initThemeSync();
    const stopCrossTab = subscribeCrossTabSync();

    return () => {
      stopTheme();
      stopCrossTab();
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
      <AppHeader onPrefetchSearch={prefetchQuickJump} />

      <Outlet />

      {searchMounted && (
        <Suspense fallback={null}>
          <LazyQuickJumpDialog programmes={programmes} />
        </Suspense>
      )}

      <SavedVideosDrawer />
      <WatchHistoryDrawer />
      <AppToaster />
    </>
  );
}
