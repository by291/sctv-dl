import { z } from 'zod';

/**
 * Exhaustive failure categories shared across `@sctv/core`, `@sctv/server`, and `@sctv/web`.
 *
 * - `timeout`: Upstream request exceeded the configured deadline or was aborted for timeout.
 * - `http`: Upstream returned a non-2xx HTTP status or a disallowed 3xx redirect.
 * - `business`: Upstream HTTP succeeded, but its JSON envelope reported `rs !== 200`.
 * - `malformed`: Payload failed schema validation, exceeded size caps, or violated ID constraints.
 * - `network`: Transport-level error prevented receiving an HTTP response.
 * - `storage`: Browser persistence error (reserved for client storage services).
 */
export type ProgrammeFailureKind =
  | 'timeout'
  | 'http'
  | 'business'
  | 'malformed'
  | 'network'
  | 'storage';

/**
 * Wire-format error envelope exchanged between `@sctv/server` and `@sctv/web`.
 */
export interface ApiErrorPayload {
  error: {
    kind: ProgrammeFailureKind;
    message: string;
    upstreamStatus?: number;
  };
}

/**
 * Options accepted by {@link ProgrammeFailure} beyond the failure kind and message.
 */
export interface ProgrammeFailureOptions {
  httpStatus?: number | undefined;
  cause?: unknown;
}

const FAILURE_KINDS = [
  'timeout',
  'http',
  'business',
  'malformed',
  'network',
  'storage',
] as const;

const apiErrorPayloadSchema = z.object({
  error: z.object({
    kind: z.enum(FAILURE_KINDS),
    message: z.string().min(1),
    upstreamStatus: z.number().int().optional(),
  }),
});

/**
 * Typed domain error carrying a structured {@link ProgrammeFailureKind} and optional
 * upstream HTTP status or root cause.
 */
export class ProgrammeFailure extends Error {
  readonly kind: ProgrammeFailureKind;
  // Use ambient `declare` fields because `target: ES2023` enables `useDefineForClassFields`.
  // Without `declare`, emitted uninitialized fields would create own `undefined` keys when
  // omitted and clobber the non-enumerable `cause` descriptor installed by `super()`.
  declare readonly httpStatus?: number;
  declare readonly cause?: unknown;

  constructor(
    kind: ProgrammeFailureKind,
    message: string,
    options?: ProgrammeFailureOptions,
  ) {
    if (options !== undefined && 'cause' in options && options.cause !== undefined) {
      super(message, { cause: options.cause });
    } else {
      super(message);
    }

    this.name = 'ProgrammeFailure';
    this.kind = kind;

    if (options?.httpStatus !== undefined) {
      this.httpStatus = options.httpStatus;
    }
  }
}

/**
 * Serializes a {@link ProgrammeFailure} into the shared API error envelope.
 * Internal `cause` details are intentionally omitted to avoid leaking stack traces.
 */
export function toApiErrorPayload(failure: ProgrammeFailure): ApiErrorPayload {
  const error: ApiErrorPayload['error'] = {
    kind: failure.kind,
    message: failure.message,
  };

  if (failure.httpStatus !== undefined) {
    error.upstreamStatus = failure.httpStatus;
  }

  return { error };
}

/**
 * Attempts to reconstruct a {@link ProgrammeFailure} from an untrusted JSON payload.
 * Returns `null` if the payload does not match {@link ApiErrorPayload}.
 */
export function fromApiErrorPayload(payload: unknown): ProgrammeFailure | null {
  const parsed = apiErrorPayloadSchema.safeParse(payload);

  if (!parsed.success) {
    return null;
  }

  const { kind, message, upstreamStatus } = parsed.data.error;

  if (upstreamStatus !== undefined) {
    return new ProgrammeFailure(kind, message, { httpStatus: upstreamStatus });
  }

  return new ProgrammeFailure(kind, message);
}
