import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, describe, expect, it, vi } from 'vitest';
import { Hono } from 'hono';

import type { ApiErrorPayload } from '@sctv/core';
import { MEDIA_REFERER } from '@sctv/core';

import { createApp } from '../src/app.js';
import { createMediaRoutes } from '../src/routes/media.js';

const TRUSTED_MEDIA_URL = 'https://fscgc.scgchc.com/a.mp4';
const tempDirs: string[] = [];

function createTempStaticDir(): string {
  const dir = mkdtempSync(join(tmpdir(), 'sctv-server-static-'));
  tempDirs.push(dir);
  mkdirSync(join(dir, 'assets'));
  writeFileSync(join(dir, 'index.html'), '<!doctype html><title>SCTV</title>');
  writeFileSync(join(dir, 'app.js'), 'console.log("ok");');
  writeFileSync(
    join(dir, 'assets', 'bundle-hash123.js'),
    `console.log("${'x'.repeat(2048)}");`,
  );
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop();

    if (dir !== undefined) {
      rmSync(dir, { recursive: true, force: true });
    }
  }
});

describe('GET/HEAD /media/video', () => {
  it('returns 400 without calling fetch when url is missing, empty, or untrusted', async () => {
    const fetchImpl = vi.fn<typeof fetch>();
    const app = createApp({ fetchImpl });

    const invalidPaths = [
      '/media/video',
      '/media/video?url=',
      `/media/video?url=${encodeURIComponent('https://example.com/a.mp4')}`,
      `/media/video?url=${encodeURIComponent('http://127.0.0.1/a.mp4')}`,
      `/media/video?url=${encodeURIComponent('https://fscgc.scgchc.com@evil.com/a.mp4')}`,
      `/media/video?url=${encodeURIComponent('https://fscgc.scgchc.com:8443/a.mp4')}`,
      `/media/video?url=${encodeURIComponent('ftp://fscgc.scgchc.com/a.mp4')}`,
    ];

    for (const path of invalidPaths) {
      const res = await app.request(path);
      expect(res.status, `expected 400 for ${path}`).toBe(400);
      const body = (await res.json()) as ApiErrorPayload;
      expect(body.error.kind).toBe('malformed');
    }

    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it('forwards Range/If-Range, injects Referer, allowlists headers, and streams 206 bytes unchanged', async () => {
    const payload = new Uint8Array([0x00, 0x01, 0x02, 0xfe, 0xff]);
    const fetchImpl = vi.fn<typeof fetch>(async () => {
      return new Response(payload, {
        status: 206,
        headers: {
          'content-type': 'video/mp4',
          'content-length': String(payload.byteLength),
          'content-range': 'bytes 0-4/100',
          'accept-ranges': 'bytes',
          etag: '"v1"',
          'last-modified': 'Wed, 24 Dec 2026 12:00:00 GMT',
          'cache-control': 'public, max-age=3600',
          'set-cookie': 'secret=leak',
          'x-upstream-secret': 'should-strip',
        },
      });
    });

    const app = createApp({ fetchImpl });
    const res = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}`,
      {
        headers: {
          Range: 'bytes=0-1023',
          'If-Range': '"v1"',
          Cookie: 'session=client-cookie',
          Authorization: 'Bearer secret-token',
          Referer: 'https://evil.example/',
        },
      },
    );

    expect(res.status).toBe(206);
    expect(res.headers.get('content-type')).toBe('video/mp4');
    expect(res.headers.get('content-length')).toBe(String(payload.byteLength));
    expect(res.headers.get('content-range')).toBe('bytes 0-4/100');
    expect(res.headers.get('accept-ranges')).toBe('bytes');
    expect(res.headers.get('etag')).toBe('"v1"');
    expect(res.headers.get('last-modified')).toBe('Wed, 24 Dec 2026 12:00:00 GMT');
    expect(res.headers.get('cache-control')).toBe('public, max-age=3600');
    expect(res.headers.get('x-content-type-options')).toBe('nosniff');
    expect(res.headers.get('set-cookie')).toBeNull();
    expect(res.headers.get('x-upstream-secret')).toBeNull();
    expect(res.headers.get('content-disposition')).toBeNull();

    const bytes = new Uint8Array(await res.arrayBuffer());
    expect(Array.from(bytes)).toEqual(Array.from(payload));

    expect(fetchImpl).toHaveBeenCalledTimes(1);
    const [calledUrl, calledInit] = fetchImpl.mock.calls[0]!;
    expect(calledUrl).toBe(TRUSTED_MEDIA_URL);
    expect(calledInit?.method).toBe('GET');
    expect(calledInit?.redirect).toBe('manual');

    const sentHeaders = new Headers(calledInit?.headers);
    expect(sentHeaders.get('referer')).toBe(MEDIA_REFERER);
    expect(sentHeaders.get('range')).toBe('bytes=0-1023');
    expect(sentHeaders.get('if-range')).toBe('"v1"');
    expect(sentHeaders.get('cookie')).toBeNull();
    expect(sentHeaders.get('authorization')).toBeNull();
  });

  it('sends upstream HEAD with Referer and returns 200 headers with empty body', async () => {
    const fetchImpl = vi.fn<typeof fetch>(async () => {
      return new Response(null, {
        status: 200,
        headers: {
          'content-type': 'video/mp4',
          'content-length': '2048',
          'accept-ranges': 'bytes',
        },
      });
    });

    const app = createApp({ fetchImpl });
    const res = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}&download=1&filename=ep1.mp4`,
      { method: 'HEAD' },
    );

    expect(res.status).toBe(200);
    expect(res.headers.get('content-type')).toBe('video/mp4');
    expect(res.headers.get('content-length')).toBe('2048');
    expect(res.headers.get('accept-ranges')).toBe('bytes');
    expect(res.headers.get('x-content-type-options')).toBe('nosniff');
    expect(res.headers.get('content-disposition')).toBe(
      "attachment; filename=\"ep1.mp4\"; filename*=UTF-8''ep1.mp4",
    );
    expect(await res.text()).toBe('');

    expect(fetchImpl).toHaveBeenCalledTimes(1);
    const [, calledInit] = fetchImpl.mock.calls[0]!;
    expect(calledInit?.method).toBe('HEAD');
    expect(calledInit?.redirect).toBe('manual');
    expect(new Headers(calledInit?.headers).get('referer')).toBe(MEDIA_REFERER);
  });

  it('sets sanitized ASCII and RFC 5987 Content-Disposition headers when download=1', async () => {
    const fetchImpl = vi.fn<typeof fetch>(
      async () => new Response('mp4', { status: 200, headers: { 'content-type': 'video/mp4' } }),
    );
    const app = createApp({ fetchImpl });

    const cjkRes = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}&download=1&filename=${encodeURIComponent('2026-12-24_四川新闻联播.mp4')}`,
    );

    expect(cjkRes.status).toBe(200);
    expect(cjkRes.headers.get('content-disposition')).toBe(
      `attachment; filename="2026-12-24_video.mp4"; filename*=UTF-8''2026-12-24_%E5%9B%9B%E5%B7%9D%E6%96%B0%E9%97%BB%E8%81%94%E6%92%AD.mp4`,
    );

    // Confirm RFC 5987 escapes `'`, `(`, `)`, while sanitizeVideoFilename strips `*` and `/`.
    const specialRes = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}&download=1&filename=${encodeURIComponent("ep'(1)*bad/name.mp4")}`,
    );

    expect(specialRes.status).toBe(200);
    expect(specialRes.headers.get('content-disposition')).toBe(
      `attachment; filename="ep1badname.mp4"; filename*=UTF-8''ep%27%281%29badname.mp4`,
    );

    // Empty/whitespace filename falls back to video.mp4 without duplicating .mp4.
    const fallbackRes = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}&download=1&filename=${encodeURIComponent('   .mp4')}`,
    );

    expect(fallbackRes.status).toBe(200);
    expect(fallbackRes.headers.get('content-disposition')).toBe(
      `attachment; filename="video.mp4"; filename*=UTF-8''video.mp4`,
    );

    // Trailing whitespace after `.mp4` is trimmed before stripping the extension.
    const trailingSpaceRes = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}&download=1&filename=${encodeURIComponent('2026-12-24_标题.mp4 ')}`,
    );

    expect(trailingSpaceRes.status).toBe(200);
    expect(trailingSpaceRes.headers.get('content-disposition')).toBe(
      `attachment; filename="2026-12-24_video.mp4"; filename*=UTF-8''2026-12-24_%E6%A0%87%E9%A2%98.mp4`,
    );

    // Non-ISO prefix before `_` must not be parsed as a broadcast date prefix.
    const nonIsoPrefixRes = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}&download=1&filename=${encodeURIComponent('ep_标题.mp4')}`,
    );

    expect(nonIsoPrefixRes.status).toBe(200);
    expect(nonIsoPrefixRes.headers.get('content-disposition')).toBe(
      `attachment; filename="ep_.mp4"; filename*=UTF-8''ep_%E6%A0%87%E9%A2%98.mp4`,
    );
  });

  it('propagates 404, 403, and 416 JSON errors and rejects 3xx redirects and 5xx errors with 502', async () => {
    const cases: Array<{
      upstreamStatus: number;
      expectedStatus: number;
      headers?: Record<string, string>;
    }> = [
      { upstreamStatus: 404, expectedStatus: 404 },
      { upstreamStatus: 403, expectedStatus: 403 },
      {
        upstreamStatus: 416,
        expectedStatus: 416,
        headers: { 'content-range': 'bytes */1024' },
      },
      {
        upstreamStatus: 302,
        expectedStatus: 502,
        headers: { location: 'https://evil.example/payload.mp4' },
      },
      {
        upstreamStatus: 307,
        expectedStatus: 502,
        headers: { location: 'https://fscgc.scgchc.com/other.mp4' },
      },
      { upstreamStatus: 503, expectedStatus: 502 },
    ];

    for (const testCase of cases) {
      let bodyCancelled = false;
      const upstreamBody = new ReadableStream<Uint8Array>({
        cancel() {
          bodyCancelled = true;
        },
      });
      const fetchImpl = vi.fn<typeof fetch>(async () => {
        return new Response(upstreamBody, {
          status: testCase.upstreamStatus,
          ...(testCase.headers !== undefined ? { headers: testCase.headers } : {}),
        });
      });

      const app = createApp({ fetchImpl });
      const res = await app.request(
        `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}`,
      );

      expect(res.status, `upstream ${testCase.upstreamStatus}`).toBe(testCase.expectedStatus);
      expect(res.headers.get('location')).toBeNull();

      if (testCase.upstreamStatus === 416) {
        expect(res.headers.get('content-range')).toBe('bytes */1024');
      }

      const body = (await res.json()) as ApiErrorPayload;
      expect(body.error.kind).toBe('http');
      expect(body.error.upstreamStatus).toBe(testCase.upstreamStatus);
      expect(bodyCancelled, `upstream body cancelled for ${testCase.upstreamStatus}`).toBe(true);
    }
  });

  it('aborts the upstream AbortSignal and cancels the upstream reader when downstream cancels', async () => {
    let capturedSignal: AbortSignal | undefined;
    let upstreamAborted = false;
    let upstreamStreamCancelled = false;

    const fetchImpl = vi.fn<typeof fetch>(async (_input, init) => {
      capturedSignal = init?.signal ?? undefined;
      capturedSignal?.addEventListener(
        'abort',
        () => {
          upstreamAborted = true;
        },
        { once: true },
      );

      const upstreamStream = new ReadableStream<Uint8Array>({
        start(controller) {
          controller.enqueue(new Uint8Array([1, 2, 3, 4]));
        },
        cancel() {
          upstreamStreamCancelled = true;
        },
      });

      return new Response(upstreamStream, {
        status: 200,
        headers: { 'content-type': 'video/mp4' },
      });
    });

    const app = createApp({ fetchImpl });
    const res = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}`,
    );

    expect(res.status).toBe(200);
    expect(res.body).not.toBeNull();

    await res.body!.cancel('client disconnected');

    expect(capturedSignal?.aborted).toBe(true);
    expect(upstreamAborted).toBe(true);
    expect(upstreamStreamCancelled).toBe(true);
  });

  it('aborts the upstream request when the incoming request signal aborts', async () => {
    const requestController = new AbortController();
    let upstreamAborted = false;

    const fetchImpl = vi.fn<typeof fetch>(async (_input, init) => {
      init?.signal?.addEventListener(
        'abort',
        () => {
          upstreamAborted = true;
        },
        { once: true },
      );

      return await new Promise<Response>((_resolve, reject) => {
        init?.signal?.addEventListener(
          'abort',
          () => reject(new DOMException('Aborted', 'AbortError')),
          { once: true },
        );
      });
    });

    const app = createApp({ fetchImpl });
    const responsePromise = app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}`,
      { signal: requestController.signal },
    );

    requestController.abort('client hung up');
    const res = await responsePromise;

    expect(upstreamAborted).toBe(true);
    expect(res.status).toBe(502);
    const body = (await res.json()) as ApiErrorPayload;
    expect(body.error.kind).toBe('network');
  });

  it('aborts with 504 when upstream headers stall past headersTimeoutMs, but never times out active streams', async () => {
    let stalledReason: unknown;
    const stalledFetch = vi.fn<typeof fetch>(async (_input, init) => {
      return await new Promise<Response>((_resolve, reject) => {
        init?.signal?.addEventListener(
          'abort',
          () => {
            stalledReason = init.signal?.reason;
            reject(init.signal?.reason ?? new DOMException('Timed out', 'TimeoutError'));
          },
          { once: true },
        );
      });
    });

    const timeoutApp = new Hono();
    timeoutApp.route(
      '/media',
      createMediaRoutes({ fetchImpl: stalledFetch, headersTimeoutMs: 25 }),
    );

    const timeoutRes = await timeoutApp.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}`,
    );
    expect(timeoutRes.status).toBe(504);
    expect((stalledReason as Error | undefined)?.name).toBe('TimeoutError');
    expect(((await timeoutRes.json()) as ApiErrorPayload).error.kind).toBe('timeout');

    // Once headers arrive, slow body streaming must continue past `headersTimeoutMs`.
    const slowBodyFetch = vi.fn<typeof fetch>(async (_input, init) => {
      const stream = new ReadableStream<Uint8Array>({
        async start(controller) {
          controller.enqueue(new Uint8Array([1, 2]));
          await new Promise((resolve) => setTimeout(resolve, 60));
          expect(init?.signal?.aborted).toBe(false);
          controller.enqueue(new Uint8Array([3, 4]));
          controller.close();
        },
      });

      return new Response(stream, {
        status: 200,
        headers: { 'content-type': 'video/mp4' },
      });
    });

    const streamApp = new Hono();
    streamApp.route(
      '/media',
      createMediaRoutes({ fetchImpl: slowBodyFetch, headersTimeoutMs: 25 }),
    );

    const streamRes = await streamApp.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}`,
    );
    expect(streamRes.status).toBe(200);
    expect(Array.from(new Uint8Array(await streamRes.arrayBuffer()))).toEqual([
      1, 2, 3, 4,
    ]);
  });
});

