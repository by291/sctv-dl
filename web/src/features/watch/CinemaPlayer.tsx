import 'media-chrome/lang/zh-CN';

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
  Play,
  RotateCcw,
  SkipForward,
} from 'lucide-react';
import { MediaController, MediaLoadingIndicator } from 'media-chrome/react';
import { useEffect, useMemo, useRef, useState } from 'react';
import type { Ref } from 'react';

import { programmeApi } from '@/api/client';
import { formatPublishTime } from '@/lib/format-time';
import { useBookmarksStore } from '@/stores/bookmarks-store';
import { Button } from '@/ui/Button';
import { Skeleton } from '@/ui/Skeleton';
import { appToaster } from '@/ui/Toaster';
import styles from './CinemaPlayer.module.css';
import { triggerBrowserDownload } from './download-utils';
import { PlayerControlBar } from './PlayerControlBar';
import { PlayerOverlays } from './PlayerOverlays';
import { useCinemaPlayer } from './use-cinema-player';
import type { CinemaPlayerHandle } from './use-cinema-player';

export type { CinemaPlayerHandle, CinemaQuality } from './use-cinema-player';

export interface CinemaPlayerProps {
  /** React 19 native ref prop exposing imperative playback controls. */
  ref?: Ref<CinemaPlayerHandle> | undefined;
  programmeId: string;
  programmeName: string;
  dateId: string;
  broadcastDate: string | null;
  content: ProgrammeContent | null;
  loading?: boolean | undefined;
  hasNext?: boolean | undefined;
  onNext?: (() => void) | undefined;
  onRetry?: (() => void) | undefined;
  onDownloadSingle?: ((content: ProgrammeContent, filename: string) => void) | undefined;
  streamUrlBuilder?: ((videoUrl: string) => string) | undefined;
  downloadUrlBuilder?: ((videoUrl: string, filename: string) => string) | undefined;
  className?: string | undefined;
}

const defaultStreamUrlBuilder = (url: string) => programmeApi.buildVideoStreamUrl(url);

const defaultDownloadUrlBuilder = (url: string, filename: string) =>
  programmeApi.buildVideoDownloadUrl(url, filename);

/**
 * 16:9 Media Chrome video stage paired with an elevated info, bookmark,
 * copy-link, and download toolbar card below.
 */
