import type { RefObject } from 'react';

import { useShortcuts } from '@/lib/shortcuts';
import type { ShortcutBinding } from '@/lib/shortcuts';
import { useOverlayStore } from '@/stores/overlay-store';
import type { CinemaPlayerHandle } from './use-cinema-player';

const DEFAULT_SEEK_STEP_SECONDS = 10;
const DEFAULT_VOLUME_STEP = 0.1;

/**
 * Registers desktop playback keyboard shortcuts (`Space`, `←/→`, `↑/↓`, `M`, `F`)
 * scoped to the Watch page lifecycle. Automatically yields whenever a modal or
 * drawer overlay is open in `useOverlayStore`.
 */
export function useWatchShortcuts(playerRef: RefObject<CinemaPlayerHandle | null>): void {
  const isOverlayOpen = useOverlayStore((state) => state.activeOverlay !== null);

  const bindPlayerAction = (
    action: (player: CinemaPlayerHandle) => void,
    options?: Omit<ShortcutBinding, 'handler'>,
  ): ShortcutBinding => ({
    ...options,
    handler: (event) => {
      const player = playerRef.current;
      if (!player) {
        return;
      }

      event.preventDefault();
      action(player);
    },
  });

  const toggleMute = bindPlayerAction((player) => player.toggleMute());
  const toggleFullscreen = bindPlayerAction((player) => player.toggleFullscreen());

  useShortcuts(
    {
      Space: bindPlayerAction((player) => player.togglePlay(), { ignoreInteractiveSpace: true }),
      ArrowLeft: bindPlayerAction((player) => player.seekBy(-DEFAULT_SEEK_STEP_SECONDS)),
      ArrowRight: bindPlayerAction((player) => player.seekBy(DEFAULT_SEEK_STEP_SECONDS)),
      ArrowUp: bindPlayerAction((player) => player.adjustVolume(DEFAULT_VOLUME_STEP)),
      ArrowDown: bindPlayerAction((player) => player.adjustVolume(-DEFAULT_VOLUME_STEP)),
      m: toggleMute,
      M: toggleMute,
      f: toggleFullscreen,
      F: toggleFullscreen,
    },
    !isOverlayOpen,
  );
}
