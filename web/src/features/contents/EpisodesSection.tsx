import { Checkbox } from '@ark-ui/react/checkbox';
import { Portal } from '@ark-ui/react/portal';
import { Tooltip } from '@ark-ui/react/tooltip';
import { sanitizeVideoFilename } from '@sctv/core';
import type { ProgrammeContent } from '@sctv/core';
import {
  AlertCircle,
  Check,
  Download,
  Minus,
  Play,
  X,
} from 'lucide-react';
import type { ReactNode } from 'react';
import { useMemo, useState } from 'react';

import { useWatchHistoryStore } from '../../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { Button } from '../../ui/Button.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { StateView } from '../../ui/StateView.js';
import { getWatchProgressSummary } from '../history/watch-progress.js';
import styles from './EpisodesSection.module.css';

/** Layout variants for {@link EpisodesSection}. */
export type EpisodesLayout = 'side' | 'cinema';

/**
 * Props accepted by {@link EpisodesSection}.
 */
export interface EpisodesSectionProps {
  /** Episodes and clips belonging to the active broadcast edition. */
  contents: readonly ProgrammeContent[];
  /** Playlist column (`side`) or Apple TV 4-column card grid (`cinema`). */
  layout: EpisodesLayout;
  /** Currently playing content ID used to highlight the active row/card. */
  activeContentId?: string | null | undefined;
  /** Broadcast date (`YYYY-MM-DD`) passed into `sanitizeVideoFilename`. */
  broadcastDate?: string | null | undefined;
  /** Optional watch history override; defaults to `useWatchHistoryStore`. */
  historyEntries?: readonly WatchHistoryEntry[] | undefined;
  /** Shows layout-matched shimmer placeholders while fetching episodes. */
  loading?: boolean | undefined;
  /** Error message rendered inside a retryable {@link StateView}. */
  error?: string | null | undefined;
  /** Retries the episode list request after an error. */
  onRetry?: (() => void) | undefined;
  /** Fired when the user selects a playable item to watch. */
  onPlay: (content: ProgrammeContent) => void;
  /** Fired when clicking an item's hover single-download icon button. */
  onDownloadSingle?:
    | ((content: ProgrammeContent, filename: string) => void)
    | undefined;
  /** Fired with the selected playable episodes when confirming batch download. */
  onBatchDownload?: ((items: ProgrammeContent[]) => void) | undefined;
  /** Optional section heading. Defaults to `'本期节目'`. */
  heading?: string | undefined;
  /** Optional control row rendered directly beneath the section header (e.g. DateNavigator). */
  subHeader?: ReactNode;
  /** Optional controlled batch selection mode flag. */
  batchMode?: boolean | undefined;
  /** Callback fired when toggling batch selection mode in controlled usage. */
  onBatchModeChange?: ((next: boolean) => void) | undefined;
  /** Optional controlled set of selected episode IDs. */
  selectedIds?: ReadonlySet<string> | undefined;
  /** Callback fired when selected episode IDs change in controlled usage. */
  onSelectedIdsChange?: ((next: Set<string>) => void) | undefined;
  /** Optional extra CSS class applied to the section wrapper. */
  className?: string | undefined;
}

const FULL_EPISODE_PATTERN = /完整版|全集/;
const TOOLTIP_MIN_TITLE_LENGTH = 24;
const SIDE_SKELETON_COUNT = 6;
const CINEMA_SKELETON_COUNT = 8;

/**
 * Trims a raw `pubTime` string into a concise display label (date + hour:minute
 * when present) without failing on varying upstream formats.
 */
function formatPublishTime(pubTime: string | null): string | null {
  if (!pubTime) {
    return null;
  }

  const trimmed = pubTime.trim();
  if (!trimmed) {
    return null;
  }

  const dateTimeMatch = /^(\d{4})-(\d{2})-(\d{2})\s+(\d{2}:\d{2})/.exec(trimmed);
  if (dateTimeMatch) {
    return `${dateTimeMatch[2]}-${dateTimeMatch[3]} ${dateTimeMatch[4]}`;
  }

  return trimmed;
}

