/**
 * Triggers a browser file download via a transient hidden anchor element.
 * Centralizing this helper keeps single-file downloads and paced batch
 * downloads consistent across features and unit tests.
 */
export function triggerBrowserDownload(url: string, filename: string): void {
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = filename;
  anchor.rel = 'noopener';
  anchor.style.display = 'none';

  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
}

export interface PacedDownloadItem {
  url: string;
  filename: string;
}

export interface PacedDownloadOptions {
  /** Delay between consecutive downloads so browsers do not coalesce them. Defaults to `350` ms. */
  intervalMs?: number | undefined;
  /** Invoked once all queued downloads have been dispatched. */
  onComplete?: ((total: number) => void) | undefined;
}

const DEFAULT_BATCH_DOWNLOAD_INTERVAL_MS = 350;

/**
 * Dispatches browser downloads sequentially spaced apart by `intervalMs` and
 * returns a cancellation handle that clears any pending timer.
 */
export function dispatchPacedDownloads(
  queue: readonly PacedDownloadItem[],
  options: PacedDownloadOptions = {},
): () => void {
  if (queue.length === 0) {
    return () => {};
  }

  const intervalMs = options.intervalMs ?? DEFAULT_BATCH_DOWNLOAD_INTERVAL_MS;
  let timerId: ReturnType<typeof setTimeout> | null = null;
  let cancelled = false;

  const dispatchNext = (index: number) => {
    if (cancelled) {
      return;
    }

    const entry = queue[index];
    if (!entry) {
      return;
    }

    triggerBrowserDownload(entry.url, entry.filename);

    if (index + 1 < queue.length) {
      timerId = setTimeout(() => dispatchNext(index + 1), intervalMs);
    } else {
      timerId = null;
      options.onComplete?.(queue.length);
    }
  };

  dispatchNext(0);

  return () => {
    cancelled = true;
    if (timerId !== null) {
      clearTimeout(timerId);
      timerId = null;
    }
  };
}
