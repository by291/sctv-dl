import { match as matchPinyin } from 'pinyin-pro';

const ASCII_QUERY_RE = /^[a-z0-9]+$/;

/**
 * Scores a single normalized query term against `target` across literal text
 * and `pinyin-pro`'s built-in polyphone-aware `match()`.
 *
 * Score tiers:
 * - `100`: exact literal match
 * - `90` / `80`: literal prefix / substring
 * - `65` / `55`: contiguous pinyin match starting at index 0 vs mid-string
 * - `0`: no match
 */
function scoreSingleTerm(term: string, target: string): number {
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

  const matchedIndices = matchPinyin(target, compactTerm, {
    continuous: true,
    precision: 'start',
    insensitive: true,
    v: true,
  });

  if (matchedIndices && matchedIndices.length > 0) {
    return matchedIndices[0] === 0 ? 65 : 55;
  }

  return 0;
}

/**
 * Computes a deterministic relevance score for `query` against `target`.
 * Supports multi-token whitespace-separated AND matching (`score = 30`).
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
