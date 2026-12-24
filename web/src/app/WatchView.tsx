import { useQuery } from '@tanstack/react-query';
import type { DownloadExportItem, Programme, ProgrammeContent } from '@sctv/core';
import { ChevronRight, Heart, Play, RefreshCw } from 'lucide-react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { RefObject } from 'react';

import { EpisodesSection } from '../features/contents/EpisodesSection.js';
import { buildDateIndex } from '../features/dates/date-index.js';
import { DateNavigator } from '../features/dates/DateNavigator.js';
import { BatchActionPill } from '../features/downloads/BatchActionPill.js';
import { triggerBrowserDownload } from '../features/downloads/download-utils.js';
import { getWatchProgressSummary } from '../features/history/watch-progress.js';
import { CinemaPlayer } from '../features/player/CinemaPlayer.js';
import type { CinemaPlayerHandle } from '../features/player/CinemaPlayer.js';
import { programmeApi } from '../services/api/programme-api.js';
import { useFavoritesStore } from '../services/storage/favorites-store.js';
import { useWatchHistoryStore } from '../services/storage/watch-history-store.js';
import type { WatchHistoryEntry } from '../services/storage/watch-history-store.js';
import { CoverImage } from '../ui/CoverImage.js';
import { StateView } from '../ui/StateView.js';
import { appToaster } from '../ui/Toaster.js';
import type { RouteTransitionOptions, WatchRoutePatch } from './routes.js';
import styles from './WatchView.module.css';

const MORE_PROGRAMMES_COUNT = 8;
const RECENT_HISTORY_COUNT = 6;

/**
 * Props accepted by {@link WatchView}.
 */
