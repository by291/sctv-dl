import type { Programme } from '@sctv/core';

import { useFavoritesStore } from '../../services/storage/favorites-store.js';
import { useWatchHistoryStore } from '../../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { ContinueWatching } from './ContinueWatching.js';
import styles from './HomeView.module.css';
import { LatestSpotlightCarousel } from './LatestSpotlightCarousel.js';
import type { CarouselPlayTarget } from './LatestSpotlightCarousel.js';
import { ProgrammeGallery } from './ProgrammeGallery.js';

/**
 * Props accepted by {@link HomeView}.
 * Pinned programmes and watch history default to their shared Zustand stores,
 * with optional prop overrides to keep component tests deterministic.
 */
export interface HomeViewProps {
  /** Catalogue programmes fetched from the server. */
  programmes: Programme[];
  /** Loading flag for the programme catalogue query. */
  loading?: boolean | undefined;
  /** Optional localized error message shown when catalogue loading fails. */
  error?: string | null | undefined;
  /** Callback fired by the retry button in error/empty states. */
  onRetry?: (() => void) | undefined;
  /** Current search query controlled by the header search pill. */
  searchQuery: string;
  /** Optional callback to clear search from the empty gallery state. */
  onClearSearch?: (() => void) | undefined;
  /** Navigates to the watch view for the selected programme. */
  onSelectProgramme: (programme: Programme) => void;
  /** Jumps directly to a specific latest episode selected from the carousel. */
  onPlayContent?: ((target: CarouselPlayTarget) => void) | undefined;
  /** Resumes playback for a chosen watch history card. */
  onResumeHistory: (entry: WatchHistoryEntry) => void;
  /** Opens the full Watch History drawer from "查看全部". */
  onOpenHistory?: (() => void) | undefined;
  /** Optional pinned IDs override (defaults to `useFavoritesStore`). */
  favoriteIds?: string[] | undefined;
  /** Optional pin toggle override (defaults to `useFavoritesStore.toggle`). */
  onToggleFavorite?: ((programmeId: string) => void) | undefined;
  /** Optional watch history override (defaults to `useWatchHistoryStore`). */
  historyEntries?: WatchHistoryEntry[] | undefined;
}

/**
 * Home discovery surface combining:
 * 1. Live `最新播出` spotlight carousel for pinned/flagship programmes
 * 2. Frameless 4-column `继续观看` shelf (when history exists)
 * 3. Frameless 5-column `节目广场` poster wall with pure pin-to-top ordering.
 */
export function HomeView({
  programmes,
  loading = false,
  error = null,
  onRetry,
  searchQuery,
  onClearSearch,
  onSelectProgramme,
  onPlayContent,
  onResumeHistory,
  onOpenHistory,
  favoriteIds: favoriteIdsProp,
  onToggleFavorite: onToggleFavoriteProp,
  historyEntries: historyEntriesProp,
}: HomeViewProps) {
  // Keep selectors pointing directly at stable Zustand store references.
  const storePinnedIds = useFavoritesStore((state) => state.ids);
  const storeTogglePin = useFavoritesStore((state) => state.toggle);
  const storeHistoryEntries = useWatchHistoryStore((state) => state.entries);

  const pinnedIds = favoriteIdsProp ?? storePinnedIds;
  const togglePin = onToggleFavoriteProp ?? storeTogglePin;
  const historyEntries = historyEntriesProp ?? storeHistoryEntries;

  const isSearching = searchQuery.trim().length > 0;
  const showCarousel = !isSearching && !error && (loading || programmes.length > 0);
  const showContinueWatching = !isSearching && historyEntries.length > 0;

  const handlePlayCarouselTarget = (target: CarouselPlayTarget) => {
    if (onPlayContent) {
      onPlayContent(target);
      return;
    }

    const programme = programmes.find((item) => item.id === target.programmeId);
    if (programme) {
      onSelectProgramme(programme);
    }
  };

  return (
    <main className={styles.main}>
      <div className={styles.container}>
        {showCarousel && (
          <LatestSpotlightCarousel
            programmes={programmes}
            pinnedIds={pinnedIds}
            loading={loading}
            onSelectProgramme={onSelectProgramme}
            onPlayContent={handlePlayCarouselTarget}
          />
        )}

        {showContinueWatching && (
          <ContinueWatching
            entries={historyEntries}
            onResume={onResumeHistory}
            onOpenHistory={onOpenHistory}
          />
        )}

        <ProgrammeGallery
          programmes={programmes}
          favoriteIds={pinnedIds}
          onToggleFavorite={togglePin}
          onSelectProgramme={onSelectProgramme}
          loading={loading}
          error={error}
          onRetry={onRetry}
          searchQuery={searchQuery}
          onClearSearch={onClearSearch}
        />
      </div>
    </main>
  );
}
