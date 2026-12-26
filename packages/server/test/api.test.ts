import { describe, expect, it, vi } from 'vitest';
import { Hono } from 'hono';

import type { ApiErrorPayload } from '@sctv/core';
import { ProgrammeFailure } from '@sctv/core';

import { TtlSingleflightCache } from '../src/cache/ttl-cache.js';
import { createApiRoutes } from '../src/routes/api.js';
import { UpstreamProgrammeClient } from '../src/upstream/programme-client.js';

function createJsonResponse(body: unknown, init?: ResponseInit): Response {
  return new Response(JSON.stringify(body), {
    status: 200,
    headers: { 'content-type': 'application/json' },
    ...init,
  });
}

function createTestApp(options: {
  fetchImpl: typeof fetch;
  timeoutMs?: number;
  maxBodyBytes?: number;
  cache?: TtlSingleflightCache<unknown>;
}) {
  const client = new UpstreamProgrammeClient({
    fetchImpl: options.fetchImpl,
    ...(options.timeoutMs !== undefined ? { timeoutMs: options.timeoutMs } : {}),
    ...(options.maxBodyBytes !== undefined ? { maxBodyBytes: options.maxBodyBytes } : {}),
  });

  const app = new Hono();
  app.route(
    '/api',
    createApiRoutes({
      client,
      ...(options.cache !== undefined ? { cache: options.cache } : {}),
    }),
  );

  return { app, client };
}

function createDeferred<T>() {
  let resolve!: (value: T) => void;
  let reject!: (reason?: unknown) => void;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });

  return { promise, resolve, reject };
}

