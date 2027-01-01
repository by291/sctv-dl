import { useQuery } from '@tanstack/react-query';
import { useEffect, useRef } from 'react';
import { Outlet, useLocation } from 'react-router';

import { programmeApi } from '@/api/client';
import { programmeKeys } from '@/api/queries';
import { SavedVideosDrawer } from '@/features/library/SavedVideosDrawer';
import { WatchHistoryDrawer } from '@/features/library/WatchHistoryDrawer';
import { QuickJumpDialog } from '@/features/search/QuickJumpDialog';
import { useShortcuts } from '@/lib/shortcuts';
import { initThemeSync } from '@/lib/theme';
import { useOverlayStore } from '@/stores/overlay-store';
import { subscribeCrossTabSync } from '@/stores/persist';
import { AppToaster } from '@/ui/Toaster';
import { AppHeader } from './AppHeader';

/**
 * Shared route shell rendered across Home and Watch pages:
 * - Syncs persisted theme (`system | light | dark`) and cross-tab storage events
 * - Hosts `AppHeader`, `<Outlet />`, `QuickJumpDialog`, library drawers, and `AppToaster`
 * - Binds app-wide navigation shortcuts via `tinykeys` (`$mod+k` and `/`)
 */
export function RootLayout() {
  const location = useLocation();

  const activeOverlay = useOverlayStore((state) => state.activeOverlay);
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

  const isOverlayOpen = activeOverlay !== null;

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
    },
    true,
  );

  return (
    <>
      <AppHeader />

      <Outlet />

      <QuickJumpDialog programmes={programmes} />
      <SavedVideosDrawer />
      <WatchHistoryDrawer />

      <AppToaster />
    </>
  );
}
