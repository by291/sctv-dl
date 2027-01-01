import clsx from 'clsx';
import { useState } from 'react';
import type { ReactNode } from 'react';

import styles from './CoverImage.module.css';

interface StudioPalette {
  id: string;
  background: string;
  glow: string;
}

const DEFAULT_PALETTE: StudioPalette = {
  id: 'crimson',
  background: 'linear-gradient(145deg, #3c1722 0%, #6d2031 52%, #1d1522 100%)',
  glow: 'rgba(244, 114, 132, 0.28)',
};

// Curated cinema poster gradients used deterministically when upstream cover
// art is missing or fails to load (404/hotlink block).
const STUDIO_PALETTES: readonly StudioPalette[] = [
  DEFAULT_PALETTE,
  {
    id: 'cobalt',
    background: 'linear-gradient(145deg, #162447 0%, #1f4068 54%, #101626 100%)',
    glow: 'rgba(96, 165, 250, 0.28)',
  },
  {
    id: 'emerald',
    background: 'linear-gradient(145deg, #113537 0%, #1d5b56 54%, #0f1b20 100%)',
    glow: 'rgba(52, 211, 153, 0.26)',
  },
  {
    id: 'amber',
    background: 'linear-gradient(145deg, #3f2318 0%, #7c3b20 52%, #1f1716 100%)',
    glow: 'rgba(251, 191, 36, 0.26)',
  },
  {
    id: 'plum',
    background: 'linear-gradient(145deg, #271a3f 0%, #52306f 54%, #141222 100%)',
    glow: 'rgba(192, 132, 252, 0.26)',
  },
  {
    id: 'slate',
    background: 'linear-gradient(145deg, #1e293b 0%, #334155 52%, #0f172a 100%)',
    glow: 'rgba(148, 163, 184, 0.28)',
  },
];

/**
 * Computes a deterministic non-negative FNV-1a-style hash so the same programme
 * or episode title always receives the same studio fallback palette.
 */
function pickStudioPalette(title: string): StudioPalette {
  let hash = 2166136261;

  for (let i = 0; i < title.length; i += 1) {
    hash ^= title.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }

  const index = Math.abs(hash) % STUDIO_PALETTES.length;
  return STUDIO_PALETTES[index] ?? DEFAULT_PALETTE;
}

/** Corner radius presets supported by {@link CoverImage}. */
export type CoverImageRadius = 'none' | 'xs' | 'sm' | 'md' | 'lg';

const RADIUS_CLASS: Record<CoverImageRadius, string | undefined> = {
  none: styles.radiusNone,
  xs: styles.radiusXs,
  sm: styles.radiusSm,
  md: styles.radiusMd,
  lg: styles.radiusLg,
};

/**
 * Props accepted by {@link CoverImage}.
 */
export interface CoverImageProps {
  /** Normalized cover URL from `@sctv/core` (or `null` when absent). */
  src: string | null | undefined;
  /** Programme or clip title used for fallback poster watermark and default `alt`. */
  title: string;
  /** Accessible alternative text; defaults to `title`. */
  alt?: string | undefined;
  /** CSS aspect ratio preset. Defaults to `'16/9'`. */
  aspectRatio?: '16/9' | '4/3' | '3/4' | '1/1' | undefined;
  /**
   * Corner radius preset. Pass `'none'` when an outer wrapper already applies
   * `border` + `border-radius` + `overflow: hidden` so the outer box clips the
   * artwork concentrically without corner gaps. Defaults to `'md'`.
   */
  radius?: CoverImageRadius | undefined;
  /** Loads eagerly for above-the-fold hero posters. */
  priority?: boolean | undefined;
  /** Optional corner badge rendered above the artwork. */
  badge?: ReactNode;
  /** Optional interactive overlay (e.g., hover play indicator or progress bar). */
  overlay?: ReactNode;
  /** Optional extra CSS class applied to the outer frame. */
  className?: string | undefined;
}

const MAX_LOADED_URL_CACHE = 500;
// Remember cover URLs that already finished decoding in this session so
// remounted cards (drawers, route revisits, mode switches) paint immediately
// without flashing through `opacity: 0` fade-in again.
const loadedCoverUrls = new Set<string>();

function rememberLoadedCover(url: string): void {
  if (loadedCoverUrls.has(url)) {
    return;
  }

  if (loadedCoverUrls.size >= MAX_LOADED_URL_CACHE) {
    const oldest = loadedCoverUrls.values().next().value;
    if (oldest !== undefined) {
      loadedCoverUrls.delete(oldest);
    }
  }

  loadedCoverUrls.add(url);
}

/**
 * Resilient media cover frame. When `src` is absent or returns an HTTP error,
 * smoothly displays a deterministic studio-gradient poster card with watermark
 * typography instead of a broken browser image icon.
 */
export function CoverImage({
  src,
  title,
  alt,
  aspectRatio = '16/9',
  radius = 'md',
  priority = false,
  badge,
  overlay,
  className,
}: CoverImageProps) {
  // Store the URL that failed/loaded rather than a boolean so switching `src`
  // resets image state immediately without needing a `useEffect`.
  const [failedSrc, setFailedSrc] = useState<string | null>(null);
  const [loadedSrc, setLoadedSrc] = useState<string | null>(null);

  const normalizedSrc = typeof src === 'string' && src.length > 0 ? src : null;
  const shouldShowFallback = normalizedSrc === null || failedSrc === normalizedSrc;
  const isLoaded =
    normalizedSrc !== null && (loadedSrc === normalizedSrc || loadedCoverUrls.has(normalizedSrc));
  const palette = pickStudioPalette(title);
  const frameClassName = clsx(styles.frame, RADIUS_CLASS[radius], className);

  return (
    <div className={frameClassName} style={{ aspectRatio }}>
      {shouldShowFallback ? (
        <div
          className={styles.fallback}
          style={{ background: palette.background }}
          data-palette={palette.id}
          role="img"
          aria-label={alt ?? title}
        >
          <span
            className={styles.fallbackGlow}
            style={{
              background: `radial-gradient(circle, ${palette.glow} 0%, transparent 70%)`,
            }}
            aria-hidden="true"
          />
          <span className={styles.fallbackRing} aria-hidden="true" />
          <span className={styles.fallbackBrand} aria-hidden="true">
            SCTV
          </span>
          <span className={styles.fallbackTitle} aria-hidden="true">
            {title}
          </span>
        </div>
      ) : (
        <>
          {!isLoaded && (
            <div
              className={styles.placeholder}
              style={{ background: palette.background }}
              aria-hidden="true"
            />
          )}
          <img
            src={normalizedSrc}
            alt={alt ?? title}
            loading={priority ? 'eager' : 'lazy'}
            decoding="async"
            referrerPolicy="no-referrer"
            className={styles.image}
            data-loaded={isLoaded ? 'true' : 'false'}
            onLoad={() => {
              rememberLoadedCover(normalizedSrc);
              setLoadedSrc(normalizedSrc);
            }}
            onError={() => {
              loadedCoverUrls.delete(normalizedSrc);
              setFailedSrc(normalizedSrc);
            }}
          />
        </>
      )}

      {badge && <div className={styles.badgeSlot}>{badge}</div>}
      {overlay && <div className={styles.overlaySlot}>{overlay}</div>}
    </div>
  );
}
