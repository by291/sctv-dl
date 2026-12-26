import { Hono } from 'hono';
import type { Context } from 'hono';

import {
  ProgrammeFailure,
  toApiErrorPayload,
  validateEntityId,
} from '@sctv/core';
import type { BroadcastDate } from '@sctv/core';

import { TtlSingleflightCache } from '../cache/ttl-cache.js';
import type { UpstreamProgrammeClient } from '../upstream/programme-client.js';

const DEFAULT_CACHE_MAX_ENTRIES = 512;
const PROGRAMMES_TTL_MS = 5 * 60 * 1000;
const DATES_TTL_MS = 2 * 60 * 1000;
const CONTENTS_TTL_MS = 1 * 60 * 1000;
const API_CACHE_CONTROL_PUBLIC = 'public, max-age=60';
const API_CACHE_CONTROL_NO_STORE = 'no-store';
const POSITIVE_INTEGER_PATTERN = /^[1-9]\d*$/;
const ISO_DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;

/**
 * Dependencies injected into {@link createApiRoutes}.
 */
export interface ApiRoutesDependencies {
  client: UpstreamProgrammeClient;
  cache?: TtlSingleflightCache<unknown>;
}

/**
 * Returns true when the caller explicitly requested a fresh upstream fetch (`?refresh=1`).
 */
function shouldBypassCache(c: Context): boolean {
  return c.req.query('refresh') === '1';
}

/**
 * Applies browser/proxy `Cache-Control` headers for successful `/api/v1/*` GET
 * responses while preventing forced `?refresh=1` responses from being stored.
 */
function setApiCacheControl(c: Context, bypass: boolean): void {
  c.header(
    'Cache-Control',
    bypass ? API_CACHE_CONTROL_NO_STORE : API_CACHE_CONTROL_PUBLIC,
  );
}

/**
 * Validates optional `?limit=<positive int>` query parameters used to project
 * large archive lists (such as the 3,400+ row broadcast date list).
 */
function parseOptionalLimitParam(
  c: Context,
): { ok: true; value: number | undefined } | { ok: false; response: Response } {
  const rawLimit = c.req.query('limit');
  if (rawLimit === undefined) {
    return { ok: true, value: undefined };
  }

  if (!POSITIVE_INTEGER_PATTERN.test(rawLimit)) {
    return {
      ok: false,
      response: c.json(
        toApiErrorPayload(
          new ProgrammeFailure('malformed', '无效的条数限制参数'),
        ),
        400,
      ),
    };
  }

  const parsed = Number(rawLimit);
  if (!Number.isSafeInteger(parsed) || parsed <= 0) {
    return {
      ok: false,
      response: c.json(
        toApiErrorPayload(
          new ProgrammeFailure('malformed', '无效的条数限制参数'),
        ),
        400,
      ),
    };
  }

  return { ok: true, value: parsed };
}

/**
 * Projects the newest `limit` broadcast dates from a cached full archive list
 * without mutating the cached array.
 *
 * Uses a zero-allocation O(N) pass for the common `?limit=1` spotlight case and
 * falls back to a stable descending ISO-date sort for larger limits.
 */
function selectLatestBroadcastDates(
  dates: readonly BroadcastDate[],
  limit: number,
): BroadcastDate[] {
  if (dates.length === 0) {
    return [];
  }

  if (limit === 1) {
    let bestValid: BroadcastDate | null = null;
    let firstFallback: BroadcastDate | null = null;

    for (const entry of dates) {
      if (!entry.id) {
        continue;
      }

      if (firstFallback === null) {
        firstFallback = entry;
      }

      if (
        ISO_DATE_PATTERN.test(entry.date) &&
        (bestValid === null || entry.date > bestValid.date)
      ) {
        bestValid = entry;
      }
    }

    const chosen = bestValid ?? firstFallback;
    return chosen ? [chosen] : [];
  }

  const sorted = [...dates].sort((a, b) => {
    const aValid = ISO_DATE_PATTERN.test(a.date);
    const bValid = ISO_DATE_PATTERN.test(b.date);

    if (aValid && bValid) {
      return b.date < a.date ? -1 : b.date > a.date ? 1 : 0;
    }

    if (aValid !== bValid) {
      return aValid ? -1 : 1;
    }

    return 0;
  });

  return sorted.slice(0, limit);
}

