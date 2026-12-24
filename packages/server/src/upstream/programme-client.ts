import type { BroadcastDate, Programme, ProgrammeContent } from '@sctv/core';
import {
  DEFAULT_REQUEST_TIMEOUT_MS,
  MAXIMUM_METADATA_BODY_BYTES,
  ProgrammeFailure,
  UPSTREAM_API_ORIGIN,
  parseContents,
  parseDates,
  parseEnvelope,
  parseProgrammes,
  validateEntityId,
} from '@sctv/core';

const CONTENT_LENGTH_PATTERN = /^\d+$/;
const utf8Decoder = new TextDecoder('utf-8', { fatal: true });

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

function isTimeoutError(error: unknown): boolean {
  return (
    (typeof DOMException !== 'undefined' &&
      error instanceof DOMException &&
      error.name === 'TimeoutError') ||
    (error instanceof Error && error.name === 'TimeoutError')
  );
}

/**
 * Cancels a response body without letting teardown errors mask the primary failure.
 */
async function cancelBodySafely(body: ReadableStream<Uint8Array> | null): Promise<void> {
  if (body === null) {
    return;
  }

  try {
    await body.cancel();
  } catch {
    // Ignore secondary stream cancellation failures.
  }
}

/**
 * Concatenates streamed byte chunks into a single buffer before UTF-8 decoding
 * so multi-byte characters split across chunk boundaries decode accurately.
 */
function concatChunks(chunks: readonly Uint8Array[], totalBytes: number): Uint8Array {
  const combined = new Uint8Array(totalBytes);
  let offset = 0;

  for (const chunk of chunks) {
    combined.set(chunk, offset);
    offset += chunk.byteLength;
  }

  return combined;
}

/**
 * HTTP client for the SCTV upstream metadata API (`gw.scgchc.com`).
 *
 * Security and reliability invariants:
 * - Entity IDs are validated against {@link validateEntityId} before URL construction.
 * - Redirects are rejected (`redirect: 'manual'`) to prevent SSRF or off-host hops.
 * - Every request links caller `AbortSignal` with an enforced timeout deadline via
 *   `AbortSignal.any([signal, AbortSignal.timeout(timeoutMs)])`.
 * - Response bodies are capped at `maxBodyBytes` both via `Content-Length` pre-check
 *   and during chunk-by-chunk streaming before UTF-8 decoding or `JSON.parse`.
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
    const payload = await this.requestJson('/app/v1/programs?page=0&size=100', signal);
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

  /**
   * Executes a bounded, non-redirecting GET request against the configured origin
   * and parses the UTF-8 JSON body.
   */
  private async requestJson(path: string, signal?: AbortSignal): Promise<unknown> {
    const url = new URL(path, this.origin).toString();
    const timeoutSignal = AbortSignal.timeout(this.timeoutMs);
    const combinedSignal =
      signal !== undefined ? AbortSignal.any([signal, timeoutSignal]) : timeoutSignal;

    // Call through a detached reference so `this` is not bound to this client instance.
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
      throw this.classifyTransportError(error, timeoutSignal, signal);
    }

    if (
      response.type === 'opaqueredirect' ||
      (response.status >= 300 && response.status < 400)
    ) {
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

    await this.assertDeclaredLengthWithinLimit(response);

    const rawBytes = await this.readBodyWithinLimit(response, combinedSignal, timeoutSignal, signal);
    let text: string;

    try {
      text = utf8Decoder.decode(rawBytes);
    } catch (error) {
      throw new ProgrammeFailure('malformed', '上游响应包含无效的 UTF-8 字节', {
        cause: error,
      });
    }

    try {
      return JSON.parse(text) as unknown;
    } catch (error) {
      throw new ProgrammeFailure('malformed', '上游响应不是有效的 JSON', {
        cause: error,
      });
    }
  }

  /**
   * Fails fast when the upstream `Content-Length` header already exceeds `maxBodyBytes`,
   * cancelling the underlying stream so no oversized payload is buffered.
   */
  private async assertDeclaredLengthWithinLimit(response: Response): Promise<void> {
    const rawLength = response.headers.get('content-length')?.trim();

    if (rawLength === undefined || rawLength.length === 0) {
      return;
    }

    if (!CONTENT_LENGTH_PATTERN.test(rawLength)) {
      return;
    }

    const declaredBytes = Number(rawLength);

    if (declaredBytes > this.maxBodyBytes) {
      await cancelBodySafely(response.body);
      throw new ProgrammeFailure('malformed', '上游响应体积超过限制');
    }
  }

  /**
   * Reads `response.body` chunk by chunk, enforcing `maxBodyBytes` and aborting
   * the stream immediately when the cap is exceeded or the combined signal fires.
   */
  private async readBodyWithinLimit(
    response: Response,
    combinedSignal: AbortSignal,
    timeoutSignal: AbortSignal,
    userSignal?: AbortSignal,
  ): Promise<Uint8Array> {
    if (response.body === null) {
      throw new ProgrammeFailure('malformed', '上游响应体为空');
    }

    const reader = response.body.getReader();
    const chunks: Uint8Array[] = [];
    let totalBytes = 0;

    // Abort listener guarantees even custom/stalled streams stop waiting on timeout or cancel.
    const handleAbort = () => {
      reader.cancel(combinedSignal.reason).catch(() => {});
    };

    if (combinedSignal.aborted) {
      handleAbort();
      reader.releaseLock();
      throw this.classifyTransportError(combinedSignal.reason, timeoutSignal, userSignal);
    }

    combinedSignal.addEventListener('abort', handleAbort, { once: true });

    try {
      while (true) {
        if (combinedSignal.aborted) {
          throw this.classifyTransportError(
            combinedSignal.reason,
            timeoutSignal,
            userSignal,
          );
        }

        const { done, value } = await reader.read();

        // Web Streams resolves pending reads with `{ done: true }` when cancelled,
        // so re-check abort state before treating `done` as a complete body.
        if (combinedSignal.aborted) {
          throw this.classifyTransportError(
            combinedSignal.reason,
            timeoutSignal,
            userSignal,
          );
        }

        if (done) {
          break;
        }

        totalBytes += value.byteLength;

        if (totalBytes > this.maxBodyBytes) {
          await reader.cancel('Response body exceeded maximum allowed bytes').catch(() => {});
          throw new ProgrammeFailure('malformed', '上游响应体积超过限制');
        }

        chunks.push(value);
      }

      return concatChunks(chunks, totalBytes);
    } catch (error) {
      if (error instanceof ProgrammeFailure) {
        throw error;
      }

      throw this.classifyTransportError(error, timeoutSignal, userSignal);
    } finally {
      combinedSignal.removeEventListener('abort', handleAbort);
      reader.releaseLock();
    }
  }

  /**
   * Distinguishes timeout deadlines from caller-initiated cancellations and
   * general transport errors so HTTP routes can map `timeout` to 504 cleanly.
   */
  private classifyTransportError(
    error: unknown,
    timeoutSignal: AbortSignal,
    userSignal?: AbortSignal,
  ): ProgrammeFailure {
    if (error instanceof ProgrammeFailure) {
      return error;
    }

    if (timeoutSignal.aborted || isTimeoutError(error)) {
      return new ProgrammeFailure('timeout', '上游请求超时', { cause: error });
    }

    if (userSignal?.aborted === true) {
      return new ProgrammeFailure('network', '请求已取消', { cause: error });
    }

    return new ProgrammeFailure('network', '上游网络连接失败', { cause: error });
  }
}
