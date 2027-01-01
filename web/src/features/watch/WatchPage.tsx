import { useQuery } from '@tanstack/react-query';
import { sanitizeVideoFilename } from '@sctv/core';
import type { ProgrammeContent } from '@sctv/core';
import { ArrowLeft, Pin, RefreshCw } from 'lucide-react';
import { useCallback, useEffect, useLayoutEffect, useRef } from 'react';
import { Link, Navigate, useParams } from 'react-router';

import { programmeApi } from '@/api/client';
import { programmesQueryOptions } from '@/api/queries';
import { HOME_PATH } from '@/app/routes';
import { getErrorMessage } from '@/lib/error';
import { scrollWindowTo } from '@/lib/scroll-memory';
import { useFavoritesStore } from '@/stores/favorites-store';
import { useWatchContextStore } from '@/stores/watch-context-store';
import { Button } from '@/ui/Button';
import { IconButton } from '@/ui/IconButton';
import { StateView } from '@/ui/StateView';
import { appToaster } from '@/ui/Toaster';
import { CinemaPlayer } from './CinemaPlayer';
import type { CinemaPlayerHandle } from './CinemaPlayer';
import { DateNavigator } from './DateNavigator';
import { dispatchPacedDownloads, triggerBrowserDownload } from './download-utils';
import { EpisodesSection } from './EpisodesSection';
import { useWatchEdition } from './use-watch-edition';
import styles from './WatchPage.module.css';

/**
 * Self-contained two-column watch workspace (`/programmes/:programmeId`):
 * - Quiet top context bar with `<Link>` back button, programme title, pin toggle, and refresh
 * - Left column: 16:9 `CinemaPlayer` stage + elevated info/download toolbar
 * - Right column: equal-height playlist card with `DateNavigator` + `EpisodesSection`
 */
export function WatchPage() {
  const params = useParams<{ programmeId: string }>();
  const programmeId = params.programmeId?.trim() ?? '';

  if (!programmeId) {
    return <Navigate to={HOME_PATH} replace />;
  }

  return <WatchPageContent programmeId={programmeId} />;
}

