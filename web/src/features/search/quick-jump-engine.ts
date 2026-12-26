import type { Programme, ProgrammeContent } from '@sctv/core';

import { buildWatchPath } from '@/app/routes';
import { getWatchProgressSummary } from '@/features/library/watch-progress';
import { formatPublishTime } from '@/lib/format-time';
import { orderProgrammesWithPins } from '@/lib/programme-utils';
import type { SavedVideoEntry } from '@/stores/bookmarks-store';
import type { WatchHistoryEntry } from '@/stores/history-store';
import type { ActiveWatchContext } from '@/stores/watch-context-store';
import { scoreTextMatch } from './pinyin-match';
import { parseSearchQuery } from './query-parser';

const MAX_DEFAULT_PROGRAMMES = 6;
const MAX_DEFAULT_SAVED = 3;
const MAX_DEFAULT_HISTORY = 3;
const MAX_DATE_JUMP_ITEMS = 4;
const MAX_CURRENT_CLIPS = 6;
const MAX_PROGRAMME_MATCHES = 6;
const MAX_PROGRAMME_WITH_DATE_MATCHES = 4;
const MAX_SAVED_MATCHES = 4;
const MAX_HISTORY_MATCHES = 4;

export type QuickJumpItemKind = 'date-jump' | 'current-clip' | 'programme' | 'saved' | 'history';

/**
 * Display-ready selectable row rendered inside a {@link QuickJumpGroup}.
 * Carries its canonical destination route `to` directly for navigation.
 */
export interface QuickJumpItem {
  id: string;
  kind: QuickJumpItemKind;
  title: string;
  subtitle?: string | undefined;
  coverUrl?: string | null | undefined;
  badge?: string | undefined;
  badgeTone?: 'accent' | 'neutral' | 'muted' | undefined;
  disabled: boolean;
  to: string;
}

export interface QuickJumpGroup {
  id: 'date-jump' | 'current-clips' | 'programmes' | 'saved' | 'history';
  label: string;
  items: QuickJumpItem[];
}

export interface QuickJumpEngineInput {
  query: string;
  programmes: readonly Programme[];
  pinnedIds: readonly string[];
  savedVideos: readonly SavedVideoEntry[];
  historyEntries: readonly WatchHistoryEntry[];
  watchContext: ActiveWatchContext | null;
  referenceDate?: Date | undefined;
}

function scoreAndRankProgrammes(
  keyword: string,
  programmes: readonly Programme[],
  pinnedSet: ReadonlySet<string>,
  limit: number,
  scoreName: (name: string) => number = (name) => scoreTextMatch(keyword, name),
): Programme[] {
  const scored: Array<{ programme: Programme; score: number; order: number }> = [];

  for (let i = 0; i < programmes.length; i += 1) {
    const programme = programmes[i];
    if (!programme) {
      continue;
    }

    const baseScore = scoreName(programme.name);
    if (baseScore === 0) {
      continue;
    }

    const pinnedBonus = pinnedSet.has(programme.id) ? 5 : 0;
    scored.push({ programme, score: baseScore + pinnedBonus, order: i });
  }

  return scored
    .toSorted((a, b) => b.score - a.score || a.order - b.order)
    .slice(0, limit)
    .map((entry) => entry.programme);
}

function toProgrammeItem(
  programme: Programme,
  pinnedSet: ReadonlySet<string>,
  activeProgrammeId: string | null,
): QuickJumpItem {
  const isCurrent = activeProgrammeId === programme.id;
  const isPinned = pinnedSet.has(programme.id);

  let badge: string | undefined;
  let badgeTone: QuickJumpItem['badgeTone'];

  if (isCurrent) {
    badge = '当前节目';
    badgeTone = 'accent';
  } else if (isPinned) {
    badge = '置顶';
    badgeTone = 'accent';
  }

  return {
    id: `programme:${programme.id}`,
    kind: 'programme',
    title: programme.name,
    coverUrl: programme.coverUrl,
    badge,
    badgeTone,
    disabled: false,
    to: buildWatchPath({ programmeId: programme.id }),
  };
}

function toSavedVideoItem(entry: SavedVideoEntry): QuickJumpItem {
  const subtitle = entry.date ? `${entry.programmeName} · ${entry.date}` : entry.programmeName;

  return {
    id: `saved:${entry.contentId}`,
    kind: 'saved',
    title: entry.title || entry.programmeName,
    subtitle,
    coverUrl: entry.coverUrl,
    badge: '已收藏',
    badgeTone: 'accent',
    disabled: false,
    to: buildWatchPath({
      programmeId: entry.programmeId,
      dateId: entry.dateId,
      videoId: entry.contentId,
    }),
  };
}

function toHistoryItem(entry: WatchHistoryEntry): QuickJumpItem {
  const progress = getWatchProgressSummary(entry);
  const subtitle = entry.date ? `${entry.programmeName} · ${entry.date}` : entry.programmeName;

  return {
    id: `history:${entry.contentId}`,
    kind: 'history',
    title: entry.title || entry.programmeName,
    subtitle,
    coverUrl: entry.coverUrl,
    badge: progress.badgeLabel ?? undefined,
    badgeTone: entry.completed ? 'neutral' : 'muted',
    disabled: false,
    to: buildWatchPath({
      programmeId: entry.programmeId,
      dateId: entry.dateId,
      videoId: entry.contentId,
    }),
  };
}

