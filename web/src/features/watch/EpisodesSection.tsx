import type { ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import { Check, Download, Film, Minus, X } from 'lucide-react';
import { useCallback, useMemo, useState } from 'react';
import type { ReactNode } from 'react';

import { buildWatchPath } from '@/app/routes';
import { getWatchProgressSummary } from '@/features/library/watch-progress';
import { useShortcuts } from '@/lib/shortcuts';
import { useHistoryStore } from '@/stores/history-store';
import type { WatchHistoryEntry } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { Button } from '@/ui/Button';
import { SectionHeader } from '@/ui/SectionHeader';
import { Skeleton } from '@/ui/Skeleton';
import { StateView } from '@/ui/StateView';
import { EpisodeRow } from './EpisodeRow';
import styles from './EpisodesSection.module.css';

const SKELETON_ROW_COUNT = 6;

export interface EpisodesSectionProps {
  /** Active programme ID used to build canonical `<Link>` episode URLs. */
  programmeId: string;
  /** Resolved broadcast edition ID used to build canonical `<Link>` URLs. */
  dateId: string | null;
  /** Broadcast clips and full episodes returned for the active edition. */
  contents: readonly ProgrammeContent[];
  /** Currently playing content ID highlighted in the list. */
  activeContentId?: string | null | undefined;
  /** Optional custom heading (defaults to `本期节目`). */
  heading?: string | undefined;
  /** Optional sub-header element (e.g. `DateNavigator`) rendered inside the pod. */
  subHeader?: ReactNode;
  loading?: boolean | undefined;
  error?: string | null | undefined;
  onRetry?: (() => void) | undefined;
  onBatchDownload?: ((items: ProgrammeContent[]) => void) | undefined;
  className?: string | undefined;
}

/**
 * Self-contained side-panel episode playlist with internal batch selection
 * mode (automatically exited on edition switch or global `Escape`), recessed
 * `DateNavigator` slot, and `<Link>`-based `EpisodeRow` items.
 */
export function EpisodesSection({
  programmeId,
  dateId,
  contents,
  activeContentId = null,
  heading = '本期节目',
  subHeader,
  loading = false,
  error = null,
  onRetry,
  onBatchDownload,
  className,
}: EpisodesSectionProps) {
  const historyEntries = useHistoryStore((state) => state.entries);
  const isOverlayOpen = useOverlayStore((state) => state.activeOverlay !== null);

  const editionKey = `${programmeId}:${dateId ?? ''}`;
  const [batchState, setBatchState] = useState<{
    editionKey: string;
    active: boolean;
    selectedIds: Set<string>;
  }>(() => ({
    editionKey,
    active: false,
    selectedIds: new Set(),
  }));

  // Derive active batch mode against `editionKey` so switching programme or
  // broadcast edition resets selection synchronously without an extra effect.
  const isCurrentEdition = batchState.editionKey === editionKey;
  const batchMode = isCurrentEdition && batchState.active;
  const selectedIds = useMemo(
    () => (isCurrentEdition ? batchState.selectedIds : new Set<string>()),
    [isCurrentEdition, batchState.selectedIds],
  );

  const exitBatchMode = useCallback(() => {
    setBatchState({
      editionKey,
      active: false,
      selectedIds: new Set(),
    });
  }, [editionKey]);

  // Press `Escape` to exit batch mode when no modal/drawer overlay is open.
  useShortcuts(
    {
      Escape: {
        handler: () => {
          exitBatchMode();
        },
      },
    },
    batchMode && !isOverlayOpen,
  );

  const historyByContentId = useMemo(() => {
    const map = new Map<string, WatchHistoryEntry>();

    for (const entry of historyEntries) {
      if (!map.has(entry.contentId)) {
        map.set(entry.contentId, entry);
      }
    }

    return map;
  }, [historyEntries]);

  const playableItems = useMemo(() => contents.filter((item) => item.playable), [contents]);

  const selectedPlayableItems = useMemo(
    () => playableItems.filter((item) => selectedIds.has(item.id)),
    [playableItems, selectedIds],
  );

  const selectedCount = selectedPlayableItems.length;
  const allPlayableSelected = playableItems.length > 0 && selectedCount === playableItems.length;
  const partiallySelected = selectedCount > 0 && !allPlayableSelected;

  const toggleItemSelection = useCallback(
    (contentId: string, nextChecked: boolean) => {
      setBatchState((prev) => {
        const base = prev.editionKey === editionKey ? prev.selectedIds : new Set<string>();
        const next = new Set(base);
        if (nextChecked) {
          next.add(contentId);
        } else {
          next.delete(contentId);
        }
        return { editionKey, active: true, selectedIds: next };
      });
    },
    [editionKey],
  );

  const handleToggleSelectAll = () => {
    setBatchState({
      editionKey,
      active: true,
      selectedIds: allPlayableSelected ? new Set() : new Set(playableItems.map((item) => item.id)),
    });
  };

  const handleConfirmBatchDownload = () => {
    if (selectedPlayableItems.length === 0) {
      return;
    }

    onBatchDownload?.(selectedPlayableItems);
    exitBatchMode();
  };

  const hasInteractiveContents = !loading && !error && contents.length > 0;

  return (
    <section className={clsx(styles.section, className)} aria-label={heading}>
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
                (allPlayableSelected || partiallySelected) && styles.selectAllBoxActive,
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

            <Button
              variant="ghost"
              size="sm"
              pill
              leftIcon={<X size={14} aria-hidden="true" />}
              onClick={exitBatchMode}
            >
              取消
            </Button>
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
                onClick={() => {
                  setBatchState({
                    editionKey,
                    active: true,
                    selectedIds: new Set(),
                  });
                }}
              >
                批量下载
              </Button>
            ) : undefined
          }
        />
      )}

      {subHeader && <div className={styles.subHeader}>{subHeader}</div>}

      {loading ? (
        <div className={styles.list} role="status" aria-label="正在加载节目内容">
          {Array.from({ length: SKELETON_ROW_COUNT }, (_, idx) => (
            <div key={idx} className={styles.skeletonRow}>
              <Skeleton aspectRatio="16/9" radius="sm" className={styles.skeletonThumb} />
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
        <div className={styles.listViewport}>
          <ul className={styles.list}>
            {contents.map((item) => {
              const isActive = item.id === activeContentId;
              const historyEntry = historyByContentId.get(item.id);
              const progress = historyEntry ? getWatchProgressSummary(historyEntry) : null;
              const href = dateId
                ? buildWatchPath({
                    programmeId,
                    dateId,
                    videoId: item.id,
                  })
                : null;

              return (
                <EpisodeRow
                  key={item.id}
                  item={item}
                  href={href}
                  isActive={isActive}
                  isSelected={item.playable && selectedIds.has(item.id)}
                  batchMode={batchMode}
                  progressPercent={progress?.percent ?? 0}
                  progressLabel={isActive ? null : progress?.statusLabel || null}
                  progressCompleted={Boolean(historyEntry?.completed)}
                  onToggleSelection={toggleItemSelection}
                />
              );
            })}
          </ul>
        </div>
      )}
    </section>
  );
}
