import { ProgrammeFailure } from '@sctv/core';
import type { BroadcastDate, Programme, ProgrammeContent } from '@sctv/core';

import {
  DEFAULT_REQUEST_TIMEOUT_MS,
  MAXIMUM_METADATA_BODY_BYTES,
  UPSTREAM_API_ORIGIN,
} from './constants.js';
import { parseContents, parseDates, parseEnvelope, parseProgrammes } from './parsers.js';
import { cancelBodySafely, classifyTransportError, readBoundedUtf8Body } from './stream-utils.js';
import { validateEntityId } from './validators.js';

const PROGRAMMES_PAGE_SIZE = 100;

/**
 * Configuration overrides for {@link UpstreamProgrammeClient}.
 */
export interface ProgrammeClientOptions {
  /** Custom `fetch` implementation used for upstream requests (primarily for tests). */
  fetchImpl?: typeof fetch;
  /** Upstream metadata API origin; defaults to {@link UPSTREAM_API_ORIGIN}. */
  origin?: string;
  /** Per-request timeout deadline in milliseconds; defaults to {@link DEFAULT_REQUEST_TIMEOUT_MS}. */
  timeoutMs?: number;
  /** Maximum buffered response size in bytes; defaults to {@link MAXIMUM_METADATA_BODY_BYTES}. */
  maxBodyBytes?: number;
}

/**
 * HTTP client for the SCTV upstream metadata API (`gw.scgchc.com`).
 *
 * Security and reliability invariants:
 * - Entity IDs are validated against {@link validateEntityId} before URL construction.
 * - Redirects are rejected (`redirect: 'manual'`) to prevent SSRF or off-host hops.
 * - Every request links caller `AbortSignal` with a strict timeout deadline.
 * - Response bodies are capped at `maxBodyBytes` during streaming before decoding.
 */
export class UpstreamProgrammeClient {
  private readonly fetchImpl: typeof fetch;
  private readonly origin: string;
  private readonly timeoutMs: number;
  private readonly maxBodyBytes: number;

  constructor(options: ProgrammeClientOptions = {}) {
    const timeoutMs = options.timeoutMs ?? DEFAULT_REQUEST_TIMEOUT_MS;
    const maxBodyBytes = options.maxBodyBytes ?? MAXIMUM_METADATA_BODY_BYTES;

    if (!Number.isFinite(timeoutMs) || timeoutMs <= 0) {
      throw new RangeError('timeoutMs must be a positive finite number');
    }

    if (!Number.isInteger(maxBodyBytes) || maxBodyBytes < 1) {
      throw new RangeError('maxBodyBytes must be a positive integer');
    }

    this.fetchImpl = options.fetchImpl ?? globalThis.fetch;
    this.origin = (options.origin ?? UPSTREAM_API_ORIGIN).replace(/\/+$/, '');
    this.timeoutMs = timeoutMs;
    this.maxBodyBytes = maxBodyBytes;
  }

  /**
   * Fetches and normalizes the programme catalogue (`page=0&size=100`).
   */
  async programmes(signal?: AbortSignal): Promise<Programme[]> {
    const payload = await this.requestJson(
      `/app/v1/programs?page=0&size=${PROGRAMMES_PAGE_SIZE}`,
      signal,
    );
    return parseProgrammes(parseEnvelope(payload));
  }

  /**
   * Fetches and normalizes broadcast dates for a programme in upstream order.
   * Duplicate calendar dates are preserved because they represent distinct editions.
   */
  async dates(programmeId: string, signal?: AbortSignal): Promise<BroadcastDate[]> {
    const safeProgrammeId = validateEntityId(programmeId);
    const payload = await this.requestJson(
      `/app/v1/programs/${encodeURIComponent(safeProgrammeId)}/dates/list`,
      signal,
    );
    return parseDates(parseEnvelope(payload));
  }

  /**
   * Fetches and normalizes video items for a specific programme broadcast edition.
   */
  async contents(
    programmeId: string,
    dateId: string,
    signal?: AbortSignal,
  ): Promise<ProgrammeContent[]> {
    const safeProgrammeId = validateEntityId(programmeId);
    const safeDateId = validateEntityId(dateId);
    const payload = await this.requestJson(
      `/app/v1/programs/${encodeURIComponent(safeProgrammeId)}/dates/${encodeURIComponent(safeDateId)}/contents/list`,
      signal,
    );
    return parseContents(parseEnvelope(payload));
  }

  private async requestJson(path: string, signal?: AbortSignal): Promise<unknown> {
    const url = new URL(path, this.origin).toString();
    const timeoutSignal = AbortSignal.timeout(this.timeoutMs);
    const combinedSignal =
      signal !== undefined ? AbortSignal.any([signal, timeoutSignal]) : timeoutSignal;

    // Invoke via local binding so `this` is never bound to this client instance.
    const fetchFn = this.fetchImpl;
    let response: Response;

    try {
      response = await fetchFn(url, {
        method: 'GET',
        headers: { Accept: 'application/json' },
        redirect: 'manual',
        signal: combinedSignal,
      });
    } catch (error) {
      throw classifyTransportError(error, timeoutSignal, signal);
    }

    if (response.type === 'opaqueredirect' || (response.status >= 300 && response.status < 400)) {
      await cancelBodySafely(response.body);
      throw new ProgrammeFailure('http', '上游返回了不允许的重定向', {
        httpStatus: response.status,
      });
    }

    if (!response.ok) {
      await cancelBodySafely(response.body);
      throw new ProgrammeFailure('http', `上游请求失败（HTTP ${response.status}）`, {
        httpStatus: response.status,
      });
    }

    const text = await readBoundedUtf8Body(response, {
      maxBodyBytes: this.maxBodyBytes,
      combinedSignal,
      timeoutSignal,
      userSignal: signal,
    });

    try {
      return JSON.parse(text) as unknown;
    } catch (error) {
      throw new ProgrammeFailure('malformed', '上游响应不是有效的 JSON', {
        cause: error,
      });
    }
  }
}
