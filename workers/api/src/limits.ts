import { DurableObject } from "cloudflare:workers";
import { HttpError } from "./http";
import { londonWall } from "./time";

/** Requests one IP address may make each minute. A live call takes a turn every few seconds at most. */
export const PER_IP_PER_MINUTE = 30;
/** Requests one install may make each UK day: plenty of briefs and calls, not an open tap on Claude. */
export const PER_INSTALL_PER_DAY = 200;

export const INSTALL_HEADER = "X-Install-Id";
const INSTALL_ID = /^[A-Za-z0-9-]{16,64}$/;

export interface Hit {
  ok: boolean;
  /** Seconds until the window resets, when not ok. */
  retryAfter: number;
}

/** A counter in fixed windows, one object per IP address or install id. */
export class Limiter extends DurableObject<Env> {
  async hit(bucket: string, limit: number, retryAfter: number): Promise<Hit> {
    const count = (await this.ctx.storage.get<number>(bucket)) ?? 0;
    if (count >= limit) return { ok: false, retryAfter };
    await this.ctx.storage.put(bucket, count + 1);
    const stale = [...(await this.ctx.storage.list<number>()).keys()].filter((key) => key !== bucket);
    for (const key of stale) await this.ctx.storage.delete(key);
    return { ok: true, retryAfter: 0 };
  }
}

export function installId(request: Request): string {
  const id = request.headers.get(INSTALL_HEADER)?.trim() ?? "";
  if (!INSTALL_ID.test(id)) throw new HttpError(400, "install_id_required", { message: `Send a random ${INSTALL_HEADER} header, 16 to 64 letters, digits or dashes.` });
  return id;
}

/** Counts this request against its IP's minute and its install's UK day, or throws a 429. */
export async function checkLimits(env: Pick<Env, "LIMITER">, request: Request, install: string, now = new Date()): Promise<void> {
  const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
  const minute = Math.floor(now.getTime() / 60_000);
  const secondsLeft = 60 - now.getUTCSeconds();
  const perIp = await env.LIMITER.getByName(`ip:${ip}`).hit(`m:${minute}`, PER_IP_PER_MINUTE, secondsLeft);
  if (!perIp.ok) throw new HttpError(429, "rate_limited", { message: "Slow down, agent. Try again in a minute." }, { "Retry-After": String(perIp.retryAfter) });

  const day = londonWall(now).slice(0, 10);
  const perInstall = await env.LIMITER.getByName(`install:${install}`).hit(`d:${day}`, PER_INSTALL_PER_DAY, 3600);
  if (!perInstall.ok) throw new HttpError(429, "daily_cap", { message: "That's today's quota of handler time. Back tomorrow." }, { "Retry-After": "3600" });
}
