import { Dialog } from '@ark-ui/react/dialog';
import { Portal } from '@ark-ui/react/portal';
import { Bookmark, Play, Trash2, X } from 'lucide-react';
import { useEffect, useMemo, useState } from 'react';

import { useSavedVideosStore } from '../../services/storage/saved-videos-store.js';
import type { SavedVideoEntry } from '../../services/storage/saved-videos-store.js';
import { useWatchHistoryStore } from '../../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { Button } from '../../ui/Button.js';
import { CoverImage } from '../../ui/CoverImage.js';
import { StateView } from '../../ui/StateView.js';
import { getWatchProgressSummary } from '../history/watch-progress.js';
import styles from './SavedVideosDrawer.module.css';

/**
 * Props accepted by {@link SavedVideosDrawer}.
 */
export interface SavedVideosDrawerProps {
  /** Controls drawer open visibility. */
  open: boolean;
  /** Fired whenever Ark UI requests opening or closing the drawer. */
  onOpenChange: (open: boolean) => void;
  /** Fired when the user clicks a bookmarked entry to jump straight to playback. */
  onSelect: (entry: SavedVideoEntry) => void;
  /** Optional saved-videos override (defaults to `useSavedVideosStore`). */
  entries?: SavedVideoEntry[] | undefined;
  /** Optional watch-history override used to overlay playback progress. */
  historyEntries?: WatchHistoryEntry[] | undefined;
  /** Optional single-item unbookmark override (defaults to store `remove`). */
  onRemove?: ((contentId: string) => void) | undefined;
  /** Optional clear-all override (defaults to store `clear`). */
  onClear?: (() => void) | undefined;
}

/**
 * Slide-over Ark UI dialog displaying bookmarked single videos in reverse
 * chronological order, with linked watch progress overlays, single-item
 * removal, clear-all, and one-click playback navigation.
 */
export function SavedVideosDrawer({
  open,
  onOpenChange,
  onSelect,
  entries: entriesProp,
  historyEntries: historyEntriesProp,
  onRemove: onRemoveProp,
  onClear: onClearProp,
}: SavedVideosDrawerProps) {
  // Select stable store references so React 19 + Zustand v5 avoid extra renders.
  const storeEntries = useSavedVideosStore((state) => state.entries);
  const storeRemove = useSavedVideosStore((state) => state.remove);
  const storeClear = useSavedVideosStore((state) => state.clear);
  const storeHistoryEntries = useWatchHistoryStore((state) => state.entries);

  const visibleEntries = entriesProp ?? storeEntries;
  const sourceHistory = historyEntriesProp ?? storeHistoryEntries;
  const handleRemove = onRemoveProp ?? storeRemove;
  const handleClear = onClearProp ?? storeClear;

  // Require an explicit two-step confirmation before wiping saved bookmarks.
  const [confirmingClear, setConfirmingClear] = useState<boolean>(false);

  useEffect(() => {
    if (!open || visibleEntries.length === 0) {
      setConfirmingClear(false);
    }
  }, [open, visibleEntries.length]);

  // Index watch history by `contentId` so each saved card can reflect whether
  // the video is already in progress or finished without mutating bookmarks.
  const historyByContentId = useMemo(() => {
    const map = new Map<string, WatchHistoryEntry>();

    for (const entry of sourceHistory) {
      if (!map.has(entry.contentId)) {
        map.set(entry.contentId, entry);
      }
    }

    return map;
  }, [sourceHistory]);

  const handleSelectEntry = (entry: SavedVideoEntry) => {
    onSelect(entry);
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
                <Dialog.Title className={styles.title}>我的收藏</Dialog.Title>
                {visibleEntries.length > 0 && (
                  <Dialog.Description className={styles.subtitle}>
                    {visibleEntries.length} 条收藏
                  </Dialog.Description>
                )}
              </div>

              <div className={styles.headerActions}>
                {visibleEntries.length > 0 &&
                  (confirmingClear ? (
                    <div
                      className={styles.clearConfirmGroup}
                      role="group"
                      aria-label="确认清空收藏"
                    >
                      <Button
                        variant="danger"
                        size="sm"
                        pill
                        onClick={() => {
                          handleClear();
                          setConfirmingClear(false);
                        }}
                      >
                        确认清空
                      </Button>

                      <Button
                        variant="ghost"
                        size="sm"
                        pill
                        onClick={() => setConfirmingClear(false)}
                      >
                        取消
                      </Button>
                    </div>
                  ) : (
                    <Button
                      variant="ghost"
                      size="sm"
                      pill
                      leftIcon={<Trash2 size={14} aria-hidden="true" />}
                      className={styles.clearButton}
                      onClick={() => setConfirmingClear(true)}
                    >
                      清空全部
                    </Button>
                  ))}

                <Dialog.CloseTrigger
                  className={styles.closeButton}
                  aria-label="关闭我的收藏"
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
                  icon={<Bookmark size={22} aria-hidden="true" />}
                  title="暂无收藏视频"
                  description="在播放页点击收藏按钮，即可保存视频方便后续回看。"
                  className={styles.emptyState}
                />
              ) : (
                <ul className={styles.list}>
                  {visibleEntries.map((entry) => {
                    const historyEntry = historyByContentId.get(entry.contentId);
                    const progress = historyEntry
                      ? getWatchProgressSummary(historyEntry)
                      : null;
                    const displayTitle = entry.title || entry.programmeName;

                    return (
                      <li key={entry.contentId} className={styles.item}>
                        <button
                          type="button"
                          className={styles.entryButton}
                          onClick={() => handleSelectEntry(entry)}
                          aria-label={`播放 ${displayTitle}`}
                        >
                          <div className={styles.thumb}>
                            <CoverImage
                              src={entry.coverUrl}
                              title={displayTitle}
                              radius="sm"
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

                                  {progress && progress.percent > 0 && (
                                    <span
                                      className={styles.progressTrack}
                                      aria-hidden="true"
                                    >
                                      <span
                                        className={
                                          historyEntry?.completed
                                            ? `${styles.progressFill} ${styles.progressFillCompleted}`
                                            : styles.progressFill
                                        }
                                        style={{ width: `${progress.percent}%` }}
                                      />
                                    </span>
                                  )}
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
                            {progress?.statusLabel && (
                              <p
                                className={
                                  historyEntry?.completed
                                    ? `${styles.progressText} ${styles.progressTextCompleted}`
                                    : styles.progressText
                                }
                              >
                                {progress.statusLabel}
                              </p>
                            )}
                          </div>
                        </button>

                        <button
                          type="button"
                          className={styles.removeButton}
                          onClick={() => handleRemove(entry.contentId)}
                          aria-label={`取消收藏 ${displayTitle}`}
                          title={`取消收藏 ${displayTitle}`}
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
