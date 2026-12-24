import { existsSync } from 'node:fs';

import { serveStatic } from '@hono/node-server/serve-static';
import { Hono } from 'hono';

import { createApiRoutes } from './routes/api.js';
import { createMediaRoutes } from './routes/media.js';
import { UpstreamProgrammeClient } from './upstream/programme-client.js';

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

  app.route('/api', createApiRoutes({ client }));
  app.route(
    '/media',
    createMediaRoutes(
      options.fetchImpl !== undefined ? { fetchImpl: options.fetchImpl } : undefined,
    ),
  );

  if (options.staticDir !== undefined && existsSync(options.staticDir)) {
    const assetMiddleware = serveStatic({ root: options.staticDir });
    const spaFallbackMiddleware = serveStatic({
      root: options.staticDir,
      path: 'index.html',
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