describe('TtlSingleflightCache', () => {
  it('caches values until TTL expires and evicts least-recently-used entries', async () => {
    let currentTime = 1_000;
    const cache = new TtlSingleflightCache<string>({
      maxEntries: 2,
      now: () => currentTime,
    });

    let loads = 0;
    const load = (label: string) => async () => {
      loads += 1;
      return `${label}#${loads}`;
    };

    expect(await cache.getOrLoad('a', 100, load('a'))).toBe('a#1');
    expect(await cache.getOrLoad('b', 100, load('b'))).toBe('b#2');

    // Touch `a` so `b` becomes least-recently-used before inserting `c`.
    currentTime = 1_050;
    expect(await cache.getOrLoad('a', 100, load('a'))).toBe('a#1');
    expect(await cache.getOrLoad('c', 100, load('c'))).toBe('c#3');

    // `a` and `c` remain hot; `b` was evicted and must reload.
    expect(await cache.getOrLoad('a', 100, load('a'))).toBe('a#1');
    expect(await cache.getOrLoad('b', 100, load('b'))).toBe('b#4');

    // Once TTL expires, entries reload cleanly.
    currentTime = 1_200;
    expect(await cache.getOrLoad('a', 100, load('a'))).toBe('a#5');
  });

  it('coalesces concurrent calls for the same key and does not cache rejections', async () => {
    const cache = new TtlSingleflightCache<string>({ maxEntries: 10 });
    const deferred = createDeferred<string>();
    const loader = vi.fn(() => deferred.promise);

    const p1 = cache.getOrLoad('k', 5_000, loader);
    const p2 = cache.getOrLoad('k', 5_000, loader);
    expect(loader).toHaveBeenCalledTimes(1);

    deferred.reject(new Error('transient'));
    await expect(p1).rejects.toThrow('transient');
    await expect(p2).rejects.toThrow('transient');

    const retry = vi.fn(async () => 'recovered');
    expect(await cache.getOrLoad('k', 5_000, retry)).toBe('recovered');
    expect(retry).toHaveBeenCalledTimes(1);
  });

  it('keeps bypassed refresh result instead of letting an older in-flight load overwrite it', async () => {
    const cache = new TtlSingleflightCache<string>({ maxEntries: 10 });
    const stale = createDeferred<string>();
    const fresh = createDeferred<string>();

    const first = cache.getOrLoad('k', 5_000, () => stale.promise);
    const refreshed = cache.getOrLoad('k', 5_000, () => fresh.promise, { bypass: true });

    fresh.resolve('fresh-value');
    expect(await refreshed).toBe('fresh-value');

    stale.resolve('stale-value');
    expect(await first).toBe('stale-value');

    const subsequent = vi.fn(async () => 'unexpected');
    expect(await cache.getOrLoad('k', 5_000, subsequent)).toBe('fresh-value');
    expect(subsequent).not.toHaveBeenCalled();
  });

  it('prunes expired entries before evicting live hot entries when full', async () => {
    let currentTime = 0;
    const cache = new TtlSingleflightCache<string>({
      maxEntries: 2,
      now: () => currentTime,
    });

    expect(await cache.getOrLoad('short', 50, async () => 's1')).toBe('s1');
    expect(await cache.getOrLoad('long', 500, async () => 'l1')).toBe('l1');

    // Expire `short` before inserting `new`; `long` must remain cached.
    currentTime = 100;
    expect(await cache.getOrLoad('new', 500, async () => 'n1')).toBe('n1');

    const longReload = vi.fn(async () => 'l2');
    expect(await cache.getOrLoad('long', 500, longReload)).toBe('l1');
    expect(longReload).not.toHaveBeenCalled();
  });

  it('does not poison inFlight when loader throws synchronously', async () => {
    const cache = new TtlSingleflightCache<string>({ maxEntries: 10 });
    const syncBoom = new Error('sync boom');

    await expect(
      cache.getOrLoad('sync-key', 5_000, () => {
        throw syncBoom;
      }),
    ).rejects.toBe(syncBoom);

    const recoveryLoader = vi.fn(async () => 'recovered-after-sync-throw');
    expect(await cache.getOrLoad('sync-key', 5_000, recoveryLoader)).toBe(
      'recovered-after-sync-throw',
    );
    expect(recoveryLoader).toHaveBeenCalledTimes(1);
  });

  it('does not cache entries when ttlMs is non-finite or non-positive', async () => {
    const cache = new TtlSingleflightCache<string>({ maxEntries: 10 });
    const loader = vi.fn(async () => 'v');

    await cache.getOrLoad('nan', Number.NaN, loader);
    await cache.getOrLoad('nan', Number.NaN, loader);
    await cache.getOrLoad('inf', Number.POSITIVE_INFINITY, loader);
    await cache.getOrLoad('inf', Number.POSITIVE_INFINITY, loader);
    await cache.getOrLoad('zero', 0, loader);
    await cache.getOrLoad('zero', 0, loader);

    expect(loader).toHaveBeenCalledTimes(6);
  });

  it('rejects non-positive or non-integer maxEntries', () => {
    expect(() => new TtlSingleflightCache({ maxEntries: 0 })).toThrow(RangeError);
    expect(() => new TtlSingleflightCache({ maxEntries: 1.5 })).toThrow(RangeError);
  });
});

