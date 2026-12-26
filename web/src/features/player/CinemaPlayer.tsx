import { sanitizeVideoFilename } from '@sctv/core';
import type { ProgrammeContent } from '@sctv/core';
import clsx from 'clsx';
import {
  AlertCircle,
  Bookmark,
  Check,
  Download,
  Film,
  Link2,
  RotateCcw,
  SkipForward,
} from 'lucide-react';
import { forwardRef, useEffect, useMemo, useRef, useState } from 'react';

import { programmeApi } from '../../services/api/programme-api.js';
import { useSavedVideosStore } from '../../services/storage/saved-videos-store.js';
import { formatPublishTime } from '../../shared/format-time.js';
import { Button } from '../../ui/Button.js';
import { Skeleton } from '../../ui/Skeleton.js';
import { appToaster } from '../../ui/Toaster.js';
import { triggerBrowserDownload } from '../downloads/download-utils.js';
import type {
  CinemaPlayerFactory,
  CinemaPlayerHandle,
} from './artplayer-adapter.js';
import styles from './CinemaPlayer.module.css';
import { useCinemaPlayer } from './use-cinema-player.js';

export type {
  CinemaPlayerFactory,
  CinemaPlayerHandle,
  CinemaPlayerInstance,
  CinemaQuality,
} from './artplayer-adapter.js';

/**
 * Props accepted by {@link CinemaPlayer}.
 */
export interface CinemaPlayerProps {
  /** Active programme ID stored alongside watch history records. */
  programmeId: string;
  /** Active programme title shown in history entries. */
  programmeName: string;
  /** Active broadcast edition ID stored alongside watch history records. */
  dateId: string;
  /** Calendar date (`YYYY-MM-DD`) used for sanitized download filenames and history. */
  broadcastDate: string | null;
  /** Active clip or full episode to render, or `null` when none is selected. */
  content: ProgrammeContent | null;
  /** True while the active date or episode list is fetching so the stage & info bar keep steady dimensions. */
  loading?: boolean | undefined;
  /** Whether a subsequent playable episode exists for `下一条` / auto-play-next. */
  hasNext?: boolean | undefined;
  /** Advances playback to the next playable episode. */
  onNext?: (() => void) | undefined;
  /** Optional retry hook invoked when retrying an upstream-unplayable entry. */
  onRetry?: (() => void) | undefined;
  /** Optional callback overriding the default single-file browser download. */
  onDownloadSingle?:
    | ((content: ProgrammeContent, filename: string) => void)
    | undefined;
  /** Optional stream URL builder override (defaults to `programmeApi.buildVideoStreamUrl`). */
  streamUrlBuilder?: ((videoUrl: string) => string) | undefined;
  /** Optional download URL builder override (defaults to `programmeApi.buildVideoDownloadUrl`). */
  downloadUrlBuilder?: ((videoUrl: string, filename: string) => string) | undefined;
  /** Optional player factory for testing without Artplayer canvas/media side effects. */
  createPlayer?: CinemaPlayerFactory | undefined;
  /** Extra CSS class appended to the player root element. */
  className?: string | undefined;
}

const defaultStreamUrlBuilder = (url: string) =>
  programmeApi.buildVideoStreamUrl(url);

const defaultDownloadUrlBuilder = (url: string, filename: string) =>
  programmeApi.buildVideoDownloadUrl(url, filename);

/**
 * 16:9 video stage powered by {@link useCinemaPlayer} paired with an elevated
 * info and download toolbar card below.
 */
