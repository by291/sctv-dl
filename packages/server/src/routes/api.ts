import { Hono } from 'hono';
import type { Context } from 'hono';
import { z } from 'zod';

import {
  ProgrammeFailure,
  findLatestBroadcastDate,
  selectLatestBroadcastDates,
  toApiErrorPayload,
} from '@sctv/core';
import type { BroadcastDate, Programme, ProgrammeContent, SpotlightSlide } from '@sctv/core';

import { AppCache } from '../cache/app-cache.js';
import type { UpstreamProgrammeClient } from '../upstream/programme-client.js';
import { ENTITY_ID_PATTERN } from '../upstream/validators.js';
import { zodValidator } from './validation.js';

const DEFAULT_CACHE_MAX_ENTRIES = 512;
const PROGRAMMES_TTL_MS = 5 * 60 * 1000;
const DATES_TTL_MS = 2 * 60 * 1000;
const CONTENTS_TTL_MS = 1 * 60 * 1000;
const MAX_SPOTLIGHT_SLIDES = 4;
const MAX_SPOTLIGHT_SIDE_CLIPS = 3;

const API_CACHE_CONTROL_PUBLIC = 'public, max-age=60';
const API_CACHE_CONTROL_NO_STORE = 'no-store';
const POSITIVE_INTEGER_PATTERN = /^[1-9]\d*$/;

const entityIdSchema = z.string().regex(ENTITY_ID_PATTERN);

const programmeParamSchema = z.object({
  programmeId: entityIdSchema,
});

const contentsParamSchema = z.object({
  programmeId: entityIdSchema,
  dateId: entityIdSchema,
});

const refreshQuerySchema = z.object({
  refresh: z.string().optional(),
});

const datesQuerySchema = z.object({
  refresh: z.string().optional(),
  limit: z
    .string()
    .refine((value) => {
      if (!POSITIVE_INTEGER_PATTERN.test(value)) {
        return false;
      }

      const parsed = Number(value);
      return Number.isSafeInteger(parsed) && parsed > 0;
    })
    .optional(),
});

const spotlightQuerySchema = z.object({
  refresh: z.string().optional(),
  pinnedIds: z
    .string()
    .refine((raw) =>
      raw
        .split(',')
        .map((token) => token.trim())
        .filter((token) => token.length > 0)
        .every((id) => ENTITY_ID_PATTERN.test(id)),
    )
    .optional(),
});

/**
 * Dependencies injected into {@link createApiRoutes}.
 */
export interface ApiRoutesDependencies {
  client: UpstreamProgrammeClient;
  cache?: AppCache | undefined;
}

function setApiCacheControl(c: Context, bypass: boolean): void {
  c.header('Cache-Control', bypass ? API_CACHE_CONTROL_NO_STORE : API_CACHE_CONTROL_PUBLIC);
}

/**
 * Selects up to 4 target programmes for the Home spotlight carousel:
 * requested valid `pinnedIds` present in the catalogue come first in order,
 * always topped up from remaining catalogue programmes so Home can fetch
 * `/programmes` and `/spotlight` in parallel without waterfalls.
 */
function selectSpotlightProgrammes(
  programmes: readonly Programme[],
  pinnedIds: readonly string[],
): Programme[] {
  const byId = new Map(programmes.map((item) => [item.id, item]));
  const selected: Programme[] = [];
  const seen = new Set<string>();

  for (const id of pinnedIds) {
    const match = byId.get(id);

    if (match && !seen.has(match.id)) {
      seen.add(match.id);
      selected.push(match);
    }

    if (selected.length >= MAX_SPOTLIGHT_SLIDES) {
      return selected;
    }
  }

  for (const programme of programmes) {
    if (!seen.has(programme.id)) {
      seen.add(programme.id);
      selected.push(programme);
    }

    if (selected.length >= MAX_SPOTLIGHT_SLIDES) {
      break;
    }
  }

  return selected;
}

/**
 * Picks the visual lead clip (preferring the first playable clip with cover
 * artwork) and up to 3 trailing playable side clips for a spotlight slide.
 */
function pickSpotlightClips(contents: readonly ProgrammeContent[]): {
  lead: ProgrammeContent;
  sideClips: ProgrammeContent[];
} | null {
  const playable = contents.filter((item) => item.playable && item.videoUrl);

  if (playable.length === 0) {
    return null;
  }

  const lead = playable.find((item) => Boolean(item.coverUrl)) ?? playable[0]!;
  const sideClips = playable
    .filter((item) => item.id !== lead.id)
    .slice(0, MAX_SPOTLIGHT_SIDE_CLIPS);

  return { lead, sideClips };
}

/**
 * Creates the metadata API router mounted under `/api`.
 *
 * Shared cache loaders deliberately omit per-request `AbortSignal` so one
 * disconnecting client cannot abort a singleflight request coalesced for other
 * concurrent callers; upstream requests remain bounded by the client timeout.
 */
