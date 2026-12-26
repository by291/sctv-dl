import { describe, expect, it } from 'vitest';

import { ProgrammeFailure, fromApiErrorPayload, toApiErrorPayload } from '../src/index.js';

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
