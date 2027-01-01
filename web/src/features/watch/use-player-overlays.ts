import { useCallback, useEffect, useRef, useState } from 'react';
import type { MouseEvent as ReactMouseEvent, RefObject } from 'react';

import { buildPlayerVideoStats, probeMediaHeadMetadata } from './player-stats';
import type { MediaHeadMetadata, PlayerVideoStats } from './player-stats';

const CONTEXT_MENU_ESTIMATED_WIDTH = 204;
const CONTEXT_MENU_ESTIMATED_HEIGHT = 264;
const CONTEXT_MENU_EDGE_PADDING = 8;
const VIDEO_INFO_REFRESH_INTERVAL_MS = 1000;
const MAX_HEAD_METADATA_CACHE = 50;

export type PlayerMenuKind = 'quality' | 'rate' | 'settings' | null;
export type PlayerOverlayPanelKind = 'info' | 'shortcuts' | null;

export interface PlayerContextMenuPosition {
  x: number;
  y: number;
}

function clamp(value: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, value));
}

export interface UsePlayerOverlaysParams {
  controllerRef: RefObject<HTMLElement | null>;
  videoRef: RefObject<HTMLVideoElement | null>;
  activeSrc: string | null;
  activeRawMediaUrl: string | null;
  qualityLabel: string;
  playbackRate: number;
}

export interface UsePlayerOverlaysResult {
  openMenu: PlayerMenuKind;
  contextMenu: PlayerContextMenuPosition | null;
  videoInfo: PlayerVideoStats | null;
  isShortcutsOpen: boolean;
  hasActiveOverlay: boolean;
  toggleMenu: (menu: Exclude<PlayerMenuKind, null>) => void;
  closeAll: () => void;
  openVideoInfo: () => void;
  openShortcutsPanel: () => void;
  closeOverlayPanel: () => void;
  handleVideoContextMenu: (event: ReactMouseEvent<HTMLVideoElement>) => void;
  consumeDismissedPointerClick: () => boolean;
}

/**
 * Manages transient in-player UI overlays (bottom control popovers, custom
 * right-click context menu, live video stats card, and shortcuts reference)
 * independently from core `<video>` playback state.
 */
