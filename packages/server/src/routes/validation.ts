import { validator } from 'hono/validator';
import type { z } from 'zod';

/**
 * Server-local validation error representing malformed client parameters or
 * query strings. Caught by `app.onError()` and translated to HTTP `400`
 * (distinct from upstream `ProgrammeFailure('malformed')`, which maps to `502`).
 */
export class BadRequestError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'BadRequestError';
  }
}

/**
 * Validates a Hono request target (`param` or `query`) against a Zod schema,
 * throwing {@link BadRequestError} on failure while preserving full Hono RPC
 * type inference via `c.req.valid(...)`.
 */
export function zodValidator<Target extends 'param' | 'query', Schema extends z.ZodType>(
  target: Target,
  schema: Schema,
  errorMessage: string,
) {
  return validator(target, (value) => {
    const parsed = schema.safeParse(value);

    if (!parsed.success) {
      throw new BadRequestError(errorMessage);
    }

    return parsed.data as z.output<Schema>;
  });
}
