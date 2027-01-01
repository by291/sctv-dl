import { useQuery } from '@tanstack/react-query';
import { useLayoutEffect, useRef } from 'react';

import { programmesQueryOptions } from '@/api/queries';
import { getErrorMessage } from '@/lib/error';
import { getSavedHomeScrollY, scrollWindowTo, setSavedHomeScrollY } from '@/lib/scroll-memory';
import { ContinueWatching } from './ContinueWatching';
import styles from './HomePage.module.css';
import { ProgrammeGallery } from './ProgrammeGallery';
import { SpotlightCarousel } from './SpotlightCarousel';

/**
 * Home discovery page combining:
 * 1. Single-request `SpotlightCarousel` (fires in parallel with catalogue load)
 * 2. Frameless 4-column `ContinueWatching` shelf
 * 3. Frameless 5-column `ProgrammeGallery` poster wall with pin-to-top ordering
 */
export function HomePage() {
  const programmesQuery = useQuery(programmesQueryOptions());
  const programmes = programmesQuery.data ?? [];

  // Snapshot the saved Home scroll position on mount so navigating back from
  // WatchPage (via browser Back, Watch back button, or header brand link)
  // restores the user's browsing spot before paint.
  const pendingRestoreYRef = useRef<number>(getSavedHomeScrollY());

  useLayoutEffect(() => {
    const targetY = pendingRestoreYRef.current;
    if (targetY <= 0) {
      return;
    }

    scrollWindowTo(targetY, 'instant');

    // Keep the restore target until programme cards finish loading in case the
    // query cache expired while watching; otherwise clear immediately so later
    // background refetches never override user scrolling.
    if (!programmesQuery.isPending) {
      pendingRestoreYRef.current = 0;
    }
  }, [programmesQuery.isPending]);

  useLayoutEffect(() => {
    let active = true;

    const handleScroll = () => {
      if (!active || pendingRestoreYRef.current > 0) {
        return;
      }

      setSavedHomeScrollY(window.scrollY);
    };

    window.addEventListener('scroll', handleScroll, { passive: true });

    return () => {
      active = false;
      window.removeEventListener('scroll', handleScroll);
    };
  }, []);

  const errorMessage = programmesQuery.isError
    ? getErrorMessage(programmesQuery.error, '无法获取节目列表，请检查网络或服务状态后重试。')
    : null;

  return (
    <main className={styles.main}>
      <div className={styles.container}>
        {!errorMessage && <SpotlightCarousel />}

        <ContinueWatching />

        <ProgrammeGallery
          programmes={programmes}
          loading={programmesQuery.isPending}
          error={errorMessage}
          onRetry={() => void programmesQuery.refetch()}
        />
      </div>
    </main>
  );
}
