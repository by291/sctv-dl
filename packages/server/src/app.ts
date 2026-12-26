import { existsSync } from 'node:fs';
import { basename } from 'node:path';

import { serveStatic } from '@hono/node-server/serve-static';
import { Hono } from 'hono';
import { compress } from 'hono/compress';
import { logger } from 'hono/logger';
import { secureHeaders } from 'hono/secure-headers';

import { ProgrammeFailure, toApiErrorPayload } from '@sctv/core';

import type { AppCache } from './cache/app-cache.js';
import { createApiRoutes } from './routes/api.js';
import type { ApiAppType } from './routes/api.js';
import { createMediaRoutes } from './routes/media.js';
import { BadRequestError } from './routes/validation.js';
import { UpstreamProgrammeClient } from './upstream/programme-client.js';

export type { ApiAppType };

const IMMUTABLE_ASSET_CACHE_CONTROL = 'public, max-age=31536000, immutable';
const HTML_NO_CACHE_CONTROL = 'no-cache';

/**
 * Configuration options for {@link createApp}.
 */
export interface AppOptions {
  /** Custom `fetch` implementation used by upstream metadata and media routes. */
  fetchImpl?: typeof fetch;
  /** Optional shared cache instance (primarily for deterministic tests). */
  cache?: AppCache;
  /** Optional timeout override in milliseconds for upstream metadata calls. */
  timeoutMs?: number;
  /** Optional maximum metadata response size in bytes. */
  maxBodyBytes?: number;
  /** Optional directory containing built frontend static assets and `index.html`. */
  staticDir?: string;
  /** Enables Hono request logging (enabled by default in production `index.ts`). */
  enableLogger?: boolean;
}

/**
 * Constructs the Hono application mounting `/api`, `/media`, global error
 * translation, security headers, and optional static SPA hosting.
 */
export function createApp(options: AppOptions = {}): Hono {
  const app = new Hono();
  const client = new UpstreamProgrammeClient({
    ...(options.fetchImpl !== undefined ? { fetchImpl: options.fetchImpl } : {}),
    ...(options.timeoutMs !== undefined ? { timeoutMs: options.timeoutMs } : {}),
    ...(options.maxBodyBytes !== undefined ? { maxBodyBytes: options.maxBodyBytes } : {}),
  });

  // Centralized error boundary:
  // - Client validation errors (`BadRequestError`) -> 400
  // - Upstream timeout failures -> 504
  // - All other upstream/malformed/business/network failures -> 502
  app.onError((error, c) => {
    if (error instanceof BadRequestError) {
      return c.json(toApiErrorPayload(new ProgrammeFailure('malformed', error.message)), 400);
    }

    const failure =
      error instanceof ProgrammeFailure
        ? error
        : new ProgrammeFailure('network', '上游服务暂时不可用');
    const status = failure.kind === 'timeout' ? 504 : 502;

    return c.json(toApiErrorPayload(failure), status);
  });

  if (options.enableLogger) {
    app.use('*', logger());
  }

  // Standard non-CSP security headers; keep COEP/CORP disabled so external
  // upstream cover art and the pre-paint theme script work cleanly.
  app.use(
    '*',
    secureHeaders({
      crossOriginEmbedderPolicy: false,
      crossOriginResourcePolicy: false,
    }),
  );

  // Compress JSON API responses and static text assets, while strictly
  // excluding `/media/*` so already-compressed MP4 video streams pass through
  // untouched without CPU overhead or `Content-Length` stripping.
  const compressMiddleware = compress();
  app.use('/api/*', compressMiddleware);

  app.route(
    '/api',
    createApiRoutes({
      client,
      ...(options.cache !== undefined ? { cache: options.cache } : {}),
    }),
  );
  app.route(
    '/media',
    createMediaRoutes(
      options.fetchImpl !== undefined ? { fetchImpl: options.fetchImpl } : undefined,
    ),
  );

  if (options.staticDir !== undefined && existsSync(options.staticDir)) {
    const assetMiddleware = serveStatic({
      root: options.staticDir,
      onFound: (filePath, c) => {
        // Vite emits content-hashed bundles under `/assets/*` that can be
        // cached permanently, whereas `index.html` must revalidate on each load.
        if (c.req.path.startsWith('/assets/')) {
          c.header('Cache-Control', IMMUTABLE_ASSET_CACHE_CONTROL);
        } else if (basename(filePath) === 'index.html') {
          c.header('Cache-Control', HTML_NO_CACHE_CONTROL);
        }
      },
    });
    const spaFallbackMiddleware = serveStatic({
      root: options.staticDir,
      path: 'index.html',
      onFound: (_filePath, c) => {
        c.header('Cache-Control', HTML_NO_CACHE_CONTROL);
      },
    });

    // `/api/*` and `/media/*` already terminate in their mounted routers
    // (including explicit 404 JSON fallbacks), so only static/SPA routes reach here.
    app.get('*', compressMiddleware, assetMiddleware, spaFallbackMiddleware);
  }

  return app;
}
