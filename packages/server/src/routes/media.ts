import { Hono } from 'hono';
import type { Context } from 'hono';

import {
  MEDIA_REFERER,
  ProgrammeFailure,
  isTrustedMediaUrl,
  sanitizeVideoFilename,
  toApiErrorPayload,
  toAsciiFallbackFilename,
} from '@sctv/core';

import { cancelBodySafely, isTimeoutError } from '../upstream/stream-utils.js';

const FORWARDED_REQUEST_HEADERS = ['range', 'if-range'] as const;

// Explicit response header allowlist prevents upstream cookies, redirect targets,
// or internal server headers from leaking across the same-origin proxy boundary.
const ALLOWED_RESPONSE_HEADERS = [
  'content-type',
  'content-length',
  'content-range',
  'accept-ranges',
  'etag',
  'last-modified',
  'cache-control',
] as const;

const MP4_EXTENSION_PATTERN = /\.mp4$/i;
const LEADING_ASCII_DATE_PREFIX_PATTERN = /^(\d{4}-\d{2}-\d{2})_(.*)\.mp4$/s;
const DEFAULT_HEADERS_TIMEOUT_MS = 15_000;

/**
 * Dependencies injected into {@link createMediaRoutes}.
 */
export interface MediaRoutesDependencies {
  /** Custom `fetch` implementation used for upstream media requests (primarily for tests). */
  fetchImpl?: typeof fetch;
  /**
   * Maximum milliseconds to wait for upstream connect + response headers before
   * aborting with `504`. Cleared immediately once headers arrive so active
   * streaming bodies are never timed out. Defaults to `15_000`.
   */
  headersTimeoutMs?: number;
}

/**
 * Builds the minimal header set sent to upstream media CDNs. Client cookies,
 * authorization headers, and arbitrary referers are intentionally dropped.
 */
function buildUpstreamRequestHeaders(c: Context): Headers {
  const headers = new Headers();
  // SCTV media CDNs enforce hotlink protection requiring the official web Referer.
  headers.set('Referer', MEDIA_REFERER);

  for (const name of FORWARDED_REQUEST_HEADERS) {
    const value = c.req.header(name);

    if (value !== undefined && value.length > 0) {
      headers.set(name, value);
    }
  }

  return headers;
}

/**
 * Copies only allowlisted playback/caching headers from the upstream response.
 */
function buildDownstreamResponseHeaders(upstreamHeaders: Headers): Headers {
  const headers = new Headers();

  for (const name of ALLOWED_RESPONSE_HEADERS) {
    const value = upstreamHeaders.get(name);

    if (value !== null) {
      headers.set(name, value);
    }
  }

  headers.set('x-content-type-options', 'nosniff');
  return headers;
}

/**
 * Percent-encodes characters excluded from RFC 5987 `attr-char` that
 * `encodeURIComponent` leaves literal (`'`, `(`, `)`, `*`).
 */