export function usePlayerOverlays({
  controllerRef,
  videoRef,
  activeSrc,
  activeRawMediaUrl,
  qualityLabel,
  playbackRate,
}: UsePlayerOverlaysParams): UsePlayerOverlaysResult {
  const headMetadataCacheRef = useRef<Map<string, MediaHeadMetadata>>(new Map());
  const dismissedOnPointerDownRef = useRef<boolean>(false);
  const latestRateRef = useRef<number>(playbackRate);

  const [openMenu, setOpenMenu] = useState<PlayerMenuKind>(null);
  const [contextMenu, setContextMenu] = useState<PlayerContextMenuPosition | null>(null);
  const [overlayPanel, setOverlayPanel] = useState<PlayerOverlayPanelKind>(null);
  const [videoInfoState, setVideoInfoState] = useState<{
    src: string;
    stats: PlayerVideoStats;
  } | null>(null);

  useEffect(() => {
    latestRateRef.current = playbackRate;
  }, [playbackRate]);

  const isVideoInfoOpen = overlayPanel === 'info';
  const isShortcutsOpen = overlayPanel === 'shortcuts';
  const hasActiveOverlay = openMenu !== null || contextMenu !== null || overlayPanel !== null;

  const closeAll = useCallback(() => {
    setOpenMenu(null);
    setContextMenu(null);
    setOverlayPanel(null);
  }, []);

  // Dismiss any open menu/panel on outside pointerdown or Escape. Track outside
  // dismissal in a ref so the subsequent `click` on `<video>` does not toggle
  // playback right after closing a menu.
  useEffect(() => {
    if (!hasActiveOverlay) {
      return;
    }

    const handlePointerDown = (event: PointerEvent) => {
      const target = event.target;
      if (target instanceof HTMLElement && target.closest('[data-player-menu-root="true"]')) {
        return;
      }

      dismissedOnPointerDownRef.current = true;
      setOpenMenu(null);
      setContextMenu(null);
      setOverlayPanel(null);
    };

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        event.preventDefault();
        setOpenMenu(null);
        setContextMenu(null);
        setOverlayPanel(null);
      }
    };

    document.addEventListener('pointerdown', handlePointerDown);
    document.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('pointerdown', handlePointerDown);
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, [hasActiveOverlay]);

  // While the "视频信息" panel is open, probe `HEAD /media/video` once per stream
  // URL (cached with bounded size) and refresh live buffer/frame stats every 1s.
  useEffect(() => {
    if (!isVideoInfoOpen || !activeSrc) {
      return;
    }

    const cached = headMetadataCacheRef.current.get(activeSrc) ?? null;
    let headMeta: MediaHeadMetadata | null = cached;
    let headLoading = cached === null;

    const refreshSnapshot = () => {
      setVideoInfoState({
        src: activeSrc,
        stats: buildPlayerVideoStats({
          video: videoRef.current,
          qualityLabel,
          playbackRate: latestRateRef.current,
          rawMediaUrl: activeRawMediaUrl,
          headMeta,
          headLoading,
        }),
      });
    };

    const controller = new AbortController();
    if (cached === null) {
      void probeMediaHeadMetadata(activeSrc, controller.signal).then((meta) => {
        if (controller.signal.aborted) {
          return;
        }

        const cache = headMetadataCacheRef.current;
        if (cache.size >= MAX_HEAD_METADATA_CACHE) {
          const oldestKey = cache.keys().next().value;
          if (oldestKey !== undefined) {
            cache.delete(oldestKey);
          }
        }
        cache.set(activeSrc, meta);

        headMeta = meta;
        headLoading = false;
        refreshSnapshot();
      });
    }

    const timer = setInterval(refreshSnapshot, VIDEO_INFO_REFRESH_INTERVAL_MS);

    return () => {
      controller.abort();
      clearInterval(timer);
    };
  }, [isVideoInfoOpen, activeSrc, qualityLabel, activeRawMediaUrl, videoRef]);

  const toggleMenu = useCallback((menu: Exclude<PlayerMenuKind, null>) => {
    setContextMenu(null);
    setOpenMenu((prev) => (prev === menu ? null : menu));
  }, []);

  const openVideoInfo = useCallback(() => {
    setContextMenu(null);
    setOpenMenu(null);

    if (activeSrc) {
      const cached = headMetadataCacheRef.current.get(activeSrc) ?? null;
      setVideoInfoState({
        src: activeSrc,
        stats: buildPlayerVideoStats({
          video: videoRef.current,
          qualityLabel,
          playbackRate: latestRateRef.current,
          rawMediaUrl: activeRawMediaUrl,
          headMeta: cached,
          headLoading: cached === null,
        }),
      });
    }

    setOverlayPanel('info');
  }, [activeSrc, qualityLabel, activeRawMediaUrl, videoRef]);

  const openShortcutsPanel = useCallback(() => {
    setContextMenu(null);
    setOpenMenu(null);
    setOverlayPanel('shortcuts');
  }, []);

  const closeOverlayPanel = useCallback(() => {
    setOverlayPanel(null);
  }, []);

  const handleVideoContextMenu = useCallback(
    (event: ReactMouseEvent<HTMLVideoElement>) => {
      event.preventDefault();
      setOpenMenu(null);
      setOverlayPanel(null);

      const host = controllerRef.current ?? event.currentTarget;
      const rect = host.getBoundingClientRect();
      const rawX = event.clientX - rect.left;
      const rawY = event.clientY - rect.top;

      const maxX = Math.max(
        CONTEXT_MENU_EDGE_PADDING,
        rect.width - CONTEXT_MENU_ESTIMATED_WIDTH - CONTEXT_MENU_EDGE_PADDING,
      );
      const maxY = Math.max(
        CONTEXT_MENU_EDGE_PADDING,
        rect.height - CONTEXT_MENU_ESTIMATED_HEIGHT - CONTEXT_MENU_EDGE_PADDING,
      );

      setContextMenu({
        x: Math.round(clamp(rawX, CONTEXT_MENU_EDGE_PADDING, maxX)),
        y: Math.round(clamp(rawY, CONTEXT_MENU_EDGE_PADDING, maxY)),
      });
    },
    [controllerRef],
  );

  const consumeDismissedPointerClick = useCallback(() => {
    if (dismissedOnPointerDownRef.current) {
      dismissedOnPointerDownRef.current = false;
      return true;
    }

    return false;
  }, []);

  // Derive visible video info against current `activeSrc` so switching quality
  // or episodes never renders stale stats from a previous stream.
  const videoInfo: PlayerVideoStats | null =
    isVideoInfoOpen && activeSrc && videoInfoState?.src === activeSrc
      ? { ...videoInfoState.stats, qualityLabel, playbackRate }
      : null;

  return {
    openMenu,
    contextMenu,
    videoInfo,
    isShortcutsOpen,
    hasActiveOverlay,
    toggleMenu,
    closeAll,
    openVideoInfo,
    openShortcutsPanel,
    closeOverlayPanel,
    handleVideoContextMenu,
    consumeDismissedPointerClick,
  };
}
