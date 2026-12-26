import { match as matchPinyin, pinyin } from 'pinyin-pro';

interface PinyinIndexEntry {
  fullPinyin: string;
  initials: string;
  /** 26-bit mask of leading ASCII `a-z` chars across all polyphonic readings. */
  firstCharMask: number;
  /** 26-bit mask of all ASCII `a-z` chars appearing in any polyphonic reading. */
  allCharMask: number;
  /** 10-bit mask of ASCII digits `0-9` appearing in the target string. */
  digitMask: number;
  /** Deduplicated lowercase ASCII syllable readings per character position. */
  readings: readonly (readonly string[])[];
}

// Cap raised from 1,000 to 4,000 and backed by LRU eviction so browsing long
// archives never triggers a full cache wipe and recomputation spike.
const MAX_CACHE_ENTRIES = 4_000;
const ASCII_QUERY_RE = /^[a-z0-9]+$/;
const UMLAUT_VOWEL_RE = /[üǖǘǚǜ]/g;
const COMBINING_MARKS_RE = /[\u0300-\u036f]/g;

// Precomputed LRU pinyin cache keyed by raw target string to keep keystroke
// scoring near-instant across programmes, watch history, and cached clips.
const pinyinCache = new Map<string, PinyinIndexEntry>();

function stripTonesToAscii(syllable: string): string {
  return syllable
    .toLocaleLowerCase()
    .replace(UMLAUT_VOWEL_RE, 'v')
    .normalize('NFD')
    .replace(COMBINING_MARKS_RE, '');
}

function addTextToMasks(
  text: string,
  masks: { firstCharMask: number; allCharMask: number; digitMask: number },
): void {
  if (text.length === 0) {
    return;
  }

  const firstCode = text.charCodeAt(0);
  if (firstCode >= 97 && firstCode <= 122) {
    masks.firstCharMask |= 1 << (firstCode - 97);
  }

  for (let i = 0; i < text.length; i += 1) {
    const code = text.charCodeAt(i);
    if (code >= 97 && code <= 122) {
      masks.allCharMask |= 1 << (code - 97);
    } else if (code >= 48 && code <= 57) {
      masks.digitMask |= 1 << (code - 48);
    }
  }
}

function getPinyinEntry(target: string): PinyinIndexEntry {
  const cached = pinyinCache.get(target);
  if (cached) {
    // Re-insert on hit to maintain true LRU ordering in JavaScript `Map`.
    pinyinCache.delete(target);
    pinyinCache.set(target, cached);
    return cached;
  }

  if (pinyinCache.size >= MAX_CACHE_ENTRIES) {
    const oldestKey = pinyinCache.keys().next().value;
    if (oldestKey !== undefined) {
      pinyinCache.delete(oldestKey);
    }
  }

  // Query `pinyin-pro` once with `type: 'all'` to extract full pinyin, initials,
  // and polyphonic syllable readings in a single dictionary pass.
  const tokens = pinyin(target, {
    type: 'all',
    toneType: 'none',
    v: true,
  });

  let fullPinyin = '';
  let initials = '';
  const masks = { firstCharMask: 0, allCharMask: 0, digitMask: 0 };
  const readings: string[][] = [];

  for (let i = 0; i < tokens.length; i += 1) {
    const token = tokens[i]!;
    const primary = (token.pinyin || token.origin).toLocaleLowerCase();
    const initial = (token.first || token.origin).toLocaleLowerCase();

    fullPinyin += primary;
    initials += initial;

    const charReadings: string[] = [];
    const seen = new Set<string>();

    const pushReading = (raw: string) => {
      const normalized = stripTonesToAscii(raw);
      if (normalized.length === 0 || seen.has(normalized)) {
        return;
      }

      seen.add(normalized);
      charReadings.push(normalized);
      addTextToMasks(normalized, masks);
    };

    pushReading(primary);
    for (let j = 0; j < token.polyphonic.length; j += 1) {
      pushReading(token.polyphonic[j]!);
    }

    readings.push(charReadings);
  }

  const entry: PinyinIndexEntry = {
    fullPinyin,
    initials,
    firstCharMask: masks.firstCharMask,
    allCharMask: masks.allCharMask,
    digitMask: masks.digitMask,
    readings,
  };

  pinyinCache.set(target, entry);
  return entry;
}

/**
 * O(query.length) bitmask pre-filter verifying that `compactTerm`'s leading
 * character and every constituent character exist in at least one polyphonic
 * reading (or literal digit) of `entry`.
 */
function passesCharMaskPrefilter(
  entry: PinyinIndexEntry,
  compactTerm: string,
): boolean {
  const firstCode = compactTerm.charCodeAt(0);
  if (firstCode >= 97 && firstCode <= 122) {
    if ((entry.firstCharMask & (1 << (firstCode - 97))) === 0) {
      return false;
    }
  } else if (firstCode >= 48 && firstCode <= 57) {
    if ((entry.digitMask & (1 << (firstCode - 48))) === 0) {
      return false;
    }
  }

  for (let i = 0; i < compactTerm.length; i += 1) {
    const code = compactTerm.charCodeAt(i);
    if (code >= 97 && code <= 122) {
      if ((entry.allCharMask & (1 << (code - 97))) === 0) {
        return false;
      }
    } else if (code >= 48 && code <= 57) {
      if ((entry.digitMask & (1 << (code - 48))) === 0) {
        return false;
      }
    }
  }

  return true;
}

