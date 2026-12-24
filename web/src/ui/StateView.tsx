import { AlertCircle, Inbox, WifiOff } from 'lucide-react';
import type { ReactNode } from 'react';

import { Button } from './Button.js';
import styles from './StateView.module.css';

/** Semantic state modes supported by {@link StateView}. */
export type StateViewVariant = 'empty' | 'error' | 'offline';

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
  /** Optional secondary control rendered alongside the primary button. */
  secondaryAction?: ReactNode;
  /** Uses tighter padding suited for side panels or inline sections. */
  compact?: boolean | undefined;
  /** Optional extra CSS class name. */
  className?: string | undefined;
}

function renderDefaultIcon(variant: StateViewVariant): ReactNode {
  switch (variant) {
    case 'error':
      return <AlertCircle size={24} aria-hidden="true" />;
    case 'offline':
      return <WifiOff size={24} aria-hidden="true" />;
    case 'empty':
      return <Inbox size={24} aria-hidden="true" />;
  }
}

const HALO_CLASS: Record<StateViewVariant, string | undefined> = {
  empty: styles.haloEmpty,
  error: styles.haloError,
  offline: styles.haloOffline,
};

/**
 * Unified empty, error, and offline presentation block providing calm visual
 * hierarchy and direct recovery actions across gallery, date, and player views.
 */
export function StateView({
  variant = 'empty',
  title,
  description,
  icon,
  actionLabel,
  onAction,
  secondaryAction,
  compact = false,
  className,
}: StateViewProps) {
  const classes = [styles.container, compact && styles.compact, className]
    .filter(Boolean)
    .join(' ');
  const haloClasses = [styles.iconHalo, HALO_CLASS[variant]]
    .filter(Boolean)
    .join(' ');

  return (
    <div
      className={classes}
      role={variant === 'empty' ? 'status' : 'alert'}
    >
      <div className={haloClasses}>{icon ?? renderDefaultIcon(variant)}</div>
      <h3 className={styles.title}>{title}</h3>
      {description && <p className={styles.description}>{description}</p>}
      {(actionLabel && onAction) || secondaryAction ? (
        <div className={styles.actions}>
          {actionLabel && onAction && (
            <Button variant="primary" pill size={compact ? 'sm' : 'md'} onClick={onAction}>
              {actionLabel}
            </Button>
          )}
          {secondaryAction}
        </div>
      ) : null}
    </div>
  );
}
