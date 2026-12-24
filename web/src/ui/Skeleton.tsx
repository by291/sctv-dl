import type { CSSProperties } from 'react';

import styles from './Skeleton.module.css';

/** Corner radius presets for {@link Skeleton}. */
export type SkeletonRadius = 'sm' | 'md' | 'lg' | 'pill' | 'circle';

/**
 * Props accepted by {@link Skeleton}.
 */
export interface SkeletonProps {
  /** Explicit CSS width (e.g. `'100%'`, `180`). */
  width?: string | number | undefined;
  /** Explicit CSS height (e.g. `16`, `'4rem'`). */
  height?: string | number | undefined;
  /** Optional aspect ratio (useful for shimmering video card placeholders). */
  aspectRatio?: string | undefined;
  /** Corner radius preset. Defaults to `'md'`. */
  radius?: SkeletonRadius | undefined;
  /** Optional screen-reader label when this skeleton stands alone. */
  label?: string | undefined;
  /** Optional extra CSS class name. */
  className?: string | undefined;
}

const RADIUS_CLASS: Record<SkeletonRadius, string | undefined> = {
  sm: styles.sm,
  md: styles.md,
  lg: styles.lg,
  pill: styles.pill,
  circle: styles.circle,
};

/**
 * Low-contrast shimmer placeholder mirroring content geometry during fetches.
 */
export function Skeleton({
  width,
  height,
  aspectRatio,
  radius = 'md',
  label,
  className,
}: SkeletonProps) {
  const inlineStyle: CSSProperties = {};

  if (width !== undefined) {
    inlineStyle.width = typeof width === 'number' ? `${width}px` : width;
  }

  if (height !== undefined) {
    inlineStyle.height = typeof height === 'number' ? `${height}px` : height;
  }

  if (aspectRatio !== undefined) {
    inlineStyle.aspectRatio = aspectRatio;
  }

  const classes = [styles.skeleton, RADIUS_CLASS[radius], className]
    .filter(Boolean)
    .join(' ');

  return (
    <span
      className={classes}
      style={inlineStyle}
      role={label ? 'status' : undefined}
      aria-label={label}
      aria-hidden={label ? undefined : true}
    />
  );
}
