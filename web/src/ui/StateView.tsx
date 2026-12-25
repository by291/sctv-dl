import clsx from 'clsx';
import { AlertCircle, Inbox } from 'lucide-react';
import type { ReactNode } from 'react';

import { Button } from './Button.js';
import styles from './StateView.module.css';

/** Semantic state modes supported by {@link StateView}. */
export type StateViewVariant = 'empty' | 'error';

/**
 * Props accepted by {@link StateView}.
 */
export interface StateViewProps {
  /** Determines default icon, tint halo, and ARIA live role. Defaults to `'empty'`. */
  variant?: StateViewVariant | undefined;
  /** Primary short headline explaining the current state. */
  title: string;
  /** Optional supporting explanation or recovery hint. */
  description?: string | undefined;
  /** Optional custom icon overriding the variant default. */
  icon?: ReactNode;
  /** Label for the primary recovery/action button. */
  actionLabel?: string | undefined;
  /** Callback invoked when the primary action button is clicked. */
  onAction?: (() => void) | undefined;
  /** Uses tighter padding suited for side panels or inline sections. */
  compact?: boolean | undefined;
  /** Optional extra CSS class name. */
  className?: string | undefined;
}

const HALO_CLASS: Record<StateViewVariant, string | undefined> = {
  empty: styles.haloEmpty,
  error: styles.haloError,
};

/**
 * Unified empty and error presentation block providing calm visual hierarchy
 * and direct recovery actions across gallery, date, and player views.
 */
export function StateView({
  variant = 'empty',
  title,
  description,
  icon,
  actionLabel,
  onAction,
  compact = false,
  className,
}: StateViewProps) {
  const defaultIcon =
    variant === 'error' ? (
      <AlertCircle size={24} aria-hidden="true" />
    ) : (
      <Inbox size={24} aria-hidden="true" />
    );

  return (
    <div
      className={clsx(styles.container, compact && styles.compact, className)}
      role={variant === 'empty' ? 'status' : 'alert'}
    >
      <div className={clsx(styles.iconHalo, HALO_CLASS[variant])}>
        {icon ?? defaultIcon}
      </div>
      <h3 className={styles.title}>{title}</h3>
      {description && <p className={styles.description}>{description}</p>}
      {actionLabel && onAction && (
        <div className={styles.actions}>
          <Button
            variant="primary"
            pill
            size={compact ? 'sm' : 'md'}
            onClick={onAction}
          >
            {actionLabel}
          </Button>
        </div>
      )}
    </div>
  );
}
