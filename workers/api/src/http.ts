export const BASE_PATH = "/day21/api/v1";

export function json(body: unknown, status = 200, headers?: HeadersInit): Response {
  return Response.json(body, { status, headers });
}

export function error(status: number, code: string, extra?: Record<string, unknown>, headers?: HeadersInit): Response {
  return json({ error: code, ...extra }, status, headers);
}

export class HttpError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    readonly extra?: Record<string, unknown>,
    readonly headers?: HeadersInit,
  ) {
    super(code);
  }

  toResponse(): Response {
    return error(this.status, this.code, this.extra, this.headers);
  }
}

export async function readJson(request: Request, maxBytes: number): Promise<unknown> {
  const declared = Number(request.headers.get("Content-Length"));
  if (declared > maxBytes) throw new HttpError(413, "body_too_large");
  const text = await request.text();
  if (new TextEncoder().encode(text).byteLength > maxBytes) throw new HttpError(413, "body_too_large");
  try {
    return JSON.parse(text);
  } catch {
    throw new HttpError(400, "invalid_json");
  }
}

export function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** A trimmed string of at most [max] characters, or an [HttpError] naming [field]. */
export function text(input: Record<string, unknown>, field: string, max: number, code: string, { optional = false } = {}): string {
  const value = input[field];
  if (optional && (value === undefined || value === null)) return "";
  if (typeof value !== "string" || (!optional && !value.trim()) || value.length > max) {
    throw new HttpError(400, code, { message: `${field} must be text up to ${max} characters.` });
  }
  return value.trim();
}

/** An ISO 8601 instant, or an [HttpError] naming [field]. */
export function instant(input: Record<string, unknown>, field: string, code: string): Date {
  const value = input[field];
  const date = typeof value === "string" && /^\d{4}-\d{2}-\d{2}T/.test(value) ? new Date(value) : null;
  if (!date || Number.isNaN(date.getTime())) throw new HttpError(400, code, { message: `${field} must be an ISO 8601 time.` });
  return date;
}
