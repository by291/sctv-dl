import { describe, expect, it, vi } from 'vitest';

import type { ApiErrorPayload, SpotlightSlide } from '@sctv/core';
import { ProgrammeFailure } from '@sctv/core';

import { createApp } from '../src/app.js';
import { AppCache } from '../src/cache/app-cache.js';
import { UpstreamProgrammeClient } from '../src/upstream/programme-client.js';

function createJsonResponse(body: unknown, init?: ResponseInit): Response {
  return new Response(JSON.stringify(body), {
    status: 200,
    headers: { 'content-type': 'application/json' },
    ...init,
  });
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

describe('AppCache (lru-cache singleflight)', () => {
  it('caches resolved values, coalesces concurrent calls, and does not cache rejections', async () => {
    const cache = new AppCache<string>({ maxEntries: 10 });
    const deferred = createDeferred<string>();
    const loader = vi.fn<() => Promise<string>>(() => deferred.promise);

    const p1 = cache.getOrLoad('k', 5_000, loader);
    const p2 = cache.getOrLoad('k', 5_000, loader);
    expect(loader).toHaveBeenCalledTimes(1);

    deferred.reject(new Error('transient'));
    await expect(p1).rejects.toThrow('transient');
    await expect(p2).rejects.toThrow('transient');

    const retry = vi.fn<() => Promise<string>>(async () => 'recovered');
    expect(await cache.getOrLoad('k', 5_000, retry)).toBe('recovered');
    expect(retry).toHaveBeenCalledTimes(1);

    // Subsequent read hits cache without calling loader again.
    const secondRead = vi.fn<() => Promise<string>>(async () => 'stale');
    expect(await cache.getOrLoad('k', 5_000, secondRead)).toBe('recovered');
    expect(secondRead).not.toHaveBeenCalled();

    // `bypass: true` forces a fresh fetch and updates the cache.
    const refreshed = vi.fn<() => Promise<string>>(async () => 'fresh');
    expect(await cache.getOrLoad('k', 5_000, refreshed, { bypass: true })).toBe('fresh');
    expect(refreshed).toHaveBeenCalledTimes(1);
  });

  it('evicts least-recently-used entries when exceeding maxEntries', async () => {
    const cache = new AppCache<string>({ maxEntries: 2 });

    let loads = 0;
    const load = (label: string) => async () => {
      loads += 1;
      return `${label}#${loads}`;
    };

    expect(await cache.getOrLoad('a', 5_000, load('a'))).toBe('a#1');
    expect(await cache.getOrLoad('b', 5_000, load('b'))).toBe('b#2');

    // Touch `a` so `b` becomes least-recently-used before inserting `c`.
    expect(await cache.getOrLoad('a', 5_000, load('a'))).toBe('a#1');
    expect(await cache.getOrLoad('c', 5_000, load('c'))).toBe('c#3');

    // `a` stays cached while `b` must reload.
    expect(await cache.getOrLoad('a', 5_000, load('a'))).toBe('a#1');
    expect(await cache.getOrLoad('b', 5_000, load('b'))).toBe('b#4');
  });

  it('skips caching for non-positive or non-finite TTLs and rejects invalid maxEntries', async () => {
    expect(() => new AppCache({ maxEntries: 0 })).toThrow(RangeError);
    expect(() => new AppCache({ maxEntries: 1.5 })).toThrow(RangeError);

    const cache = new AppCache<string>({ maxEntries: 4 });
    const loader = vi.fn<() => Promise<string>>(async () => 'v');

    await cache.getOrLoad('zero', 0, loader);
    await cache.getOrLoad('zero', 0, loader);
    await cache.getOrLoad('nan', Number.NaN, loader);
    await cache.getOrLoad('nan', Number.NaN, loader);

    expect(loader).toHaveBeenCalledTimes(4);
  });
});

describe('/api/v1 metadata routes', () => {
  it('GET /api/health returns 200 { status: "ok" }', async () => {
    const fetchMock = vi.fn<typeof fetch>();
    const app = createApp({ fetchImpl: fetchMock });

    const res = await app.request('/api/health');

    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ status: 'ok' });
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('GET /api/v1/programmes normalizes records, caches calls, and bypasses cache with ?refresh=1', async () => {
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

    const app = createApp({ fetchImpl: fetchMock });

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
    expect(fetchMock).toHaveBeenCalledTimes(1);

    const refreshed = await app.request('/api/v1/programmes?refresh=1');
    expect(refreshed.status).toBe(200);
    expect(refreshed.headers.get('cache-control')).toBe('no-store');
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it('GET /api/v1/spotlight tops up pinnedIds to 4 slides, truncates >4 IDs, omits failing slides, and rejects invalid IDs', async () => {
    const programmes = [
      { id: 'p1', name: '节目一', cover: '/sctv/p1.jpg' },
      { id: 'p2', name: '节目二', cover: '/sctv/p2.jpg' },
      { id: 'p3', name: '节目三', cover: '/sctv/p3.jpg' },
      { id: 'p4', name: '节目四', cover: '/sctv/p4.jpg' },
      { id: 'p5', name: '节目五', cover: '/sctv/p5.jpg' },
    ];

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = String(input);

      if (url.includes('/app/v1/programs?')) {
        return createJsonResponse({ rs: 200, data: { records: programmes } });
      }

      // Simulate `p3` upstream failure so partial-failure resilience is exercised.
      if (url.includes('/programs/p3/dates/list')) {
        return new Response('Upstream error', { status: 503 });
      }

      const dateMatch = /\/programs\/(p\d)\/dates\/list/.exec(url);
      if (dateMatch?.[1]) {
        const id = dateMatch[1];
        return createJsonResponse({
          rs: 200,
          data: [
            { id: `${id}-d1`, date: '2026-12-20' },
            { id: `${id}-d2`, date: '2026-12-26' },
          ],
        });
      }

      const contentMatch = /\/programs\/(p\d)\/dates\/(p\d-d2)\/contents\/list/.exec(url);
      if (contentMatch?.[1]) {
        const id = contentMatch[1];
        return createJsonResponse({
          rs: 200,
          data: [
            {
              id: `${id}-c1`,
              title: `${id} 无封面头版`,
              cover: null,
              video: `https://fscgc.scgchc.com/${id}-1.mp4`,
              pubTime: '2026-12-26 19:00:00',
            },
            {
              id: `${id}-c2`,
              title: `${id} 带封面头条`,
              cover: `/sctv/${id}-c2.jpg`,
              video: `https://fscgc.scgchc.com/${id}-2.mp4`,
              pubTime: '2026-12-26 19:10:00',
            },
            {
              id: `${id}-c3`,
              title: `${id} 不可播条目`,
              cover: null,
              video: '',
            },
          ],
        });
      }

      return new Response('Not found', { status: 404 });
    });

    const app = createApp({ fetchImpl: fetchMock });

    // Pinning `p5` + one stale ID `ghost`: server puts `p5` first and tops up
    // with `p1`, `p2`, `p3` (skipping failing `p3` cleanly).
    const toppedUpRes = await app.request('/api/v1/spotlight?pinnedIds=p5,ghost');
    expect(toppedUpRes.status).toBe(200);
    const toppedUp = (await toppedUpRes.json()) as { data: SpotlightSlide[] };
    expect(toppedUp.data.map((s) => s.programme.id)).toEqual(['p5', 'p1', 'p2']);
    // Lead prefers the first playable item with cover art (`c2`), sideClips has `c1`.
    expect(toppedUp.data[0]?.lead.id).toBe('p5-c2');
    expect(toppedUp.data[0]?.sideClips.map((c) => c.id)).toEqual(['p5-c1']);
    expect(toppedUp.data[0]?.totalCount).toBe(3);

    // Passing >4 valid pinned IDs truncates to the first 4 rather than returning 400.
    const truncatedRes = await app.request('/api/v1/spotlight?pinnedIds=p5,p4,p2,p1,p3');
    expect(truncatedRes.status).toBe(200);
    const truncated = (await truncatedRes.json()) as { data: SpotlightSlide[] };
    expect(truncated.data.map((s) => s.programme.id)).toEqual(['p5', 'p4', 'p2', 'p1']);

    // Malformed entity ID in pinnedIds returns 400 without calling upstream.
    const badRes = await app.request('/api/v1/spotlight?pinnedIds=p1,bad..id');
    expect(badRes.status).toBe(400);
    expect(((await badRes.json()) as ApiErrorPayload).error.kind).toBe('malformed');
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

    const app = createApp({ fetchImpl: fetchMock });

    const latestRes = await app.request('/api/v1/programmes/1/dates?limit=1');
    expect(latestRes.status).toBe(200);
    expect(await latestRes.json()).toEqual({
      data: [{ id: 'new-1', date: '2026-12-24' }],
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);

    const topTwoRes = await app.request('/api/v1/programmes/1/dates?limit=2');
    expect(topTwoRes.status).toBe(200);
    expect(await topTwoRes.json()).toEqual({
      data: [
        { id: 'new-1', date: '2026-12-24' },
        { id: 'new-2', date: '2026-12-24' },
      ],
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);

    const fullRes = await app.request('/api/v1/programmes/1/dates');
    expect(fullRes.status).toBe(200);
    expect(((await fullRes.json()) as { data: unknown[] }).data).toHaveLength(4);
    expect(fetchMock).toHaveBeenCalledTimes(1);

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
    const app = createApp({ fetchImpl: fetchMock });

    const p1 = app.request('/api/v1/programmes');
    const p2 = app.request('/api/v1/programmes');

    await vi.waitFor(() => {
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });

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
        url === 'https://gw.scgchc.com/app/v1/programs/1/dates/2136048946817183746/contents/list'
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

    const app = createApp({ fetchImpl: fetchMock });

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
    const app = createApp({ fetchImpl: fetchMock });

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

    const app = createApp({ fetchImpl: fetchMock });
    const res = await app.request('/api/v1/programmes');

    expect(res.status).toBe(502);
    const body = (await res.json()) as ApiErrorPayload;
    expect(body.error.kind).toBe('http');
    expect(body.error.upstreamStatus).toBe(302);
  });

  it('rejects upstream response exceeding maxBodyBytes via Content-Length and cancels body stream', async () => {
    const cancelSpy = vi.fn<() => Promise<void>>(async () => {});
    const body = new ReadableStream<Uint8Array>({
      start() {},
      cancel: cancelSpy,
    });

    const fetchMock = vi.fn<typeof fetch>(
      async () =>
        new Response(body, {
          status: 200,
          headers: { 'content-length': '2048' },
        }),
    );

    const app = createApp({ fetchImpl: fetchMock, maxBodyBytes: 1024 });
    const res = await app.request('/api/v1/programmes');

    expect(res.status).toBe(502);
    expect(((await res.json()) as ApiErrorPayload).error.kind).toBe('malformed');
    expect(cancelSpy).toHaveBeenCalledTimes(1);
  });

  it('aborts chunked upstream stream exceeding maxBodyBytes without Content-Length and returns 502', async () => {
    const cancelSpy = vi.fn<() => Promise<void>>(async () => {});
    let chunksSent = 0;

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

    const app = createApp({ fetchImpl: fetchMock, maxBodyBytes: 1024 });
    const res = await app.request('/api/v1/programmes');

    expect(res.status).toBe(502);
    expect(((await res.json()) as ApiErrorPayload).error.kind).toBe('malformed');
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

    const timeoutApp = createApp({ fetchImpl: timeoutFetch, timeoutMs: 25 });
    const timeoutRes = await timeoutApp.request('/api/v1/programmes');

    expect(timeoutRes.status).toBe(504);
    expect(((await timeoutRes.json()) as ApiErrorPayload).error.kind).toBe('timeout');

    const businessFetch = vi.fn<typeof fetch>(async () =>
      createJsonResponse({ rs: 500, error: '上游异常' }),
    );
    const businessApp = createApp({ fetchImpl: businessFetch });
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
    const badUtf8App = createApp({ fetchImpl: badUtf8Fetch });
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
    const badJsonApp = createApp({ fetchImpl: badJsonFetch });
    const badJsonRes = await badJsonApp.request('/api/v1/programmes');

    expect(badJsonRes.status).toBe(502);
    expect(((await badJsonRes.json()) as ApiErrorPayload).error.kind).toBe('malformed');

    const httpErrorFetch = vi.fn<typeof fetch>(
      async () => new Response('Unavailable', { status: 503 }),
    );
    const httpErrorApp = createApp({ fetchImpl: httpErrorFetch });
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

    const client = new UpstreamProgrammeClient({
      fetchImpl: fetchMock,
      timeoutMs: 5_000,
    });
    const pending = client.programmes(controller.signal);
    controller.abort();

    await expect(pending).rejects.toMatchObject({
      name: 'ProgrammeFailure',
      kind: 'network',
    });
  });

  it('returns 504 timeout when upstream sends partial JSON headers/body and stalls mid-stream', async () => {
    const cancelSpy = vi.fn<() => Promise<void>>(async () => {});
    let sentPartial = false;

    const stalledBody = new ReadableStream<Uint8Array>({
      pull(controller) {
        if (!sentPartial) {
          sentPartial = true;
          controller.enqueue(new TextEncoder().encode('{"rs":200,"data":'));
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

    const app = createApp({ fetchImpl: fetchMock, timeoutMs: 25 });
    const res = await app.request('/api/v1/programmes');

    expect(res.status).toBe(504);
    expect(((await res.json()) as ApiErrorPayload).error.kind).toBe('timeout');
    expect(cancelSpy).toHaveBeenCalledTimes(1);
  });

  it('classifies caller abort mid-stream as network rather than malformed', async () => {
    const controller = new AbortController();
    const cancelSpy = vi.fn<() => Promise<void>>(async () => {});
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

    const client = new UpstreamProgrammeClient({
      fetchImpl: fetchMock,
      timeoutMs: 5_000,
    });
    const pending = client.programmes(controller.signal);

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
    await expect(client.contents('1', 'a/b')).rejects.toMatchObject({
      kind: 'malformed',
    });
    expect(fetchMock).not.toHaveBeenCalled();
  });
});
