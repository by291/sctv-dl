import { sanitizeVideoFilename } from './filename.js';
import { MEDIA_REFERER } from './models.js';

const CONTROL_CHARACTERS_PATTERN = /[\u0000-\u001f\u007f]/g;

/**
 * Minimal item metadata needed to generate download manifests and scripts.
 */
export interface DownloadExportItem {
  id: string;
  title: string;
  date?: string | null | undefined;
  videoUrl: string;
}

/**
 * Strips ASCII control characters (`\r`, `\n`, `\t`, `\0`, etc.) so untrusted
 * URLs or header values cannot split lines and inject extra `aria2c` options
 * or corrupt line-oriented URL exports.
 */
function sanitizeSingleLineValue(raw: string): string {
  return raw.replace(CONTROL_CHARACTERS_PATTERN, '');
}

/**
 * Wraps an arbitrary string in POSIX single quotes (`'...'`) and escapes every
 * embedded single quote as `'\''`. Inside single quotes, bash performs no
 * variable expansion, command substitution, globbing, or backslash escaping.
 */
function quotePosixShellArg(value: string): string {
  return `'${value.replaceAll("'", "'\\''")}'`;
}

/**
 * Formats items into an `aria2c -i` input file, pairing each single-line media
 * URL with the required upstream `Referer` header and a sanitized `out` filename.
 */
export function exportAria2Input(items: readonly DownloadExportItem[]): string {
  if (items.length === 0) {
    return '';
  }

  const refererHeaderLine = `  header=Referer: ${sanitizeSingleLineValue(MEDIA_REFERER)}`;

  return items
    .map((item) => {
      const safeUrl = sanitizeSingleLineValue(item.videoUrl);
      const filename = sanitizeVideoFilename(item.title, item.date);

      return [safeUrl, refererHeaderLine, `  out=${filename}`].join('\n');
    })
    .join('\n');
}

/**
 * Generates an executable `bash` download script using `curl -L --fail --continue-at -`,
 * the required `Referer` header, and strict POSIX single-quote escaping for all
 * user-derived filenames and URLs.
 */
export function exportCurlScript(items: readonly DownloadExportItem[]): string {
  const refererArg = quotePosixShellArg(`Referer: ${sanitizeSingleLineValue(MEDIA_REFERER)}`);
  const headerLines = ['#!/usr/bin/env bash', 'set -euo pipefail'];

  const commandLines = items.map((item) => {
    const safeUrl = sanitizeSingleLineValue(item.videoUrl);
    const filename = sanitizeVideoFilename(item.title, item.date);

    return [
      'curl -L --fail --continue-at -',
      `-H ${refererArg}`,
      `-o ${quotePosixShellArg(filename)}`,
      '--',
      quotePosixShellArg(safeUrl),
    ].join(' ');
  });

  return `${[...headerLines, ...commandLines].join('\n')}\n`;
}

/**
 * Joins sanitized single-line media URLs with newline separators for clipboard
 * export or plain-text download managers.
 */
export function exportRawUrls(items: readonly DownloadExportItem[]): string {
  return items.map((item) => sanitizeSingleLineValue(item.videoUrl)).join('\n');
}
