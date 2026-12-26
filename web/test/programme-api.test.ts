import { describe, expect, it, vi } from 'vitest';
import { ProgrammeFailure, toApiErrorPayload } from '@sctv/core';

import { ProgrammeApiClient } from '@/api/client';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

describe('ProgrammeApiClient (Hono RPC)', () => {
  it('fetches programmes, spotlight, dates, and contents with query options and signal', async () => {
    const programmes = [
      {
        id: '2136048946817183746',
        name: '四川新闻联播',
        coverUrl: 'https://kscgc.scgchc.com/a.jpg',
      },
    ];
    const dates = [{ id: '10790', date: '2021-06-08' }];
    const contents = [
      {
        id: 'c-1',
        title: '四川新闻联播完整版',
        coverUrl: null,
        videoUrl: 'https://fscgc.scgchc.com/NewsMedia/a.mp4',
        standardVideoUrl: null,
        pubTime: '2021-06-08 19:00:00',
        playable: true,
      },
    ];
    const spotlight = [
      {
        programme: programmes[0],
        dateId: '10790',
        broadcastDate: '2021-06-08',
        totalCount: 1,
        lead: contents[0],
        sideClips: [],
      },
    ];

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = String(input);

      if (url.includes('/api/v1/programmes?')) {
        return jsonResponse({ data: programmes });
      }

      if (url.includes('/api/v1/spotlight?')) {
        return jsonResponse({ data: spotlight });
      }

      if (url.includes('/dates/10790/contents')) {
        return jsonResponse({ data: contents });
      }

      if (url.includes('/dates?')) {
        return jsonResponse({ data: dates });
      }

      return new Response('Not Found', { status: 404 });
    });

    const client = new ProgrammeApiClient({
      baseUrl: 'http://localhost:3001',
      fetchImpl: fetchMock,
    });
    const controller = new AbortController();

    expect(await client.getProgrammes({ refresh: true, signal: controller.signal })).toEqual(
      programmes,
    );
    expect(await client.getSpotlight(['1', '2'])).toEqual(spotlight);
    expect(await client.getDates('1', { limit: 1 })).toEqual(dates);
    expect(await client.getContents('1', '10790')).toEqual(contents);

    expect(String(fetchMock.mock.calls[0]?.[0])).toBe(
      'http://localhost:3001/api/v1/programmes?refresh=1',
    );
    expect(String(fetchMock.mock.calls[1]?.[0])).toBe(
      'http://localhost:3001/api/v1/spotlight?pinnedIds=1%2C2',
    );
    expect(String(fetchMock.mock.calls[2]?.[0])).toBe(
      'http://localhost:3001/api/v1/programmes/1/dates?limit=1',
    );
  });

  it('reconstructs structured ProgrammeFailure from API error envelopes and falls back for non-JSON errors', async () => {
    const structuredFetch = vi.fn<typeof fetch>(async () =>
      jsonResponse(
        toApiErrorPayload(new ProgrammeFailure('timeout', '上游请求超时', { httpStatus: 504 })),
        504,
      ),
    );
    const clientA = new ProgrammeApiClient({
      baseUrl: 'http://localhost:3001',
      fetchImpl: structuredFetch,
    });

    await expect(clientA.getProgrammes()).rejects.toMatchObject({
      name: 'ProgrammeFailure',
      kind: 'timeout',
      message: '上游请求超时',
      httpStatus: 504,
    });

    const plainFetch = vi.fn<typeof fetch>(
      async () => new Response('Bad Gateway', { status: 502 }),
    );
    const clientB = new ProgrammeApiClient({
      baseUrl: 'http://localhost:3001',
      fetchImpl: plainFetch,
    });

    await expect(clientB.getProgrammes()).rejects.toMatchObject({
      name: 'ProgrammeFailure',
      kind: 'http',
      httpStatus: 502,
    });
  });

  it('maps network errors, preserves aborts, and rejects malformed JSON envelopes', async () => {
    const networkClient = new ProgrammeApiClient({
      baseUrl: 'http://localhost:3001',
      fetchImpl: vi.fn<typeof fetch>(async () => {
        throw new TypeError('Failed to fetch');
      }),
    });

    await expect(networkClient.getProgrammes()).rejects.toMatchObject({
      kind: 'network',
    });

    const controller = new AbortController();
    const abortError = new DOMException('Aborted', 'AbortError');
    const abortClient = new ProgrammeApiClient({
      baseUrl: 'http://localhost:3001',
      fetchImpl: vi.fn<typeof fetch>(async () => {
        controller.abort();
        throw abortError;
      }),
    });

    await expect(abortClient.getProgrammes({ signal: controller.signal })).rejects.toBe(abortError);

    const malformedClient = new ProgrammeApiClient({
      baseUrl: 'http://localhost:3001',
      fetchImpl: vi.fn<typeof fetch>(async () => jsonResponse({ notData: [] })),
    });

    await expect(malformedClient.getProgrammes()).rejects.toMatchObject({
      kind: 'malformed',
    });
  });

  it('builds safe streaming and download URLs without doubling .mp4 extensions', () => {
    const client = new ProgrammeApiClient({ baseUrl: 'https://tv.example/' });

    expect(client.buildVideoStreamUrl('https://fscgc.scgchc.com/NewsMedia/a.mp4')).toBe(
      'https://tv.example/media/video?url=https%3A%2F%2Ffscgc.scgchc.com%2FNewsMedia%2Fa.mp4',
    );

    expect(
      client.buildVideoDownloadUrl(
        'https://fscgc.scgchc.com/NewsMedia/a.mp4',
        '2026-12-26_新闻:联播.mp4',
      ),
    ).toBe(
      'https://tv.example/media/video?url=https%3A%2F%2Ffscgc.scgchc.com%2FNewsMedia%2Fa.mp4&download=1&filename=2026-12-26_%E6%96%B0%E9%97%BB%E8%81%94%E6%92%AD.mp4',
    );
  });
});
