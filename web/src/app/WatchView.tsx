import { sanitizeVideoFilename } from '@sctv/core';
import type { Programme, ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import { ArrowLeft, Pin, RefreshCw } from 'lucide-react';
import { useCallback, useEffect, useRef, useState } from 'react';
import type { MutableRefObject, RefObject } from 'react';

import { EpisodesSection } from '../features/contents/EpisodesSection.js';
import { DateNavigator } from '../features/dates/DateNavigator.js';
import {
  dispatchPacedDownloads,
  triggerBrowserDownload,
} from '../features/downloads/download-utils.js';
import { CinemaPlayer } from '../features/player/CinemaPlayer.js';
import type { CinemaPlayerHandle } from '../features/player/CinemaPlayer.js';
import type { ActiveWatchContext } from '../features/search/quick-jump-engine.js';
import { programmeApi } from '../services/api/programme-api.js';
import { useFavoritesStore } from '../services/storage/favorites-store.js';
import { getErrorMessage } from '../shared/error-utils.js';
import { StateView } from '../ui/StateView.js';
import { appToaster } from '../ui/Toaster.js';
import type { RouteTransitionOptions, WatchRoutePatch } from './routes.js';
import { useWatchEdition } from './use-watch-edition.js';
import styles from './WatchView.module.css';

/**
 * Props accepted by {@link WatchView}.
 */
export interface WatchViewProps {
  /** Selected programme metadata from the catalogue, if loaded. */
  programme: Programme | null;
  /** Active programme Snowflake ID from the URL route. */
  programmeId: string;
  /** Exact broadcast edition ID (`?dateId=`), when resolved. */
  dateId: string | null;
  /** Calendar date query fallback (`?date=YYYY-MM-DD`). */
  dateFallback: string | null;
  /** Selected clip or full-episode content ID (`?video=`). */
  videoId: string | null;
  /** Forwarded ref to control the active `CinemaPlayer` from global shortcuts. */
  playerRef: RefObject<CinemaPlayerHandle | null>;
  /** Initial `?refresh=1` flag bypassing short server caches on first load. */
  initialRefresh?: boolean | undefined;
  /** Called once the initial `?refresh=1` flag has been consumed. */
  onInitialRefreshConsumed?: (() => void) | undefined;
  /** Returns to the home programme gallery. */
  onGoHome: () => void;
  /** Updates query parameters for resolved dates and selected episodes. */
  onUpdateWatch: (
    patch: WatchRoutePatch,
    options?: RouteTransitionOptions,
  ) => void;
  /** Optional ref registered with a callback to cancel batch mode on global `Escape`. */
  cancelBatchModeRef?: MutableRefObject<(() => void) | null> | undefined;
  /** Optional controlled batch selection flag (defaults to internal WatchView state). */
  batchMode?: boolean | undefined;
  onBatchModeChange?: ((next: boolean) => void) | undefined;
  /** Optional controlled selected episode IDs (defaults to internal WatchView state). */
  selectedIds?: Set<string> | undefined;
  onSelectedIdsChange?: ((next: Set<string>) => void) | undefined;
  /** Optional listener reporting live watch context to tests. */
  onActiveWatchContextChange?:
    | ((context: ActiveWatchContext | null) => void)
    | undefined;
}

/**
 * Balanced 2-column watch workspace:
 * - Quiet top context strip with back button, programme name, pin toggle, and refresh.
 * - Left column: rounded 16:9 Artplayer stage + elevated info/download card.
 * - Right column: equal-height playlist card with date navigator and scrolling episode list.
 */
export function WatchView({
  programme,
  programmeId,
  dateId,
  dateFallback,
  videoId,
  playerRef,
  initialRefresh = false,
  onInitialRefreshConsumed,
  onGoHome,
  onUpdateWatch,
  cancelBatchModeRef,
  batchMode: controlledBatchMode,
  onBatchModeChange,
  selectedIds: controlledSelectedIds,
  onSelectedIdsChange,
  onActiveWatchContextChange,
}: WatchViewProps) {
  const pinnedIds = useFavoritesStore((state) => state.ids);
  const togglePin = useFavoritesStore((state) => state.toggle);
  const cancelBatchDownloadRef = useRef<(() => void) | null>(null);

  // Keep batch selection state local to WatchView so toggling checkboxes or
  // entering batch mode never re-renders root `AppShell` or sibling drawers.
  const [internalBatchMode, setInternalBatchMode] = useState<boolean>(false);
  const [internalSelectedIds, setInternalSelectedIds] = useState<Set<string>>(
    () => new Set(),
  );

  const batchMode = controlledBatchMode ?? internalBatchMode;
  const selectedIds = controlledSelectedIds ?? internalSelectedIds;

  const setBatchMode = useCallback(
    (next: boolean) => {
      if (onBatchModeChange) {
        onBatchModeChange(next);
        return;
      }

      setInternalBatchMode(next);
    },
    [onBatchModeChange],
  );

  const setSelectedIds = useCallback(
    (next: Set<string>) => {
      if (onSelectedIdsChange) {
        onSelectedIdsChange(next);
        return;
      }

      setInternalSelectedIds(next);
    },
    [onSelectedIdsChange],
  );

  const programmeName = programme?.name ?? `节目 #${programmeId}`;
  const isPinned = pinnedIds.includes(programmeId);

  const handleEditionChange = useCallback(() => {
    cancelBatchDownloadRef.current?.();
    cancelBatchDownloadRef.current = null;
    setBatchMode(false);
    setSelectedIds(new Set());
  }, [setBatchMode, setSelectedIds]);

  // Register a clean Escape callback on the shell ref without lifting batch
  // selection state into `AppShell`.
  useEffect(() => {
    if (!cancelBatchModeRef) {
      return;
    }

    cancelBatchModeRef.current = () => {
      setBatchMode(false);
      setSelectedIds(new Set());
    };

    return () => {
      cancelBatchModeRef.current = null;
    };
  }, [cancelBatchModeRef, setBatchMode, setSelectedIds]);

  useEffect(() => {
    return () => {
      cancelBatchDownloadRef.current?.();
      cancelBatchDownloadRef.current = null;
    };
  }, []);

  const edition = useWatchEdition({
    programmeId,
    programmeName,
    dateId,
    dateFallback,
    videoId,
    initialRefresh,
    onInitialRefreshConsumed,
    onUpdateWatch,
    onEditionChange: handleEditionChange,
    onActiveWatchContextChange,
  });

  const handleSelectDateId = useCallback(
    (nextDateId: string) => {
      onUpdateWatch(
        {
          dateId: nextDateId,
          dateFallback: null,
          videoId: null,
        },
        { replace: false },
      );
    },
    [onUpdateWatch],
  );

  const handlePlayContent = useCallback(
    (item: ProgrammeContent) => {
      if (!edition.resolvedDateId) {
        return;
      }

      onUpdateWatch(
        {
          dateId: edition.resolvedDateId,
          dateFallback: null,
          videoId: item.id,
        },
        { replace: false },
      );
    },
    [edition.resolvedDateId, onUpdateWatch],
  );

  const handlePlayNext = useCallback(() => {
    if (edition.nextPlayableContent) {
      handlePlayContent(edition.nextPlayableContent);
    }
  }, [edition.nextPlayableContent, handlePlayContent]);

  const handleDownloadSingle = useCallback(
    (item: ProgrammeContent, filename: string) => {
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
    },
    [],
  );

  const handleBatchDownload = useCallback(
    (items: ProgrammeContent[]) => {
      const queue = items
        .filter((item): item is ProgrammeContent & { videoUrl: string } =>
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
                  description:
                    '若浏览器拦截多个下载，请在地址栏允许此站点的多文件下载。',
                }
              : {}),
          });
        },
      });

      setBatchMode(false);
      setSelectedIds(new Set());
    },
    [edition.activeDate, setBatchMode, setSelectedIds],
  );

  const handleTogglePin = () => {
    togglePin(programmeId);
    appToaster.create({
      type: 'info',
      title: isPinned
        ? `已取消置顶「${programmeName}」`
        : `已置顶「${programmeName}」`,
    });
  };

  return (
    <main className={styles.main}>
      <div className={styles.container}>
        <div className={styles.contextBar}>
          <div className={styles.titleGroup}>
            <button
              type="button"
              className={styles.backButton}
              onClick={onGoHome}
              aria-label="返回"
              title="返回"
            >
              <ArrowLeft size={16} aria-hidden="true" />
            </button>

            <span className={styles.channelName}>{programmeName}</span>
          </div>

          <div className={styles.channelActions}>
            <button
              type="button"
              aria-pressed={isPinned}
              className={clsx(
                styles.favoriteButton,
                isPinned && styles.favoriteButtonActive,
              )}
              onClick={handleTogglePin}
            >
              <Pin
                size={14}
                fill={isPinned ? 'currentColor' : 'none'}
                aria-hidden="true"
              />
              <span>{isPinned ? '已置顶' : '置顶'}</span>
            </button>

            <button
              type="button"
              className={styles.refreshButton}
              onClick={edition.refreshAll}
              aria-label="刷新节目数据"
              title="刷新"
            >
              <RefreshCw
                size={15}
                className={edition.isRefreshing ? styles.spin : undefined}
                aria-hidden="true"
              />
            </button>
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
                ref={playerRef}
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
                    contents={edition.contents}
                    activeContentId={edition.activeContent?.id ?? null}
                    broadcastDate={edition.activeDate}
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
                        ? getErrorMessage(
                            edition.contentsError,
                            '无法加载当日节目列表，请重试。',
                          )
                        : null
                    }
                    onRetry={edition.refetchContents}
                    onPlay={handlePlayContent}
                    onBatchDownload={handleBatchDownload}
                    batchMode={batchMode}
                    onBatchModeChange={setBatchMode}
                    selectedIds={selectedIds}
                    onSelectedIdsChange={setSelectedIds}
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
