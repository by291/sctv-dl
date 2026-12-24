import { useQuery } from '@tanstack/react-query';
import type { DownloadExportItem, Programme, ProgrammeContent } from '@sctv/core';
import {
  ArrowLeft,
  Columns2,
  Heart,
  MonitorPlay,
  RefreshCw,
} from 'lucide-react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { RefObject } from 'react';

import { EpisodesSection } from '../features/contents/EpisodesSection.js';
import { buildDateIndex } from '../features/dates/date-index.js';
import { DateNavigator } from '../features/dates/DateNavigator.js';
import { BatchActionPill } from '../features/downloads/BatchActionPill.js';
import { triggerBrowserDownload } from '../features/downloads/download-utils.js';
import { CinemaPlayer } from '../features/player/CinemaPlayer.js';
import type { CinemaPlayerHandle } from '../features/player/CinemaPlayer.js';
import { programmeApi } from '../services/api/programme-api.js';
import { useFavoritesStore } from '../services/storage/favorites-store.js';
import { usePreferencesStore } from '../services/storage/preferences-store.js';
import { Button } from '../ui/Button.js';
import { StateView } from '../ui/StateView.js';
import { appToaster } from '../ui/Toaster.js';
import type { RouteTransitionOptions, WatchRoutePatch } from './use-url-state.js';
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
 * Watch surface pairing the horizontal broadcast date navigator, dark 16:9
 * `CinemaPlayer`, side/cinema `EpisodesSection`, layout switcher, favorite
 * pill, and floating `BatchActionPill`.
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
}: WatchViewProps) {
  // Select primitive/stable store slices under React 19 + Zustand v5.
  const watchLayout = usePreferencesStore((state) => state.watchLayout);
  const updatePreferences = usePreferencesStore((state) => state.update);
  const favoriteIds = useFavoritesStore((state) => state.ids);
  const toggleFavorite = useFavoritesStore((state) => state.toggle);

  // One-shot cache-bypass flags consumed by their respective queries so manual
  // refresh or `?refresh=1` never stays sticky on subsequent navigations.
  const [refreshNonce, setRefreshNonce] = useState<number>(initialRefresh ? 1 : 0);
  const datesBypassRef = useRef<boolean>(initialRefresh);
  const contentsBypassRef = useRef<boolean>(initialRefresh);
  const lastProgrammeIdRef = useRef<string>(programmeId);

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

  // Resolve exact `dateId` or fall back from `?date=YYYY-MM-DD` to its first
  // edition (or the newest broadcast edition when no valid date is provided).
  const resolvedDateId = useMemo(() => {
    if (dateIndex.uniqueDates.length === 0) {
      return null;
    }

    if (dateId && dateIndex.byId.has(dateId)) {
      return dateId;
    }

    if (dateFallback) {
      const fallbackEdition = dateIndex.byDate.get(dateFallback)?.[0];
      if (fallbackEdition) {
        return fallbackEdition.id;
      }
    }

    const latestDate = dateIndex.latestDate;
    return latestDate ? (dateIndex.byDate.get(latestDate)?.[0]?.id ?? null) : null;
  }, [dateIndex, dateId, dateFallback]);

  // Keep the URL canonical using `replaceState` so Back navigation never loops.
  useEffect(() => {
    if (!datesQuery.isSuccess || resolvedDateId === null) {
      return;
    }

    if (dateId !== resolvedDateId || dateFallback !== null) {
      onUpdateWatch({ dateId: resolvedDateId, dateFallback: null }, { replace: true });
    }
  }, [datesQuery.isSuccess, resolvedDateId, dateId, dateFallback, onUpdateWatch]);

  // Clear batch selections whenever changing broadcast edition or programme.
  useEffect(() => {
    onBatchModeChange(false);
    onSelectedIdsChange(new Set());
  }, [programmeId, resolvedDateId, onBatchModeChange, onSelectedIdsChange]);

  const activeDate = resolvedDateId
    ? (dateIndex.byId.get(resolvedDateId)?.date ?? null)
    : null;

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
      const matched = contents.find((item) => item.id === videoId);
      if (matched) {
        return matched;
      }
    }

    return contents.find((item) => item.playable) ?? contents[0] ?? null;
  }, [contents, videoId]);

  useEffect(() => {
    if (!contentsQuery.isSuccess || !activeContent) {
      return;
    }

    if (videoId !== activeContent.id) {
      onUpdateWatch({ videoId: activeContent.id }, { replace: true });
    }
  }, [contentsQuery.isSuccess, activeContent, videoId, onUpdateWatch]);

  const nextPlayableContent = useMemo<ProgrammeContent | null>(() => {
    if (!activeContent) {
      return null;
    }

    const startIndex = contents.findIndex((item) => item.id === activeContent.id);
    if (startIndex < 0) {
      return null;
    }

    for (let i = startIndex + 1; i < contents.length; i += 1) {
      const candidate = contents[i];
      if (candidate?.playable && candidate.videoUrl) {
        return candidate;
      }
    }

    return null;
  }, [contents, activeContent]);

  const selectedPlayableItems = useMemo(
    () =>
      contents.filter(
        (item) => item.playable && item.videoUrl !== null && selectedIds.has(item.id),
      ),
    [contents, selectedIds],
  );

  const isFavorite = favoriteIds.includes(programmeId);
  const programmeName = programme?.name ?? '节目回看';

  const handleToggleFavorite = () => {
    toggleFavorite(programmeId);
    appToaster.create({
      type: 'success',
      title: isFavorite ? `已取消收藏「${programmeName}」` : `已收藏「${programmeName}」`,
    });
  };

  const handleSelectDateId = useCallback(
    (nextDateId: string) => {
      if (nextDateId === resolvedDateId) {
        return;
      }

      onUpdateWatch(
        { dateId: nextDateId, dateFallback: null, videoId: null },
        { replace: false },
      );
    },
    [resolvedDateId, onUpdateWatch],
  );

  const handlePlayContent = useCallback(
    (content: ProgrammeContent) => {
      if (!content.playable) {
        return;
      }

      onUpdateWatch({ videoId: content.id }, { replace: false });
    },
    [onUpdateWatch],
  );

  const handlePlayNext = useCallback(() => {
    if (!nextPlayableContent) {
      return;
    }

    onUpdateWatch({ videoId: nextPlayableContent.id }, { replace: false });
  }, [nextPlayableContent, onUpdateWatch]);

  const handleDownloadSingle = useCallback(
    (content: ProgrammeContent, filename: string) => {
      if (!content.videoUrl) {
        return;
      }

      const url = programmeApi.buildVideoDownloadUrl(content.videoUrl, filename);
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
    (items: readonly ProgrammeContent[]) => {
      const exportItems = items
        .map((item) => toExportItem(item, activeDate))
        .filter((item): item is DownloadExportItem => item !== null);

      if (exportItems.length === 0) {
        appToaster.create({
          type: 'error',
          title: '没有可导出的有效视频链接',
        });
        return;
      }

      onOpenExport(exportItems);
    },
    [activeDate, onOpenExport],
  );

  const handleRefresh = () => {
    datesBypassRef.current = true;
    contentsBypassRef.current = true;
    setRefreshNonce((prev) => prev + 1);
    appToaster.create({
      type: 'info',
      title: '正在刷新最新节目列表…',
    });
  };

  const handleExitBatchMode = () => {
    onBatchModeChange(false);
    onSelectedIdsChange(new Set());
  };

  const isRefreshing = datesQuery.isFetching || contentsQuery.isFetching;

  return (
    <main className={styles.main}>
      <div className={styles.container}>
        <div className={styles.topBar}>
          <div className={styles.headingGroup}>
            <Button
              variant="ghost"
              size="sm"
              pill
              leftIcon={<ArrowLeft size={16} aria-hidden="true" />}
              onClick={onGoHome}
            >
              节目广场
            </Button>

            <div className={styles.programmeMeta}>
              <span className={styles.programmeTitle}>{programmeName}</span>
              {activeDate && (
                <span className={styles.dateChip}>{activeDate}</span>
              )}
            </div>
          </div>

          <div className={styles.topActions}>
            <div
              className={styles.layoutSwitch}
              role="group"
              aria-label="播放布局"
            >
              <button
                type="button"
                aria-pressed={watchLayout === 'side'}
                className={
                  watchLayout === 'side'
                    ? `${styles.layoutPill} ${styles.layoutPillActive}`
                    : styles.layoutPill
                }
                onClick={() => updatePreferences({ watchLayout: 'side' })}
              >
                <Columns2 size={14} aria-hidden="true" />
                <span>右侧选集</span>
              </button>
              <button
                type="button"
                aria-pressed={watchLayout === 'cinema'}
                className={
                  watchLayout === 'cinema'
                    ? `${styles.layoutPill} ${styles.layoutPillActive}`
                    : styles.layoutPill
                }
                onClick={() => updatePreferences({ watchLayout: 'cinema' })}
              >
                <MonitorPlay size={14} aria-hidden="true" />
                <span>宽屏剧场</span>
              </button>
            </div>

            <button
              type="button"
              aria-pressed={isFavorite}
              className={
                isFavorite
                  ? `${styles.favoritePill} ${styles.favoritePillActive}`
                  : styles.favoritePill
              }
              onClick={handleToggleFavorite}
            >
              <Heart
                size={15}
                fill={isFavorite ? 'currentColor' : 'none'}
                aria-hidden="true"
              />
              <span>{isFavorite ? '已收藏' : '收藏'}</span>
            </button>

            <button
              type="button"
              className={styles.refreshButton}
              onClick={handleRefresh}
              aria-label="刷新节目数据"
              title="跳过缓存刷新最新节目"
            >
              <RefreshCw
                size={16}
                className={isRefreshing ? styles.spin : undefined}
                aria-hidden="true"
              />
            </button>
          </div>
        </div>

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
          <DateNavigator
            dates={dates}
            dateIndex={dateIndex}
            activeDateId={resolvedDateId}
            loading={datesQuery.isPending}
            onSelectDateId={handleSelectDateId}
          />
        )}

        {!datesQuery.isError && (
          <div
            className={
              watchLayout === 'side' ? styles.sideGrid : styles.cinemaStack
            }
          >
            <div className={styles.playerColumn}>
              <CinemaPlayer
                ref={playerRef}
                programmeId={programmeId}
                programmeName={programmeName}
                dateId={resolvedDateId ?? ''}
                broadcastDate={activeDate}
                content={activeContent}
                hasNext={Boolean(nextPlayableContent)}
                onNext={handlePlayNext}
                onRetry={() => void contentsQuery.refetch()}
                onOpenExport={(content) => handleOpenExportForItems([content])}
                onDownloadSingle={handleDownloadSingle}
              />
            </div>

            <div
              className={
                watchLayout === 'side'
                  ? styles.episodesColumnSide
                  : styles.episodesColumnCinema
              }
            >
              <EpisodesSection
                key={resolvedDateId ?? 'none'}
                contents={contents}
                layout={watchLayout}
                activeContentId={activeContent?.id ?? null}
                broadcastDate={activeDate}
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
