import { useQuery } from '@tanstack/react-query';

import { programmesQueryOptions } from '@/api/queries';
import { getErrorMessage } from '@/lib/error';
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