export const CinemaPlayer = forwardRef<CinemaPlayerHandle, CinemaPlayerProps>(
  function CinemaPlayer(
    {
      programmeId,
      programmeName,
      dateId,
      broadcastDate,
      content,
      loading = false,
      hasNext = false,
      onNext,
      onRetry,
      onDownloadSingle,
      streamUrlBuilder = defaultStreamUrlBuilder,
      downloadUrlBuilder = defaultDownloadUrlBuilder,
      createPlayer,
      className,
    },
    ref,
  ) {
    const [linkCopied, setLinkCopied] = useState<boolean>(false);
    const copyTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

    // Select stable store references so Zustand v5 never allocates inside selectors.
    const savedEntries = useSavedVideosStore((state) => state.entries);
    const toggleSavedVideo = useSavedVideosStore((state) => state.toggle);

    useEffect(() => {
      return () => {
        if (copyTimerRef.current !== null) {
          clearTimeout(copyTimerRef.current);
        }
      };
    }, []);

    const { containerRef, isPlayable, mediaError, retryPlayback } =
      useCinemaPlayer({
        programmeId,
        programmeName,
        dateId,
        broadcastDate,
        content,
        hasNext,
        onNext,
        streamUrlBuilder,
        createPlayer,
        handleRef: ref,
      });

    const filenamePreview = useMemo(() => {
      if (!content) {
        return null;
      }
      return sanitizeVideoFilename(content.title, broadcastDate);
    }, [content, broadcastDate]);

    const handleRetryClick = () => {
      if (!isPlayable) {
        onRetry?.();
        return;
      }

      retryPlayback();
    };

    const handleDownloadVideo = () => {
      if (!content || !content.videoUrl || !filenamePreview) {
        return;
      }

      if (onDownloadSingle) {
        onDownloadSingle(content, filenamePreview);
        return;
      }

      const downloadUrl = downloadUrlBuilder(content.videoUrl, filenamePreview);
      triggerBrowserDownload(downloadUrl, filenamePreview);
      appToaster.create({
        type: 'success',
        title: '已开始下载视频',
        description: filenamePreview,
      });
    };

    const isSaved = useMemo(
      () =>
        Boolean(
          content &&
            savedEntries.some((entry) => entry.contentId === content.id),
        ),
      [content, savedEntries],
    );

    // Only allow bookmarking playable clips once the broadcast edition dateId
    // has resolved so clicking a saved entry always opens a valid watch route.
    const canBookmark = Boolean(content && isPlayable && dateId);

    const handleToggleBookmark = () => {
      if (!content || !canBookmark) {
        return;
      }

      const nowSaved = toggleSavedVideo({
        programmeId,
        programmeName,
        dateId,
        date: broadcastDate ?? '',
        contentId: content.id,
        title: content.title,
        coverUrl: content.coverUrl,
      });

      appToaster.create({
        type: 'info',
        title: nowSaved ? '已收藏视频' : '已取消收藏',
      });
    };

    const handleCopyPageLink = async () => {
      if (typeof window === 'undefined') {
        return;
      }

      try {
        await navigator.clipboard.writeText(window.location.href);
        setLinkCopied(true);
        appToaster.create({
          type: 'success',
          title: '已复制播放链接',
        });

        if (copyTimerRef.current !== null) {
          clearTimeout(copyTimerRef.current);
        }
        copyTimerRef.current = setTimeout(() => {
          setLinkCopied(false);
        }, 2000);
      } catch {
        appToaster.create({
          type: 'error',
          title: '复制链接失败',
        });
      }
    };

    const formattedPubTime = formatPublishTime(content?.pubTime, 'full');
    const showUnavailableOverlay = Boolean(content && !isPlayable);
    const showErrorOverlay = Boolean(content && isPlayable && mediaError);

    return (
      <div className={clsx(styles.root, className)}>
        <div className={styles.stage}>
          {content && isPlayable && (
            <div ref={containerRef} className={styles.playerMount} />
          )}

          {!content && !loading && (
            <div className={styles.emptyStage}>
              <div className={styles.emptyIcon}>
                <Film size={28} aria-hidden="true" />
              </div>
              <p className={styles.emptyTitle}>暂无播放内容</p>
            </div>
          )}

          {(showUnavailableOverlay || showErrorOverlay) && (
            <div className={styles.overlay} role="alert">
              <div className={styles.overlayIcon}>
                <AlertCircle size={28} aria-hidden="true" />
              </div>
              <h2 className={styles.overlayTitle}>
                {showUnavailableOverlay ? '该视频暂不可播放' : '视频播放失败'}
              </h2>
              <p className={styles.overlayDesc}>
                {showUnavailableOverlay
                  ? '该条历史视频缺少有效地址或已下线。'
                  : '视频地址可能已过期或暂时无法连接。'}
              </p>

              <div className={styles.overlayActions}>
                <Button
                  variant="primary"
                  pill
                  size="sm"
                  leftIcon={<RotateCcw size={15} aria-hidden="true" />}
                  onClick={handleRetryClick}
                >
                  重试
                </Button>

                {hasNext && onNext && (
                  <Button
                    variant="secondary"
                    pill
                    size="sm"
                    className={styles.overlaySecondaryBtn}
                    leftIcon={<SkipForward size={15} aria-hidden="true" />}
                    onClick={onNext}
                  >
                    下一条
                  </Button>
                )}
              </div>
            </div>
          )}
        </div>

        {/* Keep the info & action card mounted with steady height while loading
         * new broadcast dates so neither the left nor right column jumps. */}
        {(content || loading) && (
          <div className={styles.toolbar}>
            <div className={styles.titleBlock}>
              {content ? (
                <>
                  <h1 className={styles.title} title={content.title}>
                    {content.title}
                  </h1>
                  <span className={styles.metaItem}>
                    {formattedPubTime ?? '\u00A0'}
                  </span>
                </>
              ) : (
                <>
                  <Skeleton width="62%" height={24} radius="sm" />
                  <Skeleton width={132} height={14} radius="sm" />
                </>
              )}
            </div>

            <div className={styles.toolbarRow}>
              <div className={styles.primaryActions}>
                <Button
                  variant="primary"
                  pill
                  size="sm"
                  disabled={!isPlayable}
                  leftIcon={<Download size={15} aria-hidden="true" />}
                  onClick={handleDownloadVideo}
                >
                  下载视频
                </Button>

                <Button
                  variant="ghost"
                  pill
                  size="sm"
                  disabled={!canBookmark}
                  aria-pressed={isSaved}
                  className={clsx(
                    styles.bookmarkButton,
                    isSaved && styles.bookmarkButtonActive,
                  )}
                  leftIcon={
                    <Bookmark
                      size={15}
                      fill={isSaved ? 'currentColor' : 'none'}
                      aria-hidden="true"
                    />
                  }
                  onClick={handleToggleBookmark}
                >
                  <span className={styles.stableLabel}>
                    <span className={styles.stableLabelText}>
                      {isSaved ? '已收藏' : '收藏'}
                    </span>
                    <span className={styles.stableLabelSizer} aria-hidden="true">
                      已收藏
                    </span>
                  </span>
                </Button>

                <Button
                  variant="ghost"
                  pill
                  size="sm"
                  disabled={!content}
                  leftIcon={
                    linkCopied ? (
                      <Check size={15} aria-hidden="true" />
                    ) : (
                      <Link2 size={15} aria-hidden="true" />
                    )
                  }
                  onClick={() => void handleCopyPageLink()}
                >
                  <span className={styles.stableLabel}>
                    <span className={styles.stableLabelText}>
                      {linkCopied ? '已复制' : '复制链接'}
                    </span>
                    <span className={styles.stableLabelSizer} aria-hidden="true">
                      复制链接
                    </span>
                  </span>
                </Button>
              </div>
            </div>
          </div>
        )}
      </div>
    );
  },
);
