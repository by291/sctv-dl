import {
  QueryClient,
  QueryClientProvider,
  useQuery,
} from '@tanstack/react-query';
import type { Programme } from '@sctv/core';
import {
  Suspense,
  lazy,
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import {
  BrowserRouter,
  Navigate,
  Route,
  Routes,
  useLocation,
  useMatch,
  useNavigate,
  useParams,
  useSearchParams,
} from 'react-router';

import { SavedVideosDrawer } from '../features/bookmarks/SavedVideosDrawer.js';
import { WatchHistoryDrawer } from '../features/history/WatchHistoryDrawer.js';
import { HomeView } from '../features/home/HomeView.js';
import type { CinemaPlayerHandle } from '../features/player/CinemaPlayer.js';
import { usePlayerShortcuts } from '../features/player/use-player-shortcuts.js';
import type {
  ActiveWatchContext,
  QuickJumpAction,
} from '../features/search/quick-jump-engine.js';
import { programmeApi } from '../services/api/programme-api.js';
import { programmeKeys } from '../services/api/programme-queries.js';
import {
  FAVORITES_STORAGE_KEY,
  useFavoritesStore,
} from '../services/storage/favorites-store.js';
import {
  PREFERENCES_STORAGE_KEY,
  usePreferencesStore,
} from '../services/storage/preferences-store.js';
import {
  SAVED_VIDEOS_STORAGE_KEY,
  useSavedVideosStore,
} from '../services/storage/saved-videos-store.js';
import type { SavedVideoEntry } from '../services/storage/saved-videos-store.js';
import {
  WATCH_HISTORY_STORAGE_KEY,
  useWatchHistoryStore,
} from '../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../services/storage/watch-history-store.js';
import { getErrorMessage } from '../shared/error-utils.js';
import { AppToaster } from '../ui/Toaster.js';
import { AppHeader } from './AppHeader.js';
import { WatchRouteSkeleton } from './WatchRouteSkeleton.js';
import {
  HOME_PATH,
  WATCH_ROUTE_PATTERN,
  buildWatchPath,
  parseLegacyRootWatchRedirect,
  parseWatchSearchParams,
} from './routes.js';
import type { RouteTransitionOptions, WatchRoutePatch } from './routes.js';

// Split WatchView (which pulls in `artplayer`) and QuickJumpDialog (which pulls
// in `pinyin-pro` dictionaries) out of the initial home bundle, with idle/hover
// prefetching so `⌘K` opens instantaneously without first-press lag.
const LazyWatchView = lazy(() =>
  import('./WatchView.js').then((module) => ({ default: module.WatchView })),
);

const loadQuickJumpDialog = () =>
  import('../features/search/QuickJumpDialog.js');

const LazyQuickJumpDialog = lazy(() =>
  loadQuickJumpDialog().then((module) => ({
    default: module.QuickJumpDialog,
  })),
);

interface WatchRouteViewProps {
  programmes: Programme[];
  playerRef: React.RefObject<CinemaPlayerHandle | null>;
  initialRefresh: boolean;
  onInitialRefreshConsumed: () => void;
  onGoHome: () => void;
  batchMode: boolean;
  onBatchModeChange: (next: boolean) => void;
  selectedIds: Set<string>;
  onSelectedIdsChange: (next: Set<string>) => void;
  onActiveWatchContextChange: (context: ActiveWatchContext | null) => void;
}

/**
 * Route adapter for `/programmes/:programmeId` bridging `react-router` params
 * and search params into the lazy-loaded {@link LazyWatchView}.
 */
function WatchRouteView({
  programmes,
  playerRef,
  initialRefresh,
  onInitialRefreshConsumed,
  onGoHome,
  batchMode,
  onBatchModeChange,
  selectedIds,
  onSelectedIdsChange,
  onActiveWatchContextChange,
}: WatchRouteViewProps) {
  const navigate = useNavigate();
  const params = useParams<{ programmeId: string }>();
  const [searchParams] = useSearchParams();

  const rawProgrammeId = params.programmeId?.trim() ?? '';
  const watchSearch = useMemo(
    () => parseWatchSearchParams(searchParams),
    [searchParams],
  );

  // Keep a ref to the latest route values so synchronous chained patches
  // inside WatchView effects merge deterministically without stale closures.
  const latestRouteRef = useRef({
    programmeId: rawProgrammeId,
    ...watchSearch,
  });

  latestRouteRef.current = {
    programmeId: rawProgrammeId,
    ...watchSearch,
  };

  const activeProgramme = useMemo<Programme | null>(() => {
    if (!rawProgrammeId) {
      return null;
    }

    return programmes.find((item) => item.id === rawProgrammeId) ?? null;
  }, [programmes, rawProgrammeId]);

  const handleUpdateWatch = useCallback(
    (patch: WatchRoutePatch, options?: RouteTransitionOptions) => {
      const current = latestRouteRef.current;

      const nextProgrammeId =
        patch.programmeId !== undefined
          ? (patch.programmeId?.trim() ?? '')
          : current.programmeId;

      if (!nextProgrammeId) {
        void navigate(HOME_PATH, { replace: options?.replace ?? true });
        return;
      }

      const nextDateId =
        patch.dateId !== undefined ? (patch.dateId ?? null) : current.dateId;

      let nextDateFallback: string | null;
      if (nextDateId !== null) {
        nextDateFallback = null;
      } else if (patch.dateFallback !== undefined) {
        nextDateFallback = patch.dateFallback ?? null;
      } else {
        nextDateFallback = current.dateFallback;
      }

      const nextVideoId =
        patch.videoId !== undefined ? (patch.videoId ?? null) : current.videoId;

      latestRouteRef.current = {
        programmeId: nextProgrammeId,
        dateId: nextDateId,
        dateFallback: nextDateFallback,
        videoId: nextVideoId,
      };

      const target = buildWatchPath({
        programmeId: nextProgrammeId,
        dateId: nextDateId,
        dateFallback: nextDateFallback,
        videoId: nextVideoId,
      });

      // Default to replace so automatic date/clip resolution never traps
      // users in Back-button redirect loops.
      void navigate(target, { replace: options?.replace ?? true });
    },
    [navigate],
  );

  if (!rawProgrammeId) {
    return <Navigate to={HOME_PATH} replace />;
  }

  return (
    <Suspense fallback={<WatchRouteSkeleton />}>
      <LazyWatchView
        programme={activeProgramme}
        programmeId={rawProgrammeId}
        dateId={watchSearch.dateId}
        dateFallback={watchSearch.dateFallback}
        videoId={watchSearch.videoId}
        playerRef={playerRef}
        initialRefresh={initialRefresh}
        onInitialRefreshConsumed={onInitialRefreshConsumed}
        onGoHome={onGoHome}
        onUpdateWatch={handleUpdateWatch}
        batchMode={batchMode}
        onBatchModeChange={onBatchModeChange}
        selectedIds={selectedIds}
        onSelectedIdsChange={onSelectedIdsChange}
        onActiveWatchContextChange={onActiveWatchContextChange}
      />
    </Suspense>
  );
}

/**
 * Router-aware SPA shell shared between production (`BrowserRouter`) and unit
 * tests (`MemoryRouter`).
 */
export function AppShell() {
  const navigate = useNavigate();
  const location = useLocation();
  const watchMatch = useMatch(WATCH_ROUTE_PATTERN);

  const activeProgrammeId = watchMatch?.params.programmeId?.trim() ?? null;
  const isWatchView = Boolean(activeProgrammeId);

  // Consume `?refresh=1` once on initial load so subsequent refetches and
  // navigations return to normal server caching.
  const initialRefreshRequested =
    new URLSearchParams(location.search).get('refresh') === '1';
  const programmesBypassRef = useRef<boolean>(initialRefreshRequested);
  const [initialWatchRefresh, setInitialWatchRefresh] = useState<boolean>(
    () => initialRefreshRequested,
  );

  const [quickJumpOpen, setQuickJumpOpen] = useState<boolean>(false);
  const [quickJumpMounted, setQuickJumpMounted] = useState<boolean>(false);
  const [activeWatchContext, setActiveWatchContext] =
    useState<ActiveWatchContext | null>(null);
  const [savedOpen, setSavedOpen] = useState<boolean>(false);
  const [historyOpen, setHistoryOpen] = useState<boolean>(false);
  const [batchMode, setBatchMode] = useState<boolean>(false);
  const [selectedIds, setSelectedIds] = useState<Set<string>>(() => new Set());

  const playerRef = useRef<CinemaPlayerHandle | null>(null);

  // Synchronize localStorage-backed stores cleanly across browser tabs.
  useEffect(() => {
    const handleStorage = (event: StorageEvent) => {
      if (event.key === PREFERENCES_STORAGE_KEY) {
        usePreferencesStore.getState().hydrate();
      } else if (event.key === FAVORITES_STORAGE_KEY) {
        useFavoritesStore.getState().hydrate();
      } else if (event.key === SAVED_VIDEOS_STORAGE_KEY) {
        useSavedVideosStore.getState().hydrate();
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
    queryKey: programmeKeys.all,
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

  const legacyRootRedirect = useMemo(
    () =>
      location.pathname === HOME_PATH
        ? parseLegacyRootWatchRedirect(location.search)
        : null,
    [location.pathname, location.search],
  );

  // Warm up the lazy QuickJumpDialog + `pinyin-pro` chunk once idle so the
  // very first `⌘K` keypress opens immediately without waiting on chunk load.
  useEffect(() => {
    const timer = window.setTimeout(() => {
      void loadQuickJumpDialog();
    }, 1200);

    return () => {
      window.clearTimeout(timer);
    };
  }, []);

  const openQuickJump = useCallback(() => {
    setQuickJumpMounted(true);
    setQuickJumpOpen(true);
  }, []);

  const toggleQuickJump = useCallback(() => {
    setQuickJumpMounted(true);
    setQuickJumpOpen((prev) => !prev);
  }, []);

  const prefetchQuickJump = useCallback(() => {
    void loadQuickJumpDialog();
  }, []);

  const handleGoHome = useCallback(() => {
    void navigate(HOME_PATH);
  }, [navigate]);

  const handleSelectProgramme = useCallback(
    (programme: Programme) => {
      void navigate(buildWatchPath({ programmeId: programme.id }));
    },
    [navigate],
  );

  const handlePlayCarouselContent = useCallback(
    (target: { programmeId: string; dateId: string; videoId: string }) => {
      void navigate(
        buildWatchPath({
          programmeId: target.programmeId,
          dateId: target.dateId,
          videoId: target.videoId,
        }),
      );
    },
    [navigate],
  );

  const handleOpenSavedDrawer = useCallback(() => {
    setHistoryOpen(false);
    setSavedOpen(true);
  }, []);

  const handleOpenHistoryDrawer = useCallback(() => {
    setSavedOpen(false);
    setHistoryOpen(true);
  }, []);

  const handleOpenSavedVideo = useCallback(
    (entry: SavedVideoEntry) => {
      void navigate(
        buildWatchPath({
          programmeId: entry.programmeId,
          dateId: entry.dateId,
          videoId: entry.contentId,
        }),
      );
    },
    [navigate],
  );

  const handleResumeHistory = useCallback(
    (entry: WatchHistoryEntry) => {
      void navigate(
        buildWatchPath({
          programmeId: entry.programmeId,
          dateId: entry.dateId,
          videoId: entry.contentId,
        }),
      );
    },
    [navigate],
  );

  const handleQuickJumpAction = useCallback(
    (action: QuickJumpAction) => {
      switch (action.type) {
        case 'open-programme':
          handleSelectProgramme(action.programme);
          break;
        case 'open-date':
          void navigate(
            buildWatchPath({
              programmeId: action.programmeId,
              dateFallback: action.isoDate,
            }),
          );
          break;
        case 'play-clip':
          void navigate(
            buildWatchPath({
              programmeId: action.programmeId,
              dateId: action.dateId,
              videoId: action.videoId,
            }),
          );
          break;
        case 'resume-history':
          handleResumeHistory(action.entry);
          break;
      }
    },
    [handleResumeHistory, handleSelectProgramme, navigate],
  );

  const handleEscape = useCallback(() => {
    if (batchMode && !savedOpen && !historyOpen && !quickJumpOpen) {
      setBatchMode(false);
      setSelectedIds(new Set());
    }
  }, [batchMode, savedOpen, historyOpen, quickJumpOpen]);

  const handleConsumeInitialRefresh = useCallback(() => {
    setInitialWatchRefresh(false);
  }, []);

  const isOverlayOpen = savedOpen || historyOpen || quickJumpOpen;

  usePlayerShortcuts(
    {
      onTogglePlay: () => playerRef.current?.togglePlay(),
      onSeekBackward: (seconds) => playerRef.current?.seekBy(-seconds),
      onSeekForward: (seconds) => playerRef.current?.seekBy(seconds),
      onVolumeChange: (delta) => playerRef.current?.adjustVolume(delta),
      onToggleMute: () => playerRef.current?.toggleMute(),
      onToggleFullscreen: () => playerRef.current?.toggleFullscreen(),
      onFocusSearch: openQuickJump,
      onToggleSearch: toggleQuickJump,
      onEscape: handleEscape,
    },
    {
      enabled: true,
      mediaEnabled: isWatchView && !isOverlayOpen,
      searchEnabled: !isOverlayOpen,
    },
  );

  return (
    <>
      <AppHeader
        onOpenSearch={openQuickJump}
        onPrefetchSearch={prefetchQuickJump}
        onGoHome={handleGoHome}
        onOpenSaved={handleOpenSavedDrawer}
        onOpenHistory={handleOpenHistoryDrawer}
      />

      <Routes>
        <Route
          path={HOME_PATH}
          element={
            legacyRootRedirect ? (
              <Navigate to={legacyRootRedirect} replace />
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
                onSelectProgramme={handleSelectProgramme}
                onPlayContent={handlePlayCarouselContent}
                onResumeHistory={handleResumeHistory}
                onOpenHistory={handleOpenHistoryDrawer}
              />
            )
          }
        />

        <Route
          path={WATCH_ROUTE_PATTERN}
          element={
            <WatchRouteView
              programmes={programmes}
              playerRef={playerRef}
              initialRefresh={initialWatchRefresh}
              onInitialRefreshConsumed={handleConsumeInitialRefresh}
              onGoHome={handleGoHome}
              batchMode={batchMode}
              onBatchModeChange={setBatchMode}
              selectedIds={selectedIds}
              onSelectedIdsChange={setSelectedIds}
              onActiveWatchContextChange={setActiveWatchContext}
            />
          }
        />

        <Route path="*" element={<Navigate to={HOME_PATH} replace />} />
      </Routes>

      {quickJumpMounted && (
        <Suspense fallback={null}>
          <LazyQuickJumpDialog
            open={quickJumpOpen}
            onOpenChange={setQuickJumpOpen}
            programmes={programmes}
            watchContext={isWatchView ? activeWatchContext : null}
            onSelectAction={handleQuickJumpAction}
          />
        </Suspense>
      )}

      <SavedVideosDrawer
        open={savedOpen}
        onOpenChange={setSavedOpen}
        onSelect={handleOpenSavedVideo}
      />

      <WatchHistoryDrawer
        open={historyOpen}
        onOpenChange={setHistoryOpen}
        onResume={handleResumeHistory}
      />

      <AppToaster />
    </>
  );
}

/**
 * Root application component configuring TanStack Query caching defaults
 * (`staleTime: 60_000`, `retry: 1`) and `react-router`'s `BrowserRouter`.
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
      <BrowserRouter>
        <AppShell />
      </BrowserRouter>
    </QueryClientProvider>
  );
}