function encodeRfc5987ValueChars(value: string): string {
  return encodeURIComponent(value).replace(
    /['()*]/g,
    (char) => `%${char.charCodeAt(0).toString(16).toUpperCase()}`,
  );
}

/**
 * Builds a dual ASCII fallback + RFC 5987 UTF-8 `Content-Disposition` header
 * value for forced downloads (`?download=1`). Both variants pass through
 * `@sctv/core` filename sanitizers to block header injection and illegal path characters.
 */
function buildContentDisposition(rawFilename: string | undefined): string {
  // Trim whitespace before stripping one trailing `.mp4` so callers passing
  // `foo.mp4 ` do not receive `foo.mp4.mp4`.
  const stem = (rawFilename ?? '').trim().replace(MP4_EXTENSION_PATTERN, '');
  const sanitizedFilename = sanitizeVideoFilename(stem);
  const datePrefixMatch = LEADING_ASCII_DATE_PREFIX_PATTERN.exec(sanitizedFilename);

  const asciiFallback =
    datePrefixMatch !== null && datePrefixMatch[1] !== undefined
      ? toAsciiFallbackFilename(datePrefixMatch[1], datePrefixMatch[2] ?? '')
      : toAsciiFallbackFilename(
          null,
          sanitizedFilename.replace(MP4_EXTENSION_PATTERN, ''),
        );

  const encodedFilename = encodeRfc5987ValueChars(sanitizedFilename);
  return `attachment; filename="${asciiFallback}"; filename*=UTF-8''${encodedFilename}`;
}

/**
 * Maps disallowed redirects and non-2xx upstream responses to structured JSON errors.
 * Meaningful client-facing statuses (`403`, `404`, `416`) are preserved verbatim;
 * redirects and other upstream failures map to `502`.
 */
function mapUpstreamErrorResponse(c: Context, upstream: Response): Response {
  const status = upstream.status;

  if (upstream.type === 'opaqueredirect' || (status >= 300 && status < 400)) {
    const failureOptions =
      status >= 300 && status < 400 ? { httpStatus: status } : undefined;
    return c.json(
      toApiErrorPayload(
        new ProgrammeFailure('http', '上游返回了不允许的重定向', failureOptions),
      ),
      502,
    );
  }

  const message =
    status === 404
      ? '媒体资源不存在或已过期'
      : status === 403
        ? '上游拒绝访问该媒体资源'
        : status === 416
          ? '请求的视频分段范围无效'
          : `上游媒体请求失败（HTTP ${status}）`;

  const failure = new ProgrammeFailure('http', message, { httpStatus: status });

  if (status === 403) {
    return c.json(toApiErrorPayload(failure), 403);
  }

  if (status === 404) {
    return c.json(toApiErrorPayload(failure), 404);
  }

  if (status === 416) {
    const contentRange = upstream.headers.get('content-range');

    if (contentRange !== null) {
      return c.json(toApiErrorPayload(failure), 416, {
        'content-range': contentRange,
      });
    }

    return c.json(toApiErrorPayload(failure), 416);
  }

  return c.json(toApiErrorPayload(failure), 502);
}

/**
 * Wraps the upstream response stream so downstream cancellation immediately
 * aborts the upstream fetch controller and cancels the upstream reader,
 * freeing the CDN socket without buffering unread bytes.
 */
function wrapUpstreamBody(
  body: ReadableStream<Uint8Array>,
  upstreamController: AbortController,
  cleanupAbortListener: () => void,
): ReadableStream<Uint8Array> {
  const reader = body.getReader();
  let cleanedUp = false;
  let cancelled = false;
  let released = false;

  const cleanup = () => {
    if (cleanedUp) {
      return;
    }

    cleanedUp = true;
    cleanupAbortListener();
  };

  const releaseReader = () => {
    if (released) {
      return;
    }

    released = true;
    reader.releaseLock();
  };

  return new ReadableStream<Uint8Array>({
    async pull(controller) {
      if (cancelled) {
        releaseReader();
        return;
      }

      try {
        const { done, value } = await reader.read();

        // Concurrent `cancel()` resolves pending reads with `{ done: true }`;
        // guard against calling `controller.close()` on a cancelled stream.
        if (cancelled) {
          releaseReader();
          return;
        }

        if (done) {
          cleanup();
          releaseReader();
          controller.close();
          return;
        }

        controller.enqueue(value);
      } catch (error) {
        cleanup();
        releaseReader();

        if (!cancelled) {
          controller.error(error);
        }
      }
    },
    async cancel(reason) {
      cancelled = true;
      cleanup();
      // Abort upstream before cancelling the reader so the underlying socket
      // closes immediately even if the readable stream still has queued chunks.
      upstreamController.abort(reason);

      try {
        await reader.cancel(reason);
      } catch {
        // Ignore secondary cancellation failures after aborting upstream.
      } finally {
        releaseReader();
      }
    },
  });
}

/**
 * Creates the streaming media proxy router mounted under `/media`.
 *
 * Security and lifecycle invariants:
 * - Strictly validates `?url=` with {@link isTrustedMediaUrl} before calling `fetch`
 *   to prevent SSRF (arbitrary hosts, loopback/IP literals, userinfo tricks, non-default ports).
 * - Disables redirect following (`redirect: 'manual'`) and rejects all 3xx responses with `502`
 *   so an allowlisted CDN cannot redirect the proxy to an untrusted host.
 * - Links a dedicated `AbortController` to `c.req.raw.signal` and to the downstream
 *   stream's `cancel()` callback so client disconnects tear down upstream transfers immediately.
 * - Passes through only allowlisted response headers and sanitizes forced-download filenames
 *   with both ASCII fallback and RFC 5987 UTF-8 encoding.
 */
export function createMediaRoutes(deps: MediaRoutesDependencies = {}): Hono {
  const app = new Hono();
  const fetchImpl = deps.fetchImpl ?? globalThis.fetch;
  const headersTimeoutMs = deps.headersTimeoutMs ?? DEFAULT_HEADERS_TIMEOUT_MS;

  const handleMediaRequest = async (c: Context): Promise<Response> => {
    const rawUrl = c.req.query('url');

    if (rawUrl === undefined || !isTrustedMediaUrl(rawUrl)) {
      return c.json(
        toApiErrorPayload(new ProgrammeFailure('malformed', '无效或不受信任的媒体地址')),
        400,
      );
    }

    const upstreamController = new AbortController();
    const requestSignal = c.req.raw.signal;

    const onRequestAbort = () => {
      upstreamController.abort(requestSignal.reason);
    };

    const cleanupAbortListener = () => {
      requestSignal.removeEventListener('abort', onRequestAbort);
    };

    if (requestSignal.aborted) {
      upstreamController.abort(requestSignal.reason);
    } else {
      requestSignal.addEventListener('abort', onRequestAbort, { once: true });
    }

    let upstream: Response;
    let headersTimeoutId: ReturnType<typeof setTimeout> | undefined;

    try {
      // Bound only the upstream connect + response-headers handshake so hung
      // CDN edges fail fast with 504 without interrupting active MP4 streaming.
      if (!upstreamController.signal.aborted && headersTimeoutMs > 0) {
        headersTimeoutId = setTimeout(() => {
          upstreamController.abort(
            new DOMException('Upstream media headers timed out', 'TimeoutError'),
          );
        }, headersTimeoutMs);
      }

      // Call through a detached reference so `this` is not bound to any container object.
      const fetchFn = fetchImpl;
      upstream = await fetchFn(rawUrl, {
        method: c.req.method,
        headers: buildUpstreamRequestHeaders(c),
        redirect: 'manual',
        signal: upstreamController.signal,
      });
    } catch (error) {
      cleanupAbortListener();

      if (
        isTimeoutError(error) ||
        isTimeoutError(upstreamController.signal.reason)
      ) {
        return c.json(
          toApiErrorPayload(
            new ProgrammeFailure('timeout', '上游媒体请求超时', { cause: error }),
          ),
          504,
        );
      }

      const message = requestSignal.aborted ? '请求已取消' : '上游媒体连接失败';
      return c.json(
        toApiErrorPayload(new ProgrammeFailure('network', message, { cause: error })),
        502,
      );
    } finally {
      if (headersTimeoutId !== undefined) {
        clearTimeout(headersTimeoutId);
      }
    }

    if (
      upstream.type === 'opaqueredirect' ||
      (upstream.status >= 300 && upstream.status < 400) ||
      !upstream.ok
    ) {
      cleanupAbortListener();
      await cancelBodySafely(upstream.body);
      return mapUpstreamErrorResponse(c, upstream);
    }

    const headers = buildDownstreamResponseHeaders(upstream.headers);

    if (c.req.query('download') === '1') {
      headers.set('content-disposition', buildContentDisposition(c.req.query('filename')));
    }

    if (c.req.method === 'HEAD' || upstream.body === null) {
      cleanupAbortListener();
      await cancelBodySafely(upstream.body);
      return new Response(null, {
        status: upstream.status,
        headers,
      });
    }

    const responseStream = wrapUpstreamBody(
      upstream.body,
      upstreamController,
      cleanupAbortListener,
    );

    return new Response(responseStream, {
      status: upstream.status,
      headers,
    });
  };

  app.get('/video', handleMediaRequest);
  app.on('HEAD', '/video', handleMediaRequest);

  return app;
}
