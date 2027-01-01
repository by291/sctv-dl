import clsx from 'clsx';
import {
  Check,
  Maximize,
  Minimize,
  Pause,
  PictureInPicture2,
  Play,
  Settings,
  Volume1,
  Volume2,
  VolumeX,
} from 'lucide-react';
import {
  MediaControlBar,
  MediaFullscreenButton,
  MediaMuteButton,
  MediaPipButton,
  MediaPlayButton,
  MediaTimeDisplay,
  MediaTimeRange,
  MediaVolumeRange,
} from 'media-chrome/react';

import styles from './CinemaPlayer.module.css';
import { PLAYBACK_RATE_OPTIONS } from './use-cinema-player';
import type { CinemaQuality } from './use-cinema-player';
import type { PlayerMenuKind } from './use-player-overlays';

export interface PlayerControlBarProps {
  activeQuality: CinemaQuality;
  hasSdQuality: boolean;
  playbackRate: number;
  autoPlay: boolean;
  autoPlayNext: boolean;
  openMenu: PlayerMenuKind;
  onToggleMenu: (menu: Exclude<PlayerMenuKind, null>) => void;
  onSwitchQuality: (quality: CinemaQuality) => void;
  onSelectPlaybackRate: (rate: number) => void;
  onToggleAutoPlay: () => void;
  onToggleAutoPlayNext: () => void;
}

/**
 * Bottom Media Chrome control dock: full-width seekbar above transport controls,
 * volume cluster, time display, centered Quality/Rate/Settings popovers, PiP,
 * and fullscreen triggers.
 */
export function PlayerControlBar({
  activeQuality,
  hasSdQuality,
  playbackRate,
  autoPlay,
  autoPlayNext,
  openMenu,
  onToggleMenu,
  onSwitchQuality,
  onSelectPlaybackRate,
  onToggleAutoPlay,
  onToggleAutoPlayNext,
}: PlayerControlBarProps) {
  return (
    <div className={styles.chromeDock}>
      <MediaControlBar className={styles.scrubberBar}>
        <MediaTimeRange className={styles.timeRange} />
      </MediaControlBar>

      <MediaControlBar className={styles.controlsBar}>
        <div className={styles.controlsGroup}>
          <MediaPlayButton className={clsx(styles.iconControl, styles.iconControlSolid)}>
            <Play slot="play" size={18} fill="currentColor" aria-hidden="true" />
            <Pause slot="pause" size={18} fill="currentColor" aria-hidden="true" />
          </MediaPlayButton>

          <div className={styles.volumeCluster}>
            <MediaMuteButton className={styles.iconControl}>
              <VolumeX slot="off" size={18} aria-hidden="true" />
              <Volume1 slot="low" size={18} aria-hidden="true" />
              <Volume1 slot="medium" size={18} aria-hidden="true" />
              <Volume2 slot="high" size={18} aria-hidden="true" />
            </MediaMuteButton>

            <MediaVolumeRange className={styles.volumeRange} />
          </div>

          <MediaTimeDisplay showDuration noToggle className={styles.timeDisplay} />
        </div>

        <div className={styles.controlsGroup}>
          {hasSdQuality && (
            <div className={styles.menuAnchor} data-player-menu-root="true">
              <button
                type="button"
                className={styles.textControl}
                aria-haspopup="menu"
                aria-expanded={openMenu === 'quality'}
                aria-label="切换清晰度"
                onClick={() => onToggleMenu('quality')}
              >
                {activeQuality === 'sd' ? '标清' : '原画'}
              </button>

              {openMenu === 'quality' && (
                <div className={styles.menuPanel} role="menu" aria-label="清晰度">
                  <button
                    type="button"
                    role="menuitemradio"
                    aria-checked={activeQuality === 'hd'}
                    className={clsx(
                      styles.menuOption,
                      activeQuality === 'hd' && styles.menuOptionActive,
                    )}
                    onClick={() => onSwitchQuality('hd')}
                  >
                    <span>原画</span>
                    {activeQuality === 'hd' && <Check size={14} aria-hidden="true" />}
                  </button>

                  <button
                    type="button"
                    role="menuitemradio"
                    aria-checked={activeQuality === 'sd'}
                    className={clsx(
                      styles.menuOption,
                      activeQuality === 'sd' && styles.menuOptionActive,
                    )}
                    onClick={() => onSwitchQuality('sd')}
                  >
                    <span>标清</span>
                    {activeQuality === 'sd' && <Check size={14} aria-hidden="true" />}
                  </button>
                </div>
              )}
            </div>
          )}

          <div className={styles.menuAnchor} data-player-menu-root="true">
            <button
              type="button"
              className={styles.textControl}
              aria-haspopup="menu"
              aria-expanded={openMenu === 'rate'}
              aria-label="播放倍速"
              onClick={() => onToggleMenu('rate')}
            >
              {playbackRate === 1 ? '倍速' : `${playbackRate}x`}
            </button>

            {openMenu === 'rate' && (
              <div
                className={clsx(styles.menuPanel, styles.compactMenuPanel)}
                role="menu"
                aria-label="播放倍速"
              >
                {PLAYBACK_RATE_OPTIONS.map((rate) => (
                  <button
                    key={rate}
                    type="button"
                    role="menuitemradio"
                    aria-checked={playbackRate === rate}
                    className={clsx(
                      styles.menuOption,
                      styles.menuOptionCentered,
                      playbackRate === rate && styles.menuOptionActive,
                    )}
                    onClick={() => onSelectPlaybackRate(rate)}
                  >
                    {rate}x
                  </button>
                ))}
              </div>
            )}
          </div>

          <div className={styles.menuAnchor} data-player-menu-root="true">
            <button
              type="button"
              className={styles.iconButton}
              aria-haspopup="menu"
              aria-expanded={openMenu === 'settings'}
              aria-label="播放设置"
              title="播放设置"
              onClick={() => onToggleMenu('settings')}
            >
              <Settings size={17} aria-hidden="true" />
            </button>

            {openMenu === 'settings' && (
              <div
                className={clsx(styles.menuPanel, styles.settingsPanel)}
                role="menu"
                aria-label="播放设置"
              >
                <button
                  type="button"
                  role="menuitemcheckbox"
                  aria-checked={autoPlay}
                  className={styles.switchRow}
                  onClick={onToggleAutoPlay}
                >
                  <span>自动播放</span>
                  <span
                    className={clsx(styles.switchTrack, autoPlay && styles.switchTrackOn)}
                    aria-hidden="true"
                  >
                    <span className={styles.switchThumb} />
                  </span>
                </button>

                <button
                  type="button"
                  role="menuitemcheckbox"
                  aria-checked={autoPlayNext}
                  className={styles.switchRow}
                  onClick={onToggleAutoPlayNext}
                >
                  <span>自动连播</span>
                  <span
                    className={clsx(styles.switchTrack, autoPlayNext && styles.switchTrackOn)}
                    aria-hidden="true"
                  >
                    <span className={styles.switchThumb} />
                  </span>
                </button>
              </div>
            )}
          </div>

          <MediaPipButton className={styles.iconControl}>
            <PictureInPicture2 slot="enter" size={17} aria-hidden="true" />
            <PictureInPicture2 slot="exit" size={17} aria-hidden="true" />
          </MediaPipButton>

          <MediaFullscreenButton className={styles.iconControl}>
            <Maximize slot="enter" size={17} aria-hidden="true" />
            <Minimize slot="exit" size={17} aria-hidden="true" />
          </MediaFullscreenButton>
        </div>
      </MediaControlBar>
    </div>
  );
}
