import { describe, expect, it } from 'vitest';

import {
  ProgrammeFailure,
  fromApiErrorPayload,
  parseContents,
  parseDates,
  parseEnvelope,
  parseProgrammes,
  toApiErrorPayload,
} from '../src/index.js';

describe('ProgrammeFailure API payload conversion', () => {
  it('round-trips a failure with optional httpStatus', () => {
    const failure = new ProgrammeFailure('http', 'Upstream HTTP 404', { httpStatus: 404 });
    const payload = toApiErrorPayload(failure);

    expect(payload).toEqual({
      error: {
        kind: 'http',
        message: 'Upstream HTTP 404',
        upstreamStatus: 404,
      },
    });

    const restored = fromApiErrorPayload(payload);
    expect(restored).toBeInstanceOf(ProgrammeFailure);
    expect(restored?.kind).toBe('http');
    expect(restored?.message).toBe('Upstream HTTP 404');
    expect(restored?.httpStatus).toBe(404);
  });

  it('omits upstreamStatus when httpStatus is absent', () => {
    const failure = new ProgrammeFailure('timeout', 'Request timed out');
    const payload = toApiErrorPayload(failure);

    expect(payload).toEqual({
      error: {
        kind: 'timeout',
        message: 'Request timed out',
      },
    });
    expect('upstreamStatus' in payload.error).toBe(false);

    const restored = fromApiErrorPayload(payload);
    expect(restored?.kind).toBe('timeout');
    expect(restored?.httpStatus).toBeUndefined();
  });

  it.each([
    null,
    'error',
    {},
    { error: { kind: 'unknown', message: 'bad' } },
    { error: { kind: 'http', message: '' } },
    { error: { kind: 'http', message: 'bad', upstreamStatus: '404' } },
  ])('returns null for malformed error payload %j', (payload) => {
    expect(fromApiErrorPayload(payload)).toBeNull();
  });

  it('omits own httpStatus and cause keys when omitted or explicitly undefined', () => {
    const plain = new ProgrammeFailure('network', 'Connection failed');
    const explicitUndefined = new ProgrammeFailure('network', 'Connection failed', {
      httpStatus: undefined,
      cause: undefined,
    });

    for (const failure of [plain, explicitUndefined]) {
      expect(Object.hasOwn(failure, 'httpStatus')).toBe(false);
      expect(Object.hasOwn(failure, 'cause')).toBe(false);
      expect(failure.httpStatus).toBeUndefined();
      expect(failure.cause).toBeUndefined();
    }
  });

  it('preserves standard non-enumerable Error.cause descriptor when cause is supplied', () => {
    const rootCause = new TypeError('socket hang up');
    const failure = new ProgrammeFailure('network', 'Upstream reset', {
      httpStatus: 502,
      cause: rootCause,
    });

    expect(Object.hasOwn(failure, 'httpStatus')).toBe(true);
    expect(failure.httpStatus).toBe(502);
    expect(Object.hasOwn(failure, 'cause')).toBe(true);
    expect(failure.cause).toBe(rootCause);
    expect(Object.getOwnPropertyDescriptor(failure, 'cause')?.enumerable).toBe(false);
  });
});

describe('parseEnvelope', () => {
  it('returns data when rs === 200', () => {
    expect(parseEnvelope({ rs: 200, data: { records: [] } })).toEqual({ records: [] });
    expect(parseEnvelope({ rs: 200, data: [] })).toEqual([]);
  });

  it('throws business failure with upstream error message when rs !== 200', () => {
    let caught: unknown;

    try {
      parseEnvelope({ rs: 500, error: '上游错误' });
    } catch (error) {
      caught = error;
    }

    expect(caught).toBeInstanceOf(ProgrammeFailure);
    expect((caught as ProgrammeFailure).kind).toBe('business');
    expect((caught as ProgrammeFailure).message).toBe('上游错误');
  });

  it('falls back to default message when rs !== 200 and error is missing or blank', () => {
    for (const envelope of [{ rs: 500 }, { rs: 503, error: '   ' }, { rs: 400, error: null }]) {
      let caught: unknown;

      try {
        parseEnvelope(envelope);
      } catch (error) {
        caught = error;
      }

      expect(caught).toBeInstanceOf(ProgrammeFailure);
      expect((caught as ProgrammeFailure).kind).toBe('business');
      expect((caught as ProgrammeFailure).message).toBe('节目服务暂时不可用');
    }
  });

  it.each([null, 'invalid', [], {}, { rs: '200', data: [] }, { rs: 200 }])(
    'throws malformed failure for invalid envelope %j',
    (raw) => {
      let caught: unknown;

      try {
        parseEnvelope(raw);
      } catch (error) {
        caught = error;
      }

      expect(caught).toBeInstanceOf(ProgrammeFailure);
      expect((caught as ProgrammeFailure).kind).toBe('malformed');
    },
  );
});

