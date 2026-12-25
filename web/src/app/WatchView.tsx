import { useQuery } from '@tanstack/react-query';
import type { DownloadExportItem, Programme, ProgrammeContent } from '@sctv/core';
import { ArrowLeft, Pin, RefreshCw } from 'lucide-react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { RefObject } from 'react';

import { EpisodesSection } from '../features/contents/EpisodesSection.js';
import {
  buildDateIndex,
  findClosestBroadcastDate,
} from '../features/dates/date-index.js';
import { DateNavigator } from '../features/dates/DateNavigator.js';
import { BatchActionPill } from '../features/downloads/BatchActionPill.js';
import { triggerBrowserDownload } from '../features/downloads/download-utils.js';
import { CinemaPlayer } from '../features/player/CinemaPlayer.js';
import type { CinemaPlayerHandle } from '../features/player/CinemaPlayer.js';
import type { ActiveWatchContext } from '../features/search/quick-jump-engine.js';
import { programmeApi } from '../services/api/programme-api.js';
import { useFavoritesStore } from '../services/storage/favorites-store.js';
import { StateView } from '../ui/StateView.js';
import { appToaster } from '../ui/Toaster.js';
import type { RouteTransitionOptions, WatchRoutePatch } from './routes.js';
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
  /** Legacy calendar date query fallback (`?date=YYYY-MM-DD`). */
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
  onUpdateWatch: (patch: WatchRoutePatch, options?: RouteTransitionOptions) => void;
  /** Opens the `ExportCommandsDialog` with one or more export items. */
  onOpenExport: (items: DownloadExportItem[]) => void;
  /** Controlled batch selection flag shared with global `Escape` handling. */
  batchMode: boolean;
  onBatchModeChange: (next: boolean) => void;
  /** Controlled selected episode IDs cleared cleanly on date switches. */
  selectedIds: Set<string>;
  onSelectedIdsChange: (next: Set<string>) => void;
  /** Optional listener reporting the active watch context to the global Quick Jump palette. */
  onActiveWatchContextChange?: ((context: ActiveWatchContext | null) => void) | undefined;
}

function toExportItem(
  content: ProgrammeContent,
  broadcastDate: string | null,
): DownloadExportItem | null {
  if (!content.playable || !content.videoUrl) {
    return null;
  }

  return {
    id: content.id,
    title: content.title,
    date: broadcastDate,
    videoUrl: content.videoUrl,
  };
}

function getErrorMessage(error: unknown, fallback: string): string {
  if (error instanceof Error && error.message.trim().length > 0) {
    return error.message;
  }

  return fallback;
}

