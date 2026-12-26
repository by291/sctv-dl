import clsx from 'clsx';
import { X } from 'lucide-react';
import { Link } from 'react-router';

import { IconButton } from '@/ui/IconButton';
import { MediaThumbnail } from './MediaThumbnail';
import styles from './VideoListItem.module.css';

export interface VideoListItemProps {
  /** Target watch route navigated to via native React Router `<Link>`. */
  to: string;
  /** Accessible label for the primary navigation link. */
  actionLabel: string;
  coverUrl: string | null;
  title: string;
  /** Compact metadata line above the title (e.g. `四川新闻联播 · 2026-12-26`). */
  eyebrow: string;
  /** Optional 0..100 progress bar percentage. */
  progressPercent?: number | undefined;
  /** Optional status text below the title (e.g. `01:20 / 05:00` or `已看完`). */
  progressLabel?: string | null | undefined;
  completed?: boolean | undefined;
  /** Fired when clicking the link (e.g. to close the containing drawer). */
  onNavigate?: (() => void) | undefined;
  /** Accessible label for the trailing remove button. */
  removeLabel: string;
  /** Callback invoked when removing this item. */
  onRemove: () => void;
}

/**
 * Shared horizontal video row rendered inside Saved Videos and Watch History
 * drawers. Uses native `<Link>` for Cmd/Ctrl-click new-tab support.
 */
export function VideoListItem({
  to,
  actionLabel,
  coverUrl,
  title,
  eyebrow,
  progressPercent = 0,
  progressLabel,
  completed = false,
  onNavigate,
  removeLabel,
  onRemove,
}: VideoListItemProps) {
  return (
    <li className={styles.item}>
      <Link to={to} className={styles.entryLink} aria-label={actionLabel} onClick={onNavigate}>
        <div className={styles.thumb}>
          <MediaThumbnail
            src={coverUrl}
            title={title}
            radius="sm"
            progressPercent={progressPercent}
            completed={completed}
          />
        </div>

        <div className={styles.meta}>
          <p className={styles.eyebrow}>{eyebrow}</p>
          <p className={styles.title}>{title}</p>
          {progressLabel && (
            <p className={clsx(styles.progressText, completed && styles.progressTextCompleted)}>
              {progressLabel}
            </p>
          )}
        </div>
      </Link>

      <IconButton
        variant="danger-ghost"
        size="sm"
        className={styles.removeButton}
        aria-label={removeLabel}
        title={removeLabel}
        onClick={onRemove}
      >
        <X size={15} aria-hidden="true" />
      </IconButton>
    </li>
  );
}
