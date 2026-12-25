import '@testing-library/jest-dom/vitest';
import { describe, expect, it } from 'vitest';

import { scoreTextMatch } from '../src/features/search/pinyin-match.js';
import { parseSearchQuery } from '../src/features/search/query-parser.js';

describe('parseSearchQuery', () => {
  const referenceDate = new Date(2026, 0, 10); // 2026-01-10

  it('parses relative Chinese date keywords with and without programme keywords', () => {
    expect(parseSearchQuery('今天', referenceDate)).toEqual({
      raw: '今天',
      keyword: '',
      dateIntent: { isoDate: '2026-01-10', label: '今天' },
    });

    expect(parseSearchQuery('昨天', referenceDate)).toEqual({
      raw: '昨天',
      keyword: '',
      dateIntent: { isoDate: '2026-01-09', label: '昨天' },
    });

    expect(parseSearchQuery('xwlb 前天', referenceDate)).toEqual({
      raw: 'xwlb 前天',
      keyword: 'xwlb',
      dateIntent: { isoDate: '2026-01-08', label: '前天' },
    });
  });

  it('parses full ISO, slash, dot, Chinese, and 8-digit compact dates', () => {
    expect(parseSearchQuery('2025-10-01', referenceDate).dateIntent).toEqual({
      isoDate: '2025-10-01',
      label: '2025-10-01',
    });

    expect(parseSearchQuery('2025/9/5', referenceDate).dateIntent).toEqual({
      isoDate: '2025-09-05',
      label: '2025-09-05',
    });

    expect(parseSearchQuery('新闻联播 2025.10.01', referenceDate)).toEqual({
      raw: '新闻联播 2025.10.01',
      keyword: '新闻联播',
      dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' },
    });

    expect(parseSearchQuery('2025年10月1日 超安逸', referenceDate)).toEqual({
      raw: '2025年10月1日 超安逸',
      keyword: '超安逸',
      dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' },
    });

    expect(parseSearchQuery('xwlb 20251001', referenceDate)).toEqual({
      raw: 'xwlb 20251001',
      keyword: 'xwlb',
      dateIntent: { isoDate: '2025-10-01', label: '2025-10-01' },
    });
  });

  it('parses month-day tokens and rolls future dates back by one year', () => {
    // 2026-01-05 is on or before 2026-01-10 -> stays in 2026.
    expect(parseSearchQuery('1-5', referenceDate).dateIntent).toEqual({
      isoDate: '2026-01-05',
      label: '2026-01-05',
    });

    // 12-28 relative to 2026-01-10 would be in the future -> rolls back to 2025-12-28.
    expect(parseSearchQuery('新闻联播 12.28', referenceDate)).toEqual({
      raw: '新闻联播 12.28',
      keyword: '新闻联播',
      dateIntent: { isoDate: '2025-12-28', label: '2025-12-28' },
    });

    expect(parseSearchQuery('12月24日', referenceDate).dateIntent).toEqual({
      isoDate: '2025-12-24',
      label: '2025-12-24',
    });
  });

  it('rejects impossible calendar dates and leaves them as plain keywords', () => {
    expect(parseSearchQuery('2025-02-30', referenceDate)).toEqual({
      raw: '2025-02-30',
      keyword: '2025-02-30',
      dateIntent: null,
    });

    expect(parseSearchQuery('2025-13-01', referenceDate)).toEqual({
      raw: '2025-13-01',
      keyword: '2025-13-01',
      dateIntent: null,
    });

    expect(parseSearchQuery('99999999', referenceDate)).toEqual({
      raw: '99999999',
      keyword: '99999999',
      dateIntent: null,
    });
  });
});

describe('scoreTextMatch', () => {
  it('ranks exact, prefix, and substring matches ahead of pinyin matches', () => {
    const exact = scoreTextMatch('四川新闻联播', '四川新闻联播');
    const prefix = scoreTextMatch('四川', '四川新闻联播');
    const substring = scoreTextMatch('新闻联播', '四川新闻联播');
    const initials = scoreTextMatch('scxwlb', '四川新闻联播');
    const partialInitials = scoreTextMatch('xwlb', '四川新闻联播');
    const fullPinyin = scoreTextMatch('xinwenlianbo', '四川新闻联播');

    expect(exact).toBeGreaterThan(prefix);
    expect(prefix).toBeGreaterThan(substring);
    expect(substring).toBeGreaterThan(initials);
    expect(initials).toBeGreaterThan(partialInitials);
    expect(partialInitials).toBeGreaterThan(0);
    expect(fullPinyin).toBeGreaterThan(0);
  });

  it('matches common Sichuan polyphones and multi-token queries', () => {
    expect(scoreTextMatch('cq', '聚焦重庆铁路新进展')).toBeGreaterThan(0);
    expect(scoreTextMatch('chongqing', '聚焦重庆铁路新进展')).toBeGreaterThan(0);
    expect(scoreTextMatch('zasc', '早安四川')).toBeGreaterThan(0);
    expect(scoreTextMatch('cay', '四川超安逸')).toBeGreaterThan(0);
    expect(scoreTextMatch('四川 联播', '四川新闻联播')).toBeGreaterThan(0);
    expect(scoreTextMatch('四川 体育', '四川新闻联播')).toBe(0);
  });
});
