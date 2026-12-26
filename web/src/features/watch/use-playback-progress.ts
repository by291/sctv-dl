import type { ProgrammeContent } from '@sctv/core';
import { useCallback, useEffect, useRef } from 'react';

import { formatPlaybackTime } from '@/lib/format-time';
import { useHistoryStore } from '@/stores/history-store';
import { appToaster } from '@/ui/Toaster';
import type { CinemaPlayerInstance } from './artplayer-adapter';

const PROGRESS_SAVE_INTERVAL_MS = 4_000;
const MINIMUM_RESUME_SECONDS = 5;

export interface UsePlaybackProgressParams {
  programmeId: string;
  programmeName: string;
  dateId: string;
  broadcastDate: string | null;
  content: ProgrammeContent | null;
}

/**
 * Encapsulates watch-history persistence and one-shot playback resumption:
 * - Throttles periodic progress ticks to every 4 seconds
 * - Flushes immediately on pause, ended, or player teardown
 * - Seeks once on `loadedmetadata` when a non-completed resume position > 5s exists
 */
export function usePlaybackProgress({
  programmeId,
  programmeName,
  dateId,
  broadcastDate,
  content,
}: UsePlaybackProgressParams) {
  const lastSavedAtRef = useRef<number>(0);
  const lastPositionRef = useRef<{ time: number; duration: number }>({
    time: 0,
    duration: 0,
  });
  const hasResumedRef = useRef<boolean>(false);

  const metaRef = useRef({
    programmeId,
    programmeName,
    dateId,
    broadcastDate,
    content,
  });

  useEffect(() => {
    metaRef.current = {
      programmeId,
      programmeName,
      dateId,
      broadcastDate,
      content,
    };
  }, [programmeId, programmeName, dateId, broadcastDate, content]);

  const resetSession = useCallback(() => {
    hasResumedRef.current = false;
    lastSavedAtRef.current = 0;
    lastPositionRef.current = { time: 0, duration: 0 };
  }, []);

  const persistProgress = useCallback(
    (timeSeconds: number, durationSeconds: number, force: boolean) => {
      const snapshot = metaRef.current;
      const activeContent = snapshot.content;

      if (!activeContent || !snapshot.dateId) {
        return;
      }

      const safeTime = Number.isFinite(timeSeconds) ? Math.max(0, timeSeconds) : 0;
      const safeDuration = Number.isFinite(durationSeconds) ? Math.max(0, durationSeconds) : 0;

      if (safeTime <= 0 && safeDuration <= 0) {
        return;
      }

      const now = Date.now();
      if (!force && now - lastSavedAtRef.current < PROGRESS_SAVE_INTERVAL_MS) {
        return;
      }

      lastSavedAtRef.current = now;
      useHistoryStore.getState().record({
        programmeId: snapshot.programmeId,
        programmeName: snapshot.programmeName,
        dateId: snapshot.dateId,
        date: snapshot.broadcastDate ?? '',
        contentId: activeContent.id,
        title: activeContent.title,
        coverUrl: activeContent.coverUrl,
        positionSeconds: safeTime,
        durationSeconds: safeDuration,
      });
    },
    [],
  );

  const recordPosition = useCallback(
    (time: number, duration: number, force: boolean) => {
      lastPositionRef.current = { time, duration };
      persistProgress(time, duration, force);
    },
    [persistProgress],
  );

  const flushOnTeardown = useCallback(() => {
    if (lastPositionRef.current.time > 0) {
      persistProgress(lastPositionRef.current.time, lastPositionRef.current.duration, true);
    }
  }, [persistProgress]);

  const restoreResumePosition = useCallback((instance: CinemaPlayerInstance, contentId: string) => {
    const duration = instance.duration;
    lastPositionRef.current.duration = duration;

    if (hasResumedRef.current) {
      return;
    }
    hasResumedRef.current = true;

    const savedEntry = useHistoryStore
      .getState()
      .entries.find((entry) => entry.contentId === contentId);

    if (
      savedEntry &&
      savedEntry.positionSeconds > MINIMUM_RESUME_SECONDS &&
      !savedEntry.completed
    ) {
      const maxSeek = duration > 0 ? Math.max(0, duration - 1) : savedEntry.positionSeconds;
      const targetSeconds = Math.min(savedEntry.positionSeconds, maxSeek);
      instance.setCurrentTime(targetSeconds);
      lastPositionRef.current.time = targetSeconds;

      appToaster.create({
        type: 'info',
        title: `已恢复至 ${formatPlaybackTime(targetSeconds)}`,
      });
    }
  }, []);

  return {
    resetSession,
    recordPosition,
    flushOnTeardown,
    restoreResumePosition,
  };
}
