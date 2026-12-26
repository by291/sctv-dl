import { afterEach, describe, expect, it, vi } from 'vitest';

import {
  ProgrammeFailure,
  toApiErrorPayload,
} from '@sctv/core';

import { ProgrammeApiClient } from '../src/services/api/programme-api.js';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

describe('ProgrammeApiClient', () => {
  it('fetches and parses programmes, dates, and contents with refresh and signal support', async () => {
    const programmes = [
      { id: '2136048946817183746', name: '四川新闻联播', coverUrl: 'https://kscgc.scgchc.com/a.jpg' },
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

    const fetchMock = vi.fn<typeof fetch>(async (input) => {
      const url = String(input);
      if (url.startsWith('/api/v1/programmes?')) {
        return jsonResponse({ data: programmes });
      }
      if (url.includes('/dates/10790/contents')) {
        return jsonResponse({ data: contents });
      }
      if (url.includes('/dates')) {
        return jsonResponse({ data: dates });
      }
      return jsonResponse({ error: { kind: 'http', message: 'not found' } }, 404);
    });

    const controller = new AbortController();
    const client = new ProgrammeApiClient({ fetchImpl: fetchMock });

    await expect(
      client.getProgrammes({ refresh: true, signal: controller.signal }),
    ).resolves.toEqual(programmes);
    expect(fetchMock).toHaveBeenLastCalledWith('/api/v1/programmes?refresh=1', {
      signal: controller.signal,
    });

    await expect(
      client.getDates('2136048946817183746'),
    ).resolves.toEqual(dates);
    expect(fetchMock).toHaveBeenLastCalledWith(
      '/api/v1/programmes/2136048946817183746/dates',
      {},
    );

    await expect(
      client.getDates('2136048946817183746', { limit: 1 }),
    ).resolves.toEqual(dates);
    expect(fetchMock).toHaveBeenLastCalledWith(
      '/api/v1/programmes/2136048946817183746/dates?limit=1',
      {},
    );

    await expect(
      client.getDates('2136048946817183746', { refresh: true, limit: 5 }),
    ).resolves.toEqual(dates);
    expect(fetchMock).toHaveBeenLastCalledWith(
      '/api/v1/programmes/2136048946817183746/dates?refresh=1&limit=5',
      {},
    );

    await expect(
      client.getContents('2136048946817183746', '10790', { refresh: true }),
    ).resolves.toEqual(contents);
    expect(fetchMock).toHaveBeenLastCalledWith(
      '/api/v1/programmes/2136048946817183746/dates/10790/contents?refresh=1',
      {},
    );
  });

  it('reconstructs ProgrammeFailure from server ApiErrorPayload responses', async () => {
    const serverFailure = new ProgrammeFailure('timeout', '上游请求超时', {
      httpStatus: 504,
    });
    const fetchMock = vi.fn<typeof fetch>(async () =>
      jsonResponse(toApiErrorPayload(serverFailure), 504),
    );
    const client = new ProgrammeApiClient({ fetchImpl: fetchMock });

    await expect(client.getProgrammes()).rejects.toMatchObject({
      name: 'ProgrammeFailure',
      kind: 'timeout',
      message: '上游请求超时',
      httpStatus: 504,
    });
  });

  it('falls back to http ProgrammeFailure when error response body is not an ApiErrorPayload', async () => {
    const fetchMock = vi.fn<typeof fetch>(
      async () => new Response('Bad Gateway', { status: 502 }),
    );
    const client = new ProgrammeApiClient({ fetchImpl: fetchMock });

    await expect(client.getDates('prog-1')).rejects.toMatchObject({
      name: 'ProgrammeFailure',
      kind: 'http',
      httpStatus: 502,
    });
  });

  it('throws ProgrammeFailure(malformed) when 2xx payload lacks a data array', async () => {
    const fetchMock = vi.fn<typeof fetch>(async () => jsonResponse({ wrong: true }));
    const client = new ProgrammeApiClient({ fetchImpl: fetchMock });

    await expect(client.getProgrammes()).rejects.toMatchObject({
      name: 'ProgrammeFailure',
      kind: 'malformed',
    });
  });

  it('throws ProgrammeFailure(network) when fetch rejects', async () => {
    const cause = new TypeError('Failed to fetch');
    const fetchMock = vi.fn<typeof fetch>(async () => {
      throw cause;
    });
    const client = new ProgrammeApiClient({ fetchImpl: fetchMock });

    const error = await client.getProgrammes().catch((err: unknown) => err);
    expect(error).toBeInstanceOf(ProgrammeFailure);
    expect((error as ProgrammeFailure).kind).toBe('network');
    expect((error as ProgrammeFailure).cause).toBe(cause);
  });

  it('rethrows abort error when caller AbortSignal is already aborted', async () => {
    const controller = new AbortController();
    const abortError = new DOMException('Request aborted', 'AbortError');
    controller.abort(abortError);

    const fetchMock = vi.fn<typeof fetch>(async () => {
      throw abortError;
    });
    const client = new ProgrammeApiClient({ fetchImpl: fetchMock });

    await expect(
      client.getProgrammes({ signal: controller.signal }),
    ).rejects.toBe(abortError);
  });

  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it('invokes default globalThis.fetch with globalThis as receiver', async () => {
    let capturedReceiver: unknown;
    vi.stubGlobal('fetch', async function (this: unknown) {
      capturedReceiver = this;
      return jsonResponse({ data: [] });
    });

    const client = new ProgrammeApiClient();
    await expect(client.getProgrammes()).resolves.toEqual([]);
    expect(capturedReceiver).toBe(globalThis);
  });

  it('rethrows abort error when caller AbortSignal aborts during response.json()', async () => {
    const controller = new AbortController();
    const abortError = new DOMException('Body read aborted', 'AbortError');
    const fetchMock = vi.fn<typeof fetch>(async () => {
      return {
        ok: true,
        status: 200,
        json: async () => {
          controller.abort(abortError);
          throw abortError;
        },
      } as unknown as Response;
    });
    const client = new ProgrammeApiClient({ fetchImpl: fetchMock });

    await expect(
      client.getProgrammes({ signal: controller.signal }),
    ).rejects.toBe(abortError);
  });

  it('rethrows abort error when caller AbortSignal aborts while reading error JSON body', async () => {
    const controller = new AbortController();
    const abortError = new DOMException('Error body aborted', 'AbortError');
    const fetchMock = vi.fn<typeof fetch>(async () => {
      return {
        ok: false,
        status: 502,
        json: async () => {
          controller.abort(abortError);
          throw abortError;
        },
      } as unknown as Response;
    });
    const client = new ProgrammeApiClient({ fetchImpl: fetchMock });

    await expect(
      client.getProgrammes({ signal: controller.signal }),
    ).rejects.toBe(abortError);
  });

  it('builds properly encoded stream and download URLs using filename sanitization', () => {
    const client = new ProgrammeApiClient();
    const videoUrl = 'https://fscgc.scgchc.com/NewsMedia/a b&c=1.mp4';

    expect(client.buildVideoStreamUrl(videoUrl)).toBe(
      `/media/video?url=${encodeURIComponent(videoUrl)}`,
    );

    expect(client.buildVideoDownloadUrl(videoUrl, '2026-12-24_四川新闻:完整版.mp4')).toBe(
      `/media/video?url=${encodeURIComponent(videoUrl)}&download=1&filename=${encodeURIComponent('2026-12-24_四川新闻完整版.mp4')}`,
    );

    expect(client.buildVideoDownloadUrl(videoUrl, '2026-12-24_早间新闻')).toBe(
      `/media/video?url=${encodeURIComponent(videoUrl)}&download=1&filename=${encodeURIComponent('2026-12-24_早间新闻.mp4')}`,
    );
  });
});
