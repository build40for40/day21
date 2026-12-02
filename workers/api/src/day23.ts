/**
 * The Day 23 to-do list API, which Mum's daily guide reads and ticks. The
 * list belongs to the `day23` app: this Worker only reads today's items and
 * asks it to tick one, always as `by: "mum"`.
 */

export const CARDS = ["medicine", "water", "food", "walk", "wash", "dress", "out", "other"] as const;
export type Card = (typeof CARDS)[number];

/** Mum never ticks these. The person taps the card themselves, and the Day 23 API refuses it too. */
export const TAP_ONLY: readonly Card[] = ["medicine"];

export interface Item {
  id: string;
  title: string;
  card: Card;
  time: string | null;
  note: string | null;
  done: boolean;
  doneAt: string | null;
  doneBy: "tap" | "mum" | "button" | null;
}

export interface Today {
  date: string;
  now: Item | null;
  items: Item[];
}

export interface TapResult {
  ticked: Item | null;
  next: Item | null;
}

export const DEFAULT_DAY23_API = "https://build40for40.com/day23/api/v1";
const LIST_ID = /^[A-Za-z0-9_-]{1,64}$/;

export function isCard(value: unknown): value is Card {
  return typeof value === "string" && (CARDS as readonly string[]).includes(value);
}

export function isListId(value: unknown): value is string {
  return typeof value === "string" && LIST_ID.test(value);
}

export class Day23Error extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
  ) {
    super(code);
  }
}

function base(env: { DAY23_API?: string }): string {
  return (env.DAY23_API?.trim() || DEFAULT_DAY23_API).replace(/\/+$/, "");
}

async function call<T>(env: { DAY23_API?: string }, path: string, init?: RequestInit): Promise<T> {
  let response: Response;
  try {
    response = await fetch(base(env) + path, { ...init, headers: { Accept: "application/json", ...(init?.body ? { "Content-Type": "application/json" } : {}) } });
  } catch {
    throw new Day23Error(502, "list_unreachable");
  }
  const body = (await response.json().catch(() => null)) as Record<string, unknown> | null;
  if (!response.ok) throw new Day23Error(response.status, typeof body?.error === "string" ? body.error : "list_error");
  if (!body) throw new Day23Error(502, "list_error");
  return body as T;
}

export async function fetchToday(env: { DAY23_API?: string }, list: string): Promise<Today> {
  const today = await call<Today>(env, `/lists/${encodeURIComponent(list)}/today`);
  if (!Array.isArray(today.items)) throw new Day23Error(502, "list_error");
  return today;
}

export async function tapCard(env: { DAY23_API?: string }, list: string, card: Card): Promise<TapResult> {
  const result = await call<TapResult>(env, `/lists/${encodeURIComponent(list)}/tap`, { method: "POST", body: JSON.stringify({ card, by: "mum" }) });
  return { ticked: result.ticked ?? null, next: result.next ?? null };
}
