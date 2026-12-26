import { describe, expect, it } from 'vitest';

import { ProgrammeFailure } from '@sctv/core';

import {
  DEFAULT_IMAGE_ORIGIN,
  DEFAULT_REQUEST_TIMEOUT_MS,
  MAXIMUM_METADATA_BODY_BYTES,
  MEDIA_REFERER,
  UPSTREAM_API_ORIGIN,
} from '../src/upstream/constants.js';
import {
  isTrustedMediaUrl,
  normalizeCoverUrl,
  validateEntityId,
} from '../src/upstream/validators.js';

describe('upstream constants', () => {
  it('exports verified upstream origins, referer, and safety limits', () => {
    expect(UPSTREAM_API_ORIGIN).toBe('https://gw.scgchc.com');
    expect(DEFAULT_IMAGE_ORIGIN).toBe('https://kscgc.scgchc.com');
    expect(MEDIA_REFERER).toBe('https://kscgc.scgchc.com/');
    expect(MAXIMUM_METADATA_BODY_BYTES).toBe(2 * 1024 * 1024);
    expect(DEFAULT_REQUEST_TIMEOUT_MS).toBe(20_000);
  });
});

describe('validateEntityId', () => {
  it('accepts numeric Snowflake IDs, underscores, hyphens, and 64-character IDs', () => {
    expect(validateEntityId('2136048946817183746')).toBe('2136048946817183746');
    expect(validateEntityId('prog_01-ABC')).toBe('prog_01-ABC');
    expect(validateEntityId('a'.repeat(64))).toBe('a'.repeat(64));
  });

  it.each(['../1', '', 'a/b', 'a'.repeat(65), 'id\n', 'has space', 'id?x=1'])(
    'rejects invalid entity ID %j with malformed ProgrammeFailure',
    (invalidId) => {
      let caught: unknown;

      try {
        validateEntityId(invalidId);
      } catch (error) {
        caught = error;
      }

      expect(caught).toBeInstanceOf(ProgrammeFailure);
      expect((caught as ProgrammeFailure).kind).toBe('malformed');
    },
  );
});

describe('isTrustedMediaUrl', () => {
  it.each([
    'https://fscgc.scgchc.com/NewsMedia/a.mp4',
    'https://fscgc.sctv-tf.com/a.mp4',
    'http://h264.sctv-tf.com/a.mp4',
    'https://scgchc.com/a.mp4',
    'https://sctv-tf.com/a.mp4',
    'https://fscgc.scgchc.com:443/a.mp4',
    'http://h264.sctv-tf.com:80/a.mp4',
  ])('allows trusted media URL %s', (url) => {
    expect(isTrustedMediaUrl(url)).toBe(true);
  });

  it.each([
    'https://example.com/a.mp4',
    'https://evilscgchc.com/a.mp4',
    'https://fscgc.scgchc.com@evil.com/a.mp4',
    'https://user:pass@fscgc.scgchc.com/a.mp4',
    'https://@fscgc.scgchc.com/a.mp4',
    'https://fscgc.scgchc.com:8443/a.mp4',
    'http://h264.sctv-tf.com:443/a.mp4',
    'https://fscgc.scgchc.com./a.mp4',
    'https://.scgchc.com/a.mp4',
    'https://..scgchc.com/a.mp4',
    'https://a..scgchc.com/a.mp4',
    'https://fscgc.scgchc.com\\@evil.com/a.mp4',
    'http://127.0.0.1/a.mp4',
    'http://[::1]/a.mp4',
    'ftp://fscgc.scgchc.com/a.mp4',
    'javascript:alert(1)',
    '/relative/a.mp4',
    '',
    ' https://fscgc.scgchc.com/a.mp4',
  ])('rejects untrusted or unsafe media URL %j', (url) => {
    expect(isTrustedMediaUrl(url)).toBe(false);
  });
});

describe('normalizeCoverUrl', () => {
  it('resolves root-relative cover paths against DEFAULT_IMAGE_ORIGIN', () => {
    expect(normalizeCoverUrl('/sctv/1/a.jpg')).toBe('https://kscgc.scgchc.com/sctv/1/a.jpg');
  });

  it('preserves valid absolute http/https URLs unchanged', () => {
    expect(normalizeCoverUrl('https://kscgc.sctv-tf.com/a.jpg')).toBe(
      'https://kscgc.sctv-tf.com/a.jpg',
    );
    expect(normalizeCoverUrl('http://kscgc.sctv-tf.com/a.jpg')).toBe(
      'http://kscgc.sctv-tf.com/a.jpg',
    );
  });

  it.each([
    '',
    '   ',
    null,
    undefined,
    123,
    'not-a-url',
    '//evil.com/a.jpg',
    'ftp://kscgc.scgchc.com/a.jpg',
    'javascript:alert(1)',
  ])('returns null for empty, non-string, or invalid cover %j', (raw) => {
    expect(normalizeCoverUrl(raw)).toBeNull();
  });
});
