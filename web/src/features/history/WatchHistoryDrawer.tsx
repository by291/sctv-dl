import { Dialog } from '@ark-ui/react/dialog';
import { Portal } from '@ark-ui/react/portal';
import { Clock, Play, Trash2, X } from 'lucide-react';
import { useMemo } from 'react';

import {
  MAX_WATCH_HISTORY_ENTRIES,
  useWatchHistoryStore,
} from '../../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { Button } from '../../ui/Button.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { StateView } from '../../ui/StateView.js';
import styles from './WatchHistoryDrawer.module.css';
import { getWatchProgressSummary } from './watch-progress.js';

/**
 * Props accepted by {@link WatchHistoryDrawer}.
 */
export interface WatchHistoryDrawerProps {
  /** Controls drawer open visibility. */
  open: boolean;
  /** Fired whenever Ark UI requests opening or closing the drawer. */
  onOpenChange: (open: boolean) => void;
  /** Fired when the user clicks an entry to resume playback. */
  onResume: (entry: WatchHistoryEntry) => void;
  /** Optional entry list override (defaults to `useWatchHistoryStore`). */
  entries?: WatchHistoryEntry[] | undefined;
  /** Optional single-item removal override (defaults to store `remove`). */
  onRemove?: ((contentId: string) => void) | undefined;
  /** Optional clear-all override (defaults to store `clear`). */
  onClear?: (() => void) | undefined;
}

/**
 * Slide-over Ark UI dialog displaying up to 100 recent watch history entries
 * with 16:9 thumbnails, progress bars, single-item removal, clear-all, and
 * one-click playback resume.
 */
export function WatchHistoryDrawer({
  open,
  onOpenChange,
  onResume,
  entries: entriesProp,
  onRemove: onRemoveProp,
  onClear: onClearProp,
}: WatchHistoryDrawerProps) {
  // Select stable store references so Zustand v5 never allocates inside selectors.
  const storeEntries = useWatchHistoryStore((state) => state.entries);
  const storeRemove = useWatchHistoryStore((state) => state.remove);
  const storeClear = useWatchHistoryStore((state) => state.clear);

  const sourceEntries = entriesProp ?? storeEntries;
  const handleRemove = onRemoveProp ?? storeRemove;
  const handleClear = onClearProp ?? storeClear;

  const visibleEntries = useMemo(
    () => sourceEntries.slice(0, MAX_WATCH_HISTORY_ENTRIES),
    [sourceEntries],
  );

  const handleResumeEntry = (entry: WatchHistoryEntry) => {
    onResume(entry);
    onOpenChange(false);
  };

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
          <Dialog.Content className={styles.panel}>
            <div className={styles.header}>
              <div className={styles.headerTitleGroup}>
                <Dialog.Title className={styles.title}>观看历史</Dialog.Title>
                <Dialog.Description className={styles.subtitle}>
                  {visibleEntries.length > 0
                    ? `共 ${visibleEntries.length} 条记录，最多保留 ${MAX_WATCH_HISTORY_ENTRIES} 条`
                    : '自动记录本地播放进度，随时继续观看'}
                </Dialog.Description>
              </div>

              <div className={styles.headerActions}>
                {visibleEntries.length > 0 && (
                  <Button
                    variant="ghost"
                    size="sm"
                    pill
                    leftIcon={<Trash2 size={14} aria-hidden="true" />}
                    className={styles.clearButton}
                    onClick={handleClear}
                  >
                    清空全部
                  </Button>
                )}

                <Dialog.CloseTrigger
                  className={styles.closeButton}
                  aria-label="关闭观看历史"
                >
                  <X size={18} aria-hidden="true" />
                </Dialog.CloseTrigger>
              </div>
            </div>

            <div className={styles.body}>
              {visibleEntries.length === 0 ? (
                <StateView
                  variant="empty"
                  compact
                  icon={<Clock size={22} aria-hidden="true" />}
                  title="暂无观看历史"
                  description="播放过的节目会自动记录进度，方便随时继续观看。"
                  className={styles.emptyState}
                />
              ) : (
                <ul className={styles.list}>
                  {visibleEntries.map((entry) => {
                    const progress = getWatchProgressSummary(entry);
                    const displayTitle = entry.title || entry.programmeName;

                    return (
                      <li key={entry.contentId} className={styles.item}>
                        <button
                          type="button"
                          className={styles.entryButton}
                          onClick={() => handleResumeEntry(entry)}
                          aria-label={
                            entry.completed
                              ? `重新观看 ${displayTitle}`
                              : `继续观看 ${displayTitle}`
                          }
                        >
                          <div className={styles.thumb}>
                            <CoverImage
                              src={entry.coverUrl}
                              title={displayTitle}
                              overlay={
                                <>
                                  <span
                                    className={styles.playOverlay}
                                    aria-hidden="true"
                                  >
                                    <span className={styles.playCircle}>
                                      <Play size={14} fill="currentColor" />
                                    </span>
                                  </span>
                                  <span
                                    className={styles.progressTrack}
                                    aria-hidden="true"
                                  >
                                    <span
                                      className={
                                        entry.completed
                                          ? `${styles.progressFill} ${styles.progressFillCompleted}`
                                          : styles.progressFill
                                      }
                                      style={{ width: `${progress.percent}%` }}
                                    />
                                  </span>
                                </>
                              }
                            />
                          </div>

                          <div className={styles.meta}>
                            <p className={styles.eyebrow}>
                              {entry.programmeName}
                              {entry.date ? ` · ${entry.date}` : ''}
                            </p>
                            <p className={styles.entryTitle}>{displayTitle}</p>
                            <p
                              className={
                                entry.completed
                                  ? `${styles.progressText} ${styles.progressTextCompleted}`
                                  : styles.progressText
                              }
                            >
                              {progress.statusLabel}
                            </p>
                          </div>
                        </button>

                        <button
                          type="button"
                          className={styles.removeButton}
                          onClick={() => handleRemove(entry.contentId)}
                          aria-label={`移除 ${displayTitle}`}
                          title={`移除 ${displayTitle}`}
                        >
                          <X size={15} aria-hidden="true" />
                        </button>
                      </li>
                    );
                  })}
                </ul>
              )}
            </div>
          </Dialog.Content>
        </Dialog.Positioner>
      </Portal>
    </Dialog.Root>
  );
}
