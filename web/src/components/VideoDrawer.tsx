import { Trash2 } from 'lucide-react';
import type { ReactNode } from 'react';

import { ConfirmButton } from '@/ui/ConfirmButton';
import { DrawerBody, DrawerHeader } from '@/ui/Drawer';
import { StateView } from '@/ui/StateView';
import { VideoListItem } from './VideoListItem';
import styles from './VideoDrawer.module.css';

export interface VideoDrawerItemModel {
  id: string;
  to: string;
  actionLabel: string;
  coverUrl: string | null;
  title: string;
  eyebrow: string;
  progressPercent?: number | undefined;
  progressLabel?: string | null | undefined;
  completed?: boolean | undefined;
  removeLabel: string;
}

export interface VideoDrawerContentProps {
  title: string;
  /** Formats the count subtitle when `items.length > 0` (e.g. `3 条收藏`). */
  formatCount: (count: number) => string;
  closeLabel: string;
  confirmGroupLabel: string;
  emptyIcon: ReactNode;
  emptyTitle: string;
  emptyDescription?: string | undefined;
  items: readonly VideoDrawerItemModel[];
  onClose: () => void;
  onRemove: (id: string) => void;
  onClear: () => void;
}

/**
 * Shared slide-over drawer interior for Saved Videos and Watch History,
 * pairing `DrawerHeader` + two-step `ConfirmButton` with `<Link>`-based
 * `VideoListItem` rows and a calm empty state.
 */
export function VideoDrawerContent({
  title,
  formatCount,
  closeLabel,
  confirmGroupLabel,
  emptyIcon,
  emptyTitle,
  emptyDescription,
  items,
  onClose,
  onRemove,
  onClear,
}: VideoDrawerContentProps) {
  return (
    <>
      <DrawerHeader
        title={title}
        subtitle={items.length > 0 ? formatCount(items.length) : undefined}
        closeLabel={closeLabel}
        actions={
          items.length > 0 ? (
            <ConfirmButton
              label="清空全部"
              confirmLabel="确认清空"
              confirmGroupLabel={confirmGroupLabel}
              icon={<Trash2 size={14} aria-hidden="true" />}
              onConfirm={onClear}
            />
          ) : undefined
        }
      />

      <DrawerBody>
        {items.length === 0 ? (
          <StateView
            variant="empty"
            compact
            icon={emptyIcon}
            title={emptyTitle}
            description={emptyDescription}
            className={styles.emptyState}
          />
        ) : (
          <ul className={styles.list}>
            {items.map((item) => (
              <VideoListItem
                key={item.id}
                to={item.to}
                actionLabel={item.actionLabel}
                coverUrl={item.coverUrl}
                title={item.title}
                eyebrow={item.eyebrow}
                progressPercent={item.progressPercent}
                progressLabel={item.progressLabel}
                completed={item.completed}
                onNavigate={onClose}
                removeLabel={item.removeLabel}
                onRemove={() => onRemove(item.id)}
              />
            ))}
          </ul>
        )}
      </DrawerBody>
    </>
  );
}
