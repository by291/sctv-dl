import { LRUCache } from 'lru-cache';

/**
 * Configuration options for {@link AppCache}.
 */
export interface AppCacheOptions {
  /** Maximum number of resolved entries retained concurrently. */
  maxEntries: number;
}

/**
 * Per-lookup controls for {@link AppCache.getOrLoad}.
 */
export interface CacheLoadOptions {
  /** Skip cached entries and force a fresh upstream load (`?refresh=1`). */
  bypass?: boolean | undefined;
}

interface CacheBox<T> {
  value: T;
}

interface CacheFetchContext<T> {
  loader: () => Promise<T>;
}

/**
 * Bounded in-memory LRU TTL cache with built-in singleflight request coalescing
 * backed by `lru-cache`.
 *
 * Guarantees:
 * - Concurrent misses for the same key share a single `loader()` invocation.
 * - Rejected loads are never cached (`allowStaleOnFetchRejection: false`).
 * - `?refresh=1` forces a fresh fetch via `forceRefresh: true`.
 */
export class AppCache<T = unknown> {
  private readonly cache: LRUCache<string, CacheBox<T>, CacheFetchContext<T>>;

  constructor(options: AppCacheOptions) {
    if (!Number.isInteger(options.maxEntries) || options.maxEntries < 1) {
      throw new RangeError('maxEntries must be a positive integer');
    }

    this.cache = new LRUCache<string, CacheBox<T>, CacheFetchContext<T>>({
      max: options.maxEntries,
      // Default fallback TTL; every `getOrLoad` call overrides this with its
      // resource-specific TTL via `fetch(key, { ttl })`.
      ttl: 60_000,
      allowStaleOnFetchRejection: false,
      fetchMethod: async (_key, _staleValue, { context }) => {
        const value = await context.loader();
        return { value };
      },
    });
  }

  /**
   * Returns a fresh cached value for `key`, coalesces onto an active in-flight
   * load for the same key, or invokes `loader()` and stores its result for `ttlMs`.
   */
  async getOrLoad<V extends T>(
    key: string,
    ttlMs: number,
    loader: () => Promise<V>,
    options?: CacheLoadOptions,
  ): Promise<V> {
    if (!Number.isFinite(ttlMs) || ttlMs <= 0) {
      return loader();
    }

    const box = await this.cache.fetch(key, {
      ttl: ttlMs,
      forceRefresh: options?.bypass === true,
      context: { loader },
    });

    if (box === undefined) {
      return loader();
    }

    return box.value as V;
  }
}
