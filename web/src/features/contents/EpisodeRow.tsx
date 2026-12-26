import { Checkbox } from '@ark-ui/react/checkbox';
import { Portal } from '@ark-ui/react/portal';
import { Tooltip } from '@ark-ui/react/tooltip';
import type { ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import { AlertCircle, Check, Play } from 'lucide-react';
import { memo } from 'react';

import { formatPublishTime } from '../../shared/format-time.js';
import { CoverImage } from '../../ui/CoverImage.js';
import styles from './EpisodesSection.module.css';

const FULL_EPISODE_PATTERN = /完整版/;
const TOOLTIP_MIN_TITLE_LENGTH = 24;

// Hoisted to module scope so Ark UI's Tooltip Zag machine receives a stable
// positioning reference across re-renders.
const TOOLTIP_POSITIONING = { placement: 'top' } as const;

export interface EpisodeRowProps {
  item: ProgrammeContent;
  isActive: boolean;
  isSelected: boolean;
  batchMode: boolean;
  /** Clamped 0..100 watch progress fill percentage (primitive for `React.memo`). */
  progressPercent: number;
  /** Compact status label shown when the row is not currently playing, or `null`. */
  progressLabel: string | null;
  /** Whether the video has reached the completion threshold. */
  progressCompleted: boolean;
  onPlay: (item: ProgrammeContent) => void;
  onToggleSelection: (contentId: string, nextChecked: boolean) => void;
}

/**
 * Single side-playlist episode row with 16:9 thumbnail, watch progress track,
 * Ark UI tooltip for truncated titles, and overlay batch checkbox.
 *
 * Wrapped in `React.memo` with primitive progress props so 4-second playback
 * history updates never re-render unrelated rows in the playlist.
 */
export const EpisodeRow = memo(function EpisodeRow({
  item,
  isActive,
  isSelected,
  batchMode,
  progressPercent,
  progressLabel,
  progressCompleted,
  onPlay,
  onToggleSelection,
}: EpisodeRowProps) {
  const isPlayable = item.playable;
  const isFullEpisode = FULL_EPISODE_PATTERN.test(item.title);
  const formattedPubTime = formatPublishTime(item.pubTime, 'short');
  const enableTooltip = item.title.length >= TOOLTIP_MIN_TITLE_LENGTH;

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
      {progressPercent > 0 && (
        <span className={styles.progressTrack} aria-hidden="true">
          <span
            className={clsx(
              styles.progressFill,
              progressCompleted && styles.progressFillDone,
            )}
            style={{ width: `${progressPercent}%` }}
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
            progressLabel && (
              <span
                className={clsx(
                  styles.progressText,
                  progressCompleted && styles.progressTextDone,
                )}
              >
                {progressLabel}
              </span>
            )
          )}
        </div>
      </div>
    </button>
  );

  const triggerNode = isPlayable ? (
    playButton
  ) : (
    <div className={styles.unavailableHostSide}>{playButton}</div>
  );

  // Skip mounting Ark UI's Tooltip state machine entirely for short titles
  // that never truncate; for long titles, attach `Tooltip.Trigger` to the
  // focusable `<button>` (or non-disabled wrapper for unplayable rows).
  const interactiveAction = enableTooltip ? (
    <Tooltip.Root
      openDelay={350}
      closeDelay={100}
      positioning={TOOLTIP_POSITIONING}
      lazyMount
      unmountOnExit
    >
      <Tooltip.Trigger asChild>{triggerNode}</Tooltip.Trigger>
      <Portal>
        <Tooltip.Positioner className={styles.tooltipPositioner}>
          <Tooltip.Content className={styles.tooltipContent}>
            {item.title}
          </Tooltip.Content>
        </Tooltip.Positioner>
      </Portal>
    </Tooltip.Root>
  ) : (
    triggerNode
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
    </li>
  );
});
