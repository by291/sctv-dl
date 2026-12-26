import { Bookmark, History, Moon, Play, Search, Sun } from 'lucide-react';
import { flushSync } from 'react-dom';

import { usePreferencesStore } from '../services/storage/preferences-store.js';
import type { UserTheme } from '../services/storage/preferences-store.js';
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
 * trigger pill (`⌘K` / `/`), icon-only saved & watch history drawer triggers,
 * and theme toggle.
 */
export function AppHeader({
  onOpenSearch,
  onPrefetchSearch,
  onGoHome,
  onOpenSaved,
  onOpenHistory,
}: AppHeaderProps) {
  // Select primitive store fields so React 19 + Zustand v5 avoid unnecessary re-renders.
  const theme = usePreferencesStore((state) => state.theme);
  const updatePreferences = usePreferencesStore((state) => state.update);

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
            aria-label="返回观察四川首页"
          >
            <span className={styles.brandMark} aria-hidden="true">
              <Play size={15} fill="currentColor" strokeWidth={2.2} />
            </span>
            <span className={styles.brandTitle}>观察四川</span>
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
            className={styles.iconButton}
            onClick={onOpenSaved}
            aria-label="我的收藏"
            title="我的收藏"
          >
            <Bookmark size={18} aria-hidden="true" />
          </button>

          <button
            type="button"
            className={styles.iconButton}
            onClick={onOpenHistory}
            aria-label="观看历史"
            title="观看历史"
          >
            <History size={18} aria-hidden="true" />
          </button>

          <button
            type="button"
            className={styles.iconButton}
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
