import { Dialog } from '@ark-ui/react/dialog';
import { Portal } from '@ark-ui/react/portal';
import { X } from 'lucide-react';
import type { ReactNode } from 'react';

import styles from './Drawer.module.css';

export interface DrawerRootProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  children: ReactNode;
}

/**
 * Right-aligned slide-over drawer shell built on Ark UI `Dialog` with
 * `lazyMount` + `unmountOnExit`. Keeping store subscriptions inside `children`
 * guarantees zero background renders when closed while preserving smooth CSS
 * slide-in/slide-out animations.
 */
export function DrawerRoot({ open, onOpenChange, children }: DrawerRootProps) {
  return (
    <Dialog.Root
      open={open}
      onOpenChange={(details) => onOpenChange(details.open)}
      lazyMount
      unmountOnExit
    >
      <Portal>
        <Dialog.Backdrop className={styles.backdrop} />
        <Dialog.Positioner className={styles.positioner}>
          <Dialog.Content className={styles.panel}>{children}</Dialog.Content>
        </Dialog.Positioner>
      </Portal>
    </Dialog.Root>
  );
}

export interface DrawerHeaderProps {
  title: string;
  subtitle?: string | undefined;
  actions?: ReactNode;
  closeLabel: string;
}

export function DrawerHeader({ title, subtitle, actions, closeLabel }: DrawerHeaderProps) {
  return (
    <div className={styles.header}>
      <div className={styles.titleGroup}>
        <Dialog.Title className={styles.title}>{title}</Dialog.Title>
        {subtitle && (
          <Dialog.Description className={styles.subtitle}>{subtitle}</Dialog.Description>
        )}
      </div>

      <div className={styles.actions}>
        {actions}
        <Dialog.CloseTrigger className={styles.closeButton} aria-label={closeLabel}>
          <X size={18} aria-hidden="true" />
        </Dialog.CloseTrigger>
      </div>
    </div>
  );
}

export function DrawerBody({ children }: { children: ReactNode }) {
  return <div className={styles.body}>{children}</div>;
}