describe('/api/v1 metadata routes', () => {
  it('GET /api/health returns 200 { status: "ok" }', async () => {
    const fetchMock = vi.fn<typeof fetch>();
    const { app } = createTestApp({ fetchImpl: fetchMock });

    const res = await app.request('/api/health');

    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ status: 'ok' });
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('GET /api/v1/programmes normalizes records, caches subsequent calls, and bypasses cache with ?refresh=1', async () => {
    const fetchMock = vi.fn<typeof fetch>(async (input, init) => {
      expect(String(input)).toBe('https://gw.scgchc.com/app/v1/programs?page=0&size=100');
      expect(init?.redirect).toBe('manual');

      return createJsonResponse({
        rs: 200,
        data: {
          records: [
            {
              id: '1',
              name: '四川新闻联播',
              cover: '/sctv/1/cover.jpg',
              allowComment: 1,
            },
          ],
          total: 1,
        },
      });
    });

    const { app } = createTestApp({ fetchImpl: fetchMock });

    const first = await app.request('/api/v1/programmes');
    expect(first.status).toBe(200);
    expect(first.headers.get('cache-control')).toBe('public, max-age=60');
    expect(await first.json()).toEqual({
      data: [
        {
          id: '1',
          name: '四川新闻联播',
          coverUrl: 'https://kscgc.scgchc.com/sctv/1/cover.jpg',
        },
      ],
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);

    const cached = await app.request('/api/v1/programmes');
    expect(cached.status).toBe(200);
    expect(cached.headers.get('cache-control')).toBe('public, max-age=60');
    expect(fetchMock).toHaveBeenCalledTimes(1);

    const refreshed = await app.request('/api/v1/programmes?refresh=1');
    expect(refreshed.status).toBe(200);
    expect(refreshed.headers.get('cache-control')).toBe('no-store');
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it('supports ?limit=N projection on /dates using the shared full-archive cache and rejects invalid limits', async () => {
    const fetchMock = vi.fn<typeof fetch>(async () =>
      createJsonResponse({
        rs: 200,
        data: [
          { id: 'old-1', date: '2021-06-01' },
          { id: 'new-1', date: '2026-12-24' },
          { id: 'new-2', date: '2026-12-24' },
          { id: 'mid-1', date: '2025-01-10' },
        ],
      }),
    );

    const { app } = createTestApp({ fetchImpl: fetchMock });

    // `?limit=1` returns the first edition of the newest ISO date and warms the shared cache.
    const latestRes = await app.request('/api/v1/programmes/1/dates?limit=1');
    expect(latestRes.status).toBe(200);
    expect(latestRes.headers.get('cache-control')).toBe('public, max-age=60');
    expect(await latestRes.json()).toEqual({
      data: [{ id: 'new-1', date: '2026-12-24' }],
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);

    // `?limit=2` returns newest two editions in stable newest-first order without refetching upstream.
    const topTwoRes = await app.request('/api/v1/programmes/1/dates?limit=2');
    expect(topTwoRes.status).toBe(200);
    expect(await topTwoRes.json()).toEqual({
      data: [
        { id: 'new-1', date: '2026-12-24' },
        { id: 'new-2', date: '2026-12-24' },
      ],
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);

    // Subsequent full `/dates` request hits the exact same cache entry with 0 extra upstream calls.
    const fullRes = await app.request('/api/v1/programmes/1/dates');
    expect(fullRes.status).toBe(200);
    expect(((await fullRes.json()) as { data: unknown[] }).data).toHaveLength(4);
    expect(fetchMock).toHaveBeenCalledTimes(1);

    // Invalid `?limit=` values return 400 without touching upstream.
    for (const badLimit of ['0', '-1', 'abc', '1.5', '']) {
      const badRes = await app.request(
        `/api/v1/programmes/1/dates?limit=${encodeURIComponent(badLimit)}`,
      );
      expect(badRes.status, `limit=${badLimit}`).toBe(400);
      expect(((await badRes.json()) as ApiErrorPayload).error.kind).toBe('malformed');
    }
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('coalesces two concurrent GET /api/v1/programmes calls into a single upstream fetch', async () => {
    const responseDeferred = createDeferred<Response>();
    const fetchMock = vi.fn<typeof fetch>(() => responseDeferred.promise);
    const { app } = createTestApp({ fetchImpl: fetchMock });

    const p1 = app.request('/api/v1/programmes');
    const p2 = app.request('/api/v1/programmes');

    // Allow Hono handlers to dispatch before resolving upstream.
    await Promise.resolve();
    expect(fetchMock).toHaveBeenCalledTimes(1);

    responseDeferred.resolve(
      createJsonResponse({
        rs: 200,
        data: {
          records: [{ id: '1', name: '四川新闻联播', cover: null }],
        },
      }),
    );

    const [r1, r2] = await Promise.all([p1, p2]);
    expect(r1.status).toBe(200);
    expect(r2.status).toBe(200);
    expect(await r1.json()).toEqual({
      data: [{ id: '1', name: '四川新闻联播', coverUrl: null }],
    });
    expect(await r2.json()).toEqual({
      data: [{ id: '1', name: '四川新闻联播', coverUrl: null }],
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('returns normalized dates (preserving duplicate calendar dates) and contents', async () => {
    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = String(input);

      if (url === 'https://gw.scgchc.com/app/v1/programs/1/dates/list') {
        return createJsonResponse({
          rs: 200,
          data: [
            { id: '10790', date: '2021-06-08' },
            { id: '10789', date: '2021-06-08' },
          ],
        });
      }

      if (
        url ===
        'https://gw.scgchc.com/app/v1/programs/1/dates/2136048946817183746/contents/list'
      ) {
        return createJsonResponse({
          rs: 200,
          data: [
            {
              id: '2136054622989758465',
              title: '完整节目',
              cover: '/sctv/ep.jpg',
              video: 'https://fscgc.scgchc.com/NewsMedia/full.mp4',
              videoStandard: 'https://fscgc.scgchc.com/NewsMedia/sd.mp4',
              pubTime: '2026-12-24 19:00:00',
            },
            {
              id: '2136054622989758466',
              title: '历史失效条目',
              cover: null,
              video: 'https://evil.example/video.mp4',
              pubTime: null,
            },
          ],
        });
      }

      return new Response('Not found', { status: 404 });
    });

    const { app } = createTestApp({ fetchImpl: fetchMock });

    const datesRes = await app.request('/api/v1/programmes/1/dates');
    expect(datesRes.status).toBe(200);
    expect(await datesRes.json()).toEqual({
      data: [
        { id: '10790', date: '2021-06-08' },
        { id: '10789', date: '2021-06-08' },
      ],
    });

    const contentsRes = await app.request(
      '/api/v1/programmes/1/dates/2136048946817183746/contents',
    );
    expect(contentsRes.status).toBe(200);
    expect(await contentsRes.json()).toEqual({
      data: [
        {
          id: '2136054622989758465',
          title: '完整节目',
          coverUrl: 'https://kscgc.scgchc.com/sctv/ep.jpg',
          videoUrl: 'https://fscgc.scgchc.com/NewsMedia/full.mp4',
          standardVideoUrl: 'https://fscgc.scgchc.com/NewsMedia/sd.mp4',
          pubTime: '2026-12-24 19:00:00',
          playable: true,
        },
        {
          id: '2136054622989758466',
          title: '历史失效条目',
          coverUrl: null,
          videoUrl: null,
          standardVideoUrl: null,
          pubTime: null,
          playable: false,
        },
      ],
    });
  });

  it('rejects invalid :programmeId and :dateId with 400 ApiErrorPayload without calling fetch', async () => {
    const fetchMock = vi.fn<typeof fetch>();
    const { app } = createTestApp({ fetchImpl: fetchMock });

    for (const path of [
      '/api/v1/programmes/bad..id/dates',
      '/api/v1/programmes/a%2e%2eb/dates',
      '/api/v1/programmes/%252e%252e/dates',
      '/api/v1/programmes/1%2F2/dates',
      '/api/v1/programmes/1/dates/bad..date/contents',
    ]) {
      const res = await app.request(path);
      expect(res.status).toBe(400);
      const body = (await res.json()) as ApiErrorPayload;
      expect(body.error.kind).toBe('malformed');
    }

    // Standalone `%2e%2e` is collapsed by WHATWG `new Request()` dot-segment
    // normalization to `/api/v1/dates` before reaching Hono's router.
    const dotSegmentRes = await app.request('/api/v1/programmes/%2e%2e/dates');
    expect(dotSegmentRes.status).toBe(404);

    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('rejects upstream 302 redirect (with redirect: manual) as 502 http error', async () => {
    const fetchMock = vi.fn<typeof fetch>(async (_input, init) => {
      expect(init?.redirect).toBe('manual');
      return new Response(null, {
        status: 302,
        headers: { location: 'https://evil.example/payload' },
      });
    });

    const { app } = createTestApp({ fetchImpl: fetchMock });
    const res = await app.request('/api/v1/programmes');

    expect(res.status).toBe(502);
    const body = (await res.json()) as ApiErrorPayload;
    expect(body.error.kind).toBe('http');
    expect(body.error.upstreamStatus).toBe(302);
  });

  it('rejects upstream response exceeding maxBodyBytes via Content-Length and cancels body stream', async () => {
    const cancelSpy = vi.fn(async () => {});
    const body = new ReadableStream<Uint8Array>({
      start() {
        // Keep stream open until cancelled.
      },
      cancel: cancelSpy,
    });

    const fetchMock = vi.fn<typeof fetch>(
      async () =>
        new Response(body, {
          status: 200,
          headers: { 'content-length': '2048' },
        }),
    );

    const { app } = createTestApp({ fetchImpl: fetchMock, maxBodyBytes: 1024 });
    const res = await app.request('/api/v1/programmes');

    expect(res.status).toBe(502);
    const payload = (await res.json()) as ApiErrorPayload;
    expect(payload.error.kind).toBe('malformed');
    expect(cancelSpy).toHaveBeenCalledTimes(1);
  });

  it('aborts chunked upstream stream exceeding maxBodyBytes without Content-Length and returns 502', async () => {
    const cancelSpy = vi.fn(async () => {});
    let chunksSent = 0;

    // Use highWaterMark: 0 so pull() runs strictly on demand per reader.read() call.
    const body = new ReadableStream<Uint8Array>(
      {
        pull(controller) {
          chunksSent += 1;
          controller.enqueue(new Uint8Array(600).fill(0x61));
        },
        cancel: cancelSpy,
      },
      new CountQueuingStrategy({ highWaterMark: 0 }),
    );

    const fetchMock = vi.fn<typeof fetch>(
      async () =>
        new Response(body, {
          status: 200,
          headers: { 'content-type': 'application/json' },
        }),
    );

    const { app } = createTestApp({ fetchImpl: fetchMock, maxBodyBytes: 1024 });
    const res = await app.request('/api/v1/programmes');

    expect(res.status).toBe(502);
    const payload = (await res.json()) as ApiErrorPayload;
    expect(payload.error.kind).toBe('malformed');
    expect(chunksSent).toBe(2);
    expect(cancelSpy).toHaveBeenCalledTimes(1);
  });

  it('maps upstream timeout to 504 (kind: timeout) and upstream rs: 500 to 502 (kind: business)', async () => {
    const timeoutFetch = vi.fn<typeof fetch>(
      (_input, init) =>
        new Promise<Response>((_resolve, reject) => {
          init?.signal?.addEventListener('abort', () => {
            reject(init.signal?.reason ?? new DOMException('Timed out', 'TimeoutError'));
          });
        }),
    );

    const { app: timeoutApp } = createTestApp({
      fetchImpl: timeoutFetch,
      timeoutMs: 25,
    });
    const timeoutRes = await timeoutApp.request('/api/v1/programmes');

    expect(timeoutRes.status).toBe(504);
    const timeoutPayload = (await timeoutRes.json()) as ApiErrorPayload;
    expect(timeoutPayload.error.kind).toBe('timeout');

    const businessFetch = vi.fn<typeof fetch>(async () =>
      createJsonResponse({ rs: 500, error: '上游异常' }),
    );
    const { app: businessApp } = createTestApp({ fetchImpl: businessFetch });
    const businessRes = await businessApp.request('/api/v1/programmes');

    expect(businessRes.status).toBe(502);
    const businessPayload = (await businessRes.json()) as ApiErrorPayload;
    expect(businessPayload.error.kind).toBe('business');
    expect(businessPayload.error.message).toBe('上游异常');
  });

  it('rejects non-UTF-8, invalid JSON, and non-2xx HTTP responses with 502', async () => {
    const badUtf8Fetch = vi.fn<typeof fetch>(
      async () =>
        new Response(new Uint8Array([0xff, 0xfe]), {
          status: 200,
          headers: { 'content-type': 'application/json' },
        }),
    );
    const { app: badUtf8App } = createTestApp({ fetchImpl: badUtf8Fetch });
    const badUtf8Res = await badUtf8App.request('/api/v1/programmes');

    expect(badUtf8Res.status).toBe(502);
    expect(((await badUtf8Res.json()) as ApiErrorPayload).error.kind).toBe('malformed');

    const badJsonFetch = vi.fn<typeof fetch>(
      async () =>
        new Response('{not-json', {
          status: 200,
          headers: { 'content-type': 'application/json' },
        }),
    );
    const { app: badJsonApp } = createTestApp({ fetchImpl: badJsonFetch });
    const badJsonRes = await badJsonApp.request('/api/v1/programmes');

    expect(badJsonRes.status).toBe(502);
    expect(((await badJsonRes.json()) as ApiErrorPayload).error.kind).toBe('malformed');

    const httpErrorFetch = vi.fn<typeof fetch>(
      async () => new Response('Unavailable', { status: 503 }),
    );
    const { app: httpErrorApp } = createTestApp({ fetchImpl: httpErrorFetch });
    const httpErrorRes = await httpErrorApp.request('/api/v1/programmes');

    expect(httpErrorRes.status).toBe(502);
    const httpErrorPayload = (await httpErrorRes.json()) as ApiErrorPayload;
    expect(httpErrorPayload.error.kind).toBe('http');
    expect(httpErrorPayload.error.upstreamStatus).toBe(503);
  });

  it('propagates caller AbortSignal in UpstreamProgrammeClient directly without calling it a timeout', async () => {
    const controller = new AbortController();
    const fetchMock = vi.fn<typeof fetch>(
      (_input, init) =>
        new Promise<Response>((_resolve, reject) => {
          init?.signal?.addEventListener('abort', () => {
            reject(new DOMException('Caller aborted', 'AbortError'));
          });
        }),
    );

    const client = new UpstreamProgrammeClient({ fetchImpl: fetchMock, timeoutMs: 5_000 });
    const pending = client.programmes(controller.signal);
    controller.abort();

    await expect(pending).rejects.toMatchObject({
      name: 'ProgrammeFailure',
      kind: 'network',
    });
  });

  it('returns 504 timeout when upstream sends partial JSON headers/body and stalls mid-stream', async () => {
    const cancelSpy = vi.fn(async () => {});
    let sentPartial = false;

    const stalledBody = new ReadableStream<Uint8Array>({
      pull(controller) {
        if (!sentPartial) {
          sentPartial = true;
          controller.enqueue(new TextEncoder().encode('{"rs":200,"data":'));
        }
        // Leave the stream open without closing so only timeout cancellation ends read().
      },
      cancel: cancelSpy,
    });

    const fetchMock = vi.fn<typeof fetch>(
      async () =>
        new Response(stalledBody, {
          status: 200,
          headers: { 'content-type': 'application/json' },
        }),
    );

    const { app } = createTestApp({ fetchImpl: fetchMock, timeoutMs: 25 });
    const res = await app.request('/api/v1/programmes');

    expect(res.status).toBe(504);
    const payload = (await res.json()) as ApiErrorPayload;
    expect(payload.error.kind).toBe('timeout');
    expect(cancelSpy).toHaveBeenCalledTimes(1);
  });

  it('classifies caller abort mid-stream as network rather than malformed', async () => {
    const controller = new AbortController();
    const cancelSpy = vi.fn(async () => {});
    let sentPartial = false;

    const stalledBody = new ReadableStream<Uint8Array>({
      pull(controllerObj) {
        if (!sentPartial) {
          sentPartial = true;
          controllerObj.enqueue(new TextEncoder().encode('{"rs":200,"data":'));
        }
      },
      cancel: cancelSpy,
    });

    const fetchMock = vi.fn<typeof fetch>(
      async () =>
        new Response(stalledBody, {
          status: 200,
          headers: { 'content-type': 'application/json' },
        }),
    );

    const client = new UpstreamProgrammeClient({ fetchImpl: fetchMock, timeoutMs: 5_000 });
    const pending = client.programmes(controller.signal);

    // Abort after the initial chunk starts flowing so abort triggers mid-read.
    setTimeout(() => controller.abort(), 15);

    await expect(pending).rejects.toMatchObject({
      name: 'ProgrammeFailure',
      kind: 'network',
    });
    expect(cancelSpy).toHaveBeenCalledTimes(1);
  });

  it('validates entity IDs inside UpstreamProgrammeClient before issuing fetch', async () => {
    const fetchMock = vi.fn<typeof fetch>();
    const client = new UpstreamProgrammeClient({ fetchImpl: fetchMock });

    await expect(client.dates('../1')).rejects.toBeInstanceOf(ProgrammeFailure);
    await expect(client.contents('1', 'a/b')).rejects.toMatchObject({ kind: 'malformed' });
    expect(fetchMock).not.toHaveBeenCalled();
  });
});
