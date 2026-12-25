import type { Programme } from '@sctv/core';

/**
 * Partitions programmes so pinned items appear first while preserving relative
 * upstream catalogue order within both pinned and regular groups.
 */
export function orderProgrammesWithPins(
  programmes: readonly Programme[],
  pinnedIds: readonly string[] | ReadonlySet<string>,
): Programme[] {
  const pinnedSet =
    pinnedIds instanceof Set ? pinnedIds : new Set(pinnedIds);

  if (pinnedSet.size === 0) {
    return [...programmes];
  }

  const pinned: Programme[] = [];
  const regular: Programme[] = [];

  for (const programme of programmes) {
    if (pinnedSet.has(programme.id)) {
      pinned.push(programme);
    } else {
      regular.push(programme);
    }
  }

  return [...pinned, ...regular];
}
