import type Anthropic from "@anthropic-ai/sdk";
import { MODEL } from "./claude";
import { HttpError, instant, isPlainObject, text } from "./http";
import { PERSONAS, isHandlerId, type HandlerId } from "./prompts/personas";
import { BRIEF_RULES } from "./prompts/shared";
import { fromLondonWall, londonSpoken, londonWall } from "./time";

export const MAX_BRIEF = 1_000;
const MAX_HORIZON_MS = 24 * 60 * 60_000;

export interface BriefRequest {
  text: string;
  handler: HandlerId;
  now: Date;
  /** Codenames from their last few missions, so each one gets a fresh one. */
  recentCodenames: string[];
}

/** What the app gets back: a dossier with real instants (UTC ISO) for the phone to schedule against. */
export interface Dossier {
  codename: string;
  objective: string;
  deadline: string;
  last_safe_moment: string;
  trap: string;
  summary: string;
  /** What failing costs, in plain words. Feeds the final call. */
  stakes: string;
  /** How this kind of job is usually done: front door, side entrance, fallback and cover story. */
  intel: string;
}

/** A brief that will never succeed by retrying: a refusal, or output that doesn't fit. */
export class BriefError extends Error {}

const field = (description: string) => ({ type: "string", description });

export const dossierSchema = {
  type: "object",
  additionalProperties: false,
  required: ["codename", "objective", "deadline", "last_safe_moment", "trap", "summary", "stakes", "intel"],
  properties: {
    codename: field("Two words, ALL CAPS, in genre."),
    objective: field("What has to be done, plain words, under 15 words."),
    deadline: field("UK wall clock time it must be done by, YYYY-MM-DDTHH:MM."),
    last_safe_moment: field("UK wall clock time they must start by, YYYY-MM-DDTHH:MM."),
    trap: field("The one thing most likely to make them miss it, under 25 words."),
    summary: field("One line from the handler, in character, under 20 words."),
    stakes: field("What failing costs, plain words, under 20 words."),
    intel: field("Front door, side entrance, fallback and cover story, under 80 words. General knowledge only: no invented numbers, links, prices, policies or dates."),
  },
} as const;

export function parseBriefRequest(input: unknown): BriefRequest {
  if (!isPlainObject(input)) throw new HttpError(400, "invalid_brief", { message: "Send {text, handler, now}." });
  if (!isHandlerId(input.handler)) throw new HttpError(400, "invalid_brief", { message: "handler must be mum." });
  const recent = Array.isArray(input.recent_codenames) ? input.recent_codenames : [];
  const recentCodenames = recent.filter((c): c is string => typeof c === "string" && c.length <= 40).slice(0, 20);
  return { text: text(input, "text", MAX_BRIEF, "invalid_brief"), handler: input.handler, now: instant(input, "now", "invalid_brief"), recentCodenames };
}

export function briefRequest({ text, handler, now, recentCodenames }: BriefRequest): Anthropic.MessageCreateParamsNonStreaming {
  const persona = PERSONAS[handler];
  const recent = recentCodenames.length ? `\n\nRecent codenames, don't reuse any: ${recentCodenames.join(", ")}.` : "";
  return {
    model: MODEL,
    max_tokens: 2_000,
    system: [
      { type: "text", text: BRIEF_RULES },
      { type: "text", text: `Your handler is ${persona.name}.\n\n${persona.persona}\n\nTone for the brief: ${persona.heat.brief}` },
    ],
    messages: [
      {
        role: "user",
        content: `It's ${londonSpoken(now)} UK time (${londonWall(now)}).${recent}\n\nWhat needs doing in the next 24 hours:\n<brief>\n${text}\n</brief>`,
      },
    ],
    output_config: { effort: "low", format: { type: "json_schema", schema: dossierSchema as unknown as Record<string, unknown> } },
  };
}

/** Checks Claude's JSON and turns its UK wall clock times into instants, keeping them inside the next 24 hours. */
export function toDossier(raw: unknown, now: Date): Dossier {
  if (!isPlainObject(raw)) throw new BriefError("The dossier wasn't an object.");
  const str = (key: keyof Dossier, max: number) => {
    const value = raw[key];
    if (typeof value !== "string" || !value.trim()) throw new BriefError(`The dossier had no ${key}.`);
    return value.trim().slice(0, max);
  };
  const optional = (key: keyof Dossier, max: number) => {
    const value = raw[key];
    return typeof value === "string" ? value.trim().slice(0, max) : "";
  };
  const deadlineAt = fromLondonWall(str("deadline", 40));
  const safeAt = fromLondonWall(str("last_safe_moment", 40));
  if (!deadlineAt || !safeAt) throw new BriefError("The dossier's times didn't parse.");

  const latest = now.getTime() + MAX_HORIZON_MS;
  const deadline = Math.min(Math.max(deadlineAt.getTime(), now.getTime() + 60_000), latest);
  const safe = Math.min(Math.max(safeAt.getTime(), now.getTime()), deadline);
  return {
    codename: str("codename", 40).toUpperCase(),
    objective: str("objective", 200),
    deadline: new Date(deadline).toISOString(),
    last_safe_moment: new Date(safe).toISOString(),
    trap: str("trap", 300),
    summary: str("summary", 300),
    stakes: optional("stakes", 300),
    intel: optional("intel", 1_000),
  };
}

export async function runBrief(client: Anthropic, request: BriefRequest): Promise<Dossier> {
  const message = await client.messages.stream(briefRequest(request)).finalMessage();
  if (message.stop_reason === "refusal") throw new BriefError("Claude declined the brief.");
  const body = message.content.flatMap((b) => (b.type === "text" ? [b.text] : [])).join("");
  let raw: unknown;
  try {
    raw = JSON.parse(body);
  } catch {
    throw new BriefError("The dossier wasn't JSON.");
  }
  return toDossier(raw, request.now);
}