/**
 * Evaluates a Quick Jump query deterministically across:
 * 1. Date Jump intents (`YYYY-MM-DD`, `M月D日`, `今天/昨天/前天`)
 * 2. Active WatchPage edition clips
 * 3. Programmes (Chinese & pinyin)
 * 4. Saved Bookmarks
 * 5. Watch History
 */
export function buildQuickJumpGroups(input: QuickJumpEngineInput): QuickJumpGroup[] {
  const { query, programmes, pinnedIds, savedVideos, historyEntries, watchContext, referenceDate } =
    input;

  const pinnedSet = new Set(pinnedIds);
  const orderedProgrammes = orderProgrammesWithPins(programmes, pinnedSet);
  const parsed = parseSearchQuery(query, referenceDate);

  // Zero-query default view: top programmes, top saved bookmarks, and recent history.
  if (parsed.raw.length === 0) {
    const groups: QuickJumpGroup[] = [];
    const seenDefaultContentIds = new Set<string>();

    if (orderedProgrammes.length > 0) {
      groups.push({
        id: 'programmes',
        label: '节目',
        items: orderedProgrammes
          .slice(0, MAX_DEFAULT_PROGRAMMES)
          .map((programme) =>
            toProgrammeItem(programme, pinnedSet, watchContext?.programmeId ?? null),
          ),
      });
    }

    if (savedVideos.length > 0) {
      groups.push({
        id: 'saved',
        label: '我的收藏',
        items: savedVideos.slice(0, MAX_DEFAULT_SAVED).map((entry) => {
          seenDefaultContentIds.add(entry.contentId);
          return toSavedVideoItem(entry);
        }),
      });
    }

    const defaultHistory = historyEntries
      .filter((entry) => !seenDefaultContentIds.has(entry.contentId))
      .slice(0, MAX_DEFAULT_HISTORY);

    if (defaultHistory.length > 0) {
      groups.push({
        id: 'history',
        label: '最近观看',
        items: defaultHistory.map(toHistoryItem),
      });
    }

    return groups;
  }

  // Date-intent queries prioritize direct calendar jumps (anchored on active watch programme).
  if (parsed.dateIntent) {
    const { isoDate, label } = parsed.dateIntent;
    const groups: QuickJumpGroup[] = [];
    const targetProgrammes: Programme[] = [];
    const seenProgrammeIds = new Set<string>();

    if (parsed.keyword.length > 0) {
      const matched = scoreAndRankProgrammes(
        parsed.keyword,
        orderedProgrammes,
        pinnedSet,
        MAX_DATE_JUMP_ITEMS,
      );

      for (const programme of matched) {
        if (!seenProgrammeIds.has(programme.id)) {
          seenProgrammeIds.add(programme.id);
          targetProgrammes.push(programme);
        }
      }
    } else {
      if (watchContext) {
        const activeProgramme = programmes.find((item) => item.id === watchContext.programmeId);
        if (activeProgramme) {
          seenProgrammeIds.add(activeProgramme.id);
          targetProgrammes.push(activeProgramme);
        }
      }

      for (const programme of orderedProgrammes) {
        if (targetProgrammes.length >= MAX_DATE_JUMP_ITEMS) {
          break;
        }
        if (!seenProgrammeIds.has(programme.id)) {
          seenProgrammeIds.add(programme.id);
          targetProgrammes.push(programme);
        }
      }
    }

    if (targetProgrammes.length > 0) {
      groups.push({
        id: 'date-jump',
        label: '日期直达',
        items: targetProgrammes.map((programme) => {
          const isCurrent = watchContext?.programmeId === programme.id;

          return {
            id: `date-jump:${programme.id}:${isoDate}`,
            kind: 'date-jump',
            title: `${programme.name} · ${isoDate}`,
            subtitle: label !== isoDate ? label : undefined,
            badge: isCurrent ? '当前节目' : undefined,
            badgeTone: isCurrent ? 'accent' : undefined,
            disabled: false,
            to: buildWatchPath({
              programmeId: programme.id,
              date: isoDate,
            }),
          };
        }),
      });
    }

    if (parsed.keyword.length > 0) {
      const matchedProgrammes = scoreAndRankProgrammes(
        parsed.keyword,
        orderedProgrammes,
        pinnedSet,
        MAX_PROGRAMME_WITH_DATE_MATCHES,
      );

      if (matchedProgrammes.length > 0) {
        groups.push({
          id: 'programmes',
          label: '节目',
          items: matchedProgrammes.map((programme) =>
            toProgrammeItem(programme, pinnedSet, watchContext?.programmeId ?? null),
          ),
        });
      }
    }

    return groups;
  }

  // Keyword search across current edition clips, programmes, saved bookmarks, and history.
  const keyword = parsed.keyword;
  const groups: QuickJumpGroup[] = [];
  const seenContentIds = new Set<string>();

  const programmeNameScores = new Map<string, number>();
  const scoreProgrammeName = (programmeName: string): number => {
    const cached = programmeNameScores.get(programmeName);
    if (cached !== undefined) {
      return cached;
    }

    const score = scoreTextMatch(keyword, programmeName);
    programmeNameScores.set(programmeName, score);
    return score;
  };

  if (watchContext && watchContext.contents.length > 0) {
    const scoredClips: Array<{
      content: ProgrammeContent;
      score: number;
      order: number;
    }> = [];

    for (let i = 0; i < watchContext.contents.length; i += 1) {
      const content = watchContext.contents[i];
      if (!content) {
        continue;
      }

      const score = scoreTextMatch(keyword, content.title);
      if (score > 0) {
        scoredClips.push({ content, score, order: i });
      }
    }

    const topClips = scoredClips
      .toSorted(
        (a, b) =>
          Number(b.content.playable) - Number(a.content.playable) ||
          b.score - a.score ||
          a.order - b.order,
      )
      .slice(0, MAX_CURRENT_CLIPS);

    if (topClips.length > 0) {
      groups.push({
        id: 'current-clips',
        label: watchContext.broadcastDate ? `本期视频 · ${watchContext.broadcastDate}` : '本期视频',
        items: topClips.map(({ content }) => {
          seenContentIds.add(content.id);
          const isPlaying = watchContext.activeVideoId === content.id;
          const shortTime = formatPublishTime(content.pubTime, 'time');

          let badge: string | undefined;
          let badgeTone: QuickJumpItem['badgeTone'];

          if (!content.playable) {
            badge = '暂无视频';
            badgeTone = 'muted';
          } else if (isPlaying) {
            badge = '播放中';
            badgeTone = 'accent';
          }

          return {
            id: `current-clip:${content.id}`,
            kind: 'current-clip',
            title: content.title,
            subtitle: shortTime
              ? `${watchContext.programmeName} · ${shortTime}`
              : watchContext.programmeName,
            coverUrl: content.coverUrl,
            badge,
            badgeTone,
            disabled: !content.playable,
            to: buildWatchPath({
              programmeId: watchContext.programmeId,
              dateId: watchContext.dateId,
              videoId: content.id,
            }),
          };
        }),
      });
    }
  }

  const matchedProgrammes = scoreAndRankProgrammes(
    keyword,
    orderedProgrammes,
    pinnedSet,
    MAX_PROGRAMME_MATCHES,
    scoreProgrammeName,
  );

  if (matchedProgrammes.length > 0) {
    groups.push({
      id: 'programmes',
      label: '节目',
      items: matchedProgrammes.map((programme) =>
        toProgrammeItem(programme, pinnedSet, watchContext?.programmeId ?? null),
      ),
    });
  }

  const scoredSaved: Array<{
    entry: SavedVideoEntry;
    score: number;
    order: number;
  }> = [];

  for (let i = 0; i < savedVideos.length; i += 1) {
    const entry = savedVideos[i];
    if (!entry || seenContentIds.has(entry.contentId)) {
      continue;
    }

    const titleScore = scoreTextMatch(keyword, entry.title);
    const programmeScore = scoreProgrammeName(entry.programmeName);
    const bestScore = Math.max(titleScore, programmeScore > 0 ? programmeScore - 10 : 0);

    if (bestScore > 0) {
      scoredSaved.push({ entry, score: bestScore, order: i });
    }
  }

  const topSaved = scoredSaved
    .toSorted((a, b) => b.score - a.score || a.order - b.order)
    .slice(0, MAX_SAVED_MATCHES);

  if (topSaved.length > 0) {
    groups.push({
      id: 'saved',
      label: '我的收藏',
      items: topSaved.map(({ entry }) => {
        seenContentIds.add(entry.contentId);
        return toSavedVideoItem(entry);
      }),
    });
  }

  const scoredHistory: Array<{
    entry: WatchHistoryEntry;
    score: number;
    order: number;
  }> = [];

  for (let i = 0; i < historyEntries.length; i += 1) {
    const entry = historyEntries[i];
    if (!entry || seenContentIds.has(entry.contentId)) {
      continue;
    }

    const titleScore = scoreTextMatch(keyword, entry.title);
    const programmeScore = scoreProgrammeName(entry.programmeName);
    const bestScore = Math.max(titleScore, programmeScore > 0 ? programmeScore - 10 : 0);

    if (bestScore > 0) {
      scoredHistory.push({ entry, score: bestScore, order: i });
    }
  }

  const topHistory = scoredHistory
    .toSorted((a, b) => b.score - a.score || a.order - b.order)
    .slice(0, MAX_HISTORY_MATCHES);

  if (topHistory.length > 0) {
    groups.push({
      id: 'history',
      label: '观看历史',
      items: topHistory.map(({ entry }) => {
        seenContentIds.add(entry.contentId);
        return toHistoryItem(entry);
      }),
    });
  }

  return groups;
}
