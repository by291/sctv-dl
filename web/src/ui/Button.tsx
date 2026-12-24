import { Loader2 } from 'lucide-react';
import { forwardRef } from 'react';
import type { ButtonHTMLAttributes, ReactNode } from 'react';

import styles from './Button.module.css';

/** Visual emphasis levels for {@link Button}. */
export type ButtonVariant =
  | 'primary'
  | 'secondary'
  | 'ghost'
  | 'danger'
  | 'accent-soft';

/** Sizing presets for {@link Button}. */
export type ButtonSize = 'sm' | 'md' | 'lg' | 'icon';

/**
 * Props accepted by {@link Button}.
 */
export interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  /** Visual variant. Defaults to `'secondary'`. */
  variant?: ButtonVariant | undefined;
  /** Size preset. Defaults to `'md'`. */
  size?: ButtonSize | undefined;
  /** Renders a full capsule (`9999px`) radius suited for consumer media CTAs. */
  pill?: boolean | undefined;
  /** Displays a spinner, sets `aria-busy`, and disables interaction. */
  loading?: boolean | undefined;
  /** Optional leading icon rendered before label text. */
  leftIcon?: ReactNode;
  /** Optional trailing icon rendered after label text. */
  rightIcon?: ReactNode;
}

function joinClassNames(...parts: Array<string | false | undefined>): string {
  return parts.filter(Boolean).join(' ');
}

const VARIANT_CLASS: Record<ButtonVariant, string | undefined> = {
  primary: styles.primary,
  secondary: styles.secondary,
  ghost: styles.ghost,
  danger: styles.danger,
  'accent-soft': styles.accentSoft,
};

const SIZE_CLASS: Record<ButtonSize, string | undefined> = {
  sm: styles.sm,
  md: styles.md,
  lg: styles.lg,
  icon: styles.icon,
};

/**
 * Shared accessible button primitive supporting media-app emphasis variants,
 * capsule pills, icon-only controls, and inline loading indicators.
 * Defaults `type` to `'button'` to prevent accidental form submissions.
 */
export const Button = forwardRef<HTMLButtonElement, ButtonProps>(function Button(
  {
    variant = 'secondary',
    size = 'md',
    pill = false,
    loading = false,
    leftIcon,
    rightIcon,
    className,
    disabled,
    type = 'button',
    children,
    ...rest
  },
  ref,
) {
  const isDisabled = Boolean(disabled || loading);

  return (
    <button
      ref={ref}
      type={type}
      disabled={isDisabled}
      aria-busy={loading || undefined}
      className={joinClassNames(
        styles.button,
        VARIANT_CLASS[variant],
        SIZE_CLASS[size],
        pill && styles.pill,
        className,
      )}
      {...rest}
    >
      {loading ? (
        <Loader2 className={styles.spinner} size={16} aria-hidden="true" />
      ) : (
        leftIcon && <span className={styles.adornment}>{leftIcon}</span>
      )}
      {children}
      {!loading && rightIcon && (
        <span className={styles.adornment}>{rightIcon}</span>
      )}
    </button>
  );
});
