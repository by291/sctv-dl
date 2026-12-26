import { Skeleton } from '@/ui/Skeleton';
import styles from './WatchPage.module.css';

const SKELETON_EPISODE_ROWS = 6;

/**
 * Self-contained two-column Watch route fallback matching `WatchPage`'s exact
 * grid proportions without coupling to private child CSS modules.
 */
export function WatchPageSkeleton() {
  return (
    <main className={styles.main} aria-label="正在加载观看页" role="status">
      <div className={styles.container}>
        <div className={styles.contextBar} aria-hidden="true">
          <div className={styles.titleGroup}>
            <Skeleton width={32} height={32} radius="circle" />
            <Skeleton width={148} height={22} radius="sm" />
          </div>

          <div className={styles.channelActions}>
            <Skeleton width={76} height={32} radius="pill" />
            <Skeleton width={32} height={32} radius="circle" />
          </div>
        </div>

        <div className={styles.stageRow} aria-hidden="true">
          <div className={styles.playerColumn}>
            <div className={styles.skeletonPlayerWrap}>
              <div className={styles.skeletonStage} />

              <div className={styles.skeletonToolbar}>
                <div className={styles.skeletonTitleBlock}>
                  <Skeleton width="62%" height={24} radius="sm" />
                  <Skeleton width={132} height={14} radius="sm" />
                </div>

                <div className={styles.skeletonActions}>
                  <Skeleton width={96} height={34} radius="pill" />
                  <Skeleton width={92} height={34} radius="pill" />
                </div>
              </div>
            </div>
          </div>

          <aside className={styles.podSlot}>
            <div className={styles.episodePod}>
              <div className={styles.skeletonPodHeader}>
                <Skeleton width={96} height={20} radius="sm" />
                <Skeleton width={82} height={30} radius="pill" />
              </div>

              <Skeleton width="100%" height={36} radius="sm" />

              <div className={styles.skeletonPodRows}>
                {Array.from({ length: SKELETON_EPISODE_ROWS }, (_, idx) => (
                  <div key={idx} className={styles.skeletonPodRow}>
                    <Skeleton width={120} aspectRatio="16/9" radius="sm" />
                    <div className={styles.skeletonPodRowMeta}>
                      <Skeleton width="90%" height={14} radius="sm" />
                      <Skeleton width="58%" height={12} radius="sm" />
                    </div>
                  </div>
                ))}
              </div>
            </div>
          </aside>
        </div>
      </div>
    </main>
  );
}
