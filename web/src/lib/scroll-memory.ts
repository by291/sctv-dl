import { prefersReducedMotion } from './motion';

let savedHomeScrollY = 0;

/** Returns the last recorded vertical scroll offset for the Home discovery page. */
export function getSavedHomeScrollY(): number {
  return savedHomeScrollY;
}

/** Records the current Home vertical scroll offset (clamped to non-negative integers). */
export function setSavedHomeScrollY(scrollY: number): void {
  if (!Number.isFinite(scrollY)) {
    return;
  }

  savedHomeScrollY = Math.max(0, Math.round(scrollY));
}

/** Clears the stored Home scroll offset back to the top of the page. */
export function resetSavedHomeScrollY(): void {
  savedHomeScrollY = 0;
}

/**
 * Scrolls the window to `top`, honoring `prefers-reduced-motion` whenever
 * smooth scrolling is requested.
 */
export function scrollWindowTo(top: number, behavior: 'instant' | 'smooth' = 'instant'): void {
  if (typeof window === 'undefined' || typeof window.scrollTo !== 'function') {
    return;
  }

  const resolvedBehavior: ScrollBehavior =
    behavior === 'smooth' && !prefersReducedMotion() ? 'smooth' : 'instant';

  window.scrollTo({
    top: Math.max(0, Math.round(top)),
    left: 0,
    behavior: resolvedBehavior,
  });
}
