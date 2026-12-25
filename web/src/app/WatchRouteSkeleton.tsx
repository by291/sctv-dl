import { Skeleton } from '../ui/Skeleton.js';
import watchStyles from './WatchView.module.css';

const SKELETON_EPISODE_ROWS = 5;

/**
 * Full two-column route fallback mirroring `WatchView`'s exact container width,
 * 16:9 player stage, elevated info card, and equal-height right playlist pod
 * so resolving the lazy `WatchView` chunk causes zero layout flash.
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
            <Skeleton width={160} height={22} radius="sm" />
          </div>

          <div className={watchStyles.channelActions}>
            <Skeleton width={76} height={32} radius="pill" />
            <Skeleton width={32} height={32} radius="circle" />
          </div>
        </div>

        <div className={watchStyles.stageRow} aria-hidden="true">
          <div
            className={watchStyles.playerColumn}
            style={{
              display: 'flex',
              flexDirection: 'column',
              gap: 'var(--space-4)',
            }}
          >
            <div
              style={{
                width: '100%',
                aspectRatio: '16 / 9',
                maxHeight: 'max(420px, calc(100dvh - 220px))',
                borderRadius: 'var(--radius-lg)',
                overflow: 'hidden',
              }}
            >
              <Skeleton width="100%" height="100%" radius="lg" />
            </div>

            <div
              style={{
                display: 'flex',
                flexDirection: 'column',
                gap: 'var(--space-3)',
                padding: 'var(--space-4) var(--space-5)',
                borderRadius: 'var(--radius-lg)',
                backgroundColor: 'var(--bg-surface)',
                border: '1px solid var(--border-subtle)',
              }}
            >
              <Skeleton width="58%" height={22} radius="sm" />
              <Skeleton width={140} height={14} radius="sm" />
              <div style={{ display: 'flex', gap: 'var(--space-2)' }}>
                <Skeleton width={96} height={34} radius="pill" />
                <Skeleton width={92} height={34} radius="pill" />
              </div>
            </div>
          </div>

          <aside className={watchStyles.podSlot}>
            <div
              className={watchStyles.episodePod}
              style={{ gap: 'var(--space-3)', overflow: 'hidden' }}
            >
              <div
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  height: 32,
                }}
              >
                <Skeleton width={96} height={20} radius="sm" />
                <Skeleton width={82} height={30} radius="pill" />
              </div>

              <Skeleton width="100%" height={36} radius="sm" />

              <div
                style={{
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 'var(--space-2)',
                  marginTop: 4,
                }}
              >
                {Array.from({ length: SKELETON_EPISODE_ROWS }, (_, idx) => (
                  <div
                    key={idx}
                    style={{
                      display: 'flex',
                      alignItems: 'flex-start',
                      gap: 'var(--space-3)',
                      padding: 6,
                    }}
                  >
                    <Skeleton width={120} aspectRatio="16 / 9" radius="sm" />
                    <div
                      style={{
                        display: 'flex',
                        flexDirection: 'column',
                        gap: 6,
                        flex: 1,
                        paddingTop: 2,
                      }}
                    >
                      <Skeleton width="92%" height={14} radius="sm" />
                      <Skeleton width="56%" height={12} radius="sm" />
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
