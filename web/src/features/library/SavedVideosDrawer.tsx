import { Bookmark } from 'lucide-react';
import { useMemo } from 'react';

import { buildWatchPath } from '@/app/routes';
import { VideoDrawerContent } from '@/components/VideoDrawer';
import type { VideoDrawerItemModel } from '@/components/VideoDrawer';
import { useBookmarksStore } from '@/stores/bookmarks-store';
import { useHistoryStore } from '@/stores/history-store';
import type { WatchHistoryEntry } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { DrawerRoot } from '@/ui/Drawer';
import { getWatchProgressSummary } from './watch-progress';

function SavedVideosDrawerBody({ onClose }: { onClose: () => void }) {
  const entries = useBookmarksStore((state) => state.entries);
  const remove = useBookmarksStore((state) => state.remove);
  const clear = useBookmarksStore((state) => state.clear);
  const historyEntries = useHistoryStore((state) => state.entries);

  const items = useMemo<VideoDrawerItemModel[]>(() => {
    const historyByContentId = new Map<string, WatchHistoryEntry>();

    for (const entry of historyEntries) {
      if (!historyByContentId.has(entry.contentId)) {
        historyByContentId.set(entry.contentId, entry);
      }
    }

    return entries.map((entry) => {
      const historyEntry = historyByContentId.get(entry.contentId);
      const progress = historyEntry ? getWatchProgressSummary(historyEntry) : null;
      const displayTitle = entry.title || entry.programmeName;

      return {
        id: entry.contentId,
        to: buildWatchPath({
          programmeId: entry.programmeId,
          dateId: entry.dateId,
          videoId: entry.contentId,
        }),
        actionLabel: `播放 ${displayTitle}`,
        coverUrl: entry.coverUrl,
        title: displayTitle,
        eyebrow: entry.date ? `${entry.programmeName} · ${entry.date}` : entry.programmeName,
        progressPercent: progress?.percent ?? 0,
        progressLabel: progress?.statusLabel || null,
        completed: Boolean(historyEntry?.completed),
        removeLabel: `取消收藏 ${displayTitle}`,
      };
    });
  }, [entries, historyEntries]);

  return (
    <VideoDrawerContent
      title="我的收藏"
      formatCount={(count) => `${count} 条收藏`}
      closeLabel="关闭我的收藏"
      confirmGroupLabel="确认清空收藏"
      emptyIcon={<Bookmark size={22} aria-hidden="true" />}
      emptyTitle="暂无收藏视频"
      emptyDescription="在播放页点击收藏按钮，即可保存视频方便后续回看。"
      items={items}
      onClose={onClose}
      onRemove={remove}
      onClear={clear}
    />
  );
}

/**
 * Slide-over Saved Videos drawer bound to `useOverlayStore`.
 */
export function SavedVideosDrawer() {
  const isOpen = useOverlayStore((state) => state.activeOverlay === 'saved');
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
      <SavedVideosDrawerBody onClose={close} />
    </DrawerRoot>
  );
}
