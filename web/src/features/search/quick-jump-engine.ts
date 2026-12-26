import type { Programme, ProgrammeContent } from '@sctv/core';

import type { SavedVideoEntry } from '../../services/storage/saved-videos-store.js';
import type { WatchHistoryEntry } from '../../services/storage/watch-history-store.js';
import { formatPublishTime } from '../../shared/format-time.js';
import { orderProgrammesWithPins } from '../../shared/programme-utils.js';
import { getWatchProgressSummary } from '../history/watch-progress.js';
import { scoreTextMatch } from './pinyin-match.js';
import { parseSearchQuery } from './query-parser.js';

const MAX_DEFAULT_PROGRAMMES = 6;
const MAX_DEFAULT_SAVED = 3;
const MAX_DEFAULT_HISTORY = 3;
const MAX_DATE_JUMP_ITEMS = 4;
const MAX_CURRENT_CLIPS = 6;
const MAX_PROGRAMME_MATCHES = 6;
const MAX_PROGRAMME_WITH_DATE_MATCHES = 4;
const MAX_SAVED_MATCHES = 4;
const MAX_HISTORY_MATCHES = 4;
const MAX_CACHED_CLIP_MATCHES = 5;

/**
 * Active watch-page context supplied to {@link buildQuickJumpGroups} so search
 * results prioritize the currently open programme and broadcast edition clips.
 */
export interface ActiveWatchContext {
  programmeId: string;
  programmeName: string;
  dateId: string | null;
  broadcastDate: string | null;
  activeVideoId: string | null;
  contents: readonly ProgrammeContent[];
}

/**
 * Snapshot of a cached broadcast clip harvested from TanStack Query caches.
 */
export interface CachedSearchClip {
  programmeId: string;
  programmeName: string;
  dateId: string;
  broadcastDate: string | null;
  content: ProgrammeContent;
}

/**
 * Navigation action carried by a selectable Quick Jump result row.
 */
export type QuickJumpAction =
  | {
      type: 'open-programme';
      programme: Programme;
    }
  | {
      type: 'open-date';
      programmeId: string;
      isoDate: string;
    }
  | {
      type: 'play-clip';
      programmeId: string;
      dateId: string | null;
      videoId: string;
    }
  | {
      type: 'resume-history';
      entry: WatchHistoryEntry;
    };

/**
 * Visual category determining row layout and leading media in `QuickJumpDialog`.
 */
export type QuickJumpItemKind =
  | 'date-jump'
  | 'current-clip'
  | 'programme'
  | 'saved'
  | 'history'
  | 'cached-clip';

/**
 * Display-ready selectable row rendered inside a {@link QuickJumpGroup}.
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
  action: QuickJumpAction;
}

/**
 * Named section of Quick Jump search results.
 */
export interface QuickJumpGroup {
  id:
    | 'date-jump'
    | 'current-clips'
    | 'programmes'
    | 'saved'
    | 'history'
    | 'cached-clips';
  label: string;
  items: QuickJumpItem[];
}

/**
 * Inputs evaluated by {@link buildQuickJumpGroups}.
 */
export interface QuickJumpEngineInput {
  query: string;
  programmes: readonly Programme[];
  pinnedIds: readonly string[];
  savedVideos?: readonly SavedVideoEntry[] | undefined;
  historyEntries: readonly WatchHistoryEntry[];
  cachedClips: readonly CachedSearchClip[];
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

    // Add a small pinned tie-breaker without overriding stronger exact/prefix matches.
    const pinnedBonus = pinnedSet.has(programme.id) ? 5 : 0;
    scored.push({ programme, score: baseScore + pinnedBonus, order: i });
  }

  scored.sort((a, b) => b.score - a.score || a.order - b.order);
  return scored.slice(0, limit).map((entry) => entry.programme);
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
    action: { type: 'open-programme', programme },
  };
}

function toSavedVideoItem(entry: SavedVideoEntry): QuickJumpItem {
  const subtitleParts = [entry.programmeName];
  if (entry.date) {
    subtitleParts.push(entry.date);
  }

  return {
    id: `saved:${entry.contentId}`,
    kind: 'saved',
    title: entry.title || entry.programmeName,
    subtitle: subtitleParts.join(' · '),
    coverUrl: entry.coverUrl,
    badge: '已收藏',
    badgeTone: 'accent',
    disabled: false,
    action: {
      type: 'play-clip',
      programmeId: entry.programmeId,
      dateId: entry.dateId,
      videoId: entry.contentId,
    },
  };
}

function toHistoryItem(entry: WatchHistoryEntry): QuickJumpItem {
  const progress = getWatchProgressSummary(entry);
  const subtitleParts = [entry.programmeName];
  if (entry.date) {
    subtitleParts.push(entry.date);
  }

  return {
    id: `history:${entry.contentId}`,
    kind: 'history',
    title: entry.title || entry.programmeName,
    subtitle: subtitleParts.join(' · '),
    coverUrl: entry.coverUrl,
    badge: progress.badgeLabel ?? undefined,
    badgeTone: entry.completed ? 'neutral' : 'muted',
    disabled: false,
    action: { type: 'resume-history', entry },
  };
}

/**
 * Evaluates a Quick Jump query across date intents, active watch-edition clips,
 * programmes (Chinese/pinyin), watch history, and cached broadcast clips.
 */
