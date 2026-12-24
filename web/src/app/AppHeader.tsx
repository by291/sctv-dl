import {
  History,
  Moon,
  Play,
  Search,
  Sun,
  X,
} from 'lucide-react';
import { forwardRef } from 'react';
import type { KeyboardEvent } from 'react';

import { usePreferencesStore } from '../services/storage/preferences-store.js';
import type { UserTheme } from '../services/storage/preferences-store.js';
import { useWatchHistoryStore } from '../services/storage/watch-history-store.js';
import styles from './AppHeader.module.css';

/** Top-level header navigation destination. */
export type HeaderView = 'home' | 'watch';

/**
 * Props accepted by {@link AppHeader}.
 * The forwarded `ref` attaches directly to the centered search `<input>` so
 * app-level keyboard shortcuts (e.g. `/`) can focus it cleanly.
 */
export interface AppHeaderProps {
  /** Currently active view driving pill tab selection. */
  activeView: HeaderView;
  /** Whether the user has an active programme available to open in watch view. */
  canOpenWatch?: boolean | undefined;
  /** Controlled search query string. */
  searchQuery: string;
  /** Callback fired on every search query change or clear action. */
  onSearchChange: (nextQuery: string) => void;
  /** Callback fired when switching between `节目广场` and `正在观看`. */
  onSelectView: (view: HeaderView) => void;
  /** Callback fired when clicking the Watch History trigger. */
  onOpenHistory: () => void;
  /** Optional override for displayed history badge count (defaults to store length). */
  historyCount?: number | undefined;
  /** Optional theme override for isolated tests (defaults to `usePreferencesStore`). */
  theme?: UserTheme | undefined;
  /** Optional theme toggle override (defaults to updating `usePreferencesStore`). */
  onToggleTheme?: (() => void) | undefined;
  /** Custom placeholder text for the search pill input. */
  searchPlaceholder?: string | undefined;
}

function formatBadgeCount(count: number): string {
  return count > 99 ? '99+' : String(count);
}

/**
 * Sticky translucent glass header for the consumer streaming experience.
 * Houses brand navigation, pill view tabs, centered search bar with `/` hint,
 * watch history drawer trigger with count badge, and theme switcher.
 */
export const AppHeader = forwardRef<HTMLInputElement, AppHeaderProps>(
  function AppHeader(
    {
      activeView,
      canOpenWatch = true,
      searchQuery,
      onSearchChange,
      onSelectView,
      onOpenHistory,
      historyCount: historyCountProp,
      theme: themeProp,
      onToggleTheme: onToggleThemeProp,
      searchPlaceholder = '搜索节目名称…',
    },
    ref,
  ) {
    // Select primitive store fields so React 19 + Zustand v5 avoid unnecessary re-renders.
    const storeTheme = usePreferencesStore((state) => state.theme);
    const updatePreferences = usePreferencesStore((state) => state.update);
    const storeHistoryCount = useWatchHistoryStore(
      (state) => state.entries.length,
    );

    const theme = themeProp ?? storeTheme;
    const historyCount = historyCountProp ?? storeHistoryCount;
    const hasSearchQuery = searchQuery.length > 0;

    const handleToggleTheme = () => {
      if (onToggleThemeProp) {
        onToggleThemeProp();
        return;
      }

      updatePreferences({ theme: theme === 'dark' ? 'light' : 'dark' });
    };

    const handleSearchKeyDown = (event: KeyboardEvent<HTMLInputElement>) => {
      if (event.key !== 'Escape') {
        return;
      }

      if (hasSearchQuery) {
        event.preventDefault();
        onSearchChange('');
      } else {
        event.currentTarget.blur();
      }
    };

    return (
      <header className={styles.header}>
        <div className={styles.inner}>
          <div className={styles.leading}>
            <button
              type="button"
              className={styles.brand}
              onClick={() => onSelectView('home')}
              aria-label="返回四川观察节目广场"
            >
              <span className={styles.brandMark} aria-hidden="true">
                <Play size={16} fill="currentColor" strokeWidth={2.2} />
              </span>
              <span className={styles.brandText}>
                <span className={styles.brandTitle}>四川观察</span>
                <span className={styles.brandSubtitle}>节目点播</span>
              </span>
            </button>

            <nav className={styles.navTabs} aria-label="主导航">
              <button
                type="button"
                className={
                  activeView === 'home'
                    ? `${styles.navTab} ${styles.navTabActive}`
                    : styles.navTab
                }
                aria-current={activeView === 'home' ? 'page' : undefined}
                onClick={() => onSelectView('home')}
              >
                节目广场
              </button>
              <button
                type="button"
                className={
                  activeView === 'watch'
                    ? `${styles.navTab} ${styles.navTabActive}`
                    : styles.navTab
                }
                aria-current={activeView === 'watch' ? 'page' : undefined}
                disabled={!canOpenWatch}
                onClick={() => onSelectView('watch')}
              >
                正在观看
              </button>
            </nav>
          </div>

          <div className={styles.searchSlot}>
            <div className={styles.searchPill}>
              <Search
                size={16}
                className={styles.searchIcon}
                aria-hidden="true"
              />
              <input
                ref={ref}
                type="search"
                value={searchQuery}
                onChange={(event) => onSearchChange(event.target.value)}
                onKeyDown={handleSearchKeyDown}
                placeholder={searchPlaceholder}
                aria-label="搜索节目"
                autoComplete="off"
                spellCheck={false}
                className={styles.searchInput}
              />
              {hasSearchQuery ? (
                <button
                  type="button"
                  className={styles.clearButton}
                  onClick={() => onSearchChange('')}
                  aria-label="清空搜索"
                >
                  <X size={14} aria-hidden="true" />
                </button>
              ) : (
                <kbd className={styles.shortcutHint} aria-hidden="true">
                  /
                </kbd>
              )}
            </div>
          </div>

          <div className={styles.actions}>
            <button
              type="button"
              className={styles.historyButton}
              onClick={onOpenHistory}
              aria-label={
                historyCount > 0
                  ? `观看历史（${historyCount} 条）`
                  : '观看历史'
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
              aria-label={
                theme === 'dark' ? '切换浅色模式' : '切换深色模式'
              }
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
  },
);
