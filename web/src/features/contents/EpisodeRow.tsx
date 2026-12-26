import { Checkbox } from '@ark-ui/react/checkbox';
import { Portal } from '@ark-ui/react/portal';
import { Tooltip } from '@ark-ui/react/tooltip';
import { sanitizeVideoFilename } from '@sctv/core';
import type { ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import { AlertCircle, Bookmark, Check, Download, Play } from 'lucide-react';

import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { formatPublishTime } from '../../shared/format-time.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { getWatchProgressSummary } from '../history/watch-progress.js';
import styles from './EpisodesSection.module.css';

const FULL_EPISODE_PATTERN = /完整版/;
const TOOLTIP_MIN_TITLE_LENGTH = 24;

export interface EpisodeRowProps {
  item: ProgrammeContent;
  broadcastDate: string | null;
  isActive: boolean;
  isSelected: boolean;
  isSaved?: boolean | undefined;
  batchMode: boolean;
  historyEntry: WatchHistoryEntry | undefined;
  onPlay: (item: ProgrammeContent) => void;
  onToggleSelection: (contentId: string, nextChecked: boolean) => void;
  onToggleBookmark?: ((item: ProgrammeContent) => void) | undefined;
  onDownloadSingle?:
    | ((item: ProgrammeContent, filename: string) => void)
    | undefined;
}

/**
 * Single side-playlist episode row with 16:9 thumbnail, watch progress track,
 * Ark UI tooltip for truncated titles, overlay batch checkbox, subtle saved
 * bookmark marker, and hover quick actions (bookmark + download).
 */
export function EpisodeRow({
  item,
  broadcastDate,
  isActive,
  isSelected,
  isSaved = false,
  batchMode,
  historyEntry,
  onPlay,
  onToggleSelection,
  onToggleBookmark,
  onDownloadSingle,
}: EpisodeRowProps) {
  const isPlayable = item.playable;
  const isFullEpisode = FULL_EPISODE_PATTERN.test(item.title);
  const formattedPubTime = formatPublishTime(item.pubTime, 'short');
  const progress = historyEntry ? getWatchProgressSummary(historyEntry) : null;
  const enableTooltip = item.title.length >= TOOLTIP_MIN_TITLE_LENGTH;
  const filename = sanitizeVideoFilename(item.title, broadcastDate);

  const handlePrimaryClick = () => {
    if (!isPlayable) {
      return;
    }

    if (batchMode) {
      onToggleSelection(item.id, !isSelected);
      return;
    }

    onPlay(item);
  };

  const badge = !isPlayable ? (
    <span
      className={clsx(
        styles.badge,
        styles.badgeUnavailable,
        batchMode && styles.badgeTrailing,
      )}
    >
      <AlertCircle size={11} aria-hidden="true" />
      <span>暂不可用</span>
    </span>
  ) : isFullEpisode ? (
    <span
      className={clsx(
        styles.badge,
        styles.badgeFull,
        batchMode && styles.badgeTrailing,
      )}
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
            className={clsx(
              styles.progressFill,
              historyEntry?.completed && styles.progressFillDone,
            )}
            style={{ width: `${progress.percent}%` }}
          />
        </span>
      )}
    </>
  );

  const playButton = (
    <button
      type="button"
      disabled={!isPlayable}
      aria-label={batchMode ? `切换选择 ${item.title}` : `播放 ${item.title}`}
      className={styles.sidePlayAction}
      onClick={handlePrimaryClick}
    >
      <div className={styles.sideThumb}>
        <CoverImage
          src={item.coverUrl}
          title={item.title}
          radius="sm"
          badge={badge}
          overlay={overlay}
        />
      </div>

      <div className={styles.sideMeta}>
        <span className={styles.title}>{item.title}</span>

        <div className={styles.subMetaRow}>
          {formattedPubTime && (
            <span className={styles.pubTime}>{formattedPubTime}</span>
          )}
          {isSaved && (
            <span
              className={styles.savedMark}
              title="已收藏"
              aria-label="已收藏"
            >
              <Bookmark size={11} fill="currentColor" aria-hidden="true" />
            </span>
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
                className={clsx(
                  styles.progressText,
                  historyEntry?.completed && styles.progressTextDone,
                )}
              >
                {progress.statusLabel}
              </span>
            )
          )}
        </div>
      </div>
    </button>
  );

  // Attach Tooltip.Trigger to the focusable <button> for playable rows, and to
  // a non-disabled wrapper for unplayable rows (browsers suppress pointer
  // events on descendants of `<button disabled>`).
  const interactiveAction = (
    <Tooltip.Root
      openDelay={350}
      closeDelay={100}
      disabled={!enableTooltip}
      positioning={{ placement: 'top' }}
      lazyMount
      unmountOnExit
    >
      <Tooltip.Trigger asChild>
        {isPlayable ? (
          playButton
        ) : (
          <div className={styles.unavailableHostSide}>{playButton}</div>
        )}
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
      className={clsx(
        styles.sideItem,
        isActive && styles.itemActive,
        isSelected && styles.itemSelected,
        !isPlayable && styles.itemUnavailable,
      )}
      data-playable={isPlayable ? 'true' : 'false'}
      data-active={isActive ? 'true' : undefined}
    >
      {batchMode && (
        <Checkbox.Root
          checked={isSelected}
          disabled={!isPlayable}
          onCheckedChange={(details) =>
            onToggleSelection(item.id, details.checked === true)
          }
          className={styles.checkboxSide}
        >
          <Checkbox.Control className={styles.checkboxControl}>
            <Checkbox.Indicator className={styles.checkboxIndicator}>
              <Check size={12} strokeWidth={3} aria-hidden="true" />
            </Checkbox.Indicator>
          </Checkbox.Control>
          <Checkbox.HiddenInput aria-label={`选择 ${item.title}`} />
        </Checkbox.Root>
      )}

      {interactiveAction}

      {/* Rendered as siblings of the play `<button>` to avoid invalid nested buttons. */}
      {!batchMode && isPlayable && (
        <div className={styles.rowActionsSide}>
          {onToggleBookmark && (
            <button
              type="button"
              aria-pressed={isSaved}
              className={clsx(
                styles.actionButtonSide,
                isSaved && styles.actionButtonSideActive,
              )}
              aria-label={isSaved ? `取消收藏 ${item.title}` : `收藏 ${item.title}`}
              title={isSaved ? '取消收藏' : '收藏'}
              onClick={() => onToggleBookmark(item)}
            >
              <Bookmark
                size={14}
                fill={isSaved ? 'currentColor' : 'none'}
                aria-hidden="true"
              />
            </button>
          )}

          <button
            type="button"
            className={styles.actionButtonSide}
            aria-label={`下载 ${item.title}`}
            title={`下载 ${filename}`}
            onClick={() => onDownloadSingle?.(item, filename)}
          >
            <Download size={14} aria-hidden="true" />
          </button>
        </div>
      )}
    </li>
  );
}
