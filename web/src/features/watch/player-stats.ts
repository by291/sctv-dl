/**
 * Lightweight video telemetry helpers powering the player's "视频信息" panel
 * using native `<video>` APIs (`getVideoPlaybackQuality`, `buffered`) plus
 * on-demand `HEAD /media/video` metadata (`Content-Length` / `Content-Type`).
 */

export interface MediaHeadMetadata {
  contentLength: number | null;
  contentType: string | null;
}

export interface PlayerVideoStats {
  qualityLabel: string;
  resolution: string;
  bitrateLabel: string;
  fileSizeLabel: string;
  mimeType: string;
  framesLabel: string;
  bufferLabel: string;
  durationSeconds: number;
  playbackRate: number;
  sourceHost: string;
}

/** Formats a byte count into human-readable `KB` / `MB` / `GB`. */
export function formatByteSize(bytes: number | null): string {
  if (bytes === null || !Number.isFinite(bytes) || bytes <= 0) {
    return '--';
  }

  const units = ['B', 'KB', 'MB', 'GB'] as const;
  let value = bytes;
  let unitIndex = 0;

  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex += 1;
  }

  const decimals = unitIndex >= 2 ? 1 : 0;
  return `${value.toFixed(decimals)} ${units[unitIndex]}`;
}

/** Computes average stream bitrate (`Content-Length * 8 / duration`) in `kbps` or `Mbps`. */
export function formatAverageBitrate(bytes: number | null, durationSeconds: number): string {
  if (
    bytes === null ||
    !Number.isFinite(bytes) ||
    bytes <= 0 ||
    !Number.isFinite(durationSeconds) ||
    durationSeconds <= 0
  ) {
    return '--';
  }

  const bps = (bytes * 8) / durationSeconds;
  if (bps >= 1_000_000) {
    return `${(bps / 1_000_000).toFixed(2)} Mbps`;
  }

  return `${Math.round(bps / 1000)} kbps`;
}

/** Extracts the hostname from a media URL for display without leaking full paths. */
export function extractMediaHost(rawUrl: string | null): string {
  if (!rawUrl) {
    return '--';
  }

  try {
    return new URL(rawUrl).hostname || '--';
  } catch {
    return '--';
  }
}

/** Reads rendered & dropped frame counts via `HTMLVideoElement.getVideoPlaybackQuality`. */
export function readFrameStatsLabel(video: HTMLVideoElement | null): string {
  if (!video || typeof video.getVideoPlaybackQuality !== 'function') {
    return '--';
  }

  const quality = video.getVideoPlaybackQuality();
  const total = Number.isFinite(quality.totalVideoFrames) ? quality.totalVideoFrames : 0;
  const dropped = Number.isFinite(quality.droppedVideoFrames) ? quality.droppedVideoFrames : 0;
  return `${dropped} / ${total} 帧`;
}

/** Summarizes buffered runway ahead of the current playback position. */
export function readBufferLabel(video: HTMLVideoElement | null): string {
  if (!video) {
    return '--';
  }

  const duration = Number.isFinite(video.duration) && video.duration > 0 ? video.duration : 0;
  const currentTime = Number.isFinite(video.currentTime) ? video.currentTime : 0;
  const buffered = video.buffered;

  if (!buffered || buffered.length === 0) {
    return '0 秒';
  }

  let aheadSeconds = 0;
  let maxBufferedEnd = 0;

  for (let i = 0; i < buffered.length; i += 1) {
    const start = buffered.start(i);
    const end = buffered.end(i);
    if (end > maxBufferedEnd) {
      maxBufferedEnd = end;
    }
    if (currentTime >= start - 0.5 && currentTime <= end) {
      aheadSeconds = Math.max(0, end - currentTime);
    }
  }

  const roundedAhead = Math.round(aheadSeconds);
  if (duration > 0) {
    const pct = Math.min(100, Math.round((maxBufferedEnd / duration) * 100));
    return `余 ${roundedAhead} 秒 (${pct}%)`;
  }

  return `余 ${roundedAhead} 秒`;
}

/**
 * Fetches `Content-Length` and `Content-Type` for the active stream via an
 * on-demand `HEAD` request (zero body transfer on `@sctv/server`).
 */
export async function probeMediaHeadMetadata(
  streamUrl: string,
  signal?: AbortSignal,
): Promise<MediaHeadMetadata> {
  try {
    const response = await fetch(streamUrl, {
      method: 'HEAD',
      ...(signal ? { signal } : {}),
    });
    if (!response.ok) {
      return { contentLength: null, contentType: null };
    }

    const rawLength = response.headers.get('content-length');
    const parsedLength = rawLength !== null ? Number(rawLength) : Number.NaN;
    const contentLength = Number.isFinite(parsedLength) && parsedLength > 0 ? parsedLength : null;

    const rawType = response.headers.get('content-type');
    const contentType = rawType ? (rawType.split(';')[0]?.trim() ?? null) : null;

    return { contentLength, contentType };
  } catch {
    return { contentLength: null, contentType: null };
  }
}

/** Assembles a display-ready snapshot of all live + probed video telemetry. */
export function buildPlayerVideoStats(params: {
  video: HTMLVideoElement | null;
  qualityLabel: string;
  playbackRate: number;
  rawMediaUrl: string | null;
  headMeta: MediaHeadMetadata | null;
  headLoading: boolean;
}): PlayerVideoStats {
  const { video, qualityLabel, playbackRate, rawMediaUrl, headMeta, headLoading } = params;
  const width = video?.videoWidth ?? 0;
  const height = video?.videoHeight ?? 0;
  const durationSeconds =
    video && Number.isFinite(video.duration) && video.duration > 0 ? video.duration : 0;

  return {
    qualityLabel,
    resolution: width > 0 && height > 0 ? `${width} × ${height}` : '--',
    bitrateLabel: headLoading
      ? '检测中…'
      : formatAverageBitrate(headMeta?.contentLength ?? null, durationSeconds),
    fileSizeLabel: headLoading ? '检测中…' : formatByteSize(headMeta?.contentLength ?? null),
    mimeType: headMeta?.contentType ?? (headLoading ? '检测中…' : 'video/mp4'),
    framesLabel: readFrameStatsLabel(video),
    bufferLabel: readBufferLabel(video),
    durationSeconds,
    playbackRate,
    sourceHost: extractMediaHost(rawMediaUrl),
  };
}
