import { Clock } from 'lucide-react';
import { useMemo } from 'react';

import { buildWatchPath } from '@/app/routes';
import { VideoDrawerContent } from '@/components/VideoDrawer';
import type { VideoDrawerItemModel } from '@/components/VideoDrawer';
import { MAX_WATCH_HISTORY_ENTRIES, useHistoryStore } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { DrawerRoot } from '@/ui/Drawer';
import { getWatchProgressSummary } from './watch-progress';

function WatchHistoryDrawerBody({ onClose }: { onClose: () => void }) {
  const entries = useHistoryStore((state) => state.entries);
  const remove = useHistoryStore((state) => state.remove);
  const clear = useHistoryStore((state) => state.clear);

  const items = useMemo<VideoDrawerItemModel[]>(() => {
    return entries.slice(0, MAX_WATCH_HISTORY_ENTRIES).map((entry) => {
      const progress = getWatchProgressSummary(entry);
      const displayTitle = entry.title || entry.programmeName;

      return {
        id: entry.contentId,
        to: buildWatchPath({
          programmeId: entry.programmeId,
          dateId: entry.dateId,
          videoId: entry.contentId,
        }),
        actionLabel: entry.completed ? `重新观看 ${displayTitle}` : `继续观看 ${displayTitle}`,
        coverUrl: entry.coverUrl,
        title: displayTitle,
        eyebrow: entry.date ? `${entry.programmeName} · ${entry.date}` : entry.programmeName,
        progressPercent: progress.percent,
        progressLabel: progress.statusLabel || null,
        completed: entry.completed,
        removeLabel: `移除 ${displayTitle}`,
      };
    });
  }, [entries]);

  return (
    <VideoDrawerContent
      title="观看历史"
      formatCount={(count) => `${count} 条记录`}
      closeLabel="关闭观看历史"
      confirmGroupLabel="确认清空观看历史"
      emptyIcon={<Clock size={22} aria-hidden="true" />}
      emptyTitle="暂无观看历史"
      items={items}
      onClose={onClose}
      onRemove={remove}
      onClear={clear}
    />
  );
}

/**
 * Slide-over Watch History drawer bound to `useOverlayStore`.
 */
export function WatchHistoryDrawer() {
  const isOpen = useOverlayStore((state) => state.activeOverlay === 'history');
  const close = useOverlayStore((state) => state.close);

  return (
    <DrawerRoot
      open={isOpen}
      onOpenChange={(nextOpen) => {
        if (!nextOpen) {
          close();
        }
      }}
    >
      <WatchHistoryDrawerBody onClose={close} />
    </DrawerRoot>
  );
}
