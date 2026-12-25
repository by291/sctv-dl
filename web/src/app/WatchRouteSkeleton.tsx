import episodeStyles from '../features/contents/EpisodesSection.module.css';
import playerStyles from '../features/player/CinemaPlayer.module.css';
import { Skeleton } from '../ui/Skeleton.js';
import watchStyles from './WatchView.module.css';

const SKELETON_EPISODE_ROWS = 6;

/**
 * Full two-column route fallback reusing the exact CSS modules of `WatchView`,
 * `CinemaPlayer`, and `EpisodesSection` so resolving the lazy `WatchView` chunk
 * produces zero size or position shift.
 */
export function WatchRouteSkeleton() {
  return (
    <main
      className={watchStyles.main}
      aria-label="正在加载观看页"
      role="status"
    >
      <div className={watchStyles.container}>
        <div className={watchStyles.contextBar} aria-hidden="true">
          <div className={watchStyles.titleGroup}>
            <Skeleton width={32} height={32} radius="circle" />
            <Skeleton width={148} height={22} radius="sm" />
          </div>

          <div className={watchStyles.channelActions}>
            <Skeleton width={76} height={32} radius="pill" />
            <Skeleton width={32} height={32} radius="circle" />
          </div>
        </div>

        <div className={watchStyles.stageRow} aria-hidden="true">
          <div className={watchStyles.playerColumn}>
            <div className={playerStyles.root}>
              <div className={playerStyles.stage} />

              <div className={playerStyles.toolbar}>
                <div className={playerStyles.titleBlock}>
                  <Skeleton width="62%" height={24} radius="sm" />
                  <Skeleton width={132} height={14} radius="sm" />
                </div>

                <div className={playerStyles.toolbarRow}>
                  <div className={playerStyles.primaryActions}>
                    <Skeleton width={96} height={34} radius="pill" />
                    <Skeleton width={92} height={34} radius="pill" />
                  </div>
                </div>
              </div>
            </div>
          </div>

          <aside className={watchStyles.podSlot}>
            <div className={watchStyles.episodePod}>
              <div className={watchStyles.podListWrap}>
                <div
                  className={`${episodeStyles.section} ${episodeStyles.sideSection}`}
                >
                  <div className={episodeStyles.header}>
                    <Skeleton width={96} height={20} radius="sm" />
                    <Skeleton width={82} height={30} radius="pill" />
                  </div>

                  <div className={episodeStyles.subHeader}>
                    <Skeleton width="100%" height={36} radius="sm" />
                  </div>

                  <div className={episodeStyles.sideListViewport}>
                    <div className={episodeStyles.sideList}>
                      {Array.from({ length: SKELETON_EPISODE_ROWS }, (_, idx) => (
                        <div key={idx} className={episodeStyles.skeletonSideRow}>
                          <Skeleton
                            aspectRatio="16/9"
                            radius="sm"
                            className={episodeStyles.skeletonSideThumb}
                          />
                          <div className={episodeStyles.skeletonMeta}>
                            <Skeleton width="90%" height={14} radius="sm" />
                            <Skeleton width="58%" height={12} radius="sm" />
                          </div>
                        </div>
                      ))}
                    </div>
                  </div>
                </div>
              </div>
            </div>
          </aside>
        </div>
      </div>
    </main>
  );
}