/**
 * Polyphone-aware contiguous prefix check over cached character readings so
 * non-matching ASCII queries short-circuit before calling `pinyin-pro`'s
 * uncached `match()` fallback.
 */
function canMatchReadings(
  readings: readonly (readonly string[])[],
  query: string,
): boolean {
  const queryLen = query.length;
  const targetLen = readings.length;
  if (queryLen === 0 || targetLen === 0) {
    return false;
  }

  const firstChar = query.charCodeAt(0);
  let failedStates: Set<number> | null = null;
  const stride = queryLen + 1;

  const matchFrom = (pos: number, qPos: number): boolean => {
    if (qPos === queryLen) {
      return true;
    }

    if (pos >= targetLen) {
      return false;
    }

    const stateKey = pos * stride + qPos;
    if (failedStates !== null && failedStates.has(stateKey)) {
      return false;
    }

    const charReadings = readings[pos]!;
    const nextChar = query.charCodeAt(qPos);

    for (let r = 0; r < charReadings.length; r += 1) {
      const syl = charReadings[r]!;
      if (syl.length === 0 || syl.charCodeAt(0) !== nextChar) {
        continue;
      }

      const maxLen = Math.min(syl.length, queryLen - qPos);
      let common = 1;
      while (
        common < maxLen &&
        syl.charCodeAt(common) === query.charCodeAt(qPos + common)
      ) {
        common += 1;
      }

      for (let take = common; take >= 1; take -= 1) {
        if (matchFrom(pos + 1, qPos + take)) {
          return true;
        }
      }
    }

    if (failedStates === null) {
      failedStates = new Set<number>();
    }
    failedStates.add(stateKey);
    return false;
  };

  for (let start = 0; start < targetLen; start += 1) {
    const charReadings = readings[start]!;
    let startsWithFirst = false;

    for (let r = 0; r < charReadings.length; r += 1) {
      const syl = charReadings[r]!;
      if (syl.length > 0 && syl.charCodeAt(0) === firstChar) {
        startsWithFirst = true;
        break;
      }
    }

    if (startsWithFirst && matchFrom(start, 0)) {
      return true;
    }
  }

  return false;
}

/**
 * Scores a single normalized query term against `target` across literal text,
 * pinyin initials, full pinyin, and `pinyin-pro` polyphone-aware matching.
 *
 * Returns `0` when no match exists, or a positive relevance score in `40..100`.
 */
function scoreSingleTerm(term: string, target: string): number {
  // Evaluate literal matches first so Chinese and exact queries never pay for
  // `pinyin-pro` dictionary lookups or pollute the pinyin LRU cache.
  const normalizedTarget = target.toLocaleLowerCase();

  if (normalizedTarget === term) {
    return 100;
  }

  if (normalizedTarget.startsWith(term)) {
    return 90;
  }

  if (normalizedTarget.includes(term)) {
    return 80;
  }

  const compactTerm = term.replace(/\s+/g, '');
  if (compactTerm.length === 0 || !ASCII_QUERY_RE.test(compactTerm)) {
    return 0;
  }

  const entry = getPinyinEntry(target);

  if (entry.initials.startsWith(compactTerm)) {
    return 70;
  }

  if (entry.initials.includes(compactTerm)) {
    return 60;
  }

  if (entry.fullPinyin.startsWith(compactTerm)) {
    return 50;
  }

  if (entry.fullPinyin.includes(compactTerm)) {
    return 40;
  }

  // Short-circuit non-matching targets using cached bitmasks and polyphonic
  // syllable readings before invoking `pinyin-pro`'s uncached `match()`.
  if (
    !passesCharMaskPrefilter(entry, compactTerm) ||
    !canMatchReadings(entry.readings, compactTerm)
  ) {
    return 0;
  }

  // Fallback to `pinyin-pro`'s `match()` to confirm exact scoring for mixed
  // initials/syllables and polyphones (e.g. `重庆` -> `cq` / `chongqing`).
  const matchedIndices = matchPinyin(target, compactTerm, {
    continuous: true,
    precision: 'start',
    insensitive: true,
    v: true,
  });

  if (matchedIndices && matchedIndices.length > 0) {
    return matchedIndices[0] === 0 ? 55 : 45;
  }

  return 0;
}

/**
 * Computes a deterministic relevance score for `query` against `target`.
 *
 * Score tiers:
 * - `100`: exact literal match
 * - `90` / `80`: literal prefix / substring
 * - `70` / `60`: pinyin initials prefix / substring
 * - `55` / `50` / `45` / `40`: full pinyin or polyphone-aware match
 * - `30`: multi-token whitespace-separated AND match
 * - `0`: no match
 */
export function scoreTextMatch(query: string, target: string): number {
  const normalizedQuery = query.trim().toLocaleLowerCase();
  if (normalizedQuery.length === 0 || target.length === 0) {
    return 0;
  }

  const directScore = scoreSingleTerm(normalizedQuery, target);
  if (directScore > 0) {
    return directScore;
  }

  const tokens = normalizedQuery.split(/\s+/).filter(Boolean);
  if (tokens.length <= 1) {
    return 0;
  }

  for (const token of tokens) {
    if (scoreSingleTerm(token, target) === 0) {
      return 0;
    }
  }

  return 30;
}