/**
 * Episodes and clips section shared by the Watch View's `side` playlist and
 * `cinema` 4-column card grid.
 *
 * Clean-by-default design: no selection checkboxes appear until the user clicks
 * `批量下载`. Single-download buttons sit as sibling controls (never nested
 * inside another `<button>`), and unplayable rows (`playable: false`) display
 * an unavailable badge and cannot be played, selected, or downloaded.
 */
export function EpisodesSection({
  contents,
  layout,
  activeContentId = null,
  broadcastDate = null,
  historyEntries: historyEntriesProp,
  loading = false,
  error = null,
  onRetry,
  onPlay,
  onDownloadSingle,
  onBatchDownload,
  heading = '本期节目',
  subHeader,
  batchMode: batchModeProp,
  onBatchModeChange,
  selectedIds: selectedIdsProp,
  onSelectedIdsChange,
  className,
}: EpisodesSectionProps) {
  // Read the stable array reference from Zustand v5 so selectors never allocate.
  const storeEntries = useWatchHistoryStore((state) => state.entries);
  const sourceHistory = historyEntriesProp ?? storeEntries;

  const [internalBatchMode, setInternalBatchMode] = useState(false);
  const [internalSelectedIds, setInternalSelectedIds] = useState<Set<string>>(
    () => new Set(),
  );

  // Support both uncontrolled (isolated) and controlled (WatchView + BatchActionPill)
  // batch selection so Escape and date resets stay synchronized cleanly.
  const batchMode = batchModeProp ?? internalBatchMode;
  const selectedIds = selectedIdsProp ?? internalSelectedIds;

  const setBatchMode = (next: boolean) => {
    if (onBatchModeChange) {
      onBatchModeChange(next);
    } else {
      setInternalBatchMode(next);
    }
  };

  const setSelectedIds = (
    updater: Set<string> | ((prev: ReadonlySet<string>) => Set<string>),
  ) => {
    if (onSelectedIdsChange) {
      const next = typeof updater === 'function' ? updater(selectedIds) : updater;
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
      return;
    }

    setSelectedIds(new Set(playableItems.map((item) => item.id)));
  };

  const handleConfirmBatchDownload = () => {
    if (selectedPlayableItems.length === 0) {
      return;
    }

    onBatchDownload?.(selectedPlayableItems);
  };

  const sectionClasses = [
    styles.section,
    layout === 'side' ? styles.sideSection : styles.cinemaSection,
    className,
  ]
    .filter(Boolean)
    .join(' ');

  return (
    <section
      className={sectionClasses}
      data-layout={layout}
      aria-label={heading}
    >
      <div className={styles.header}>
        {batchMode && !loading && !error && contents.length > 0 ? (
          <button
            type="button"
            className={styles.selectAllButton}
            disabled={playableItems.length === 0}
            onClick={handleToggleSelectAll}
          >
            <span
              className={
                allPlayableSelected || partiallySelected
                  ? `${styles.selectAllBox} ${styles.selectAllBoxActive}`
                  : styles.selectAllBox
              }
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
        ) : (
          <div className={styles.titleRow}>
            <span className={styles.accentBar} aria-hidden="true" />
            <h2 className={styles.heading}>{heading}</h2>
            {!loading && contents.length > 0 && (
              <span className={styles.countPill}>{contents.length}</span>
            )}
          </div>
        )}

        {!loading && !error && contents.length > 0 && (
          <div className={styles.toolbar}>
            {batchMode ? (
              <>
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
              </>
            ) : (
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
            )}
          </div>
        )}
      </div>

      {subHeader && <div className={styles.subHeader}>{subHeader}</div>}

      {loading ? (
        <div
          className={layout === 'side' ? styles.sideList : styles.cinemaGrid}
          role="status"
          aria-label="正在加载节目内容"
        >
          {Array.from(
            {
              length:
                layout === 'side' ? SIDE_SKELETON_COUNT : CINEMA_SKELETON_COUNT,
            },
            (_, idx) => (
              <div
                key={idx}
                className={
                  layout === 'side'
                    ? styles.skeletonSideRow
                    : styles.skeletonCinemaCard
                }
              >
                <Skeleton
                  aspectRatio="16/9"
                  radius={layout === 'side' ? 'sm' : 'md'}
                  className={
                    layout === 'side'
                      ? styles.skeletonSideThumb
                      : styles.skeletonCinemaThumb
                  }
                />
                <div className={styles.skeletonMeta}>
                  <Skeleton width="90%" height={14} radius="sm" />
                  <Skeleton width="58%" height={12} radius="sm" />
                </div>
              </div>
            ),
          )}
        </div>
      ) : error ? (
        <StateView
          variant="error"
          compact={layout === 'side'}
          title="节目列表加载失败"
          description={error}
          actionLabel={onRetry ? '重新加载' : undefined}
          onAction={onRetry}
        />
      ) : contents.length === 0 ? (
        <StateView
          variant="empty"
          compact={layout === 'side'}
          title="当日暂无节目内容"
          description="可以切换其他日期或通过历史日历查看往期节目。"
        />
      ) : (
        <div
          className={
            layout === 'side' ? styles.sideListViewport : styles.cinemaListWrap
          }
        >
          <ul
            className={layout === 'side' ? styles.sideList : styles.cinemaGrid}
          >
          {contents.map((item) => {
            const isPlayable = item.playable;
            const isActive = item.id === activeContentId;
            const isSelected = isPlayable && selectedIds.has(item.id);
            const isFullEpisode = FULL_EPISODE_PATTERN.test(item.title);
            const formattedPubTime = formatPublishTime(item.pubTime);
            const historyEntry = historyByContentId.get(item.id);
            const progress = historyEntry
              ? getWatchProgressSummary(historyEntry)
              : null;
            const enableTooltip = item.title.length >= TOOLTIP_MIN_TITLE_LENGTH;
            const filename = sanitizeVideoFilename(item.title, broadcastDate);

            const handlePrimaryClick = () => {
              if (!isPlayable) {
                return;
              }

              if (batchMode) {
                toggleItemSelection(item.id, !isSelected);
                return;
              }

              onPlay(item);
            };

            const badgeTrailingClass = batchMode ? ` ${styles.badgeTrailing}` : '';
            const badge = !isPlayable ? (
              <span
                className={`${styles.badge} ${styles.badgeUnavailable}${badgeTrailingClass}`}
              >
                <AlertCircle size={11} aria-hidden="true" />
                <span>暂不可用</span>
              </span>
            ) : isFullEpisode ? (
              <span
                className={`${styles.badge} ${styles.badgeFull}${badgeTrailingClass}`}
              >
                完整版
              </span>
            ) : null;

            const overlay = (
              <>
                {isPlayable && !batchMode && (
                  <span className={styles.playOverlay} aria-hidden="true">
                    <span className={styles.playCircle}>
                      <Play size={14} fill="currentColor" />
                    </span>
                  </span>
                )}
                {progress && progress.percent > 0 && (
                  <span className={styles.progressTrack} aria-hidden="true">
                    <span
                      className={
                        historyEntry?.completed
                          ? `${styles.progressFill} ${styles.progressFillDone}`
                          : styles.progressFill
                      }
                      style={{ width: `${progress.percent}%` }}
                    />
                  </span>
                )}
              </>
            );

            const actionBody = (
              <>
                <div
                  className={
                    layout === 'side' ? styles.sideThumb : styles.cinemaThumb
                  }
                >
                  <CoverImage
                    src={item.coverUrl}
                    title={item.title}
                    radius={layout === 'side' ? 'sm' : 'md'}
                    badge={badge}
                    overlay={overlay}
                  />
                </div>

                <div
                  className={
                    layout === 'side' ? styles.sideMeta : styles.cinemaMeta
                  }
                >
                  <span className={styles.title}>{item.title}</span>

                  <div className={styles.subMetaRow}>
                    {formattedPubTime && (
                      <span className={styles.pubTime}>{formattedPubTime}</span>
                    )}
                    {isActive ? (
                      <span className={styles.playingTag}>
                        <span className={styles.playingBars} aria-hidden="true">
                          <span className={styles.playingBar} />
                          <span className={styles.playingBar} />
                          <span className={styles.playingBar} />
                        </span>
                        <span>播放中</span>
                      </span>
                    ) : (
                      progress?.statusLabel && (
                        <span
                          className={
                            historyEntry?.completed
                              ? `${styles.progressText} ${styles.progressTextDone}`
                              : styles.progressText
                          }
                        >
                          {progress.statusLabel}
                        </span>
                      )
                    )}
                  </div>
                </div>
              </>
            );

            const playButton = (
              <button
                type="button"
                disabled={!isPlayable}
                aria-label={
                  batchMode ? `切换选择 ${item.title}` : `播放 ${item.title}`
                }
                className={
                  layout === 'side'
                    ? styles.sidePlayAction
                    : styles.cinemaPlayAction
                }
                onClick={handlePrimaryClick}
              >
                {actionBody}
              </button>
            );

            // Attach Tooltip.Trigger to the focusable <button> for playable rows
            // (so keyboard focus and pointer hover both open it), and to a
            // non-disabled wrapper for unplayable rows (browsers suppress pointer
            // events on descendants of <button disabled>).
            const interactiveAction = isPlayable ? (
              <Tooltip.Root
                openDelay={350}
                closeDelay={100}
                disabled={!enableTooltip}
                positioning={{ placement: 'top' }}
                lazyMount
                unmountOnExit
              >
                <Tooltip.Trigger asChild>{playButton}</Tooltip.Trigger>
                <Portal>
                  <Tooltip.Positioner className={styles.tooltipPositioner}>
                    <Tooltip.Content className={styles.tooltipContent}>
                      {item.title}
                    </Tooltip.Content>
                  </Tooltip.Positioner>
                </Portal>
              </Tooltip.Root>
            ) : (
              <Tooltip.Root
                openDelay={350}
                closeDelay={100}
                disabled={!enableTooltip}
                positioning={{ placement: 'top' }}
                lazyMount
                unmountOnExit
              >
                <Tooltip.Trigger asChild>
                  <div
                    className={
                      layout === 'side'
                        ? styles.unavailableHostSide
                        : styles.unavailableHostCinema
                    }
                  >
                    {playButton}
                  </div>
                </Tooltip.Trigger>
                <Portal>
                  <Tooltip.Positioner className={styles.tooltipPositioner}>
                    <Tooltip.Content className={styles.tooltipContent}>
                      {item.title}
                    </Tooltip.Content>
                  </Tooltip.Positioner>
                </Portal>
              </Tooltip.Root>
            );

            return (
              <li
                key={item.id}
                className={[
                  layout === 'side' ? styles.sideItem : styles.cinemaCard,
                  isActive && styles.itemActive,
                  isSelected && styles.itemSelected,
                  !isPlayable && styles.itemUnavailable,
                ]
                  .filter(Boolean)
                  .join(' ')}
                data-playable={isPlayable ? 'true' : 'false'}
                data-active={isActive ? 'true' : undefined}
              >
                {batchMode && (
                  <Checkbox.Root
                    checked={isSelected}
                    disabled={!isPlayable}
                    onCheckedChange={(details) =>
                      toggleItemSelection(item.id, details.checked === true)
                    }
                    className={
                      layout === 'side'
                        ? styles.checkboxSide
                        : styles.checkboxCinema
                    }
                  >
                    <Checkbox.Control className={styles.checkboxControl}>
                      <Checkbox.Indicator className={styles.checkboxIndicator}>
                        <Check size={12} strokeWidth={3} aria-hidden="true" />
                      </Checkbox.Indicator>
                    </Checkbox.Control>
                    <Checkbox.HiddenInput
                      aria-label={`选择 ${item.title}`}
                    />
                  </Checkbox.Root>
                )}

                {interactiveAction}

                {/* Rendered as a sibling of the play `<button>` to avoid invalid nested buttons. */}
                {!batchMode && isPlayable && (
                  <button
                    type="button"
                    className={
                      layout === 'side'
                        ? styles.downloadButtonSide
                        : styles.downloadButtonCinema
                    }
                    aria-label={`下载 ${item.title}`}
                    title={`下载 ${filename}`}
                    onClick={() => onDownloadSingle?.(item, filename)}
                  >
                    <Download size={15} aria-hidden="true" />
                  </button>
                )}
              </li>
            );
          })}
          </ul>
        </div>
      )}
    </section>
  );
}
