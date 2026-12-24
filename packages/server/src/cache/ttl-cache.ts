/**
 * Options controlling capacity and clock source for {@link TtlSingleflightCache}.
 */
export interface TtlSingleflightCacheOptions {
  /** Maximum number of resolved entries retained concurrently. */
  maxEntries: number;
  /** Optional clock override (milliseconds since epoch) for deterministic testing. */
  now?: () => number;
}

/**
 * Per-lookup controls for {@link TtlSingleflightCache.getOrLoad}.
 */
export interface CacheLoadOptions {
  /** Skip cached entries and in-flight coalescing to trigger a fresh upstream load. */
  bypass?: boolean;
}

interface CacheEntry<T> {
  value: T;
  expiresAt: number;
  version: number;
}

interface InFlightEntry<T> {
  promise: Promise<T>;
  version: number;
}

/**
 * Bounded in-memory LRU TTL cache with singleflight request coalescing.
 *
 * Key invariants:
 * - JavaScript `Map` iteration order tracks recency (front = least recently used,
 *   back = most recently used). Every cache hit promotes its key to the back.
 * - Concurrent non-bypass misses for the same key share one `loader()` invocation.
 * - Rejected loads are never cached, so transient upstream errors recover on retry.
 * - A monotonic `sequence` version ensures a slower, older in-flight load cannot
 *   overwrite a newer entry or clear a newer bypassed request's in-flight slot.
 */
export class TtlSingleflightCache<T> {
  private readonly maxEntries: number;
  private readonly now: () => number;
  private readonly entries = new Map<string, CacheEntry<T>>();
  private readonly inFlight = new Map<string, InFlightEntry<T>>();
  private sequence = 0;

  constructor(options: TtlSingleflightCacheOptions) {
    if (!Number.isInteger(options.maxEntries) || options.maxEntries < 1) {
      throw new RangeError('maxEntries must be a positive integer');
    }

    this.maxEntries = options.maxEntries;
    this.now = options.now ?? (() => Date.now());
  }

  /**
   * Returns a fresh cached value for `key`, joins an active in-flight load for
   * the same key, or invokes `loader()` and stores its resolved result for `ttlMs`.
   */
  getOrLoad(
    key: string,
    ttlMs: number,
    loader: () => Promise<T>,
    options?: CacheLoadOptions,
  ): Promise<T> {
    const bypass = options?.bypass === true;
    const currentTime = this.now();

    if (!bypass) {
      const cached = this.entries.get(key);

      if (cached !== undefined) {
        if (cached.expiresAt > currentTime) {
          // Promote to most-recently-used position before returning.
          this.entries.delete(key);
          this.entries.set(key, cached);
          return Promise.resolve(cached.value);
        }

        this.entries.delete(key);
      }

      const active = this.inFlight.get(key);

      if (active !== undefined) {
        return active.promise;
      }
    }

    const version = this.sequence + 1;
    this.sequence = version;

    let settled = false;

    const promise = (async () => {
      try {
        const value = await loader();
        this.commitIfLatest(key, value, ttlMs, version);
        return value;
      } finally {
        settled = true;

        // Only clear the slot if no newer load (for instance a bypass refresh)
        // has replaced it while this invocation was running.
        if (this.inFlight.get(key)?.version === version) {
          this.inFlight.delete(key);
        }
      }
    })();

    // If `loader()` threw synchronously before yielding at `await`, `finally`
    // has already run above; skip inserting to avoid poisoning `inFlight`.
    if (!settled) {
      this.inFlight.set(key, { promise, version });
    }

    return promise;
  }

  /**
   * Stores a resolved value when it is still the newest known result for `key`
   * and enforces `maxEntries` by pruning expired entries before LRU eviction.
   */
  private commitIfLatest(
    key: string,
    value: T,
    ttlMs: number,
    version: number,
  ): void {
    if (!Number.isFinite(ttlMs) || ttlMs <= 0) {
      return;
    }

    const active = this.inFlight.get(key);

    if (active !== undefined && active.version > version) {
      return;
    }

    const existing = this.entries.get(key);

    if (existing !== undefined && existing.version > version) {
      return;
    }

    const currentTime = this.now();

    // Refresh insertion order so the newly written entry sits at the MRU tail.
    this.entries.delete(key);
    this.entries.set(key, {
      value,
      expiresAt: currentTime + ttlMs,
      version,
    });

    this.enforceCapacity(currentTime);
  }

  /**
   * Purges expired entries first so dead items never force eviction of live
   * hot keys, then drops the oldest remaining entries until within `maxEntries`.
   */
  private enforceCapacity(currentTime: number): void {
    if (this.entries.size <= this.maxEntries) {
      return;
    }

    for (const [entryKey, entry] of this.entries) {
      if (entry.expiresAt <= currentTime) {
        this.entries.delete(entryKey);
      }
    }

    while (this.entries.size > this.maxEntries) {
      const oldestKey = this.entries.keys().next().value;

      if (oldestKey === undefined) {
        break;
      }

      this.entries.delete(oldestKey);
    }
  }
}
