import type { CallBrief } from "./calls";
import { Day23Error, TAP_ONLY, fetchToday, isCard, isListId, tapCard, type Item } from "./day23";
import { HttpError, error, instant, json } from "./http";
import { LiveKitError, dispatchAgent, joinToken, type LiveKitConfig } from "./livekit";
import { DAILY_TOOLS, MEDICINE_NEEDS_TAP, afterTick, dailyInstructions, endDaily, nextItem, tickItem } from "./prompts/daily";
import { handlerVoice, voiceIdFor } from "./voices";

/** The daily guide speaks in Mum's voice, with none of Spectrum's fiction. */
export const DAILY_HANDLER = "mum";
/** A daily call is a quick "what's next", so the agent hangs up well before a mission call would. */
export const DAILY_CALL_MINUTES = 10;

export interface DailyEnv {
  DAY23_API?: string;
}

/** The event the daily page gets back from `POST /calls/tool`, with `say` handed on to Mum as the tool's result. */
export type DailyEvent =
  | { type: "tick"; ticked: Item | null; next: Item | null; say: string }
  | { type: "tick_refused"; card: string; reason: "medicine_needs_tap"; say: string }
  | { type: "daily_end"; reason: string };

function listFrom(body: Record<string, unknown>, code: string): string {
  if (!isListId(body.list)) throw new HttpError(400, code, { message: "list must be the list's id." });
  return body.list;
}

function listFailure(e: unknown): never {
  if (!(e instanceof Day23Error)) throw e;
  if (e.status === 404) throw new HttpError(404, "list_not_found", { message: "Couldn't find that list." });
  console.error("day23 failed", e.status, e.code);
  throw new HttpError(502, "list_unreachable", { message: "Couldn't read today's list. Try again in a minute." });
}

export function dailyBrief(instructions: string, stack: string): CallBrief {
  const voice = handlerVoice(DAILY_HANDLER);
  const spec = (tool: (typeof DAILY_TOOLS)[number]) => ({ name: tool.name, description: tool.description ?? "", input_schema: tool.input_schema });
  return {
    v: 3,
    stack,
    handler: DAILY_HANDLER,
    stage: "daily",
    instructions,
    opening: "[They've just tapped a card. You speak first.]",
    ritual: "",
    tool: spec(endDaily),
    tools: DAILY_TOOLS.map((tool) => ({ ...spec(tool), ends: tool.name === endDaily.name })),
    elevenlabs_voice_id: (voice && voiceIdFor(voice)) ?? null,
    max_minutes: DAILY_CALL_MINUTES,
  };
}

/**
 * POST /calls with `{stage: "daily", list, now}`: reads today's list from Day
 * 23, briefs Mum with the next undone item and the rest of the day, and opens
 * the line. Always on the Worker's stack.
 */
export async function handleDailyCall(body: Record<string, unknown>, env: DailyEnv, config: LiveKitConfig, stack: string, agentName: string): Promise<Response> {
  const list = listFrom(body, "invalid_call");
  const now = instant(body, "now", "invalid_call");
  const today = await fetchToday(env, list).catch(listFailure);

  const room = `day21-daily-${crypto.randomUUID()}`;
  try {
    await dispatchAgent(config, room, agentName, JSON.stringify(dailyBrief(dailyInstructions(today, now), stack)));
  } catch (e) {
    if (!(e instanceof LiveKitError)) throw e;
    console.error("daily call failed", e.message);
    return error(502, "call_unreachable", { message: "Couldn't open the line. Try again." });
  }
  const token = await joinToken(config, room, `guide-${crypto.randomUUID()}`);
  const next = nextItem(today);
  return json({ server_url: config.url, participant_token: token, room, stack, next }, 200, { "Cache-Control": "no-store" });
}

/**
 * POST /calls/tool with `{stage: "daily", list, name, input}`. `tick_item`
 * ticks the card on Day 23 as `by: "mum"` and says what to tell the person;
 * medicine is refused here before it ever reaches the list. `end_call` just
 * says the call is over.
 */
export async function handleDailyTool(body: Record<string, unknown>, env: DailyEnv): Promise<Response> {
  const list = listFrom(body, "invalid_tool");
  const input = (typeof body.input === "object" && body.input !== null ? body.input : {}) as Record<string, unknown>;
  const name = body.name ?? tickItem.name;

  if (name === endDaily.name) {
    return json({ event: { type: "daily_end", reason: typeof input.reason === "string" ? input.reason : "stopped" } satisfies DailyEvent });
  }
  if (name !== tickItem.name) throw new HttpError(400, "invalid_tool", { message: "name must be tick_item or end_call." });
  if (!isCard(input.card)) return error(422, "tool_invalid", { message: "card must be one of the cards on today's list." });

  const refused: DailyEvent = { type: "tick_refused", card: input.card, reason: "medicine_needs_tap", say: MEDICINE_NEEDS_TAP };
  if (TAP_ONLY.includes(input.card)) return json({ event: refused });
  try {
    const { ticked, next } = await tapCard(env, list, input.card);
    return json({ event: { type: "tick", ticked, next, say: afterTick(ticked, next) } satisfies DailyEvent });
  } catch (e) {
    if (e instanceof Day23Error && e.status === 409 && e.code === "medicine_needs_tap") return json({ event: refused });
    return listFailure(e);
  }
}
