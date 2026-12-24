import { Hono } from 'hono';
import type { Context } from 'hono';

import {
  ProgrammeFailure,
  toApiErrorPayload,
  validateEntityId,
} from '@sctv/core';

import { TtlSingleflightCache } from '../cache/ttl-cache.js';
import type { UpstreamProgrammeClient } from '../upstream/programme-client.js';

const DEFAULT_CACHE_MAX_ENTRIES = 512;
const PROGRAMMES_TTL_MS = 5 * 60 * 1000;
const DATES_TTL_MS = 2 * 60 * 1000;
const CONTENTS_TTL_MS = 1 * 60 * 1000;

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
    try {
      const data = await cache.getOrLoad(
        'programmes',
        PROGRAMMES_TTL_MS,
        () => client.programmes(),
        { bypass: shouldBypassCache(c) },
      );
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

    const programmeId = programmeIdResult.value;

    try {
      const data = await cache.getOrLoad(
        `dates:${programmeId}`,
        DATES_TTL_MS,
        () => client.dates(programmeId),
        { bypass: shouldBypassCache(c) },
      );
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

    try {
      const data = await cache.getOrLoad(
        `contents:${programmeId}:${dateId}`,
        CONTENTS_TTL_MS,
        () => client.contents(programmeId, dateId),
        { bypass: shouldBypassCache(c) },
      );
      return c.json({ data }, 200);
    } catch (error) {
      return respondUpstreamError(c, error);
    }
  });

  return app;
}
