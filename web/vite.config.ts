import { fileURLToPath, URL } from 'node:url';

import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';

/**
 * Development proxy target for the stateless `@sctv/server` Hono gateway.
 * Keeping `/api` and `/media` same-origin avoids CORS issues and matches
 * production static hosting under a single origin.
 */
const BACKEND_ORIGIN = 'http://127.0.0.1:3001';

export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: {
      '@': fileURLToPath(new URL('./src', import.meta.url)),
    },
  },
  server: {
    port: 5173,
    proxy: {
      '/api': {
        target: BACKEND_ORIGIN,
        changeOrigin: false,
      },
      '/media': {
        target: BACKEND_ORIGIN,
        changeOrigin: false,
      },
    },
  },
  build: {
    outDir: 'dist',
    emptyOutDir: true,
    rolldownOptions: {
      output: {
        // Split stable third-party libraries into dedicated long-cache vendor
        // chunks (`immutable` cache headers) so app deploys never invalidate
        // heavy dependencies, while keeping Watch-only libraries (`media-chrome`,
        // calendar date-picker) isolated to the lazy WatchPage route.
        codeSplitting: {
          groups: [
            {
              name: 'vendor-react',
              test: /node_modules[\\/](react|react-dom|scheduler|react-router)[\\/]/,
              priority: 40,
            },
            {
              name: 'vendor-query',
              test: /node_modules[\\/]@tanstack[\\/]/,
              priority: 35,
            },
            {
              name: 'vendor-zod',
              test: /node_modules[\\/]zod[\\/]/,
              priority: 30,
            },
            {
              name: 'vendor-pinyin',
              test: /node_modules[\\/]pinyin-pro[\\/]/,
              priority: 28,
            },
            {
              name: 'vendor-player',
              test: /node_modules[\\/](media-chrome|ce-la-react)[\\/]/,
              priority: 26,
            },
            {
              name: 'vendor-ark',
              test: /node_modules[\\/](@ark-ui[\\/]react[\\/](?!.*date-picker)|@zag-js[\\/](?!date-picker[\\/]|date-utils[\\/])[^\\/]+[\\/]|@floating-ui[\\/])/,
              priority: 20,
            },
          ],
        },
      },
    },
  },
});
