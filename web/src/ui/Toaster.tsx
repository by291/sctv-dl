import { Toast, Toaster, createToaster } from '@ark-ui/react/toast';
import {
  AlertCircle,
  CheckCircle2,
  Info,
  Loader2,
  X,
} from 'lucide-react';
import type { ReactNode } from 'react';

import styles from './Toaster.module.css';

/**
 * Shared global Ark UI toast store used across playback, favorites, download,
 * and command-copy notifications.
 */
export const appToaster = createToaster({
  placement: 'bottom-end',
  overlap: true,
  gap: 12,
  max: 4,
  duration: 3600,
});

function renderToastIcon(type: string | undefined): ReactNode {
  switch (type) {
    case 'success':
      return <CheckCircle2 size={18} className={styles.iconSuccess} aria-hidden="true" />;
    case 'error':
      return <AlertCircle size={18} className={styles.iconError} aria-hidden="true" />;
    case 'loading':
      return <Loader2 size={18} className={styles.iconLoading} aria-hidden="true" />;
    default:
      return <Info size={18} className={styles.iconInfo} aria-hidden="true" />;
  }
}

/**
 * Root toast portal bound to {@link appToaster}. Mount once near the app root
 * so any feature can trigger non-blocking transient feedback.
 */
export function AppToaster() {
  return (
    <Toaster toaster={appToaster} label="通知消息" className={styles.group}>
      {(toast) => {
        const hasBody = Boolean(toast.description || toast.action);

        return (
          <Toast.Root
            key={toast.id}
            className={styles.root}
            data-has-body={hasBody ? 'true' : undefined}
          >
            <div className={styles.iconSlot}>{renderToastIcon(toast.type)}</div>

            <div className={styles.content}>
              {toast.title && (
                <Toast.Title className={styles.title}>{toast.title}</Toast.Title>
              )}
              {toast.description && (
                <Toast.Description className={styles.description}>
                  {toast.description}
                </Toast.Description>
              )}
              {toast.action && (
                <Toast.ActionTrigger className={styles.action}>
                  {toast.action.label}
                </Toast.ActionTrigger>
              )}
            </div>

            <Toast.CloseTrigger className={styles.close} aria-label="关闭通知">
              <X size={16} aria-hidden="true" />
            </Toast.CloseTrigger>
          </Toast.Root>
        );
      }}
    </Toaster>
  );
}
