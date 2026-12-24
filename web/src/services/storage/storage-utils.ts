/**
 * Minimal subset of `Storage` used by local persistence stores so services can
 * degrade gracefully when `localStorage` is blocked (e.g., private browsing) or
 * full (`QuotaExceededError`), and remain directly injectable in tests.
 */
export interface StorageLike {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

/**
 * Returns the browser's `window.localStorage` if accessible, or `null` if running
 * without a DOM or when accessing storage throws a security exception.
 */
export function resolveBrowserStorage(): StorageLike | null {
  if (typeof window === 'undefined') {
    return null;
  }

  try {
    return window.localStorage;
  } catch {
    return null;
  }
}

/**
 * Type guard verifying a value is a non-null, non-array plain object record.
 */
export function isPlainRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * Type guard verifying a value is a non-empty string.
 */
export function isNonEmptyString(value: unknown): value is string {
  return typeof value === 'string' && value.length > 0;
}

/**
 * Reads and validates a JSON payload stored under a versioned key.
 * Any storage access error, invalid JSON syntax, or failed validator recovers
 * cleanly to `fallback` so corrupted client state never crashes rendering.
 */
export function readStorageJson<T>(
  key: string,
  fallback: T,
  parse: (raw: unknown) => T | null,
  storage?: StorageLike | null,
): T {
  const target = storage === undefined ? resolveBrowserStorage() : storage;

  if (target === null) {
    return fallback;
  }

  let rawText: string | null;

  try {
    rawText = target.getItem(key);
  } catch {
    return fallback;
  }

  if (rawText === null || rawText.length === 0) {
    return fallback;
  }

  try {
    const parsed: unknown = JSON.parse(rawText);
    const validated = parse(parsed);
    return validated !== null ? validated : fallback;
  } catch {
    return fallback;
  }
}

/**
 * Serializes and writes a value under a versioned key.
 * Returns `false` instead of throwing when storage is unavailable or quota-bound.
 */
export function writeStorageJson<T>(
  key: string,
  value: T,
  storage?: StorageLike | null,
): boolean {
  const target = storage === undefined ? resolveBrowserStorage() : storage;

  if (target === null) {
    return false;
  }

  try {
    target.setItem(key, JSON.stringify(value));
    return true;
  } catch {
    return false;
  }
}
