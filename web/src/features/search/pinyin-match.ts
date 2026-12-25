import { match as matchPinyin, pinyin } from 'pinyin-pro';

interface PinyinIndexEntry {
  normalized: string;
  fullPinyin: string;
  initials: string;
}

const MAX_CACHE_ENTRIES = 1_000;
const ASCII_QUERY_RE = /^[a-z0-9]+$/;

// Precomputed pinyin cache keyed by raw target string to keep keystroke scoring
// near-instant across programmes, watch history, and cached episode clips.
const pinyinCache = new Map<string, PinyinIndexEntry>();

function getPinyinEntry(target: string): PinyinIndexEntry {
  const cached = pinyinCache.get(target);
  if (cached) {
    return cached;
  }

  if (pinyinCache.size >= MAX_CACHE_ENTRIES) {
    pinyinCache.clear();
  }

  const normalized = target.toLocaleLowerCase();
  const fullPinyin = pinyin(target, {
    toneType: 'none',
    separator: '',
    v: true,
  }).toLocaleLowerCase();
  const initials = pinyin(target, {
    pattern: 'first',
    toneType: 'none',
    separator: '',
    v: true,
  }).toLocaleLowerCase();

  const entry: PinyinIndexEntry = { normalized, fullPinyin, initials };
  pinyinCache.set(target, entry);
  return entry;
}

/**
 * Scores a single normalized query term against `target` across literal text,
 * pinyin initials, full pinyin, and `pinyin-pro` polyphone-aware matching.
 *
 * Returns `0` when no match exists, or a positive relevance score in `40..100`.
 */
function scoreSingleTerm(term: string, target: string): number {
  const entry = getPinyinEntry(target);

  if (entry.normalized === term) {
    return 100;
  }

  if (entry.normalized.startsWith(term)) {
    return 90;
  }

  if (entry.normalized.includes(term)) {
    return 80;
  }

  const compactTerm = term.replace(/\s+/g, '');
  if (compactTerm.length === 0 || !ASCII_QUERY_RE.test(compactTerm)) {
    return 0;
  }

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

  // Fallback to `pinyin-pro`'s `match()` to cover mixed initials/syllables and
  // polyphones (e.g. `重庆` -> `cq` / `chongqing`, `成都` -> `cd`).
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
