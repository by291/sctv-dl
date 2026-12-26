import {
  ProgrammeFailure,
  fromApiErrorPayload,
  sanitizeVideoFilename,
} from '@sctv/core';
import type {
  BroadcastDate,
  Programme,
  ProgrammeContent,
} from '@sctv/core';

const TRAILING_MP4_EXTENSION = /\.mp4$/i;

/**
 * Configuration options for {@link ProgrammeApiClient}.
 */
export interface ProgrammeApiClientOptions {
  /** Optional origin prefix (defaults to same-origin relative paths). */
  baseUrl?: string | undefined;
  /** Optional `fetch` implementation for dependency injection in tests. */
  fetchImpl?: typeof fetch | undefined;
}

/**
 * Per-request controls shared across metadata API methods.
 */
export interface ProgrammeRequestOptions {
  /** Caller cancellation signal (for superseding stale programme/date queries). */
  signal?: AbortSignal | undefined;
  /** When true, appends `?refresh=1` to bypass the server's short TTL cache. */
  refresh?: boolean | undefined;
}

/**
 * Request options accepted by {@link ProgrammeApiClient.getDates}.
 */
export interface ProgrammeDatesRequestOptions extends ProgrammeRequestOptions {
  /**
   * Optional positive integer cap forwarded as `?limit=N` so callers that only
   * need the newest broadcast date (such as the Home spotlight carousel) avoid
   * downloading 3,400+ historical archive rows.
   */
  limit?: number | undefined;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * Same-origin HTTP client for `@sctv/server` metadata and media proxy endpoints.
 *
 * The browser never talks to `gw.scgchc.com` or upstream CDNs directly; every
 * request flows through `/api/v1/*` or `/media/video`, keeping CORS, hotlink
 * `Referer` injection, SSRF checks, and filename headers centralized on the server.
 */
export class ProgrammeApiClient {
  private readonly baseUrl: string;
  private readonly fetchImpl: typeof fetch;

  constructor(options: ProgrammeApiClientOptions = {}) {
    this.baseUrl = (options.baseUrl ?? '').replace(/\/+$/, '');
    // Wrap `globalThis.fetch` so strict-mode ES modules never invoke it detached
    // with `this === undefined` (which throws `TypeError: Illegal invocation`).
    this.fetchImpl =
      options.fetchImpl ??
      ((input: RequestInfo | URL, init?: RequestInit) =>
        globalThis.fetch(input, init));
  }

  /**
   * Loads the list of available SCTV programmes.
   */
  getProgrammes(options?: ProgrammeRequestOptions): Promise<Programme[]> {
    return this.requestDataArray<Programme>('/api/v1/programmes', options);
  }

  /**
   * Loads broadcast edition dates for a programme (including duplicate
   * calendar dates that carry distinct Snowflake/edition `id` values).
   * Pass `options.limit` to request only the latest `N` entries (`?limit=N`).
   */
  getDates(
    programmeId: string,
    options?: ProgrammeDatesRequestOptions,
  ): Promise<BroadcastDate[]> {
    const encodedProgrammeId = encodeURIComponent(programmeId);
    const params = new URLSearchParams();

    if (options?.refresh) {
      params.set('refresh', '1');
    }

    if (
      options?.limit !== undefined &&
      Number.isInteger(options.limit) &&
      options.limit > 0
    ) {
      params.set('limit', String(options.limit));
    }

    return this.requestDataArray<BroadcastDate>(
      `/api/v1/programmes/${encodedProgrammeId}/dates`,
      options,
      params,
    );
  }

  /**
   * Loads all video clips and full episodes for a specific broadcast edition.
   */
  getContents(
    programmeId: string,
    dateId: string,
    options?: ProgrammeRequestOptions,
  ): Promise<ProgrammeContent[]> {
    const encodedProgrammeId = encodeURIComponent(programmeId);
    const encodedDateId = encodeURIComponent(dateId);
    return this.requestDataArray<ProgrammeContent>(
      `/api/v1/programmes/${encodedProgrammeId}/dates/${encodedDateId}/contents`,
      options,
    );
  }

  /**
   * Builds the same-origin streaming URL served by `/media/video` for playback.
   */
  buildVideoStreamUrl(videoUrl: string): string {
    return `${this.baseUrl}/media/video?url=${encodeURIComponent(videoUrl)}`;
  }

  /**
   * Builds the same-origin attachment download URL served by `/media/video`.
   * Strips one trailing `.mp4` before invoking {@link sanitizeVideoFilename} so
   * callers passing either a title stem or an existing `.mp4` name never produce
   * a doubled `.mp4.mp4` suffix.
   */
  buildVideoDownloadUrl(videoUrl: string, filename: string): string {
    const stem = filename.replace(TRAILING_MP4_EXTENSION, '');
    const safeFilename = sanitizeVideoFilename(stem);

    return `${this.baseUrl}/media/video?url=${encodeURIComponent(videoUrl)}&download=1&filename=${encodeURIComponent(safeFilename)}`;
  }

  private async requestDataArray<T>(
    path: string,
    options?: ProgrammeRequestOptions,
    queryParams?: URLSearchParams,
  ): Promise<T[]> {
    let queryString = '';

    if (queryParams !== undefined) {
      const serialized = queryParams.toString();
      if (serialized.length > 0) {
        queryString = `?${serialized}`;
      }
    } else if (options?.refresh) {
      queryString = '?refresh=1';
    }

    const url = `${this.baseUrl}${path}${queryString}`;
    // Omit `signal` when undefined to satisfy `exactOptionalPropertyTypes`.
    const init: RequestInit =
      options?.signal !== undefined ? { signal: options.signal } : {};

    let response: Response;

    try {
      // Invoke via a local reference so `this` is not bound to the class instance.
      const fetchFn = this.fetchImpl;
      response = await fetchFn(url, init);
    } catch (error) {
      // Preserve intentional cancellation so TanStack Query does not surface an error state.
      if (options?.signal?.aborted) {
        throw error;
      }

      throw new ProgrammeFailure('network', '无法连接节目服务，请检查网络后重试', {
        cause: error,
      });
    }

    if (!response.ok) {
      throw await this.parseErrorResponse(response, options?.signal);
    }

    let payload: unknown;

    try {
      payload = await response.json();
    } catch (error) {
      if (options?.signal?.aborted) {
        throw error;
      }

      throw new ProgrammeFailure('malformed', '服务返回的数据无法解析', {
        cause: error,
      });
    }

    if (!isRecord(payload) || !Array.isArray(payload.data)) {
      throw new ProgrammeFailure('malformed', '服务响应格式异常');
    }

    return payload.data as T[];
  }

  private async parseErrorResponse(
    response: Response,
    signal?: AbortSignal,
  ): Promise<ProgrammeFailure> {
    try {
      const body: unknown = await response.json();
      const parsed = fromApiErrorPayload(body);

      if (parsed !== null) {
        return parsed;
      }
    } catch (error) {
      if (signal?.aborted) {
        throw error;
      }

      // Ignore non-JSON error bodies and fall back to status-based error below.
    }

    return new ProgrammeFailure(
      'http',
      `请求节目服务失败（HTTP ${response.status}）`,
      { httpStatus: response.status },
    );
  }
}

/**
 * Default shared client instance pointing at the current origin.
 */
export const programmeApi = new ProgrammeApiClient();
