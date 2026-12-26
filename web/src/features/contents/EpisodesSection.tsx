import type { ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import { Check, Download, Film, Minus, X } from 'lucide-react';
import { useMemo, useState } from 'react';
import type { ReactNode } from 'react';

import { useSavedVideosStore } from '../../services/storage/saved-videos-store.js';
import { useWatchHistoryStore } from '../../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { Button } from '../../ui/Button.js';
import { SectionHeader } from '../../ui/SectionHeader.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { StateView } from '../../ui/StateView.js';
import { EpisodeRow } from './EpisodeRow.js';
import styles from './EpisodesSection.module.css';

const SIDE_SKELETON_COUNT = 6;

/**
 * Props accepted by {@link EpisodesSection}.
 */
export interface EpisodesSectionProps {
  /** Broadcast clips and full episodes returned for the active edition. */
  contents: readonly ProgrammeContent[];
  /** Currently playing content ID highlighted in the list. */
  activeContentId?: string | null | undefined;
  /** Active broadcast date (`YYYY-MM-DD`) used for sanitized download filenames. */
  broadcastDate?: string | null | undefined;
  /** Optional custom heading (defaults to `本期节目`). */
  heading?: string | undefined;
  /** Optional sub-header element (e.g. compact `DateNavigator`) rendered inside the pod. */
  subHeader?: ReactNode;
  /** Shows shimmering skeletons while fetching contents. */
  loading?: boolean | undefined;
  /** Optional error message shown with retry action. */
  error?: string | null | undefined;
  /** Retry handler for the error state. */
  onRetry?: (() => void) | undefined;
  /** Invoked when selecting a playable clip to play. */
  onPlay: (item: ProgrammeContent) => void;
  /** Invoked when toggling a single clip's bookmark state from the row hover actions. */
  onToggleBookmark?: ((item: ProgrammeContent) => void) | undefined;
  /** Invoked when clicking an individual clip's download button. */
  onDownloadSingle?:
    | ((item: ProgrammeContent, filename: string) => void)
    | undefined;
  /** Invoked when confirming a batch download with selected playable items. */
  onBatchDownload?: ((items: ProgrammeContent[]) => void) | undefined;
  /** Optional saved video IDs override (defaults to `useSavedVideosStore`). */
  savedContentIds?: ReadonlySet<string> | undefined;
  /** Optional watch history override (defaults to `useWatchHistoryStore`). */
  historyEntries?: readonly WatchHistoryEntry[] | undefined;
  /** Optional controlled batch mode flag. */
  batchMode?: boolean | undefined;
  /** Called whenever batch mode toggles in controlled mode. */
  onBatchModeChange?: ((next: boolean) => void) | undefined;
  /** Optional controlled selected content IDs. */
  selectedIds?: ReadonlySet<string> | undefined;
  /** Called whenever selected content IDs change in controlled mode. */
  onSelectedIdsChange?: ((next: Set<string>) => void) | undefined;
  /** Optional extra CSS class applied to the section container. */
  className?: string | undefined;
}

/**
 * Side-panel episode playlist featuring a single-row header with zero-shift
 * batch selection mode, optional recessed DateNavigator slot, and internally
 * scrolling {@link EpisodeRow} items.
 */
export function EpisodesSection({
  contents,
  activeContentId = null,
  broadcastDate = null,
  heading = '本期节目',
  subHeader,
  loading = false,
  error = null,
  onRetry,
  onPlay,
  onToggleBookmark,
  onDownloadSingle,
  onBatchDownload,
  savedContentIds: savedContentIdsProp,
  historyEntries: historyEntriesProp,
  batchMode: controlledBatchMode,
  onBatchModeChange,
  selectedIds: controlledSelectedIds,
  onSelectedIdsChange,
  className,
}: EpisodesSectionProps) {
  const storeSaved = useSavedVideosStore((state) => state.entries);
  const storeHistory = useWatchHistoryStore((state) => state.entries);
  const sourceHistory = historyEntriesProp ?? storeHistory;

  const resolvedSavedIds = useMemo(() => {
    if (savedContentIdsProp) {
      return savedContentIdsProp;
    }

    return new Set(storeSaved.map((entry) => entry.contentId));
  }, [savedContentIdsProp, storeSaved]);

  // Support both uncontrolled (isolated) and controlled (WatchView) batch state.
  const [internalBatchMode, setInternalBatchMode] = useState(false);
  const [internalSelectedIds, setInternalSelectedIds] = useState<Set<string>>(
    () => new Set(),
  );

  const batchMode = controlledBatchMode ?? internalBatchMode;
  const selectedIds = controlledSelectedIds ?? internalSelectedIds;

  const setBatchMode = (next: boolean) => {
    if (onBatchModeChange) {
      onBatchModeChange(next);
      return;
    }

    setInternalBatchMode(next);
  };

  const setSelectedIds = (
    updater: Set<string> | ((prev: ReadonlySet<string>) => Set<string>),
  ) => {
    if (onSelectedIdsChange) {
      const next =
        typeof updater === 'function' ? updater(selectedIds) : updater;
      onSelectedIdsChange(next);
      return;
    }

    setInternalSelectedIds((prev) =>
      typeof updater === 'function' ? updater(prev) : updater,
    );
  };

  const historyByContentId = useMemo(() => {
    const map = new Map<string, WatchHistoryEntry>();

    for (const entry of sourceHistory) {
      if (!map.has(entry.contentId)) {
        map.set(entry.contentId, entry);
      }
    }

    return map;
  }, [sourceHistory]);

  const playableItems = useMemo(
    () => contents.filter((item) => item.playable),
    [contents],
  );

  // Derive active selections against the current playable set so switching
  // broadcast dates never leaves stale or unplayable IDs selected.
  const selectedPlayableItems = useMemo(
    () => playableItems.filter((item) => selectedIds.has(item.id)),
    [playableItems, selectedIds],
  );

  const selectedCount = selectedPlayableItems.length;
  const allPlayableSelected =
    playableItems.length > 0 && selectedCount === playableItems.length;
  const partiallySelected = selectedCount > 0 && !allPlayableSelected;

  const enterBatchMode = () => {
    setBatchMode(true);
    setSelectedIds(new Set());
  };

  const exitBatchMode = () => {
    setBatchMode(false);
    setSelectedIds(new Set());
  };

  const toggleItemSelection = (contentId: string, nextChecked: boolean) => {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      if (nextChecked) {
        next.add(contentId);
      } else {
        next.delete(contentId);
      }
      return next;
    });
  };

  const handleToggleSelectAll = () => {
    if (allPlayableSelected) {
      setSelectedIds(new Set());
    } else {
      setSelectedIds(new Set(playableItems.map((item) => item.id)));
    }
  };

  const handleConfirmBatchDownload = () => {
    if (selectedPlayableItems.length === 0) {
      return;
    }

    onBatchDownload?.(selectedPlayableItems);
  };

  const hasInteractiveContents = !loading && !error && contents.length > 0;

  return (
    <section
      className={clsx(styles.section, styles.sideSection, className)}
      aria-label={heading}
    >
      {batchMode && hasInteractiveContents ? (
        <div className={styles.header}>
          <button
            type="button"
            className={styles.selectAllButton}
            disabled={playableItems.length === 0}
            onClick={handleToggleSelectAll}
          >
            <span
              className={clsx(
                styles.selectAllBox,
                (allPlayableSelected || partiallySelected) &&
                  styles.selectAllBoxActive,
              )}
              aria-hidden="true"
            >
              {allPlayableSelected ? (
                <Check size={11} strokeWidth={3} />
              ) : partiallySelected ? (
                <Minus size={11} strokeWidth={3} />
              ) : null}
            </span>
            <span>{allPlayableSelected ? '取消全选' : '全选'}</span>
          </button>

          <div className={styles.toolbar}>
            <Button
              variant="primary"
              size="sm"
              pill
              disabled={selectedCount === 0}
              leftIcon={<Download size={14} aria-hidden="true" />}
              onClick={handleConfirmBatchDownload}
            >
              {selectedCount > 0 ? `下载已选 (${selectedCount})` : '下载已选'}
            </Button>

            <button
              type="button"
              className={styles.cancelBatchButton}
              onClick={exitBatchMode}
            >
              <X size={14} aria-hidden="true" />
              <span>取消</span>
            </button>
          </div>
        </div>
      ) : (
        <SectionHeader
          title={heading}
          size="md"
          count={!loading && contents.length > 0 ? contents.length : undefined}
          className={styles.header}
          action={
            hasInteractiveContents ? (
              <Button
                variant="secondary"
                size="sm"
                pill
                disabled={playableItems.length === 0}
                leftIcon={<Download size={14} aria-hidden="true" />}
                onClick={enterBatchMode}
              >
                批量下载
              </Button>
            ) : undefined
          }
        />
      )}

      {subHeader && <div className={styles.subHeader}>{subHeader}</div>}

      {loading ? (
        <div
          className={styles.sideList}
          role="status"
          aria-label="正在加载节目内容"
        >
          {Array.from({ length: SIDE_SKELETON_COUNT }, (_, idx) => (
            <div key={idx} className={styles.skeletonSideRow}>
              <Skeleton
                aspectRatio="16/9"
                radius="sm"
                className={styles.skeletonSideThumb}
              />
              <div className={styles.skeletonMeta}>
                <Skeleton width="90%" height={14} radius="sm" />
                <Skeleton width="58%" height={12} radius="sm" />
              </div>
            </div>
          ))}
        </div>
      ) : error ? (
        <StateView
          variant="error"
          compact
          title="节目列表加载失败"
          description={error}
          actionLabel={onRetry ? '重新加载' : undefined}
          onAction={onRetry}
        />
      ) : contents.length === 0 ? (
        <StateView
          variant="empty"
          compact
          icon={<Film size={24} aria-hidden="true" />}
          title="当日暂无节目内容"
          description="可以切换其他日期或通过历史日历查看往期节目。"
        />
      ) : (
        <div className={styles.sideListViewport}>
          <ul className={styles.sideList}>
            {contents.map((item) => (
              <EpisodeRow
                key={item.id}
                item={item}
                broadcastDate={broadcastDate}
                isActive={item.id === activeContentId}
                isSelected={item.playable && selectedIds.has(item.id)}
                isSaved={resolvedSavedIds.has(item.id)}
                batchMode={batchMode}
                historyEntry={historyByContentId.get(item.id)}
                onPlay={onPlay}
                onToggleSelection={toggleItemSelection}
                onToggleBookmark={onToggleBookmark}
                onDownloadSingle={onDownloadSingle}
              />
            ))}
          </ul>
        </div>
      )}
    </section>
  );
}
