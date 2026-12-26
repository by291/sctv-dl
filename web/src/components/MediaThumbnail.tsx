import clsx from 'clsx';
import { Play, RotateCcw } from 'lucide-react';
import type { ReactNode } from 'react';

import { CoverImage } from '@/ui/CoverImage';
import type { CoverImageRadius } from '@/ui/CoverImage';
import styles from './MediaThumbnail.module.css';

export interface MediaThumbnailProps {
  src: string | null | undefined;
  title: string;
  radius?: CoverImageRadius | undefined;
  priority?: boolean | undefined;
  badge?: ReactNode;
  /** Whether to render the centered hover play/replay overlay. Defaults to `true`. */
  showPlayOverlay?: boolean | undefined;
  /** Visual style of the hover play circle (`'dark'` for compact drawers, `'light'` for cards/episodes). */
  playOverlayTone?: 'dark' | 'light' | undefined;
  /** Clamped 0..100 playback progress percentage (omits bar when `<= 0` or undefined). */
  progressPercent?: number | undefined;
  /** Marks the progress bar and replay icon as finished. */
  completed?: boolean | undefined;
  /** Shows a replay icon instead of play when `completed` is true. */
  replayOnCompleted?: boolean | undefined;
  className?: string | undefined;
}

/**
 * Shared 16:9 media thumbnail combining {@link CoverImage}, an optional hover
 * play/replay indicator, optional corner badge, and a bottom hairline progress bar.
 * Replaces 5 duplicated overlay/progress implementations across Home, Watch, and Drawers.
 */
export function MediaThumbnail({
  src,
  title,
  radius = 'sm',
  priority = false,
  badge,
  showPlayOverlay = true,
  playOverlayTone = 'dark',
  progressPercent = 0,
  completed = false,
  replayOnCompleted = false,
  className,
}: MediaThumbnailProps) {
  const showReplay = completed && replayOnCompleted;
  const iconSize = playOverlayTone === 'light' ? 16 : 14;
  const clampedPercent = Math.min(100, Math.max(0, progressPercent));

  const overlay =
    showPlayOverlay || clampedPercent > 0 ? (
      <>
        {showPlayOverlay && (
          <span className={styles.playOverlay} aria-hidden="true">
            <span
              className={clsx(
                styles.playCircle,
                playOverlayTone === 'light' ? styles.playCircleLight : styles.playCircleDark,
                showReplay && styles.playCircleReplay,
              )}
            >
              {showReplay ? (
                <RotateCcw size={iconSize} />
              ) : (
                <Play size={iconSize} fill="currentColor" />
              )}
            </span>
          </span>
        )}

        {clampedPercent > 0 && (
          <span className={styles.progressTrack} aria-hidden="true">
            <span
              className={clsx(styles.progressFill, completed && styles.progressFillCompleted)}
              style={{ width: `${clampedPercent}%` }}
            />
          </span>
        )}
      </>
    ) : null;

  return (
    <div className={clsx(styles.root, className)}>
      <CoverImage
        src={src}
        title={title}
        radius={radius}
        priority={priority}
        badge={badge}
        overlay={overlay}
      />
    </div>
  );
}
