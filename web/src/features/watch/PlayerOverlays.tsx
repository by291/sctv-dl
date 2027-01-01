import clsx from 'clsx';
import {
  Download,
  Info,
  Keyboard,
  Link2,
  Maximize,
  Minimize,
  Pause,
  Play,
  Volume2,
  VolumeX,
  X,
} from 'lucide-react';

import { formatPlaybackTime } from '@/lib/format-time';
import styles from './CinemaPlayer.module.css';
import type { PlayerVideoStats } from './player-stats';
import type { PlayerContextMenuPosition } from './use-player-overlays';

// Media Chrome checks the lowercase `noautohide` attribute on slotted chrome
// elements so OSD/menus stay visible when controls fade out.
const NO_AUTOHIDE_ATTR = { noautohide: '' } as Record<string, string>;

export interface PlayerOverlaysProps {
  notice: string | null;
  contextMenu: PlayerContextMenuPosition | null;
  videoInfo: PlayerVideoStats | null;
  isShortcutsOpen: boolean;
  isPaused: boolean;
  isMuted: boolean;
  isFullscreen: boolean;
  onTogglePlay: () => void;
  onToggleMute: () => void;
  onToggleFullscreen: () => void;
  onCopyLink: () => void;
  onDownload: () => void;
  onOpenVideoInfo: () => void;
  onOpenShortcuts: () => void;
  onCloseOverlayPanel: () => void;
}

/**
 * Slotted in-player overlays hosted inside `<MediaController>`:
 * - Centered text-only OSD notice for keyboard shortcuts
 * - Custom right-click context menu
 * - Live video stats panel and standalone keyboard shortcuts card
 */
