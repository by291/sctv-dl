import clsx from 'clsx';
import type { ButtonHTMLAttributes, Ref } from 'react';

import styles from './IconButton.module.css';

export type IconButtonVariant = 'ghost' | 'surface' | 'danger-ghost' | 'scrim';
export type IconButtonSize = 'sm' | 'md' | 'lg';

/**
 * Props accepted by {@link IconButton}. Always requires `aria-label` so
 * icon-only controls stay accessible across headers, drawers, and cards.
 */
export interface IconButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  ref?: Ref<HTMLButtonElement> | undefined;
  'aria-label': string;
  variant?: IconButtonVariant | undefined;
  size?: IconButtonSize | undefined;
  active?: boolean | undefined;
}

const VARIANT_CLASS: Record<IconButtonVariant, string | undefined> = {
  ghost: styles.ghost,
  surface: styles.surface,
  'danger-ghost': styles.dangerGhost,
  scrim: styles.scrim,
};

const SIZE_CLASS: Record<IconButtonSize, string | undefined> = {
  sm: styles.sm,
  md: styles.md,
  lg: styles.lg,
};

/**
 * Circular icon-only button primitive shared by `AppHeader`, `WatchPage`,
 * `VideoDrawer`, `ProgrammeGallery`, and `SpotlightCarousel`.
 */
export function IconButton({
  ref,
  variant = 'ghost',
  size = 'md',
  active = false,
  className,
  type = 'button',
  children,
  ...rest
}: IconButtonProps) {
  return (
    <button
      ref={ref}
      type={type}
      className={clsx(
        styles.button,
        VARIANT_CLASS[variant],
        SIZE_CLASS[size],
        active && styles.active,
        className,
      )}
      {...rest}
    >
      {children}
    </button>
  );
}
