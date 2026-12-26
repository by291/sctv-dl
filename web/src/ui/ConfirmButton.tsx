import { useState } from 'react';
import type { ReactNode } from 'react';

import { Button } from './Button';
import styles from './ConfirmButton.module.css';

export interface ConfirmButtonProps {
  /** Initial action label (e.g. `清空全部`). */
  label: string;
  /** Confirmation button label (e.g. `确认清空`). */
  confirmLabel: string;
  /** Accessible group label announced while confirming. */
  confirmGroupLabel: string;
  /** Optional leading icon on the initial trigger. */
  icon?: ReactNode;
  /** Callback invoked only after the user clicks the confirmation button. */
  onConfirm: () => void;
}

/**
 * Two-step inline destructive button preventing accidental wipes across
 * Saved Videos and Watch History drawers.
 */
export function ConfirmButton({
  label,
  confirmLabel,
  confirmGroupLabel,
  icon,
  onConfirm,
}: ConfirmButtonProps) {
  const [confirming, setConfirming] = useState(false);

  if (confirming) {
    return (
      <div className={styles.confirmGroup} role="group" aria-label={confirmGroupLabel}>
        <Button
          variant="danger"
          size="sm"
          pill
          onClick={() => {
            onConfirm();
            setConfirming(false);
          }}
        >
          {confirmLabel}
        </Button>

        <Button variant="ghost" size="sm" pill onClick={() => setConfirming(false)}>
          取消
        </Button>
      </div>
    );
  }

  return (
    <Button
      variant="ghost"
      size="sm"
      pill
      leftIcon={icon}
      className={styles.trigger}
      onClick={() => setConfirming(true)}
    >
      {label}
    </Button>
  );
}
