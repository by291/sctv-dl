import {
  QueryClient,
  QueryClientProvider,
  useQuery,
} from '@tanstack/react-query';
import type { DownloadExportItem, Programme } from '@sctv/core';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';

import { ExportCommandsDialog } from '../features/downloads/ExportCommandsDialog.js';
import { WatchHistoryDrawer } from '../features/history/WatchHistoryDrawer.js';
import { HomeView } from '../features/home/HomeView.js';
import type { CinemaPlayerHandle } from '../features/player/CinemaPlayer.js';
import { usePlayerShortcuts } from '../features/player/use-player-shortcuts.js';
import { programmeApi } from '../services/api/programme-api.js';
import {
  FAVORITES_STORAGE_KEY,
  useFavoritesStore,
} from '../services/storage/favorites-store.js';
import {
  PREFERENCES_STORAGE_KEY,
  usePreferencesStore,
} from '../services/storage/preferences-store.js';
import {
  WATCH_HISTORY_STORAGE_KEY,
  useWatchHistoryStore,
} from '../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../services/storage/watch-history-store.js';
import { AppToaster } from '../ui/Toaster.js';
import { AppHeader } from './AppHeader.js';
import type { HeaderView } from './AppHeader.js';
import { useUrlState } from './use-url-state.js';
import { WatchView } from './WatchView.js';

function readInitialRefreshFlag(): boolean {
  if (typeof window === 'undefined') {
    return false;
  }

  return new URLSearchParams(window.location.search).get('refresh') === '1';
}

function getErrorMessage(error: unknown, fallback: string): string {
  if (error instanceof Error && error.message.trim().length > 0) {
    return error.message;
  }

  return fallback;
}