function WatchPageContent({ programmeId }: { programmeId: string }) {
  const programmesQuery = useQuery(programmesQueryOptions());
  const programme = programmesQuery.data?.find((item) => item.id === programmeId) ?? null;
  const programmeName = programme?.name ?? `节目 #${programmeId}`;

  const pinnedIds = useFavoritesStore((state) => state.ids);
  const togglePin = useFavoritesStore((state) => state.toggle);
  const isPinned = pinnedIds.includes(programmeId);

  const cancelBatchDownloadRef = useRef<(() => void) | null>(null);

  const edition = useWatchEdition(programmeId, programmeName);

  // Always start a newly opened programme at the top of the viewport without
  // jumping scroll when switching episodes within the same programme.
  useLayoutEffect(() => {
    if (programmeId) {
      scrollWindowTo(0, 'instant');
    }
  }, [programmeId]);

  // Cancel any in-flight paced batch downloads when unmounting.
  useEffect(() => {
    return () => {
      cancelBatchDownloadRef.current?.();
      cancelBatchDownloadRef.current = null;
    };
  }, []);

  const handleSelectDateId = useCallback(
    (nextDateId: string) => {
      cancelBatchDownloadRef.current?.();
      cancelBatchDownloadRef.current = null;
      edition.selectDateId(nextDateId);
    },
    [edition],
  );

  // Register the active CinemaPlayer handle in `useWatchContextStore` so
  // `RootLayout`'s global shortcuts can control playback cleanly.
  const bindPlayerHandle = useCallback((handle: CinemaPlayerHandle | null) => {
    useWatchContextStore.getState().setPlayerHandle(handle);
  }, []);

  const handlePlayNext = useCallback(() => {
    if (edition.nextPlayableContent) {
      edition.selectVideoId(edition.nextPlayableContent.id);
    }
  }, [edition]);

  const handleDownloadSingle = useCallback((item: ProgrammeContent, filename: string) => {
    if (!item.playable || !item.videoUrl) {
      return;
    }

    const url = programmeApi.buildVideoDownloadUrl(item.videoUrl, filename);
    triggerBrowserDownload(url, filename);
    appToaster.create({
      type: 'success',
      title: '已开始下载视频',
      description: filename,
    });
  }, []);

  const handleBatchDownload = useCallback(
    (items: ProgrammeContent[]) => {
      const queue = items
        .filter(
          (item): item is ProgrammeContent & { videoUrl: string } =>
            item.playable && Boolean(item.videoUrl),
        )
        .map((item) => {
          const filename = sanitizeVideoFilename(item.title, edition.activeDate);
          return {
            filename,
            url: programmeApi.buildVideoDownloadUrl(item.videoUrl, filename),
          };
        });

      if (queue.length === 0) {
        appToaster.create({
          type: 'error',
          title: '没有可下载的有效视频',
        });
        return;
      }

      cancelBatchDownloadRef.current?.();
      cancelBatchDownloadRef.current = dispatchPacedDownloads(queue, {
        onComplete: (total) => {
          cancelBatchDownloadRef.current = null;
          appToaster.create({
            type: 'success',
            title: `已发起 ${total} 个视频下载`,
            ...(total > 1
              ? {
                  description: '若浏览器拦截多个下载，请在地址栏允许此站点的多文件下载。',
                }
              : {}),
          });
        },
      });
    },
    [edition.activeDate],
  );

  const handleTogglePin = () => {
    togglePin(programmeId);
    appToaster.create({
      type: 'info',
      title: isPinned ? `已取消置顶「${programmeName}」` : `已置顶「${programmeName}」`,
    });
  };

  return (
    <main className={styles.main}>
      <div className={styles.container}>
        <div className={styles.contextBar}>
          <div className={styles.titleGroup}>
            <Link to={HOME_PATH} className={styles.backLink} aria-label="返回" title="返回">
              <ArrowLeft size={16} aria-hidden="true" />
            </Link>

            <span className={styles.channelName}>{programmeName}</span>
          </div>

          <div className={styles.channelActions}>
            <Button
              variant={isPinned ? 'accent-soft' : 'secondary'}
              size="sm"
              pill
              aria-pressed={isPinned}
              leftIcon={
                <Pin size={14} fill={isPinned ? 'currentColor' : 'none'} aria-hidden="true" />
              }
              onClick={handleTogglePin}
            >
              {isPinned ? '已置顶' : '置顶'}
            </Button>

            <IconButton
              variant="surface"
              size="md"
              aria-label="刷新节目数据"
              title="刷新"
              onClick={edition.refreshAll}
            >
              <RefreshCw
                size={15}
                className={edition.isRefreshing ? styles.spin : undefined}
                aria-hidden="true"
              />
            </IconButton>
          </div>
        </div>

        {edition.datesError ? (
          <StateView
            variant="error"
            title="播出日期加载失败"
            description={getErrorMessage(
              edition.datesError,
              '无法获取该节目的历史播出日期，请稍后重试。',
            )}
            actionLabel="重新加载"
            onAction={edition.refetchDates}
          />
        ) : (
          <div className={styles.stageRow}>
            <div className={styles.playerColumn}>
              <CinemaPlayer
                ref={bindPlayerHandle}
                programmeId={programmeId}
                programmeName={programmeName}
                dateId={edition.resolvedDateId ?? ''}
                broadcastDate={edition.activeDate}
                content={edition.activeContent}
                loading={edition.datesPending || edition.contentsPending}
                hasNext={Boolean(edition.nextPlayableContent)}
                onNext={handlePlayNext}
                onRetry={edition.refetchContents}
                onDownloadSingle={handleDownloadSingle}
              />
            </div>

            <aside className={styles.podSlot}>
              <div className={styles.episodePod}>
                <div className={styles.podListWrap}>
                  <EpisodesSection
                    programmeId={programmeId}
                    dateId={edition.resolvedDateId}
                    contents={edition.contents}
                    activeContentId={edition.activeContent?.id ?? null}
                    subHeader={
                      <DateNavigator
                        dates={edition.dates}
                        dateIndex={edition.dateIndex}
                        activeDateId={edition.resolvedDateId}
                        loading={edition.datesPending}
                        onSelectDateId={handleSelectDateId}
                      />
                    }
                    loading={edition.datesPending || edition.contentsPending}
                    error={
                      edition.contentsError
                        ? getErrorMessage(edition.contentsError, '无法加载当日节目列表，请重试。')
                        : null
                    }
                    onRetry={edition.refetchContents}
                    onBatchDownload={handleBatchDownload}
                  />
                </div>
              </div>
            </aside>
          </div>
        )}
      </div>
    </main>
  );
}
