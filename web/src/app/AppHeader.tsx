import { History, Moon, Play, Search, Sun } from 'lucide-react';
import { flushSync } from 'react-dom';

import { usePreferencesStore } from '../services/storage/preferences-store.js';
import type { UserTheme } from '../services/storage/preferences-store.js';
import { useWatchHistoryStore } from '../services/storage/watch-history-store.js';
import styles from './AppHeader.module.css';

/**
 * Props accepted by {@link AppHeader}.
 */
export interface AppHeaderProps {
  /** Opens the centered Quick Jump command palette (`⌘K` / `/`). */
  onOpenSearch: () => void;
  /** Optional prefetch callback fired on pointer hover or keyboard focus of the trigger. */
  onPrefetchSearch?: (() => void) | undefined;
  /** Callback fired when clicking the brand logo to return to the home gallery. */
  onGoHome: () => void;
  /** Callback fired when clicking the Watch History trigger. */
  onOpenHistory: () => void;
  /** Optional override for displayed history badge count (defaults to store length). */
  historyCount?: number | undefined;
  /** Optional theme override for isolated tests (defaults to `usePreferencesStore`). */
  theme?: UserTheme | undefined;
  /** Optional theme toggle override (defaults to updating `usePreferencesStore`). */
  onToggleTheme?: (() => void) | undefined;
  /** Custom prompt label displayed inside the centered search trigger pill. */
  searchPlaceholder?: string | undefined;
}

function formatBadgeCount(count: number): string {
  return count > 99 ? '99+' : String(count);
}

function getSearchShortcutLabel(): string {
  if (typeof navigator === 'undefined') {
    return '⌘K';
  }

  const platform = navigator.platform ?? navigator.userAgent ?? '';
  return /mac|iphone|ipad|ipod/i.test(platform) ? '⌘K' : 'Ctrl K';
}

/**
 * Minimal sticky translucent header: brand home link, centered Quick Jump
 * trigger pill (`⌘K` / `/`), watch history drawer trigger, and theme toggle.
 */
export function AppHeader({
  onOpenSearch,
  onPrefetchSearch,
  onGoHome,
  onOpenHistory,
  historyCount: historyCountProp,
  theme: themeProp,
  onToggleTheme: onToggleThemeProp,
  searchPlaceholder = '搜索节目、视频或日期…',
}: AppHeaderProps) {
  // Select primitive store fields so React 19 + Zustand v5 avoid unnecessary re-renders.
  const storeTheme = usePreferencesStore((state) => state.theme);
  const updatePreferences = usePreferencesStore((state) => state.update);
  const storeHistoryCount = useWatchHistoryStore(
    (state) => state.entries.length,
  );

  const theme = themeProp ?? storeTheme;
  const historyCount = historyCountProp ?? storeHistoryCount;
  const shortcutLabel = getSearchShortcutLabel();

  const handleToggleTheme = () => {
    if (onToggleThemeProp) {
      onToggleThemeProp();
      return;
    }

    const nextTheme: UserTheme = theme === 'dark' ? 'light' : 'dark';
    const applyTheme = () => {
      flushSync(() => {
        updatePreferences({ theme: nextTheme });
      });
      document.documentElement.dataset.theme = nextTheme;
    };

    const docWithTransition = document as Document & {
      startViewTransition?: (callback: () => void) => unknown;
    };
    const prefersReducedMotion =
      typeof window !== 'undefined' &&
      typeof window.matchMedia === 'function' &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    if (
      !prefersReducedMotion &&
      typeof docWithTransition.startViewTransition === 'function'
    ) {
      docWithTransition.startViewTransition(applyTheme);
      return;
    }

    updatePreferences({ theme: nextTheme });
  };

  return (
    <header className={styles.header}>
      <div className={styles.inner}>
        <div className={styles.leading}>
          <button
            type="button"
            className={styles.brand}
            onClick={onGoHome}
            aria-label="返回四川观察首页"
          >
            <span className={styles.brandMark} aria-hidden="true">
              <Play size={15} fill="currentColor" strokeWidth={2.2} />
            </span>
            <span className={styles.brandTitle}>四川观察</span>
          </button>
        </div>

        <div className={styles.searchSlot}>
          <button
            type="button"
            className={styles.searchTrigger}
            onClick={onOpenSearch}
            onMouseEnter={onPrefetchSearch}
            onFocus={onPrefetchSearch}
            aria-label={`快速搜索（节目、视频或日期，快捷键 ${shortcutLabel}）`}
            aria-haspopup="dialog"
          >
            <Search
              size={16}
              className={styles.searchIcon}
              aria-hidden="true"
            />
            <span className={styles.searchPlaceholder}>
              {searchPlaceholder}
            </span>
            <kbd className={styles.shortcutHint} aria-hidden="true">
              {shortcutLabel}
            </kbd>
          </button>
        </div>

        <div className={styles.actions}>
          <button
            type="button"
            className={styles.historyButton}
            onClick={onOpenHistory}
            aria-label={
              historyCount > 0 ? `观看历史（${historyCount} 条）` : '观看历史'
            }
          >
            <History size={17} aria-hidden="true" />
            <span className={styles.historyLabel}>观看历史</span>
            {historyCount > 0 && (
              <span className={styles.historyBadge} aria-hidden="true">
                {formatBadgeCount(historyCount)}
              </span>
            )}
          </button>

          <button
            type="button"
            className={styles.themeButton}
            onClick={handleToggleTheme}
            aria-label={theme === 'dark' ? '切换浅色模式' : '切换深色模式'}
            title={theme === 'dark' ? '切换浅色模式' : '切换深色模式'}
          >
            {theme === 'dark' ? (
              <Sun size={18} aria-hidden="true" />
            ) : (
              <Moon size={18} aria-hidden="true" />
            )}
          </button>
        </div>
      </div>
    </header>
  );
}
