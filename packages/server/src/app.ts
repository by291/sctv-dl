import { existsSync } from 'node:fs';
import { basename } from 'node:path';

import { serveStatic } from '@hono/node-server/serve-static';
import { Hono } from 'hono';
import { compress } from 'hono/compress';

import { createApiRoutes } from './routes/api.js';
import { createMediaRoutes } from './routes/media.js';
import { UpstreamProgrammeClient } from './upstream/programme-client.js';

const IMMUTABLE_ASSET_CACHE_CONTROL = 'public, max-age=31536000, immutable';
const HTML_NO_CACHE_CONTROL = 'no-cache';

/**
 * Configuration options for {@link createApp}.
 */
export interface AppOptions {
  /** Custom `fetch` implementation used by upstream metadata and media routes. */
  fetchImpl?: typeof fetch;
  /** Optional directory containing built frontend static assets and `index.html`. */
  staticDir?: string;
}

/**
 * Returns true for paths owned by the backend API or media proxy routers so
 * static asset lookup and SPA fallback never shadow backend `404` responses.
 */
function isReservedRoutePath(pathname: string): boolean {
  return (
    pathname === '/api' ||
    pathname.startsWith('/api/') ||
    pathname === '/media' ||
    pathname.startsWith('/media/')
  );
}

/**
 * Constructs the Hono application mounting `/api`, `/media`, and optional
 * static SPA hosting when `staticDir` exists on disk.
 */
export function createApp(options: AppOptions = {}): Hono {
  const app = new Hono();
  const client = new UpstreamProgrammeClient(
    options.fetchImpl !== undefined ? { fetchImpl: options.fetchImpl } : undefined,
  );

  // Compress JSON API payloads and static text assets (JS/CSS/HTML), while
  // deliberately excluding `/media/*` so already-compressed MP4 video streams
  // are proxied untouched without CPU overhead or Content-Length stripping.
  const compressMiddleware = compress();
  app.use('/api/*', compressMiddleware);

  app.route('/api', createApiRoutes({ client }));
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

    app.use('*', async (c, next) => {
      if (isReservedRoutePath(c.req.path)) {
        return next();
      }

      return compressMiddleware(c, next);
    });

    app.use('*', async (c, next) => {
      if (isReservedRoutePath(c.req.path)) {
        return next();
      }

      return assetMiddleware(c, next);
    });

    app.get('*', async (c, next) => {
      if (isReservedRoutePath(c.req.path)) {
        return next();
      }

      return spaFallbackMiddleware(c, next);
    });
  }

  return app;
}