export function PlayerOverlays({
  notice,
  contextMenu,
  videoInfo,
  isShortcutsOpen,
  isPaused,
  isMuted,
  isFullscreen,
  onTogglePlay,
  onToggleMute,
  onToggleFullscreen,
  onCopyLink,
  onDownload,
  onOpenVideoInfo,
  onOpenShortcuts,
  onCloseOverlayPanel,
}: PlayerOverlaysProps) {
  return (
    <>
      {notice !== null && (
        <div
          slot="centered-chrome"
          {...NO_AUTOHIDE_ATTR}
          className={styles.osdNotice}
          role="status"
          aria-live="polite"
        >
          {notice}
        </div>
      )}

      {contextMenu !== null && (
        <div
          slot="top-chrome"
          {...NO_AUTOHIDE_ATTR}
          data-player-menu-root="true"
          className={styles.contextMenu}
          style={{ left: `${contextMenu.x}px`, top: `${contextMenu.y}px` }}
          role="menu"
          aria-label="播放器菜单"
        >
          <button
            type="button"
            role="menuitem"
            className={styles.contextMenuItem}
            onClick={onTogglePlay}
          >
            <span className={styles.contextMenuLabel}>
              {isPaused ? (
                <Play size={14} aria-hidden="true" />
              ) : (
                <Pause size={14} aria-hidden="true" />
              )}
              <span>{isPaused ? '播放' : '暂停'}</span>
            </span>
            <kbd className={styles.contextMenuKey}>Space</kbd>
          </button>

          <button
            type="button"
            role="menuitem"
            className={styles.contextMenuItem}
            onClick={onToggleMute}
          >
            <span className={styles.contextMenuLabel}>
              {isMuted ? (
                <Volume2 size={14} aria-hidden="true" />
              ) : (
                <VolumeX size={14} aria-hidden="true" />
              )}
              <span>{isMuted ? '取消静音' : '静音'}</span>
            </span>
            <kbd className={styles.contextMenuKey}>M</kbd>
          </button>

          <button
            type="button"
            role="menuitem"
            className={styles.contextMenuItem}
            onClick={onToggleFullscreen}
          >
            <span className={styles.contextMenuLabel}>
              {isFullscreen ? (
                <Minimize size={14} aria-hidden="true" />
              ) : (
                <Maximize size={14} aria-hidden="true" />
              )}
              <span>{isFullscreen ? '退出全屏' : '进入全屏'}</span>
            </span>
            <kbd className={styles.contextMenuKey}>F</kbd>
          </button>

          <div className={styles.contextMenuDivider} />

          <button
            type="button"
            role="menuitem"
            className={styles.contextMenuItem}
            onClick={onCopyLink}
          >
            <span className={styles.contextMenuLabel}>
              <Link2 size={14} aria-hidden="true" />
              <span>复制播放链接</span>
            </span>
          </button>

          <button
            type="button"
            role="menuitem"
            className={styles.contextMenuItem}
            onClick={onDownload}
          >
            <span className={styles.contextMenuLabel}>
              <Download size={14} aria-hidden="true" />
              <span>下载当前视频</span>
            </span>
          </button>

          <div className={styles.contextMenuDivider} />

          <button
            type="button"
            role="menuitem"
            className={styles.contextMenuItem}
            onClick={onOpenVideoInfo}
          >
            <span className={styles.contextMenuLabel}>
              <Info size={14} aria-hidden="true" />
              <span>视频信息</span>
            </span>
          </button>

          <button
            type="button"
            role="menuitem"
            className={styles.contextMenuItem}
            onClick={onOpenShortcuts}
          >
            <span className={styles.contextMenuLabel}>
              <Keyboard size={14} aria-hidden="true" />
              <span>快捷键说明</span>
            </span>
          </button>
        </div>
      )}

      {videoInfo !== null && (
        <div
          slot="top-chrome"
          {...NO_AUTOHIDE_ATTR}
          data-player-menu-root="true"
          className={styles.infoPanel}
          role="region"
          aria-label="视频信息"
        >
          <div className={styles.infoHeader}>
            <span className={styles.infoTitle}>视频信息</span>
            <button
              type="button"
              className={styles.infoClose}
              aria-label="关闭视频信息"
              onClick={onCloseOverlayPanel}
            >
              <X size={14} aria-hidden="true" />
            </button>
          </div>

          <dl className={styles.infoGrid}>
            <dt>清晰度</dt>
            <dd>{videoInfo.qualityLabel}</dd>
            <dt>分辨率</dt>
            <dd>{videoInfo.resolution}</dd>
            <dt>平均码率</dt>
            <dd>{videoInfo.bitrateLabel}</dd>
            <dt>文件大小</dt>
            <dd>{videoInfo.fileSizeLabel}</dd>
            <dt>封装格式</dt>
            <dd>{videoInfo.mimeType}</dd>
            <dt>丢帧 / 总帧</dt>
            <dd>{videoInfo.framesLabel}</dd>
            <dt>缓冲进度</dt>
            <dd>{videoInfo.bufferLabel}</dd>
            <dt>总时长 / 倍速</dt>
            <dd>
              {videoInfo.durationSeconds > 0
                ? formatPlaybackTime(videoInfo.durationSeconds)
                : '--:--'}{' '}
              · {videoInfo.playbackRate}x
            </dd>
            <dt>媒体主机</dt>
            <dd className={styles.infoMono}>{videoInfo.sourceHost}</dd>
          </dl>
        </div>
      )}

      {isShortcutsOpen && (
        <div
          slot="top-chrome"
          {...NO_AUTOHIDE_ATTR}
          data-player-menu-root="true"
          className={clsx(styles.infoPanel, styles.shortcutsPanel)}
          role="region"
          aria-label="快捷键说明"
        >
          <div className={styles.infoHeader}>
            <span className={styles.infoTitle}>快捷键说明</span>
            <button
              type="button"
              className={styles.infoClose}
              aria-label="关闭快捷键说明"
              onClick={onCloseOverlayPanel}
            >
              <X size={14} aria-hidden="true" />
            </button>
          </div>

          <dl className={styles.shortcutGrid}>
            <dt>
              <kbd>Space</kbd>
            </dt>
            <dd>播放 / 暂停</dd>
            <dt>
              <kbd>←</kbd> / <kbd>→</kbd>
            </dt>
            <dd>快退 / 快进 10 秒</dd>
            <dt>
              <kbd>↑</kbd> / <kbd>↓</kbd>
            </dt>
            <dd>调高 / 调低音量</dd>
            <dt>
              <kbd>M</kbd>
            </dt>
            <dd>静音 / 取消静音</dd>
            <dt>
              <kbd>F</kbd>
            </dt>
            <dd>进入 / 退出全屏</dd>
            <dt>
              <kbd>双击画面</kbd>
            </dt>
            <dd>切换全屏</dd>
          </dl>
        </div>
      )}
    </>
  );
}
