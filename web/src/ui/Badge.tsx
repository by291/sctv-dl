import clsx from 'clsx';
import type { ReactNode } from 'react';

import styles from './Badge.module.css';

export type BadgeTone = 'accent' | 'neutral' | 'muted' | 'success' | 'warning' | 'scrim';

export interface BadgeProps {
  tone?: BadgeTone | undefined;
  className?: string | undefined;
  children: ReactNode;
}

const TONE_CLASS: Record<BadgeTone, string | undefined> = {
  accent: styles.accent,
  neutral: styles.neutral,
  muted: styles.muted,
  success: styles.success,
  warning: styles.warning,
  scrim: styles.scrim,
};

/**
 * Compact pill badge used for status tags (`置顶`, `完整版`, `暂不可用`, `已收藏`,
 * `播放中`, and remaining-time overlays).
 */
export function Badge({ tone = 'neutral', className, children }: BadgeProps) {
  return <span className={clsx(styles.badge, TONE_CLASS[tone], className)}>{children}</span>;
}
