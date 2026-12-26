import { fileURLToPath } from 'node:url';

import { serve } from '@hono/node-server';

import { createApp } from './app.js';

const DEFAULT_HOST = '0.0.0.0';
const DEFAULT_PORT = 3001;

/**
 * Parses and validates the listening port from `process.env.PORT`.
 */
function parsePort(rawPort: string | undefined): number {
  if (rawPort === undefined || rawPort.trim() === '') {
    return DEFAULT_PORT;
  }

  const parsed = Number(rawPort);

  if (!Number.isInteger(parsed) || parsed < 0 || parsed > 65535) {
    throw new RangeError(`Invalid PORT value: "${rawPort}"`);
  }

  return parsed;
}

const hostname = process.env.HOST ?? DEFAULT_HOST;
const port = parsePort(process.env.PORT);

// Resolve relative to the compiled server module (`packages/server/dist/index.js`)
// so both `pnpm --filter @sctv/server start` and `node packages/server/dist/index.js`
// locate `<repo>/web/dist` regardless of cwd.
const staticDir = fileURLToPath(new URL('../../../web/dist', import.meta.url));
const app = createApp({ staticDir, enableLogger: true });

const server = serve(
  {
    fetch: app.fetch,
    hostname,
    port,
  },
  (info) => {
    console.log(`@sctv/server listening on http://${info.address}:${info.port}`);
  },
);

const handleShutdown = () => {
  server.close(() => {
    process.exit(0);
  });
};

process.on('SIGINT', handleShutdown);
process.on('SIGTERM', handleShutdown);