export interface WatchViewProps {
  /** Selected programme metadata from the catalogue, if loaded. */
  programme: Programme | null;
  /** Full programme list used to populate the "更多节目" grid below the player. */
  programmes?: Programme[] | undefined;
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
  /** Navigates to another programme from the lower "更多节目" shelf. */
  onSelectProgramme?: ((programme: Programme) => void) | undefined;
  /** Resumes an entry from the right-hand "最近观看" list. */
  onResumeHistory?: ((entry: WatchHistoryEntry) => void) | undefined;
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
 * Bilibili-inspired two-column watch layout:
 * - Left column: video title + timestamp above the 16:9 Artplayer, flush action
 *   toolbar directly below, and a 4-column "更多节目" poster grid underneath so
 *   the left side feels balanced with no empty void.
 * - Right column: programme channel card aligned with the video title, a
 *   contained rounded playlist pod (`DateNavigator` + scrollable episodes)
 *   height-matched to the player, and a compact "最近观看" list below.
 */
export function WatchView({
  programme,
  programmes = [],
  programmeId,
  dateId,
  dateFallback,
  videoId,
  playerRef,
  initialRefresh = false,
  onInitialRefreshConsumed,
  onGoHome,
  onSelectProgramme,
  onResumeHistory,
  onUpdateWatch,
  onOpenExport,
  batchMode,
  onBatchModeChange,
  selectedIds,
  onSelectedIdsChange,
}: WatchViewProps) {
  // Select primitive/stable store slices under React 19 + Zustand v5.
  const favoriteIds = useFavoritesStore((state) => state.ids);
  const toggleFavorite = useFavoritesStore((state) => state.toggle);
  const historyEntries = useWatchHistoryStore((state) => state.entries);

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

  // Resolve the active broadcast `dateId`:
  // 1. Exact `?dateId=` match in `dateIndex.byId`
  // 2. Legacy `?date=YYYY-MM-DD` fallback -> first edition for that calendar day
  // 3. Latest available broadcast edition for the programme
  const resolvedDateId = useMemo<string | null>(() => {
    if (dates.length === 0) {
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

    if (dateId !== resolvedDateId || dateFallback !== null) {
      onUpdateWatch(
        {
          dateId: resolvedDateId,
          dateFallback: null,
        },
        { replace: true },
      );
    }
  }, [resolvedDateId, dateId, dateFallback, onUpdateWatch]);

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

  const { prevPlayableContent, nextPlayableContent } = useMemo(() => {
    if (!activeContent) {
      return { prevPlayableContent: null, nextPlayableContent: null };
    }

    const currentIndex = contents.findIndex(
      (item) => item.id === activeContent.id,
    );
    if (currentIndex === -1) {
      return { prevPlayableContent: null, nextPlayableContent: null };
    }

    let prev: ProgrammeContent | null = null;
    for (let i = currentIndex - 1; i >= 0; i -= 1) {
      const candidate = contents[i];
      if (candidate?.playable) {
        prev = candidate;
        break;
      }
    }

    let next: ProgrammeContent | null = null;
    for (let i = currentIndex + 1; i < contents.length; i += 1) {
      const candidate = contents[i];
      if (candidate?.playable) {
        next = candidate;
        break;
      }
    }

    return { prevPlayableContent: prev, nextPlayableContent: next };
  }, [contents, activeContent]);

  const selectedPlayableItems = useMemo(
    () =>
      contents.filter(
        (item) => item.playable && Boolean(item.videoUrl) && selectedIds.has(item.id),
      ),
    [contents, selectedIds],
  );

  // Other programmes for the lower-left shelf (favorites first, excluding current).
  const moreProgrammes = useMemo(() => {
    const favSet = new Set(favoriteIds);
    const others = programmes.filter((item) => item.id !== programmeId);
    const favs = others.filter((item) => favSet.has(item.id));
    const regular = others.filter((item) => !favSet.has(item.id));
    return [...favs, ...regular].slice(0, MORE_PROGRAMMES_COUNT);
  }, [programmes, favoriteIds, programmeId]);

  // Recent history items for the lower-right column (excluding currently playing clip).
  const recentHistory = useMemo(
    () =>
      historyEntries
        .filter((entry) => entry.contentId !== activeContent?.id)
        .slice(0, RECENT_HISTORY_COUNT),
    [historyEntries, activeContent?.id],
  );

  const isFavorite = favoriteIds.includes(programmeId);
  const programmeName = programme?.name ?? `节目 #${programmeId}`;
  const isRefreshing = datesQuery.isFetching || contentsQuery.isFetching;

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

  const handlePlayPrev = useCallback(() => {
    if (prevPlayableContent) {
      handlePlayContent(prevPlayableContent);
    }
  }, [prevPlayableContent, handlePlayContent]);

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
      title: isFavorite ? `已取消收藏「${programmeName}」` : `已收藏「${programmeName}」`,
    });
  };

  const handleExitBatchMode = () => {
    onBatchModeChange(false);
    onSelectedIdsChange(new Set());
  };

  const displayTitle = activeContent?.title ?? programmeName;
  const pubTime = activeContent?.pubTime?.trim() ?? null;

  return (
    <main className={styles.main}>
      <div className={styles.grid}>
        {/* ================= LEFT COLUMN ================= */}
        <div className={styles.leftColumn}>
          {/* Aligned top header (mirrors Bilibili #viewbox_report) */}
          <div className={styles.videoHeader}>
            <h1 className={styles.videoTitle} title={displayTitle}>
              {displayTitle}
            </h1>
            <div className={styles.videoMeta}>
              {pubTime && <span>{pubTime}</span>}
              {pubTime && activeDate && <span aria-hidden="true">·</span>}
              {activeDate && <span>{activeDate}</span>}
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
            <CinemaPlayer
              ref={playerRef}
              programmeId={programmeId}
              programmeName={programmeName}
              dateId={resolvedDateId ?? ''}
              broadcastDate={activeDate}
              content={activeContent}
              hideTitle
              hasPrev={Boolean(prevPlayableContent)}
              onPrev={handlePlayPrev}
              hasNext={Boolean(nextPlayableContent)}
              onNext={handlePlayNext}
              onRetry={() => void contentsQuery.refetch()}
              onOpenExport={(content) => handleOpenExportForItems([content])}
              onDownloadSingle={handleDownloadSingle}
            />
          )}

          {/* Lower-left shelf: other programmes for direct switching */}
          {moreProgrammes.length > 0 && onSelectProgramme && (
            <section
              className={styles.moreSection}
              aria-labelledby="watch-more-programmes"
            >
              <div className={styles.sectionHeader}>
                <h2 id="watch-more-programmes" className={styles.sectionTitle}>
                  更多节目
                </h2>
                <button
                  type="button"
                  className={styles.sectionLink}
                  onClick={onGoHome}
                >
                  全部节目
                  <ChevronRight size={14} aria-hidden="true" />
                </button>
              </div>

              <div className={styles.moreGrid}>
                {moreProgrammes.map((item) => (
                  <button
                    key={item.id}
                    type="button"
                    className={styles.moreCard}
                    onClick={() => onSelectProgramme(item)}
                  >
                    <div className={styles.moreThumb}>
                      <CoverImage
                        src={item.coverUrl}
                        title={item.name}
                        overlay={
                          <span className={styles.moreOverlay} aria-hidden="true">
                            <span className={styles.morePlayCircle}>
                              <Play size={14} fill="currentColor" />
                            </span>
                          </span>
                        }
                      />
                    </div>
                    <span className={styles.moreName}>{item.name}</span>
                  </button>
                ))}
              </div>
            </section>
          )}
        </div>

        {/* ================= RIGHT COLUMN ================= */}
        <aside className={styles.rightColumn}>
          {/* Aligned top programme card (mirrors Bilibili .up-panel-container) */}
          <div className={styles.channelCard}>
            <div className={styles.channelAvatar}>
              <CoverImage src={programme?.coverUrl ?? null} title={programmeName} />
            </div>

            <div className={styles.channelInfo}>
              <span className={styles.channelName}>{programmeName}</span>
              {dateIndex.uniqueDates.length > 0 && (
                <span className={styles.channelMeta}>
                  {dateIndex.uniqueDates.length.toLocaleString('zh-CN')} 期回看
                </span>
              )}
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
                <Heart
                  size={14}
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

          {/* Contained Bilibili-style playlist pod (DateNavigator + EpisodesSection) */}
          {!datesQuery.isError && (
            <div className={styles.episodePod}>
              <div className={styles.podDateBar}>
                <DateNavigator
                  dates={dates}
                  dateIndex={dateIndex}
                  activeDateId={resolvedDateId}
                  loading={datesQuery.isPending}
                  onSelectDateId={handleSelectDateId}
                />
              </div>

              <div className={styles.podListWrap}>
                <EpisodesSection
                  key={resolvedDateId ?? 'none'}
                  contents={contents}
                  layout="side"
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

          {/* Lower-right compact recent history list (mirrors Bilibili sidebar feed) */}
          {recentHistory.length > 0 && onResumeHistory && (
            <section
              className={styles.recentSection}
              aria-labelledby="watch-recent-history"
            >
              <h2 id="watch-recent-history" className={styles.sectionTitle}>
                最近观看
              </h2>

              <ul className={styles.recentList}>
                {recentHistory.map((entry) => {
                  const progress = getWatchProgressSummary(entry);
                  const title = entry.title || entry.programmeName;

                  return (
                    <li key={entry.contentId}>
                      <button
                        type="button"
                        className={styles.recentItem}
                        onClick={() => onResumeHistory(entry)}
                      >
                        <div className={styles.recentThumb}>
                          <CoverImage
                            src={entry.coverUrl}
                            title={title}
                            overlay={
                              progress.percent > 0 ? (
                                <span
                                  className={styles.recentProgressTrack}
                                  aria-hidden="true"
                                >
                                  <span
                                    className={styles.recentProgressFill}
                                    style={{ width: `${progress.percent}%` }}
                                  />
                                </span>
                              ) : null
                            }
                          />
                        </div>

                        <div className={styles.recentMeta}>
                          <span className={styles.recentTitle}>{title}</span>
                          <span className={styles.recentSub}>
                            {entry.programmeName}
                            {progress.statusLabel ? ` · ${progress.statusLabel}` : ''}
                          </span>
                        </div>
                      </button>
                    </li>
                  );
                })}
              </ul>
            </section>
          )}
        </aside>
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
