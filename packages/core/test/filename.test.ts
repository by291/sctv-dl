import { describe, expect, it } from 'vitest';

import {
  MAXIMUM_FILENAME_UTF8_BYTES,
  sanitizeVideoFilename,
  toAsciiFallbackFilename,
} from '../src/index.js';

const encoder = new TextEncoder();

describe('MAXIMUM_FILENAME_UTF8_BYTES', () => {
  it('is set to 180 UTF-8 bytes', () => {
    expect(MAXIMUM_FILENAME_UTF8_BYTES).toBe(180);
  });
});

describe('sanitizeVideoFilename', () => {
  it('formats standard Chinese title with broadcast date prefix and .mp4 extension', () => {
    expect(sanitizeVideoFilename('四川新闻联播（2026.12.24）', '2026-12-24')).toBe(
      '2026-12-24_四川新闻联播（2026.12.24）.mp4',
    );
  });

  it('omits date prefix when date is omitted, null, or empty', () => {
    expect(sanitizeVideoFilename('四川新闻联播')).toBe('四川新闻联播.mp4');
    expect(sanitizeVideoFilename('四川新闻联播', null)).toBe('四川新闻联播.mp4');
    expect(sanitizeVideoFilename('四川新闻联播', '   ')).toBe('四川新闻联播.mp4');
  });

  it('collapses full-width spaces and repeated spaces into a single ASCII space', () => {
    expect(sanitizeVideoFilename('四川\u3000\u3000新闻   联播\u30002026', '2026-12-24')).toBe(
      '2026-12-24_四川 新闻 联播 2026.mp4',
    );
  });

  it('strips OS-illegal characters and ASCII control characters', () => {
    expect(sanitizeVideoFilename('新闻/\\:*?"<>|联播\x00\x0a\x0d\x1f\x7f直播', '2026-12-24')).toBe(
      '2026-12-24_新闻联播直播.mp4',
    );
  });

  it('trims leading and trailing dots and spaces', () => {
    expect(sanitizeVideoFilename(' . .. 四川新闻联播 .. . ', '2026-12-24')).toBe(
      '2026-12-24_四川新闻联播.mp4',
    );
  });

  it('falls back to video.mp4 (with optional date prefix) when title becomes empty', () => {
    expect(sanitizeVideoFilename('', '2026-12-24')).toBe('2026-12-24_video.mp4');
    expect(sanitizeVideoFilename('///:*?"<>|...', '2026-12-24')).toBe('2026-12-24_video.mp4');
    expect(sanitizeVideoFilename('\x00\x1f   ...  ')).toBe('video.mp4');
  });

  it('clamps 120-character CJK titles within 180 UTF-8 bytes without broken UTF-8 or surrogates', () => {
    const filename = sanitizeVideoFilename('王'.repeat(120), '2026-12-24');

    expect(filename.startsWith('2026-12-24_')).toBe(true);
    expect(filename.endsWith('.mp4')).toBe(true);
    expect(encoder.encode(filename).length).toBeLessThanOrEqual(180);
    expect(filename).not.toContain('\uFFFD');
    expect(/[\uD800-\uDFFF]/.test(filename)).toBe(false);
    expect(filename.length).toBeLessThan('2026-12-24_'.length + 120 + '.mp4'.length);
  });

  it('clamps 4-byte emoji titles within 180 UTF-8 bytes without splitting surrogate pairs', () => {
    const filename = sanitizeVideoFilename('🎬'.repeat(60), '2026-12-24');

    expect(filename.startsWith('2026-12-24_')).toBe(true);
    expect(filename.endsWith('.mp4')).toBe(true);
    expect(encoder.encode(filename).length).toBeLessThanOrEqual(180);
    expect(filename).not.toContain('\uFFFD');
    const body = filename.slice('2026-12-24_'.length, -'.mp4'.length);
    expect([...body].every((char) => char === '🎬')).toBe(true);
  });

  it('strips one optional trailing .mp4 extension without doubling the suffix', () => {
    expect(sanitizeVideoFilename('2026-12-24_四川新闻联播.mp4')).toBe(
      '2026-12-24_四川新闻联播.mp4',
    );
    expect(sanitizeVideoFilename('四川新闻联播.MP4   ', '2026-12-24')).toBe(
      '2026-12-24_四川新闻联播.mp4',
    );
    expect(sanitizeVideoFilename('.mp4')).toBe('video.mp4');
  });

  it('drops unpaired UTF-16 surrogates without emitting U+FFFD replacement characters', () => {
    const filename = sanitizeVideoFilename('新闻\uD800联播\uDC00', '2026-12-24');

    expect(filename).toBe('2026-12-24_新闻联播.mp4');
    expect(filename).not.toContain('\uFFFD');
    expect(/[\uD800-\uDFFF]/.test(filename)).toBe(false);

    expect(sanitizeVideoFilename('\uD800.abc')).toBe('abc.mp4');
    expect(sanitizeVideoFilename('abc.\uDC00')).toBe('abc.mp4');
  });
});

describe('toAsciiFallbackFilename', () => {
  it('builds date + id ASCII fallback filenames and handles missing or unsafe parts', () => {
    expect(toAsciiFallbackFilename('2026-12-24', '2136054622989758465')).toBe(
      '2026-12-24_2136054622989758465.mp4',
    );
    expect(toAsciiFallbackFilename(null, '2136054622989758465')).toBe('2136054622989758465.mp4');
    expect(toAsciiFallbackFilename('2026-12-24')).toBe('2026-12-24_video.mp4');
    expect(toAsciiFallbackFilename()).toBe('video.mp4');
    expect(toAsciiFallbackFilename('2026/12/24', '../id?1')).toBe('20261224_id1.mp4');
  });
});