export function createApiRoutes(deps: ApiRoutesDependencies) {
  const { client } = deps;
  const cache = deps.cache ?? new AppCache({ maxEntries: DEFAULT_CACHE_MAX_ENTRIES });

  const loadProgrammes = (bypass: boolean) =>
    cache.getOrLoad<Programme[]>('programmes', PROGRAMMES_TTL_MS, () => client.programmes(), {
      bypass,
    });

  const loadDates = (programmeId: string, bypass: boolean) =>
    cache.getOrLoad<BroadcastDate[]>(
      `dates:${programmeId}`,
      DATES_TTL_MS,
      () => client.dates(programmeId),
      { bypass },
    );

  const loadContents = (programmeId: string, dateId: string, bypass: boolean) =>
    cache.getOrLoad<ProgrammeContent[]>(
      `contents:${programmeId}:${dateId}`,
      CONTENTS_TTL_MS,
      () => client.contents(programmeId, dateId),
      { bypass },
    );

  const app = new Hono()
    .get('/health', (c) => c.json({ status: 'ok' as const }, 200))

    .get(
      '/v1/programmes',
      zodValidator('query', refreshQuerySchema, '无效的查询参数'),
      async (c) => {
        const bypass = c.req.valid('query').refresh === '1';
        const data = await loadProgrammes(bypass);

        setApiCacheControl(c, bypass);
        return c.json({ data }, 200);
      },
    )

    .get(
      '/v1/spotlight',
      zodValidator('query', spotlightQuerySchema, '无效的精选节目参数'),
      async (c) => {
        const query = c.req.valid('query');
        const bypass = query.refresh === '1';
        const pinnedIds = query.pinnedIds
          ? Array.from(
              new Set(
                query.pinnedIds
                  .split(',')
                  .map((token) => token.trim())
                  .filter((token) => token.length > 0),
              ),
            ).slice(0, MAX_SPOTLIGHT_SLIDES)
          : [];

        const programmes = await loadProgrammes(bypass);
        const targets = selectSpotlightProgrammes(programmes, pinnedIds);

        // Assemble slides concurrently through the shared singleflight cache;
        // a single failing or empty programme is omitted rather than failing the carousel.
        const settled = await Promise.allSettled(
          targets.map(async (programme): Promise<SpotlightSlide | null> => {
            const dates = await loadDates(programme.id, bypass);
            const latest = findLatestBroadcastDate(dates);

            if (!latest) {
              return null;
            }

            const contents = await loadContents(programme.id, latest.id, bypass);
            const picked = pickSpotlightClips(contents);

            if (!picked) {
              return null;
            }

            return {
              programme,
              dateId: latest.id,
              broadcastDate: latest.date,
              totalCount: contents.length,
              lead: picked.lead,
              sideClips: picked.sideClips,
            };
          }),
        );

        const data: SpotlightSlide[] = [];

        for (const outcome of settled) {
          if (outcome.status === 'fulfilled' && outcome.value !== null) {
            data.push(outcome.value);
          }
        }

        setApiCacheControl(c, bypass);
        return c.json({ data }, 200);
      },
    )

    .get(
      '/v1/programmes/:programmeId/dates',
      zodValidator('param', programmeParamSchema, '无效的节目标识符'),
      zodValidator('query', datesQuerySchema, '无效的条数限制参数'),
      async (c) => {
        const { programmeId } = c.req.valid('param');
        const { refresh, limit: rawLimit } = c.req.valid('query');
        const bypass = refresh === '1';
        const limit = rawLimit !== undefined ? Number(rawLimit) : undefined;

        const fullDates = await loadDates(programmeId, bypass);

        // Project from the shared full-archive cache entry so `?limit=N` warms
        // the cache for subsequent WatchPage navigation while shrinking payload size.
        const data = limit !== undefined ? selectLatestBroadcastDates(fullDates, limit) : fullDates;

        setApiCacheControl(c, bypass);
        return c.json({ data }, 200);
      },
    )

    .get(
      '/v1/programmes/:programmeId/dates/:dateId/contents',
      zodValidator('param', contentsParamSchema, '无效的节目标识符'),
      zodValidator('query', refreshQuerySchema, '无效的查询参数'),
      async (c) => {
        const { programmeId, dateId } = c.req.valid('param');
        const bypass = c.req.valid('query').refresh === '1';

        const data = await loadContents(programmeId, dateId, bypass);

        setApiCacheControl(c, bypass);
        return c.json({ data }, 200);
      },
    )

    .all('*', (c) => c.json(toApiErrorPayload(new ProgrammeFailure('http', '接口不存在')), 404));

  return app;
}

/**
 * Type-only Hono RPC contract consumed by `@sctv/web` via `hc<ApiAppType>`.
 */
export type ApiAppType = ReturnType<typeof createApiRoutes>;
