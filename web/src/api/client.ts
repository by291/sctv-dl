import { hc } from 'hono/client';
import type { ApiAppType } from '@sctv/server';
import { ProgrammeFailure, fromApiErrorPayload, sanitizeVideoFilename } from '@sctv/core';
import type { BroadcastDate, Programme, ProgrammeContent, SpotlightSlide } from '@sctv/core';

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
  /** Caller cancellation signal (for superseding stale queries). */
  signal?: AbortSignal | undefined;
  /** When true, appends `?refresh=1` to bypass the server's short TTL cache. */
  refresh?: boolean | undefined;
}

/**
 * Request options accepted by {@link ProgrammeApiClient.getDates}.
 */
export interface ProgrammeDatesRequestOptions extends ProgrammeRequestOptions {
  /** Optional positive integer cap forwarded as `?limit=N`. */
  limit?: number | undefined;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * Typed same-origin HTTP client for `@sctv/server` powered by Hono RPC
 * (`hc<ApiAppType>`).
 *
 * The browser never talks to `gw.scgchc.com` or upstream CDNs directly; every
 * metadata request flows through `/api/v1/*` and every media stream/download
 * flows through `/media/video`.
 */
export class ProgrammeApiClient {
  private readonly baseUrl: string;
  private readonly rpc: ReturnType<typeof hc<ApiAppType>>;

  constructor(options: ProgrammeApiClientOptions = {}) {
    this.baseUrl = (options.baseUrl ?? '').replace(/\/+$/, '');

    // Wrap `globalThis.fetch` so strict-mode ES modules never invoke it detached
    // with `this === undefined` (which throws `TypeError: Illegal invocation`).
    const fetchFn: typeof fetch =
      options.fetchImpl ??
      ((input: RequestInfo | URL, init?: RequestInit) => globalThis.fetch(input, init));

    this.rpc = hc<ApiAppType>(`${this.baseUrl}/api`, {
      fetch: fetchFn,
    });
  }

  /**
   * Loads the full catalogue of available SCTV programmes.
   */
  getProgrammes(options?: ProgrammeRequestOptions): Promise<Programme[]> {
    const query = options?.refresh ? { refresh: '1' } : {};

    return this.executeDataArray<Programme>(
      () => this.rpc.v1.programmes.$get({ query }, this.buildRequestInit(options?.signal)),
      options?.signal,
    );
  }

  /**
   * Loads up to 4 aggregated Home spotlight slides in a single BFF round trip,
   * prioritizing `pinnedIds` and topping up from catalogue defaults on the server.
   */
  getSpotlight(
    pinnedIds: readonly string[] = [],
    options?: ProgrammeRequestOptions,
  ): Promise<SpotlightSlide[]> {
    const trimmedIds = pinnedIds
      .map((id) => id.trim())
      .filter((id) => id.length > 0)
      .slice(0, 4);

    const query: { pinnedIds?: string; refresh?: string } = {};

    if (trimmedIds.length > 0) {
      query.pinnedIds = trimmedIds.join(',');
    }

    if (options?.refresh) {
      query.refresh = '1';
    }

    return this.executeDataArray<SpotlightSlide>(
      () => this.rpc.v1.spotlight.$get({ query }, this.buildRequestInit(options?.signal)),
      options?.signal,
    );
  }

  /**
   * Loads broadcast edition dates for a programme (including duplicate
   * calendar dates that carry distinct Snowflake/edition `id` values).
   */
  getDates(programmeId: string, options?: ProgrammeDatesRequestOptions): Promise<BroadcastDate[]> {
    const query: { refresh?: string; limit?: string } = {};

    if (options?.refresh) {
      query.refresh = '1';
    }

    if (options?.limit !== undefined && Number.isInteger(options.limit) && options.limit > 0) {
      query.limit = String(options.limit);
    }

    return this.executeDataArray<BroadcastDate>(
      () =>
        this.rpc.v1.programmes[':programmeId'].dates.$get(
          { param: { programmeId }, query },
          this.buildRequestInit(options?.signal),
        ),
      options?.signal,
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
    const query = options?.refresh ? { refresh: '1' } : {};

    return this.executeDataArray<ProgrammeContent>(
      () =>
        this.rpc.v1.programmes[':programmeId'].dates[':dateId'].contents.$get(
          { param: { programmeId, dateId }, query },
          this.buildRequestInit(options?.signal),
        ),
      options?.signal,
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
   * `@sctv/core`'s `sanitizeVideoFilename` strips any trailing `.mp4` internally.
   */
  buildVideoDownloadUrl(videoUrl: string, filename: string): string {
    const safeFilename = sanitizeVideoFilename(filename);

    return `${this.baseUrl}/media/video?url=${encodeURIComponent(videoUrl)}&download=1&filename=${encodeURIComponent(safeFilename)}`;
  }

  private buildRequestInit(signal?: AbortSignal) {
    return signal !== undefined ? { init: { signal } } : undefined;
  }

  private async executeDataArray<T>(
    invoke: () => Promise<Response>,
    signal?: AbortSignal,
  ): Promise<T[]> {
    let response: Response;

    try {
      response = await invoke();
    } catch (error) {
      // Preserve intentional cancellation so TanStack Query does not surface an error state.
      if (signal?.aborted) {
        throw error;
      }

      throw new ProgrammeFailure('network', '无法连接节目服务，请检查网络后重试', {
        cause: error,
      });
    }

    if (!response.ok) {
      throw await this.parseErrorResponse(response, signal);
    }

    let payload: unknown;

    try {
      payload = await response.json();
    } catch (error) {
      if (signal?.aborted) {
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

    return new ProgrammeFailure('http', `请求节目服务失败（HTTP ${response.status}）`, {
      httpStatus: response.status,
    });
  }
}

/**
 * Default shared client instance pointing at the current origin.
 */
export const programmeApi = new ProgrammeApiClient();
