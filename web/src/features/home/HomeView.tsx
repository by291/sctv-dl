import { useState } from 'react';
import type { Programme } from '@sctv/core';

import { useFavoritesStore } from '../../services/storage/favorites-store.js';
import { useWatchHistoryStore } from '../../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { ContinueWatching } from './ContinueWatching.js';
import styles from './HomeView.module.css';
import { ProgrammeGallery } from './ProgrammeGallery.js';
import type { GalleryFilter } from './ProgrammeGallery.js';

/**
 * Props accepted by {@link HomeView}.
 * Favorites and history default to their shared Zustand stores, with optional
 * prop overrides to keep component tests deterministic and isolated.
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
  /** Resumes playback for a chosen watch history card. */
  onResumeHistory: (entry: WatchHistoryEntry) => void;
  /** Opens the full Watch History drawer from "查看全部". */
  onOpenHistory?: (() => void) | undefined;
  /** Optional favorite IDs override (defaults to `useFavoritesStore`). */
  favoriteIds?: string[] | undefined;
  /** Optional favorite toggle override (defaults to `useFavoritesStore.toggle`). */
  onToggleFavorite?: ((programmeId: string) => void) | undefined;
  /** Optional watch history override (defaults to `useWatchHistoryStore`). */
  historyEntries?: WatchHistoryEntry[] | undefined;
}

/**
 * Home discovery surface combining the horizontal `继续观看` strip and the
 * responsive 4-column `节目广场` poster gallery.
 */
export function HomeView({
  programmes,
  loading = false,
  error = null,
  onRetry,
  searchQuery,
  onClearSearch,
  onSelectProgramme,
  onResumeHistory,
  onOpenHistory,
  favoriteIds: favoriteIdsProp,
  onToggleFavorite: onToggleFavoriteProp,
  historyEntries: historyEntriesProp,
}: HomeViewProps) {
  const [filter, setFilter] = useState<GalleryFilter>('all');

  // Keep selectors pointing directly at stable Zustand store references.
  const storeFavoriteIds = useFavoritesStore((state) => state.ids);
  const storeToggleFavorite = useFavoritesStore((state) => state.toggle);
  const storeHistoryEntries = useWatchHistoryStore((state) => state.entries);

  const favoriteIds = favoriteIdsProp ?? storeFavoriteIds;
  const toggleFavorite = onToggleFavoriteProp ?? storeToggleFavorite;
  const historyEntries = historyEntriesProp ?? storeHistoryEntries;

  const isSearching = searchQuery.trim().length > 0;
  const showContinueWatching = !isSearching && historyEntries.length > 0;

  return (
    <main className={styles.main}>
      <div className={styles.container}>
        {showContinueWatching && (
          <ContinueWatching
            entries={historyEntries}
            onResume={onResumeHistory}
            onOpenHistory={onOpenHistory}
          />
        )}

        <ProgrammeGallery
          programmes={programmes}
          favoriteIds={favoriteIds}
          filter={filter}
          onFilterChange={setFilter}
          onToggleFavorite={toggleFavorite}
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
