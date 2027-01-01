import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { Suspense, lazy, useState } from 'react';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router';

import { WatchPageSkeleton } from '@/features/watch/WatchPageSkeleton';
import { ErrorBoundary } from '@/ui/ErrorBoundary';
import { RootLayout } from './RootLayout';
import { HOME_PATH, WATCH_ROUTE_PATTERN } from './routes';

// Split HomePage (which pulls in `embla-carousel` and `@formkit/auto-animate`)
// so direct visits to `/programmes/:programmeId` do not download Home-only UI.
const LazyHomePage = lazy(() =>
  import('@/features/home/HomePage').then((module) => ({
    default: module.HomePage,
  })),
);

// Split WatchPage (which pulls in `media-chrome` and the date-picker calendar)
// out of the initial Home bundle.
const LazyWatchPage = lazy(() =>
  import('@/features/watch/WatchPage').then((module) => ({
    default: module.WatchPage,
  })),
);

/**
 * Router-aware SPA route tree shared between production (`BrowserRouter`) and
 * integration tests (`MemoryRouter`).
 */
export function AppShell() {
  return (
    <ErrorBoundary>
      <Routes>
        <Route element={<RootLayout />}>
          <Route
            path={HOME_PATH}
            element={
              <Suspense fallback={null}>
                <LazyHomePage />
              </Suspense>
            }
          />
          <Route
            path={WATCH_ROUTE_PATTERN}
            element={
              <Suspense fallback={<WatchPageSkeleton />}>
                <LazyWatchPage />
              </Suspense>
            }
          />
          <Route path="*" element={<Navigate to={HOME_PATH} replace />} />
        </Route>
      </Routes>
    </ErrorBoundary>
  );
}

/**
 * Root application component configuring TanStack Query caching defaults
 * (`staleTime: 60_000`, `retry: 1`) and `react-router`'s `BrowserRouter`.
 */
export function App() {
  const [queryClient] = useState(
    () =>
      new QueryClient({
        defaultOptions: {
          queries: {
            staleTime: 60_000,
            retry: 1,
            refetchOnWindowFocus: false,
          },
        },
      }),
  );

  return (
    <QueryClientProvider client={queryClient}>
      <BrowserRouter>
        <AppShell />
      </BrowserRouter>
    </QueryClientProvider>
  );
}