function AppShell() {
  const { route, goHome, openWatch, updateWatch } = useUrlState();
  // Consume `?refresh=1` once on initial load so subsequent refetches and
  // navigations return to normal server caching.
  const programmesBypassRef = useRef<boolean>(readInitialRefreshFlag());
  const [initialWatchRefresh, setInitialWatchRefresh] = useState<boolean>(
    readInitialRefreshFlag,
  );
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [historyOpen, setHistoryOpen] = useState<boolean>(false);
  const [exportDialogOpen, setExportDialogOpen] = useState<boolean>(false);
  const [exportItems, setExportItems] = useState<DownloadExportItem[]>([]);
  const [batchMode, setBatchMode] = useState<boolean>(false);
  const [selectedIds, setSelectedIds] = useState<Set<string>>(() => new Set());
  const [lastProgrammeId, setLastProgrammeId] = useState<string | null>(
    route.programmeId,
  );

  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const playerRef = useRef<CinemaPlayerHandle | null>(null);

  const theme = usePreferencesStore((state) => state.theme);

  // Keep `document.documentElement.dataset.theme` synced with store state.
  useEffect(() => {
    document.documentElement.dataset.theme = theme;
  }, [theme]);

  // Remember the last viewed programme so switching to `节目广场` and back via
  // `正在观看` returns directly to what the user was watching.
  useEffect(() => {
    if (route.programmeId) {
      setLastProgrammeId(route.programmeId);
    }
  }, [route.programmeId]);

  // Synchronize localStorage-backed stores cleanly across browser tabs.
  useEffect(() => {
    const handleStorage = (event: StorageEvent) => {
      if (event.key === PREFERENCES_STORAGE_KEY) {
        usePreferencesStore.getState().hydrate();
      } else if (event.key === FAVORITES_STORAGE_KEY) {
        useFavoritesStore.getState().hydrate();
      } else if (event.key === WATCH_HISTORY_STORAGE_KEY) {
        useWatchHistoryStore.getState().hydrate();
      }
    };

    window.addEventListener('storage', handleStorage);
    return () => {
      window.removeEventListener('storage', handleStorage);
    };
  }, []);

  const programmesQuery = useQuery({
    queryKey: ['programmes'],
    queryFn: ({ signal }) => {
      const refresh = programmesBypassRef.current;
      programmesBypassRef.current = false;
      return programmeApi.getProgrammes({ signal, refresh });
    },
  });

  const programmes = useMemo(
    () => programmesQuery.data ?? [],
    [programmesQuery.data],
  );

  const activeProgramme = useMemo<Programme | null>(() => {
    if (!route.programmeId) {
      return null;
    }

    return programmes.find((item) => item.id === route.programmeId) ?? null;
  }, [programmes, route.programmeId]);

  const handleSelectView = useCallback(
    (view: HeaderView) => {
      if (view === 'home') {
        goHome();
        return;
      }

      const targetId = route.programmeId ?? lastProgrammeId;
      if (targetId) {
        openWatch({
          programmeId: targetId,
          dateId: route.programmeId === targetId ? route.dateId : null,
          videoId: route.programmeId === targetId ? route.videoId : null,
        });
      }
    },
    [goHome, openWatch, route.programmeId, route.dateId, route.videoId, lastProgrammeId],
  );

  const handleSearchChange = useCallback(
    (nextQuery: string) => {
      setSearchQuery(nextQuery);
      // Automatically surface filtered catalogue results when typing from watch view.
      if (route.view === 'watch' && nextQuery.trim().length > 0) {
        goHome();
      }
    },
    [route.view, goHome],
  );

  const handleSelectProgramme = useCallback(
    (programme: Programme) => {
      setSearchQuery('');
      openWatch({ programmeId: programme.id });
    },
    [openWatch],
  );

  const handleResumeHistory = useCallback(
    (entry: WatchHistoryEntry) => {
      setSearchQuery('');
      openWatch({
        programmeId: entry.programmeId,
        dateId: entry.dateId,
        videoId: entry.contentId,
      });
    },
    [openWatch],
  );

  const handleOpenExport = useCallback((items: DownloadExportItem[]) => {
    setExportItems(items);
    setExportDialogOpen(true);
  }, []);

  const handleEscape = useCallback(() => {
    if (batchMode && !exportDialogOpen && !historyOpen) {
      setBatchMode(false);
      setSelectedIds(new Set());
    }
  }, [batchMode, exportDialogOpen, historyOpen]);

  const handleConsumeInitialRefresh = useCallback(() => {
    setInitialWatchRefresh(false);
  }, []);

  const isOverlayOpen = historyOpen || exportDialogOpen;

  usePlayerShortcuts(
    {
      onTogglePlay: () => playerRef.current?.togglePlay(),
      onSeekBackward: (seconds) => playerRef.current?.seekBy(-seconds),
      onSeekForward: (seconds) => playerRef.current?.seekBy(seconds),
      onVolumeChange: (delta) => playerRef.current?.adjustVolume(delta),
      onToggleMute: () => playerRef.current?.toggleMute(),
      onToggleFullscreen: () => playerRef.current?.toggleFullscreen(),
      onFocusSearch: () => {
        searchInputRef.current?.focus();
        searchInputRef.current?.select();
      },
      onEscape: handleEscape,
    },
    {
      enabled: true,
      mediaEnabled: route.view === 'watch' && !isOverlayOpen,
      searchEnabled: !isOverlayOpen,
    },
  );

  return (
    <>
      <AppHeader
        ref={searchInputRef}
        activeView={route.view}
        canOpenWatch={Boolean(route.programmeId ?? lastProgrammeId)}
        searchQuery={searchQuery}
        onSearchChange={handleSearchChange}
        onSelectView={handleSelectView}
        onOpenHistory={() => setHistoryOpen(true)}
      />

      {route.view === 'watch' && route.programmeId ? (
        <WatchView
          programme={activeProgramme}
          programmeId={route.programmeId}
          dateId={route.dateId}
          dateFallback={route.dateFallback}
          videoId={route.videoId}
          playerRef={playerRef}
          initialRefresh={initialWatchRefresh}
          onInitialRefreshConsumed={handleConsumeInitialRefresh}
          onGoHome={() => goHome()}
          onUpdateWatch={updateWatch}
          onOpenExport={handleOpenExport}
          batchMode={batchMode}
          onBatchModeChange={setBatchMode}
          selectedIds={selectedIds}
          onSelectedIdsChange={setSelectedIds}
        />
      ) : (
        <HomeView
          programmes={programmes}
          loading={programmesQuery.isPending}
          error={
            programmesQuery.isError
              ? getErrorMessage(
                  programmesQuery.error,
                  '无法获取节目列表，请检查网络或服务状态后重试。',
                )
              : null
          }
          onRetry={() => void programmesQuery.refetch()}
          searchQuery={searchQuery}
          onClearSearch={() => setSearchQuery('')}
          onSelectProgramme={handleSelectProgramme}
          onResumeHistory={handleResumeHistory}
          onOpenHistory={() => setHistoryOpen(true)}
        />
      )}

      <WatchHistoryDrawer
        open={historyOpen}
        onOpenChange={setHistoryOpen}
        onResume={handleResumeHistory}
      />

      <ExportCommandsDialog
        open={exportDialogOpen}
        onOpenChange={setExportDialogOpen}
        items={exportItems}
      />

      <AppToaster />
    </>
  );
}

/**
 * Root application component configuring TanStack Query caching defaults
 * (`staleTime: 60_000`, `retry: 1`) and rendering the full SPA shell.
 */
export function App() {
  const [queryClient] = useState(
    () =>
      new QueryClient({
        defaultOptions: {
          queries: {
            staleTime: 60_000,
            retry: 1,
            refetchOnWindowFocus: false,
          },
        },
      }),
  );

  return (
    <QueryClientProvider client={queryClient}>
      <AppShell />
    </QueryClientProvider>
  );
}
