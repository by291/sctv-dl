import { Bookmark, History, Monitor, Moon, Play, Search, Sun } from 'lucide-react';
import { Link, useLocation } from 'react-router';

import { resetSavedHomeScrollY, scrollWindowTo } from '@/lib/scroll-memory';
import { applyThemePreference, getNextThemePreference } from '@/lib/theme';
import { useOverlayStore } from '@/stores/overlay-store';
import { usePreferencesStore } from '@/stores/preferences-store';
import type { ThemePreference } from '@/stores/preferences-store';
import { IconButton } from '@/ui/IconButton';
import styles from './AppHeader.module.css';
import { HOME_PATH } from './routes';

export interface AppHeaderProps {
  /** Optional prefetch callback fired on hover or focus of the Quick Jump trigger. */
  onPrefetchSearch?: (() => void) | undefined;
  /** Optional prefetch callback fired on hover or focus of the Saved Videos button. */
  onPrefetchSaved?: (() => void) | undefined;
  /** Optional prefetch callback fired on hover or focus of the Watch History button. */
  onPrefetchHistory?: (() => void) | undefined;
}

function getSearchShortcutLabel(): string {
  if (typeof navigator === 'undefined') {
    return '⌘K';
  }

  const platform = navigator.platform ?? navigator.userAgent ?? '';
  return /mac|iphone|ipad|ipod/i.test(platform) ? '⌘K' : 'Ctrl K';
}

const THEME_META: Record<ThemePreference, { label: string; nextHint: string }> = {
  system: { label: '外观：跟随系统', nextHint: '点击切换浅色模式' },
  light: { label: '外观：浅色模式', nextHint: '点击切换深色模式' },
  dark: { label: '外观：深色模式', nextHint: '点击切换跟随系统' },
};

/**
 * Fixed translucent top bar: native `<Link>` brand home link, centered Quick
 * Jump trigger pill (`⌘K` / `/`), Saved Videos & Watch History drawer triggers,
 * and 3-state (`system` -> `light` -> `dark`) theme cycler.
 */
export function AppHeader({
  onPrefetchSearch,
  onPrefetchSaved,
  onPrefetchHistory,
}: AppHeaderProps) {
  const location = useLocation();
  const theme = usePreferencesStore((state) => state.theme);
  const openOverlay = useOverlayStore((state) => state.open);

  const shortcutLabel = getSearchShortcutLabel();
  const themeMeta = THEME_META[theme];

  const handleCycleTheme = () => {
    applyThemePreference(getNextThemePreference(theme));
  };

  const handleBrandClick = () => {
    if (location.pathname === HOME_PATH) {
      resetSavedHomeScrollY();
      if (window.scrollY > 0) {
        scrollWindowTo(0, 'smooth');
      }
    }
  };

  return (
    <header className={styles.header}>
      <div className={styles.inner}>
        <div className={styles.leading}>
          <Link
            to={HOME_PATH}
            className={styles.brand}
            aria-label="返回观察四川首页"
            onClick={handleBrandClick}
          >
            <span className={styles.brandMark} aria-hidden="true">
              <Play size={15} fill="currentColor" strokeWidth={2.2} />
            </span>
            <span className={styles.brandTitle}>观察四川</span>
          </Link>
        </div>

        <div className={styles.searchSlot}>
          <button
            type="button"
            className={styles.searchTrigger}
            onClick={() => openOverlay('search')}
            onMouseEnter={onPrefetchSearch}
            onFocus={onPrefetchSearch}
            aria-label={`快速搜索（节目、视频或日期，快捷键 ${shortcutLabel}）`}
            aria-haspopup="dialog"
          >
            <Search size={16} className={styles.searchIcon} aria-hidden="true" />
            <span className={styles.searchPlaceholder}>搜索节目、视频或日期…</span>
            <kbd className={styles.shortcutHint} aria-hidden="true">
              {shortcutLabel}
            </kbd>
          </button>
        </div>

        <div className={styles.actions}>
          <IconButton
            size="lg"
            aria-label="我的收藏"
            title="我的收藏"
            onClick={() => openOverlay('saved')}
            onMouseEnter={onPrefetchSaved}
            onFocus={onPrefetchSaved}
          >
            <Bookmark size={18} aria-hidden="true" />
          </IconButton>

          <IconButton
            size="lg"
            aria-label="观看历史"
            title="观看历史"
            onClick={() => openOverlay('history')}
            onMouseEnter={onPrefetchHistory}
            onFocus={onPrefetchHistory}
          >
            <History size={18} aria-hidden="true" />
          </IconButton>

          <IconButton
            size="lg"
            aria-label={`${themeMeta.label}，${themeMeta.nextHint}`}
            title={`${themeMeta.label}（${themeMeta.nextHint}）`}
            onClick={handleCycleTheme}
          >
            {theme === 'system' ? (
              <Monitor size={18} aria-hidden="true" />
            ) : theme === 'dark' ? (
              <Sun size={18} aria-hidden="true" />
            ) : (
              <Moon size={18} aria-hidden="true" />
            )}
          </IconButton>
        </div>
      </div>
    </header>
  );
}