/**
 * Validates a route parameter as a safe entity ID, returning `null` after
 * writing a `400` {@link ApiErrorPayload} response if validation fails.
 */
function validateRouteParamOrRespond(
  c: Context,
  rawValue: string,
): { ok: true; value: string } | { ok: false; response: Response } {
  try {
    return { ok: true, value: validateEntityId(rawValue) };
  } catch (error) {
    const failure =
      error instanceof ProgrammeFailure
        ? error
        : new ProgrammeFailure('malformed', '无效的节目标识符');

    return { ok: false, response: c.json(toApiErrorPayload(failure), 400) };
  }
}

/**
 * Maps upstream failures to HTTP status codes (`timeout` -> `504`, all other
 * upstream failures -> `502`). Invalid route parameters are handled earlier
 * as `400` so client mistakes and upstream corruption stay distinguishable.
 */
function respondUpstreamError(c: Context, error: unknown): Response {
  const failure =
    error instanceof ProgrammeFailure
      ? error
      : new ProgrammeFailure('network', '上游服务暂时不可用');
  const status = failure.kind === 'timeout' ? 504 : 502;

  return c.json(toApiErrorPayload(failure), status);
}

/**
 * Creates the metadata API router mounted under `/api`.
 *
 * Shared cache loaders deliberately omit per-request `AbortSignal` so one
 * disconnecting client cannot abort a singleflight request coalesced for other
 * concurrent callers; upstream requests remain bounded by the client timeout.
 */
export function createApiRoutes(deps: ApiRoutesDependencies): Hono {
  const app = new Hono();
  const { client } = deps;
  const cache =
    deps.cache ??
    new TtlSingleflightCache<unknown>({ maxEntries: DEFAULT_CACHE_MAX_ENTRIES });

  app.get('/health', (c) => {
    return c.json({ status: 'ok' }, 200);
  });

  app.get('/v1/programmes', async (c) => {
    const bypass = shouldBypassCache(c);

    try {
      const data = await cache.getOrLoad(
        'programmes',
        PROGRAMMES_TTL_MS,
        () => client.programmes(),
        { bypass },
      );
      setApiCacheControl(c, bypass);
      return c.json({ data }, 200);
    } catch (error) {
      return respondUpstreamError(c, error);
    }
  });

  app.get('/v1/programmes/:programmeId/dates', async (c) => {
    const programmeIdResult = validateRouteParamOrRespond(
      c,
      c.req.param('programmeId'),
    );

    if (!programmeIdResult.ok) {
      return programmeIdResult.response;
    }

    const limitResult = parseOptionalLimitParam(c);

    if (!limitResult.ok) {
      return limitResult.response;
    }

    const programmeId = programmeIdResult.value;
    const limit = limitResult.value;
    const bypass = shouldBypassCache(c);

    try {
      const fullDates = (await cache.getOrLoad(
        `dates:${programmeId}`,
        DATES_TTL_MS,
        () => client.dates(programmeId),
        { bypass },
      )) as BroadcastDate[];

      // Project from the shared full-archive cache entry so `?limit=1` warms
      // the cache for subsequent WatchView navigation while shrinking payload
      // size from ~160 KB down to ~200 bytes.
      const data =
        limit !== undefined
          ? selectLatestBroadcastDates(fullDates, limit)
          : fullDates;

      setApiCacheControl(c, bypass);
      return c.json({ data }, 200);
    } catch (error) {
      return respondUpstreamError(c, error);
    }
  });

  app.get('/v1/programmes/:programmeId/dates/:dateId/contents', async (c) => {
    const programmeIdResult = validateRouteParamOrRespond(
      c,
      c.req.param('programmeId'),
    );

    if (!programmeIdResult.ok) {
      return programmeIdResult.response;
    }

    const dateIdResult = validateRouteParamOrRespond(c, c.req.param('dateId'));

    if (!dateIdResult.ok) {
      return dateIdResult.response;
    }

    const programmeId = programmeIdResult.value;
    const dateId = dateIdResult.value;
    const bypass = shouldBypassCache(c);

    try {
      const data = await cache.getOrLoad(
        `contents:${programmeId}:${dateId}`,
        CONTENTS_TTL_MS,
        () => client.contents(programmeId, dateId),
        { bypass },
      );
      setApiCacheControl(c, bypass);
      return c.json({ data }, 200);
    } catch (error) {
      return respondUpstreamError(c, error);
    }
  });

  return app;
}
