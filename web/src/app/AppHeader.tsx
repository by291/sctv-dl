import clsx from 'clsx';
import { Bookmark, History, Moon, Play, Search, Sun } from 'lucide-react';
import { flushSync } from 'react-dom';

import { usePreferencesStore } from '../services/storage/preferences-store.js';
import type { UserTheme } from '../services/storage/preferences-store.js';
import { useSavedVideosStore } from '../services/storage/saved-videos-store.js';
import { useWatchHistoryStore } from '../services/storage/watch-history-store.js';
import { prefersReducedMotion } from '../shared/motion.js';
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
  /** Callback fired when clicking the Saved Videos drawer trigger. */
  onOpenSaved: () => void;
  /** Callback fired when clicking the Watch History drawer trigger. */
  onOpenHistory: () => void;
  /** Optional override for displayed saved-videos badge count (defaults to store length). */
  savedCount?: number | undefined;
  /** Optional override for displayed history badge count (defaults to store length). */
  historyCount?: number | undefined;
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
 * Minimal fixed translucent header: brand home link, centered Quick Jump
 * trigger pill (`⌘K` / `/`), icon-only saved & watch history drawer triggers
 * with count badges, and theme toggle.
 */
export function AppHeader({
  onOpenSearch,
  onPrefetchSearch,
  onGoHome,
  onOpenSaved,
  onOpenHistory,
  savedCount: savedCountProp,
  historyCount: historyCountProp,
}: AppHeaderProps) {
  // Select primitive store fields so React 19 + Zustand v5 avoid unnecessary re-renders.
  const theme = usePreferencesStore((state) => state.theme);
  const updatePreferences = usePreferencesStore((state) => state.update);
  const storeSavedCount = useSavedVideosStore((state) => state.entries.length);
  const storeHistoryCount = useWatchHistoryStore(
    (state) => state.entries.length,
  );

  const savedCount = savedCountProp ?? storeSavedCount;
  const historyCount = historyCountProp ?? storeHistoryCount;
  const shortcutLabel = getSearchShortcutLabel();

  const handleToggleTheme = () => {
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

    if (
      !prefersReducedMotion() &&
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
              搜索节目、视频或日期…
            </span>
            <kbd className={styles.shortcutHint} aria-hidden="true">
              {shortcutLabel}
            </kbd>
          </button>
        </div>

        <div className={styles.actions}>
          <button
            type="button"
            className={clsx(
              styles.drawerButton,
              savedCount > 0 && styles.drawerButtonWithBadge,
            )}
            onClick={onOpenSaved}
            aria-label={
              savedCount > 0 ? `我的收藏（${savedCount} 条）` : '我的收藏'
            }
            title="我的收藏"
          >
            <Bookmark size={17} aria-hidden="true" />
            {savedCount > 0 && (
              <span className={styles.countBadge} aria-hidden="true">
                {formatBadgeCount(savedCount)}
              </span>
            )}
          </button>

          <button
            type="button"
            className={clsx(
              styles.drawerButton,
              historyCount > 0 && styles.drawerButtonWithBadge,
            )}
            onClick={onOpenHistory}
            aria-label={
              historyCount > 0 ? `观看历史（${historyCount} 条）` : '观看历史'
            }
            title="观看历史"
          >
            <History size={17} aria-hidden="true" />
            {historyCount > 0 && (
              <span className={styles.countBadge} aria-hidden="true">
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