describe('createApp static SPA serving', () => {
  it('serves static assets with Cache-Control, compresses API & static assets, and leaves /media uncompressed', async () => {
    const staticDir = createTempStaticDir();
    const largeProgrammes = Array.from({ length: 40 }, (_, i) => ({
      id: String(i + 1),
      name: `四川卫视测试节目名称第${i + 1}档`,
      cover: `/sctv/${i + 1}/cover.jpg`,
    }));

    const fetchImpl = vi.fn<typeof fetch>(async (input) => {
      const url = String(input);
      if (url.includes('/app/v1/programs')) {
        return new Response(
          JSON.stringify({ rs: 200, data: { records: largeProgrammes } }),
          { status: 200, headers: { 'content-type': 'application/json' } },
        );
      }

      return new Response(new Uint8Array(2048).fill(0x41), {
        status: 200,
        headers: {
          'content-type': 'video/mp4',
          'content-length': '2048',
        },
      });
    });

    const app = createApp({ fetchImpl, staticDir });

    const healthRes = await app.request('/api/health');
    expect(healthRes.status).toBe(200);
    expect(await healthRes.json()).toEqual({ status: 'ok' });

    // Large JSON API responses are gzip-compressed when client accepts gzip.
    const apiRes = await app.request('/api/v1/programmes', {
      headers: { 'Accept-Encoding': 'gzip' },
    });
    expect(apiRes.status).toBe(200);
    expect(apiRes.headers.get('content-encoding')).toBe('gzip');

    // `/media/*` video streams must never be touched by compression middleware.
    const mediaRes = await app.request(
      `/media/video?url=${encodeURIComponent(TRUSTED_MEDIA_URL)}`,
      { headers: { 'Accept-Encoding': 'gzip' } },
    );
    expect(mediaRes.status).toBe(200);
    expect(mediaRes.headers.get('content-encoding')).toBeNull();
    expect(mediaRes.headers.get('content-length')).toBe('2048');

    const assetRes = await app.request('/app.js');
    expect(assetRes.status).toBe(200);
    expect(await assetRes.text()).toBe('console.log("ok");');

    // Hashed Vite assets under `/assets/*` get immutable caching and gzip compression.
    const hashedAssetRes = await app.request('/assets/bundle-hash123.js', {
      headers: { 'Accept-Encoding': 'gzip' },
    });
    expect(hashedAssetRes.status).toBe(200);
    expect(hashedAssetRes.headers.get('cache-control')).toBe(
      'public, max-age=31536000, immutable',
    );
    expect(hashedAssetRes.headers.get('content-encoding')).toBe('gzip');

    // `index.html` (direct and SPA fallback) gets `no-cache`.
    const rootHtmlRes = await app.request('/');
    expect(rootHtmlRes.status).toBe(200);
    expect(rootHtmlRes.headers.get('cache-control')).toBe('no-cache');

    const spaRes = await app.request('/programmes/123');
    expect(spaRes.status).toBe(200);
    expect(spaRes.headers.get('cache-control')).toBe('no-cache');
    expect(await spaRes.text()).toContain('<title>SCTV</title>');

    const missingApiRes = await app.request('/api/does-not-exist');
    expect(missingApiRes.status).toBe(404);

    const missingMediaRes = await app.request('/media/does-not-exist');
    expect(missingMediaRes.status).toBe(404);
  });
});
