import { ProgrammeFailure } from '@sctv/core';

const CONTENT_LENGTH_PATTERN = /^\d+$/;
const utf8Decoder = new TextDecoder('utf-8', { fatal: true });

/**
 * Returns `true` when an upstream `fetch` error represents an `AbortSignal.timeout`
 * timeout failure across both DOMException and Error runtimes.
 */
export function isTimeoutError(error: unknown): boolean {
  return (
    (typeof DOMException !== 'undefined' &&
      error instanceof DOMException &&
      error.name === 'TimeoutError') ||
    (error instanceof Error && error.name === 'TimeoutError')
  );
}

/**
 * Cancels an upstream response body stream without letting teardown errors
 * mask the primary response or failure.
 */
export async function cancelBodySafely(body: ReadableStream<Uint8Array> | null): Promise<void> {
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
 * Classifies transport/abort failures, separating timeout deadlines (`timeout`)
 * from caller-initiated cancellations or general network errors (`network`).
 */
export function classifyTransportError(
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
 * Fails fast when the upstream `Content-Length` header already exceeds
 * `maxBodyBytes`, cancelling the body stream before buffering any bytes.
 */
async function assertDeclaredLengthWithinLimit(
  response: Response,
  maxBodyBytes: number,
): Promise<void> {
  const rawLength = response.headers.get('content-length')?.trim();

  if (!rawLength || !CONTENT_LENGTH_PATTERN.test(rawLength)) {
    return;
  }

  if (Number(rawLength) > maxBodyBytes) {
    await cancelBodySafely(response.body);
    throw new ProgrammeFailure('malformed', '上游响应体积超过限制');
  }
}

/**
 * Reads an upstream response stream up to `maxBodyBytes`, enforcing abort and
 * timeout signals mid-stream, and decodes the payload strictly as UTF-8 text.
 */
export async function readBoundedUtf8Body(
  response: Response,
  options: {
    maxBodyBytes: number;
    combinedSignal: AbortSignal;
    timeoutSignal: AbortSignal;
    userSignal?: AbortSignal | undefined;
  },
): Promise<string> {
  const { maxBodyBytes, combinedSignal, timeoutSignal, userSignal } = options;

  await assertDeclaredLengthWithinLimit(response, maxBodyBytes);

  if (response.body === null) {
    throw new ProgrammeFailure('malformed', '上游响应体为空');
  }

  const reader = response.body.getReader();
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;

  // Cancel the reader immediately on timeout or caller abort so stalled streams
  // never hang indefinitely waiting on `reader.read()`.
  const handleAbort = () => {
    reader.cancel(combinedSignal.reason).catch(() => {});
  };

  if (combinedSignal.aborted) {
    handleAbort();
    reader.releaseLock();
    throw classifyTransportError(combinedSignal.reason, timeoutSignal, userSignal);
  }

  combinedSignal.addEventListener('abort', handleAbort, { once: true });

  let rawBytes: Uint8Array;

  try {
    while (true) {
      if (combinedSignal.aborted) {
        throw classifyTransportError(combinedSignal.reason, timeoutSignal, userSignal);
      }

      const { done, value } = await reader.read();

      // Web Streams resolves pending reads with `{ done: true }` when cancelled;
      // re-check abort state before treating `done` as a complete response body.
      if (combinedSignal.aborted) {
        throw classifyTransportError(combinedSignal.reason, timeoutSignal, userSignal);
      }

      if (done) {
        break;
      }

      totalBytes += value.byteLength;

      if (totalBytes > maxBodyBytes) {
        await reader.cancel('Response body exceeded maximum allowed bytes').catch(() => {});
        throw new ProgrammeFailure('malformed', '上游响应体积超过限制');
      }

      chunks.push(value);
    }

    rawBytes = concatChunks(chunks, totalBytes);
  } catch (error) {
    if (error instanceof ProgrammeFailure) {
      throw error;
    }

    throw classifyTransportError(error, timeoutSignal, userSignal);
  } finally {
    combinedSignal.removeEventListener('abort', handleAbort);
    reader.releaseLock();
  }

  try {
    return utf8Decoder.decode(rawBytes);
  } catch (error) {
    throw new ProgrammeFailure('malformed', '上游响应包含无效的 UTF-8 字节', {
      cause: error,
    });
  }
}
