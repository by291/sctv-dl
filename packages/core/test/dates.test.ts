import { describe, expect, it } from 'vitest';

import {
  findLatestBroadcastDate,
  isIsoDateString,
  selectLatestBroadcastDates,
  spotlightSlideSchema,
} from '../src/index.js';
import type { BroadcastDate } from '../src/index.js';

describe('isIsoDateString', () => {
  it('accepts strict YYYY-MM-DD strings and rejects other formats', () => {
    expect(isIsoDateString('2026-12-26')).toBe(true);
    expect(isIsoDateString('2026/12/26')).toBe(false);
    expect(isIsoDateString('2026-1-5')).toBe(false);
    expect(isIsoDateString('')).toBe(false);
  });
});

describe('findLatestBroadcastDate', () => {
  it('returns the newest valid ISO date and preserves first edition on ties', () => {
    const dates: BroadcastDate[] = [
      { id: '100', date: '2026-12-20' },
      { id: '201', date: '2026-12-25' },
      { id: '202', date: '2026-12-25' },
      { id: '150', date: 'not-a-date' },
    ];

    expect(findLatestBroadcastDate(dates)).toEqual({
      id: '201',
      date: '2026-12-25',
    });
  });

  it('falls back to the first entry with an id when all dates are malformed', () => {
    const dates: BroadcastDate[] = [
      { id: '', date: '2026-12-25' },
      { id: '150', date: 'invalid' },
      { id: '151', date: 'also-invalid' },
    ];

    expect(findLatestBroadcastDate(dates)).toEqual({
      id: '150',
      date: 'invalid',
    });
    expect(findLatestBroadcastDate([])).toBeNull();
  });
});

describe('selectLatestBroadcastDates', () => {
  it('projects the newest N entries without mutating the source array', () => {
    const dates: BroadcastDate[] = [
      { id: '1', date: '2026-12-20' },
      { id: '3', date: '2026-12-26' },
      { id: '2', date: '2026-12-24' },
      { id: '4', date: 'bad-date' },
    ];
    const snapshot = [...dates];

    expect(selectLatestBroadcastDates(dates, 1)).toEqual([{ id: '3', date: '2026-12-26' }]);
    expect(selectLatestBroadcastDates(dates, 2)).toEqual([
      { id: '3', date: '2026-12-26' },
      { id: '2', date: '2026-12-24' },
    ]);
    expect(selectLatestBroadcastDates(dates, 0)).toEqual([]);
    expect(dates).toEqual(snapshot);
  });
});

describe('spotlightSlideSchema', () => {
  it('validates a normalized spotlight slide payload', () => {
    const parsed = spotlightSlideSchema.parse({
      programme: {
        id: '1',
        name: '四川新闻联播',
        coverUrl: 'https://kscgc.scgchc.com/sctv/1.jpg',
      },
      dateId: '10790',
      broadcastDate: '2026-12-26',
      totalCount: 5,
      lead: {
        id: 'c1',
        title: '今日头版',
        coverUrl: 'https://kscgc.scgchc.com/sctv/c1.jpg',
        videoUrl: 'https://fscgc.scgchc.com/c1.mp4',
        standardVideoUrl: null,
        pubTime: '2026-12-26 19:00:00',
        playable: true,
      },
      sideClips: [],
    });

    expect(parsed.programme.id).toBe('1');
    expect(parsed.totalCount).toBe(5);
  });
});
