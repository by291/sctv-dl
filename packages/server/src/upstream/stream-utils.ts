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
export async function cancelBodySafely(
  body: ReadableStream<Uint8Array> | null,
): Promise<void> {
  if (body === null) {
    return;
  }

  try {
    await body.cancel();
  } catch {
    // Ignore secondary stream cancellation failures.
  }
}
