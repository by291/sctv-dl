import { z } from 'zod';

import { ProgrammeFailure } from './failure.js';
import type { BroadcastDate, Programme, ProgrammeContent } from './models.js';
import {
  ENTITY_ID_PATTERN,
  isTrustedMediaUrl,
  normalizeCoverUrl,
} from './validators.js';

const DEFAULT_UPSTREAM_ERROR_MESSAGE = '节目服务暂时不可用';
const ISO_DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;

const envelopeSchema = z.object({
  rs: z.number(),
  error: z.string().nullable().optional(),
  data: z.unknown().optional(),
});

const rawProgrammeSchema = z.object({
  id: z.string().regex(ENTITY_ID_PATTERN),
  name: z.string().trim().min(1),
  cover: z.unknown().optional(),
});

const programmesContainerSchema = z.object({
  records: z.array(rawProgrammeSchema),
});

const rawDateSchema = z.object({
  id: z.string().regex(ENTITY_ID_PATTERN),
  date: z.string().regex(ISO_DATE_PATTERN),
});

const datesSchema = z.array(rawDateSchema);

const rawContentSchema = z.object({
  id: z.string().regex(ENTITY_ID_PATTERN),
  title: z.string().trim().min(1),
  cover: z.unknown().optional(),
  video: z.unknown().optional(),
  videoStandard: z.unknown().optional(),
  pubTime: z.unknown().optional(),
});

const contentsSchema = z.array(rawContentSchema);

/**
 * Validates and extracts a trusted media URL from an optional upstream field.
 * Invalid, empty, or untrusted entries degrade to `null` rather than throwing.
 */
function normalizeOptionalMediaUrl(raw: unknown): string | null {
  if (typeof raw !== 'string') {
    return null;
  }

  const trimmed = raw.trim();

  if (!isTrustedMediaUrl(trimmed)) {
    return null;
  }

  return trimmed;
}

/**
 * Normalizes optional string metadata (such as `pubTime`), converting empty or
 * non-string values to `null`.
 */
function normalizeOptionalText(raw: unknown): string | null {
  if (typeof raw !== 'string') {
    return null;
  }

  const trimmed = raw.trim();
  return trimmed.length > 0 ? trimmed : null;
}

/**
 * Validates the common upstream `{ rs, error?, data? }` envelope and returns `data`.
 *
 * - Non-object envelopes, missing/non-numeric `rs`, or `rs === 200` without `data`
 *   throw `ProgrammeFailure('malformed', ...)`.
 * - Any `rs !== 200` throws `ProgrammeFailure('business', ...)`, falling back to
 *   `'节目服务暂时不可用'` when `error` is missing, null, or blank.
 */
export function parseEnvelope(raw: unknown): unknown {
  const parsed = envelopeSchema.safeParse(raw);

  if (!parsed.success) {
    throw new ProgrammeFailure('malformed', '上游响应格式异常');
  }

  const { rs, error, data } = parsed.data;

  if (rs !== 200) {
    const message = normalizeOptionalText(error) ?? DEFAULT_UPSTREAM_ERROR_MESSAGE;
    throw new ProgrammeFailure('business', message);
  }

  // Require an own `data` property with a defined value so `{ rs: 200 }` fails loudly
  // while valid empty collections like `{ rs: 200, data: [] }` pass through.
  if (
    typeof raw !== 'object' ||
    raw === null ||
    !Object.hasOwn(raw, 'data') ||
    data === undefined
  ) {
    throw new ProgrammeFailure('malformed', '上游响应缺少数据字段');
  }

  return data;
}

/**
 * Parses the paginated programmes payload (`{ records, ... }`) into normalized
 * {@link Programme} records while preserving 19-digit string IDs verbatim.
 *
 * @throws {ProgrammeFailure} With `kind: 'malformed'` when container or record shape is invalid.
 */
export function parseProgrammes(data: unknown): Programme[] {
  const parsed = programmesContainerSchema.safeParse(data);

  if (!parsed.success) {
    throw new ProgrammeFailure('malformed', '节目列表数据格式异常');
  }

  return parsed.data.records.map((record) => ({
    id: record.id,
    name: record.name,
    coverUrl: normalizeCoverUrl(record.cover),
  }));
}

/**
 * Parses the broadcast-dates array in upstream order without deduplicating calendar dates
 * (duplicate dates represent distinct broadcast editions in real SCTV archives).
 *
 * @throws {ProgrammeFailure} With `kind: 'malformed'` when input is not a valid date array.
 */
export function parseDates(data: unknown): BroadcastDate[] {
  const parsed = datesSchema.safeParse(data);

  if (!parsed.success) {
    throw new ProgrammeFailure('malformed', '播出日期数据格式异常');
  }

  return parsed.data.map((entry) => ({
    id: entry.id,
    date: entry.date,
  }));
}

/**
 * Parses a broadcast edition's contents array into normalized {@link ProgrammeContent} entries.
 *
 * Container shape and required `id`/`title` fields are validated strictly, whereas missing
 * or untrusted `video` and `videoStandard` URLs degrade only the affected item (`videoUrl: null,
 * playable: false`) so valid sibling clips for the same day stay accessible.
 *
 * @throws {ProgrammeFailure} With `kind: 'malformed'` when container or required fields are invalid.
 */
export function parseContents(data: unknown): ProgrammeContent[] {
  const parsed = contentsSchema.safeParse(data);

  if (!parsed.success) {
    throw new ProgrammeFailure('malformed', '节目内容数据格式异常');
  }

  return parsed.data.map((item) => {
    const videoUrl = normalizeOptionalMediaUrl(item.video);
    const standardVideoUrl = normalizeOptionalMediaUrl(item.videoStandard);

    return {
      id: item.id,
      title: item.title,
      coverUrl: normalizeCoverUrl(item.cover),
      videoUrl,
      standardVideoUrl,
      pubTime: normalizeOptionalText(item.pubTime),
      playable: videoUrl !== null,
    };
  });
}