export function CinemaPlayer({
  ref,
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
  className,
}: CinemaPlayerProps) {
  const [linkCopied, setLinkCopied] = useState(false);
  const copyTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);

  const savedEntries = useBookmarksStore((state) => state.entries);
  const toggleSavedVideo = useBookmarksStore((state) => state.toggle);

  useEffect(() => {
    return () => {
      if (copyTimerRef.current !== null) {
        clearTimeout(copyTimerRef.current);
      }
    };
  }, []);

  const player = useCinemaPlayer({
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    content,
    hasNext,
    onNext,
    streamUrlBuilder,
    handleRef: ref,
  });

  const filenamePreview = useMemo(() => {
    if (!content) {
      return null;
    }
    return sanitizeVideoFilename(content.title, broadcastDate);
  }, [content, broadcastDate]);

  const handleRetryClick = () => {
    if (!player.isPlayable) {
      onRetry?.();
      return;
    }

    player.retryPlayback();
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
    () => Boolean(content && savedEntries.some((entry) => entry.contentId === content.id)),
    [content, savedEntries],
  );

  const canBookmark = Boolean(content && player.isPlayable && dateId);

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
  const showUnavailableOverlay = Boolean(content && !player.isPlayable);
  const showErrorOverlay = Boolean(content && player.isPlayable && player.mediaError);
  const showCenterPlayButton =
    player.isPaused && !player.isBuffering && !showErrorOverlay && player.notice === null;

  return (
    <div className={clsx(styles.root, className)}>
      <div className={styles.stage}>
        {content && player.isPlayable && player.activeSrc && (
          <MediaController
            ref={player.setControllerEl}
            className={styles.mediaController}
            lang="zh-CN"
            autohide="2"
            noHotkeys
            gesturesDisabled
            noAutohide={player.overlays.hasActiveOverlay}
          >
            <video
              key={player.videoKey ?? undefined}
              ref={player.videoRef}
              slot="media"
              src={player.activeSrc}
              poster={content.coverUrl ?? undefined}
              playsInline
              preload="metadata"
              className={styles.video}
              onClick={player.handleVideoClick}
              onDoubleClick={player.handleVideoDoubleClick}
              onContextMenu={player.overlays.handleVideoContextMenu}
              onLoadedMetadata={player.handleLoadedMetadata}
              onTimeUpdate={player.handleTimeUpdate}
              onPlay={player.handlePlay}
              onPause={player.handlePause}
              onVolumeChange={player.handleVolumeChange}
              onWaiting={player.handleWaiting}
              onPlaying={player.handlePlaying}
              onCanPlay={player.handleCanPlay}
              onEnded={player.handleEnded}
              onRateChange={player.handleRateChange}
              onError={player.handleError}
            />

            <MediaLoadingIndicator slot="centered-chrome" className={styles.loadingIndicator} />

            {showCenterPlayButton && (
              <button
                type="button"
                slot="centered-chrome"
                className={styles.centerPlayButton}
                aria-label="播放视频"
                onClick={player.handleCenterPlayClick}
              >
                <Play size={26} fill="currentColor" aria-hidden="true" />
              </button>
            )}

            <PlayerOverlays
              notice={player.notice}
              contextMenu={player.overlays.contextMenu}
              videoInfo={player.overlays.videoInfo}
              isShortcutsOpen={player.overlays.isShortcutsOpen}
              isPaused={player.isPaused}
              isMuted={player.isMuted}
              isFullscreen={player.isFullscreen}
              onTogglePlay={() => {
                player.overlays.closeAll();
                player.togglePlay();
              }}
              onToggleMute={() => {
                player.overlays.closeAll();
                player.toggleMute();
              }}
              onToggleFullscreen={() => {
                player.overlays.closeAll();
                player.toggleFullscreen();
              }}
              onCopyLink={() => {
                player.overlays.closeAll();
                void handleCopyPageLink();
              }}
              onDownload={() => {
                player.overlays.closeAll();
                handleDownloadVideo();
              }}
              onOpenVideoInfo={player.overlays.openVideoInfo}
              onOpenShortcuts={player.overlays.openShortcutsPanel}
              onCloseOverlayPanel={player.overlays.closeOverlayPanel}
            />

            <PlayerControlBar
              activeQuality={player.activeQuality}
              hasSdQuality={player.hasSdQuality}
              playbackRate={player.playbackRate}
              autoPlay={player.autoPlay}
              autoPlayNext={player.autoPlayNext}
              openMenu={player.overlays.openMenu}
              onToggleMenu={player.overlays.toggleMenu}
              onSwitchQuality={player.switchQuality}
              onSelectPlaybackRate={player.selectPlaybackRate}
              onToggleAutoPlay={player.toggleAutoPlay}
              onToggleAutoPlayNext={player.toggleAutoPlayNext}
            />
          </MediaController>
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

      {(content || loading) && (
        <div className={styles.toolbar}>
          <div className={styles.titleBlock}>
            {content ? (
              <>
                <h1 className={styles.title} title={content.title}>
                  {content.title}
                </h1>
                <span className={styles.metaItem}>{formattedPubTime ?? '\u00A0'}</span>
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
                disabled={!player.isPlayable}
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
                className={clsx(styles.bookmarkButton, isSaved && styles.bookmarkButtonActive)}
                leftIcon={
                  <Bookmark size={15} fill={isSaved ? 'currentColor' : 'none'} aria-hidden="true" />
                }
                onClick={handleToggleBookmark}
              >
                <span className={styles.stableLabel}>
                  <span className={styles.stableLabelText}>{isSaved ? '已收藏' : '收藏'}</span>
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
}
