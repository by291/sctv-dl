export {
  ProgrammeFailure,
  fromApiErrorPayload,
  toApiErrorPayload,
} from './failure.js';
export type {
  ApiErrorPayload,
  ProgrammeFailureKind,
  ProgrammeFailureOptions,
} from './failure.js';

export {
  DEFAULT_IMAGE_ORIGIN,
  DEFAULT_REQUEST_TIMEOUT_MS,
  MAXIMUM_METADATA_BODY_BYTES,
  MEDIA_REFERER,
  UPSTREAM_API_ORIGIN,
} from './models.js';
export type {
  BroadcastDate,
  Programme,
  ProgrammeContent,
} from './models.js';

export {
  parseContents,
  parseDates,
  parseEnvelope,
  parseProgrammes,
} from './parsers.js';

export {
  ENTITY_ID_PATTERN,
  isTrustedMediaUrl,
  normalizeCoverUrl,
  validateEntityId,
} from './validators.js';

export {
  MAXIMUM_FILENAME_UTF8_BYTES,
  sanitizeVideoFilename,
  toAsciiFallbackFilename,
} from './filename.js';

export {
  exportAria2Input,
  exportCurlScript,
  exportRawUrls,
} from './exporters.js';
export type { DownloadExportItem } from './exporters.js';
