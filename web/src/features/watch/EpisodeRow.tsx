import { Checkbox } from '@ark-ui/react/checkbox';
import { Portal } from '@ark-ui/react/portal';
import { Tooltip } from '@ark-ui/react/tooltip';
import type { ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import { AlertCircle, Check } from 'lucide-react';
import { memo } from 'react';
import { Link } from 'react-router';

import { MediaThumbnail } from '@/components/MediaThumbnail';
import { formatPublishTime } from '@/lib/format-time';
import { Badge } from '@/ui/Badge';
import styles from './EpisodesSection.module.css';

const FULL_EPISODE_PATTERN = /完整版/;
const TOOLTIP_MIN_TITLE_LENGTH = 24;
const TOOLTIP_POSITIONING = { placement: 'top' } as const;

export interface EpisodeRowProps {
  item: ProgrammeContent;
  /** Canonical watch route used for native `<Link>` navigation outside batch mode. */
  href: string | null;
  isActive: boolean;
  isSelected: boolean;
  batchMode: boolean;
  progressPercent: number;
  progressLabel: string | null;
  progressCompleted: boolean;
  onToggleSelection: (contentId: string, nextChecked: boolean) => void;
}

/**
 * Single side-playlist episode row with shared `MediaThumbnail`, Ark UI
 * tooltip for truncated titles, native `<Link>` playback navigation, and
 * overlay batch selection checkbox.
 *
 * Wrapped in `React.memo` with primitive progress props so 4-second playback
 * history ticks never re-render unrelated rows.
 */
export const EpisodeRow = memo(function EpisodeRow({
  item,
  href,
  isActive,
  isSelected,
  batchMode,
  progressPercent,
  progressLabel,
  progressCompleted,
  onToggleSelection,
}: EpisodeRowProps) {
  const isPlayable = item.playable;
  const isFullEpisode = FULL_EPISODE_PATTERN.test(item.title);
  const formattedPubTime = formatPublishTime(item.pubTime, 'short');
  const enableTooltip = item.title.length >= TOOLTIP_MIN_TITLE_LENGTH;

  const badge = !isPlayable ? (
    <Badge tone="warning" className={batchMode ? styles.badgeTrailing : undefined}>
      <AlertCircle size={11} aria-hidden="true" />
      <span>暂不可用</span>
    </Badge>
  ) : isFullEpisode ? (
    <Badge tone="scrim" className={batchMode ? styles.badgeTrailing : undefined}>
      完整版
    </Badge>
  ) : null;

  const rowContent = (
    <>
      <div className={styles.thumb}>
        <MediaThumbnail
          src={item.coverUrl}
          title={item.title}
          radius="sm"
          badge={badge}
          showPlayOverlay={isPlayable && !batchMode}
          playOverlayTone="light"
          progressPercent={progressPercent}
          completed={progressCompleted}
        />
      </div>

      <div className={styles.meta}>
        <span className={styles.title}>{item.title}</span>

        <div className={styles.subMetaRow}>
          {formattedPubTime && <span className={styles.pubTime}>{formattedPubTime}</span>}
          {isActive ? (
            <Badge tone="accent">
              <span className={styles.playingBars} aria-hidden="true">
                <span className={styles.playingBar} />
                <span className={styles.playingBar} />
                <span className={styles.playingBar} />
              </span>
              <span>播放中</span>
            </Badge>
          ) : (
            progressLabel && (
              <span
                className={clsx(styles.progressText, progressCompleted && styles.progressTextDone)}
              >
                {progressLabel}
              </span>
            )
          )}
        </div>
      </div>
    </>
  );

  // Keep `rowContent` mounted directly inside `<li>` and render the interactive
  // trigger as a stretched overlay so toggling batch mode switches `<Link>` <->
  // `<button>` without remounting thumbnails, covers, or playing indicators.
  const triggerNode =
    isPlayable && !batchMode && href ? (
      <Link to={href} aria-label={`播放 ${item.title}`} className={styles.rowTrigger} />
    ) : isPlayable ? (
      <button
        type="button"
        aria-label={batchMode ? `切换选择 ${item.title}` : `播放 ${item.title}`}
        className={styles.rowTrigger}
        onClick={() => {
          if (batchMode) {
            onToggleSelection(item.id, !isSelected);
          }
        }}
      />
    ) : (
      <div className={clsx(styles.rowTrigger, styles.unavailableHost)}>
        <button
          type="button"
          disabled
          aria-label={batchMode ? `切换选择 ${item.title}` : `播放 ${item.title}`}
          className={styles.rowTriggerButton}
        />
      </div>
    );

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
          <Tooltip.Content className={styles.tooltipContent}>{item.title}</Tooltip.Content>
        </Tooltip.Positioner>
      </Portal>
    </Tooltip.Root>
  ) : (
    triggerNode
  );

  return (
    <li
      className={clsx(
        styles.item,
        isActive && styles.itemActive,
        isSelected && styles.itemSelected,
        !isPlayable && styles.itemUnavailable,
      )}
      data-playable={isPlayable ? 'true' : 'false'}
      data-active={isActive ? 'true' : undefined}
    >
      <div className={styles.rowContent}>{rowContent}</div>

      {interactiveAction}

      {batchMode && (
        <Checkbox.Root
          checked={isSelected}
          disabled={!isPlayable}
          onCheckedChange={(details) => onToggleSelection(item.id, details.checked === true)}
          className={styles.checkbox}
        >
          <Checkbox.Control className={styles.checkboxControl}>
            <Checkbox.Indicator className={styles.checkboxIndicator}>
              <Check size={12} strokeWidth={3} aria-hidden="true" />
            </Checkbox.Indicator>
          </Checkbox.Control>
          <Checkbox.HiddenInput aria-label={`选择 ${item.title}`} />
        </Checkbox.Root>
      )}
    </li>
  );
});
