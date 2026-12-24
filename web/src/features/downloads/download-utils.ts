/**
 * Triggers a browser file download via a transient hidden anchor element.
 * Centralizing this helper keeps single-file downloads, paced batch downloads,
 * and command-script saves consistent across features and unit tests.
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

/**
 * Downloads generated plain-text content (`.txt` / `.sh`) using a temporary
 * Blob URL and revokes it immediately on the next tick.
 */
export function triggerTextFileDownload(
  content: string,
  filename: string,
  mimeType = 'text/plain;charset=utf-8',
): void {
  const blob = new Blob([content], { type: mimeType });
  const objectUrl = URL.createObjectURL(blob);

  try {
    triggerBrowserDownload(objectUrl, filename);
  } finally {
    URL.revokeObjectURL(objectUrl);
  }
}