describe('parseProgrammes', () => {
  it('maps paginated records and preserves 19-digit string IDs', () => {
    const result = parseProgrammes({
      records: [
        {
          id: '1',
          name: '四川新闻联播',
          cover: '/sctv/a.jpg',
          allowComment: 1,
        },
        {
          id: '2136048946817183746',
          name: '今日视点',
          cover: null,
        },
      ],
      total: 40,
    });

    expect(result).toEqual([
      {
        id: '1',
        name: '四川新闻联播',
        coverUrl: 'https://kscgc.scgchc.com/sctv/a.jpg',
      },
      {
        id: '2136048946817183746',
        name: '今日视点',
        coverUrl: null,
      },
    ]);
  });

  it.each([null, [], {}, { records: 'bad' }, { records: [{ id: '../bad', name: 'X' }] }])(
    'throws malformed failure for invalid programmes payload %j',
    (data) => {
      let caught: unknown;

      try {
        parseProgrammes(data);
      } catch (error) {
        caught = error;
      }

      expect(caught).toBeInstanceOf(ProgrammeFailure);
      expect((caught as ProgrammeFailure).kind).toBe('malformed');
    },
  );
});

describe('parseDates', () => {
  it('preserves duplicate calendar dates in their original order', () => {
    const result = parseDates([
      { id: '10790', date: '2021-06-08' },
      { id: '10789', date: '2021-06-08' },
      { id: '10788', date: '2021-06-07' },
    ]);

    expect(result).toEqual([
      { id: '10790', date: '2021-06-08' },
      { id: '10789', date: '2021-06-08' },
      { id: '10788', date: '2021-06-07' },
    ]);
  });

  it.each([
    null,
    {},
    [{ id: '10790', date: '2021/06/08' }],
    [{ id: 'bad/id', date: '2021-06-08' }],
  ])('throws malformed failure for invalid dates payload %j', (data) => {
    let caught: unknown;

    try {
      parseDates(data);
    } catch (error) {
      caught = error;
    }

    expect(caught).toBeInstanceOf(ProgrammeFailure);
    expect((caught as ProgrammeFailure).kind).toBe('malformed');
  });
});

describe('parseContents', () => {
  it('parses valid items including optional videoStandard and degrades only bad video URLs', () => {
    const result = parseContents([
      {
        id: '2136054622989758465',
        title: '完整版新闻',
        cover: '/sctv/cover.jpg',
        video: 'https://fscgc.scgchc.com/NewsMedia/full.mp4',
        videoStandard: 'https://fscgc.scgchc.com/NewsMedia/sd.mp4',
        pubTime: '2026-12-24 18:30:00',
      },
      {
        id: '2',
        title: '外链异常条目',
        cover: '',
        video: 'https://evil.com/x.mp4',
        videoStandard: 'https://evil.com/sd.mp4',
        pubTime: '   ',
      },
      {
        id: '3',
        title: '缺少视频条目',
        video: '',
      },
      {
        id: '4',
        title: '标清异常但原画正常',
        video: 'http://h264.sctv-tf.com/old.mp4',
        videoStandard: 'https://evil.com/sd.mp4',
      },
    ]);

    expect(result).toEqual([
      {
        id: '2136054622989758465',
        title: '完整版新闻',
        coverUrl: 'https://kscgc.scgchc.com/sctv/cover.jpg',
        videoUrl: 'https://fscgc.scgchc.com/NewsMedia/full.mp4',
        standardVideoUrl: 'https://fscgc.scgchc.com/NewsMedia/sd.mp4',
        pubTime: '2026-12-24 18:30:00',
        playable: true,
      },
      {
        id: '2',
        title: '外链异常条目',
        coverUrl: null,
        videoUrl: null,
        standardVideoUrl: null,
        pubTime: null,
        playable: false,
      },
      {
        id: '3',
        title: '缺少视频条目',
        coverUrl: null,
        videoUrl: null,
        standardVideoUrl: null,
        pubTime: null,
        playable: false,
      },
      {
        id: '4',
        title: '标清异常但原画正常',
        coverUrl: null,
        videoUrl: 'http://h264.sctv-tf.com/old.mp4',
        standardVideoUrl: null,
        pubTime: null,
        playable: true,
      },
    ]);
  });

  it.each([
    null,
    {},
    [{ id: '', title: 'bad' }],
    [{ id: '   ', title: 'whitespace' }],
    [{ id: '../1', title: 'traversal' }],
    [{ id: 'a/b', title: 'slash' }],
    [{ id: 'id\n', title: 'newline' }],
    [{ id: 'a'.repeat(65), title: 'too long' }],
    [{ id: '1' }],
  ])(
    'throws malformed failure for invalid contents container or missing required fields %j',
    (data) => {
      let caught: unknown;

      try {
        parseContents(data);
      } catch (error) {
        caught = error;
      }

      expect(caught).toBeInstanceOf(ProgrammeFailure);
      expect((caught as ProgrammeFailure).kind).toBe('malformed');
    },
  );
});
