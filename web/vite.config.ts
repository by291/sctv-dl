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
        // Split stable, always-loaded framework dependencies into dedicated
        // long-cache vendor chunks while leaving lazy-loaded UI primitives
        // (Ark UI Dialog/Combobox/DatePicker, Media Chrome, pinyin-pro, Embla)
        // inside their respective async chunks.
        codeSplitting: {
          groups: [
            {
              name: 'vendor-react',
              test: /node_modules[\\/](react|react-dom|scheduler|react-router)[\\/]/,
              priority: 30,
            },
            {
              name: 'vendor-query',
              test: /node_modules[\\/]@tanstack[\\/]/,
              priority: 25,
            },
            {
              name: 'vendor-zod',
              test: /node_modules[\\/]zod[\\/]/,
              priority: 20,
            },
          ],
        },
      },
    },
  },
});
