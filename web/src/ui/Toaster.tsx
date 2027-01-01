import { Toast, Toaster, createToaster } from '@ark-ui/react/toast';
import type { CreateToasterReturn } from '@ark-ui/react/toast';
import { AlertCircle, CheckCircle2, Info, Loader2, X } from 'lucide-react';
import type { ReactNode } from 'react';

import styles from './Toaster.module.css';

const MAX_VISIBLE_TOASTS = 4;
// Keep Zag's internal capacity above `MAX_VISIBLE_TOASTS` so newly created
// toasts appear immediately while evicted toasts finish their exit transition.
const INTERNAL_TOAST_CAPACITY = MAX_VISIBLE_TOASTS + 16;

type ToastRecord = ReturnType<CreateToasterReturn['getVisibleToasts']>[number];
type CreateToastData = Parameters<CreateToasterReturn['create']>[0];

function isActiveToast(toast: ToastRecord): boolean {
  return (toast as { message?: unknown }).message !== 'DISMISS';
}

/**
 * Wraps an Ark UI / Zag toast store with newest-wins eviction: once
 * `maxVisible` active toasts are on screen, creating another toast immediately
 * dismisses the oldest active toast instead of queuing behind it.
 */
export function createEvictingToaster(
  maxVisible: number = MAX_VISIBLE_TOASTS,
): CreateToasterReturn {
  const baseToaster = createToaster({
    placement: 'bottom-end',
    overlap: true,
    gap: 12,
    max: Math.max(INTERNAL_TOAST_CAPACITY, maxVisible + 16),
    duration: 3600,
  });

  const evictOldestIfNeeded = (nextId?: string) => {
    const active = baseToaster.getVisibleToasts().filter(isActiveToast);

    // Updating an already-active toast in place does not add a new slot.
    if (nextId !== undefined && active.some((toast) => toast.id === nextId)) {
      return;
    }

    const overflowCount = active.length - (maxVisible - 1);
    for (let index = 0; index < overflowCount; index += 1) {
      const oldest = active[active.length - 1 - index];
      if (oldest?.id) {
        baseToaster.dismiss(oldest.id);
      }
    }

    // Under extreme rapid bursts (< removeDelay), prune already-closing toasts
    // so Zag's internal `max` never stalls the incoming toast in its queue.
    if (baseToaster.getCount() >= baseToaster.attrs.max) {
      const closing = baseToaster.getVisibleToasts().filter((toast) => !isActiveToast(toast));
      for (const toast of closing) {
        if (toast.id) {
          baseToaster.remove(toast.id);
        }
      }
    }
  };

  const createWithEviction = (data: CreateToastData): string => {
    evictOldestIfNeeded(data.id);
    return baseToaster.create(data);
  };

  return {
    ...baseToaster,
    create: createWithEviction,
    info: (data) => {
      evictOldestIfNeeded(data.id);
      baseToaster.info(data);
    },
    success: (data) => {
      evictOldestIfNeeded(data.id);
      baseToaster.success(data);
    },
    warning: (data) => {
      evictOldestIfNeeded(data.id);
      baseToaster.warning(data);
    },
    error: (data) => {
      evictOldestIfNeeded(data.id);
      baseToaster.error(data);
    },
    loading: (data) => {
      evictOldestIfNeeded(data.id);
      baseToaster.loading(data);
    },
    promise: (promise, options, shared) => {
      evictOldestIfNeeded(shared?.id);
      return baseToaster.promise(promise, options, shared);
    },
  };
}

/**
 * Shared global Ark UI toast store used across playback, pin, download,
 * and quick-jump notifications.
 */
export const appToaster = createEvictingToaster(MAX_VISIBLE_TOASTS);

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
              {toast.title && <Toast.Title className={styles.title}>{toast.title}</Toast.Title>}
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
