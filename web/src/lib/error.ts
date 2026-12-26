/**
 * Extracts a user-readable error message from an unknown thrown value, falling
 * back to `fallback` when the value is not a non-empty `Error`.
 */
export function getErrorMessage(error: unknown, fallback: string): string {
  if (error instanceof Error && error.message.trim().length > 0) {
    return error.message;
  }

  return fallback;
}