export function buildQuickJumpGroups(
  input: QuickJumpEngineInput,
): QuickJumpGroup[] {
  const {
    query,
    programmes,
    pinnedIds,
    savedVideos = [],
    historyEntries,
    cachedClips,
    watchContext,
    referenceDate,
  } = input;

  const pinnedSet = new Set(pinnedIds);
  const orderedProgrammes = orderProgrammesWithPins(programmes, pinnedSet);
  const parsed = parseSearchQuery(query, referenceDate);

  // Zero-query default view: pinned/top programmes, top 3 saved videos, and
  // up to 3 non-duplicate recent watch history entries.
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
            toProgrammeItem(
              programme,
              pinnedSet,
              watchContext?.programmeId ?? null,
            ),
          ),
      });
    }

    if (savedVideos.length > 0) {
      const topSaved = savedVideos.slice(0, MAX_DEFAULT_SAVED);
      groups.push({
        id: 'saved',
        label: '我的收藏',
        items: topSaved.map((entry) => {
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

  // Date-intent queries prioritize direct calendar jumps (with optional programme filtering).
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
      // Pure date query: anchor on the active WatchView programme first if present.
      if (watchContext) {
        const activeProgramme = programmes.find(
          (item) => item.id === watchContext.programmeId,
        );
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
            action: {
              type: 'open-date',
              programmeId: programme.id,
              isoDate,
            },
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
            toProgrammeItem(
              programme,
              pinnedSet,
              watchContext?.programmeId ?? null,
            ),
          ),
        });
      }
    }

    return groups;
  }

  // Keyword-only search across current edition clips, programmes, history, and cached clips.
  const keyword = parsed.keyword;
  const groups: QuickJumpGroup[] = [];
  const seenContentIds = new Set<string>();

  // Memoize programme-name scores per search call so up to 500 saved videos
  // and 100 history entries sharing the same handful of programmes never
  // re-score identical `programmeName` strings hundreds of times per keystroke.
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

    // Keep playable clips ahead of unavailable entries so dead sources never
    // steal top slots or initial keyboard focus.
    scoredClips.sort(
      (a, b) =>
        Number(b.content.playable) - Number(a.content.playable) ||
        b.score - a.score ||
        a.order - b.order,
    );

    const topClips = scoredClips.slice(0, MAX_CURRENT_CLIPS);
    if (topClips.length > 0) {
      groups.push({
        id: 'current-clips',
        label: watchContext.broadcastDate
          ? `本期视频 · ${watchContext.broadcastDate}`
          : '本期视频',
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
            action: {
              type: 'play-clip',
              programmeId: watchContext.programmeId,
              dateId: watchContext.dateId,
              videoId: content.id,
            },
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
        toProgrammeItem(
          programme,
          pinnedSet,
          watchContext?.programmeId ?? null,
        ),
      ),
    });
  }

  // Match explicitly bookmarked videos before watch history and cached clips,
  // recording matched `contentId`s so downstream sections stay deduplicated.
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
    const bestScore = Math.max(
      titleScore,
      programmeScore > 0 ? programmeScore - 10 : 0,
    );

    if (bestScore > 0) {
      scoredSaved.push({ entry, score: bestScore, order: i });
    }
  }

  scoredSaved.sort((a, b) => b.score - a.score || a.order - b.order);
  const topSaved = scoredSaved.slice(0, MAX_SAVED_MATCHES);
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

  scoredHistory.sort((a, b) => b.score - a.score || a.order - b.order);
  const topHistory = scoredHistory.slice(0, MAX_HISTORY_MATCHES);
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

  const scoredCached: Array<{
    clip: CachedSearchClip;
    score: number;
    order: number;
  }> = [];

  for (let i = 0; i < cachedClips.length; i += 1) {
    const clip = cachedClips[i];
    if (!clip || seenContentIds.has(clip.content.id)) {
      continue;
    }

    const score = scoreTextMatch(keyword, clip.content.title);
    if (score > 0) {
      scoredCached.push({ clip, score, order: i });
    }
  }

  scoredCached.sort(
    (a, b) =>
      Number(b.clip.content.playable) - Number(a.clip.content.playable) ||
      b.score - a.score ||
      a.order - b.order,
  );
  const topCached: CachedSearchClip[] = [];
  for (const candidate of scoredCached) {
    if (topCached.length >= MAX_CACHED_CLIP_MATCHES) {
      break;
    }
    if (seenContentIds.has(candidate.clip.content.id)) {
      continue;
    }
    seenContentIds.add(candidate.clip.content.id);
    topCached.push(candidate.clip);
  }

  if (topCached.length > 0) {
    groups.push({
      id: 'cached-clips',
      label: '最新播出',
      items: topCached.map((clip) => {
        const subtitleParts = [clip.programmeName];
        if (clip.broadcastDate) {
          subtitleParts.push(clip.broadcastDate);
        }

        return {
          id: `cached-clip:${clip.programmeId}:${clip.dateId}:${clip.content.id}`,
          kind: 'cached-clip',
          title: clip.content.title,
          subtitle: subtitleParts.join(' · '),
          coverUrl: clip.content.coverUrl,
          badge: clip.content.playable ? undefined : '暂无视频',
          badgeTone: clip.content.playable ? undefined : 'muted',
          disabled: !clip.content.playable,
          action: {
            type: 'play-clip',
            programmeId: clip.programmeId,
            dateId: clip.dateId,
            videoId: clip.content.id,
          },
        };
      }),
    });
  }

  return groups;
}
