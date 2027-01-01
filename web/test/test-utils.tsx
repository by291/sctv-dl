import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render } from '@testing-library/react';
import type { RenderOptions } from '@testing-library/react';
import type { ReactElement, ReactNode } from 'react';
import { MemoryRouter } from 'react-router';

import { resetSavedHomeScrollY } from '@/lib/scroll-memory';
import { useBookmarksStore } from '@/stores/bookmarks-store';
import { useFavoritesStore } from '@/stores/favorites-store';
import { useHistoryStore } from '@/stores/history-store';
import { useOverlayStore } from '@/stores/overlay-store';
import { usePreferencesStore } from '@/stores/preferences-store';
import { useWatchContextStore } from '@/stores/watch-context-store';

/**
 * Resets `localStorage` and every client Zustand store back to clean defaults
 * so tests stay isolated without injecting test-only override props into views.
 */
export function resetAllStores(): void {
  window.localStorage.clear();
  usePreferencesStore.getState().reset();
  useFavoritesStore.getState().reset();
  useBookmarksStore.getState().clear();
  useHistoryStore.getState().clear();
  useOverlayStore.getState().reset();
  useWatchContextStore.setState({ context: null, playerHandle: null });
  resetSavedHomeScrollY();
}

export function createTestQueryClient(): QueryClient {
  return new QueryClient({
    defaultOptions: {
      queries: {
        retry: false,
        gcTime: 0,
      },
    },
  });
}

export interface RenderWithProvidersOptions extends Omit<RenderOptions, 'wrapper'> {
  route?: string | undefined;
  queryClient?: QueryClient | undefined;
}

/**
 * Renders a component wrapped in `QueryClientProvider` + `MemoryRouter`.
 */
export function renderWithProviders(ui: ReactElement, options: RenderWithProvidersOptions = {}) {
  const { route = '/', queryClient = createTestQueryClient(), ...renderOptions } = options;

  function Wrapper({ children }: { children: ReactNode }) {
    return (
      <QueryClientProvider client={queryClient}>
        <MemoryRouter initialEntries={[route]}>{children}</MemoryRouter>
      </QueryClientProvider>
    );
  }

  const result = render(ui, { wrapper: Wrapper, ...renderOptions });

  return {
    ...result,
    queryClient,
  };
}
