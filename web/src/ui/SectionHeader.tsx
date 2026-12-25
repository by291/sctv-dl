import clsx from 'clsx';
import type { ReactNode } from 'react';

import styles from './SectionHeader.module.css';

/** Visual scale presets for {@link SectionHeader}. */
export type SectionHeaderSize = 'md' | 'lg';

/**
 * Props accepted by {@link SectionHeader}.
 */
export interface SectionHeaderProps {
  /** Section heading text. */
  title: string;
  /** Optional DOM `id` attached to the `<h2>` for `aria-labelledby` wiring. */
  titleId?: string | undefined;
  /** Optional count label displayed in a muted pill beside the title. */
  count?: string | number | undefined;
  /** Heading scale preset (`'lg'` for Home shelves, `'md'` for Watch side panels). */
  size?: SectionHeaderSize | undefined;
  /** Optional trailing action slot (e.g. "查看全部" link or batch toggle). */
  action?: ReactNode;
  /** Optional extra CSS class applied to the outer header row. */
  className?: string | undefined;
}

/**
 * Unified section header pairing a crimson vertical accent bar, heading,
 * optional tabular count pill, and trailing action slot across Home and Watch views.
 */
export function SectionHeader({
  title,
  titleId,
  count,
  size = 'lg',
  action,
  className,
}: SectionHeaderProps) {
  return (
    <div className={clsx(styles.header, styles[size], className)}>
      <div className={styles.titleRow}>
        <span className={styles.accentBar} aria-hidden="true" />
        <h2 id={titleId} className={styles.heading}>
          {title}
        </h2>
        {count !== undefined && (
          <span className={styles.countPill}>{count}</span>
        )}
      </div>

      {action && <div className={styles.actionSlot}>{action}</div>}
    </div>
  );
}