/**
 * Airy, balanced 2-column watch workspace:
 * - Quiet top context strip with back-to-gallery breadcrumb, programme name,
 *   archive count, favorite, and refresh.
 * - Left column: rounded 16:9 Artplayer stage + separate elevated info/download card.
 * - Right column: matching elevated white playlist card with header, recessed
 *   date navigator, and internally scrolling episode list.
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
  onOpenExport,
  batchMode,
  onBatchModeChange,
  selectedIds,
  onSelectedIdsChange,
  onActiveWatchContextChange,
}: WatchViewProps) {
  // Select primitive/stable store slices under React 19 + Zustand v5.
  const favoriteIds = useFavoritesStore((state) => state.ids);
  const toggleFavorite = useFavoritesStore((state) => state.toggle);

  // One-shot cache-bypass flags consumed by their respective queries so manual
  // refresh or `?refresh=1` never stays sticky on subsequent navigations.
  const [refreshNonce, setRefreshNonce] = useState<number>(initialRefresh ? 1 : 0);
  const datesBypassRef = useRef<boolean>(initialRefresh);
  const contentsBypassRef = useRef<boolean>(initialRefresh);
  const lastProgrammeIdRef = useRef<string>(programmeId);
  const notifiedFallbackKeyRef = useRef<string | null>(null);

  if (lastProgrammeIdRef.current !== programmeId) {
    lastProgrammeIdRef.current = programmeId;
    datesBypassRef.current = false;
    contentsBypassRef.current = false;
  }

  useEffect(() => {
    if (initialRefresh) {
      onInitialRefreshConsumed?.();
    }
  }, [initialRefresh, onInitialRefreshConsumed]);

  const datesQuery = useQuery({
    queryKey: ['dates', programmeId, refreshNonce],
    queryFn: ({ signal }) => {
      const refresh = datesBypassRef.current;
      datesBypassRef.current = false;
      return programmeApi.getDates(programmeId, { signal, refresh });
    },
  });

  const dates = useMemo(() => datesQuery.data ?? [], [datesQuery.data]);
  const dateIndex = useMemo(() => buildDateIndex(dates), [dates]);

  // Resolve the active broadcast `dateId`:
  // 1. Exact `?dateId=` match in `dateIndex.byId`
  // 2. `?date=YYYY-MM-DD` query -> exact day or closest earlier broadcast edition
  // 3. Latest available broadcast edition for the programme
  const resolvedDateId = useMemo<string | null>(() => {
    if (dates.length === 0) {
      return null;
    }

    if (dateId && dateIndex.byId.has(dateId)) {
      return dateId;
    }

    if (dateFallback) {
      const closestEdition = findClosestBroadcastDate(dateIndex, dateFallback);
      if (closestEdition) {
        return closestEdition.id;
      }
    }

    const latestDate = dateIndex.latestDate;
    return (latestDate ? dateIndex.byDate.get(latestDate)?.[0]?.id : null) ?? dates[0]?.id ?? null;
  }, [dates, dateIndex, dateId, dateFallback]);

  const activeDateEntry = resolvedDateId
    ? (dateIndex.byId.get(resolvedDateId) ?? null)
    : null;
  const activeDate = activeDateEntry?.date ?? null;

  // Replace the URL silently once `?date=` fallback or default date resolves.
  useEffect(() => {
    if (!resolvedDateId) {
      return;
    }

    if (dateFallback && activeDate && activeDate !== dateFallback) {
      const noticeKey = `${programmeId}:${dateFallback}:${activeDate}`;
      if (notifiedFallbackKeyRef.current !== noticeKey) {
        notifiedFallbackKeyRef.current = noticeKey;
        appToaster.create({
          type: 'info',
          title: `${dateFallback} 无播出，已定位至 ${activeDate}`,
        });
      }
    }

    if (dateId !== resolvedDateId || dateFallback !== null) {
      onUpdateWatch(
        {
          dateId: resolvedDateId,
          dateFallback: null,
        },
        { replace: true },
      );
    }
  }, [resolvedDateId, dateId, dateFallback, activeDate, programmeId, onUpdateWatch]);

  // Clear batch selection whenever the broadcast edition changes.
  useEffect(() => {
    onBatchModeChange(false);
    onSelectedIdsChange(new Set());
  }, [resolvedDateId, onBatchModeChange, onSelectedIdsChange]);

  const contentsQuery = useQuery({
    queryKey: ['contents', programmeId, resolvedDateId, refreshNonce],
    enabled: Boolean(resolvedDateId),
    queryFn: ({ signal }) => {
      const refresh = contentsBypassRef.current;
      contentsBypassRef.current = false;
      return programmeApi.getContents(programmeId, resolvedDateId!, {
        signal,
        refresh,
      });
    },
  });

  const contents = useMemo(() => contentsQuery.data ?? [], [contentsQuery.data]);

  const activeContent = useMemo<ProgrammeContent | null>(() => {
    if (contents.length === 0) {
      return null;
    }

    if (videoId) {
      const exact = contents.find((item) => item.id === videoId);
      if (exact) {
        return exact;
      }
    }

    return contents.find((item) => item.playable) ?? contents[0] ?? null;
  }, [contents, videoId]);

  // Sync the resolved video ID into the URL via `replace` so reloads/shares match.
  useEffect(() => {
    if (!resolvedDateId || !activeContent) {
      return;
    }

    if (videoId !== activeContent.id) {
      onUpdateWatch(
        {
          dateId: resolvedDateId,
          dateFallback: null,
          videoId: activeContent.id,
        },
        { replace: true },
      );
    }
  }, [resolvedDateId, activeContent, videoId, onUpdateWatch]);

  const nextPlayableContent = useMemo<ProgrammeContent | null>(() => {
    if (!activeContent) {
      return null;
    }

    const currentIndex = contents.findIndex(
      (item) => item.id === activeContent.id,
    );
    if (currentIndex === -1) {
      return null;
    }

    for (let i = currentIndex + 1; i < contents.length; i += 1) {
      const candidate = contents[i];
      if (candidate?.playable) {
        return candidate;
      }
    }

    return null;
  }, [contents, activeContent]);

  const selectedPlayableItems = useMemo(
    () =>
      contents.filter(
        (item) => item.playable && Boolean(item.videoUrl) && selectedIds.has(item.id),
      ),
    [contents, selectedIds],
  );

  const isFavorite = favoriteIds.includes(programmeId);
  const programmeName = programme?.name ?? `节目 #${programmeId}`;
  const isRefreshing = datesQuery.isFetching || contentsQuery.isFetching;

  // Publish live watch context upward so Quick Jump can prioritize current clips
  // and date jumps without guessing internal query keys or refresh nonces.
  useEffect(() => {
    if (!onActiveWatchContextChange) {
      return;
    }

    onActiveWatchContextChange({
      programmeId,
      programmeName,
      dateId: resolvedDateId,
      broadcastDate: activeDate,
      activeVideoId: activeContent?.id ?? null,
      contents,
    });
  }, [
    onActiveWatchContextChange,
    programmeId,
    programmeName,
    resolvedDateId,
    activeDate,
    activeContent?.id,
    contents,
  ]);

  useEffect(() => {
    return () => {
      onActiveWatchContextChange?.(null);
    };
  }, [onActiveWatchContextChange]);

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
      if (!resolvedDateId) {
        return;
      }

      onUpdateWatch(
        {
          dateId: resolvedDateId,
          dateFallback: null,
          videoId: item.id,
        },
        { replace: false },
      );
    },
    [resolvedDateId, onUpdateWatch],
  );

  const handlePlayNext = useCallback(() => {
    if (nextPlayableContent) {
      handlePlayContent(nextPlayableContent);
    }
  }, [nextPlayableContent, handlePlayContent]);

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

  const handleOpenExportForItems = useCallback(
    (items: ProgrammeContent[]) => {
      const exportable = items
        .map((item) => toExportItem(item, activeDate))
        .filter((item): item is DownloadExportItem => item !== null);

      if (exportable.length === 0) {
        appToaster.create({
          type: 'error',
          title: '没有可导出的有效视频链接',
        });
        return;
      }

      onOpenExport(exportable);
    },
    [activeDate, onOpenExport],
  );

  const handleRefresh = () => {
    datesBypassRef.current = true;
    contentsBypassRef.current = true;
    setRefreshNonce((prev) => prev + 1);
  };

  const handleToggleFavorite = () => {
    toggleFavorite(programmeId);
    appToaster.create({
      type: 'info',
      title: isFavorite ? `已取消置顶「${programmeName}」` : `已置顶「${programmeName}」`,
    });
  };

  const handleExitBatchMode = () => {
    onBatchModeChange(false);
    onSelectedIdsChange(new Set());
  };

  return (
    <main className={styles.main}>
      <div className={styles.container}>
        {/* Clean programme title bar above the 2-column stage */}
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
              aria-pressed={isFavorite}
              className={
                isFavorite
                  ? `${styles.favoriteButton} ${styles.favoriteButtonActive}`
                  : styles.favoriteButton
              }
              onClick={handleToggleFavorite}
            >
              <Pin
                size={14}
                fill={isFavorite ? 'currentColor' : 'none'}
                aria-hidden="true"
              />
              <span>{isFavorite ? '已置顶' : '置顶'}</span>
            </button>

            <button
              type="button"
              className={styles.refreshButton}
              onClick={handleRefresh}
              aria-label="刷新节目数据"
              title="刷新"
            >
              <RefreshCw
                size={15}
                className={isRefreshing ? styles.spin : undefined}
                aria-hidden="true"
              />
            </button>
          </div>
        </div>

        {/* Balanced 2-column stage: right playlist card matches left player + info card */}
        {datesQuery.isError ? (
          <StateView
            variant="error"
            title="播出日期加载失败"
            description={getErrorMessage(
              datesQuery.error,
              '无法获取该节目的历史播出日期，请稍后重试。',
            )}
            actionLabel="重新加载"
            onAction={() => void datesQuery.refetch()}
          />
        ) : (
          <div className={styles.stageRow}>
            <div className={styles.playerColumn}>
              <CinemaPlayer
                ref={playerRef}
                programmeId={programmeId}
                programmeName={programmeName}
                dateId={resolvedDateId ?? ''}
                broadcastDate={activeDate}
                content={activeContent}
                loading={datesQuery.isPending || contentsQuery.isPending}
                hasNext={Boolean(nextPlayableContent)}
                onNext={handlePlayNext}
                onRetry={() => void contentsQuery.refetch()}
                onDownloadSingle={handleDownloadSingle}
              />
            </div>

            <aside className={styles.podSlot}>
              <div className={styles.episodePod}>
                <div className={styles.podListWrap}>
                  <EpisodesSection
                    contents={contents}
                    layout="side"
                    activeContentId={activeContent?.id ?? null}
                    broadcastDate={activeDate}
                    subHeader={
                      <DateNavigator
                        dates={dates}
                        dateIndex={dateIndex}
                        activeDateId={resolvedDateId}
                        loading={datesQuery.isPending}
                        onSelectDateId={handleSelectDateId}
                      />
                    }
                    loading={datesQuery.isPending || contentsQuery.isPending}
                    error={
                      contentsQuery.isError
                        ? getErrorMessage(
                            contentsQuery.error,
                            '无法加载当日节目列表，请重试。',
                          )
                        : null
                    }
                    onRetry={() => void contentsQuery.refetch()}
                    onPlay={handlePlayContent}
                    onDownloadSingle={handleDownloadSingle}
                    onBatchDownload={handleOpenExportForItems}
                    batchMode={batchMode}
                    onBatchModeChange={onBatchModeChange}
                    selectedIds={selectedIds}
                    onSelectedIdsChange={onSelectedIdsChange}
                  />
                </div>
              </div>
            </aside>
          </div>
        )}
      </div>

      <BatchActionPill
        visible={batchMode && selectedPlayableItems.length > 0}
        items={selectedPlayableItems}
        broadcastDate={activeDate}
        onExport={handleOpenExportForItems}
        onExit={handleExitBatchMode}
      />
    </main>
  );
}
