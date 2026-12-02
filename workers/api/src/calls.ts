import { handleDailyCall, handleDailyTool, type DailyEnv } from "./daily";
import { HttpError, error, instant, isPlainObject, json, readJson } from "./http";
import { checkDemoLimits, checkLimits, installId } from "./limits";
import { LiveKitError, dispatchAgent, joinToken, liveKitConfig, type LiveKitEnv } from "./livekit";
import { ToolInputError, toCallEnd, toFiledMission, toMissionClose } from "./mission";
import { CORE } from "./prompts/shared";
import { STAGE_BRIEFS, STAGE_TOOLS } from "./prompts/stages";
import { isStage, type Stage } from "./prompts/theme";
import { castBriefing, liveBriefing, parseTurnRequest, type TurnEvent, type TurnRequest } from "./turn";
import { onlyCues } from "./sounds";
import { handlerVoice, ritualFor, voiceIdFor } from "./voices";

export const DEFAULT_AGENT_NAME = "day21-voice";
export const DEFAULT_VOICE_STACK = "claude-elevenlabs";
/** Stacks whose model speaks for itself, so the handler's words can't be split around a sound or said in its own voice. */
export const REALTIME_STACKS: readonly string[] = ["gemini-live", "openai-realtime"];
/** The agent hangs up after this long, so an open line can't run up a bill for ever. */
export const MAX_CALL_MINUTES = 45;
/** What the handler is told on a landing page demo call: someone's very first taste, so it opens as a first mission. */
const DEMO_BRIEF = "# This call\nThis is the website demo: someone trying you for the first time, straight from the landing page. Open with your line for the website demo call, then run the briefing as normal.";

/** A landing page demo is one briefing, so it gets a much shorter line. */
export const DEMO_CALL_MINUTES = 4;
/** Demo calls for everyone each UK day when `DEMO_CALLS_PER_DAY` isn't a number. */
export const DEFAULT_DEMO_CALLS_PER_DAY = 100;
const MAX_BODY = 64 * 1024;
const STACK = /^[a-z0-9][a-z0-9-]{0,39}$/;

/**
 * What the voice agent is told when it's sent into a call's room, as the
 * dispatch metadata. The agent in `agents/voice` reads exactly this, and any
 * other agent registered under `LIVEKIT_AGENT_NAME` can too.
 */
export interface CallBrief {
  v: 3;
  /** Which models speak: a key of the agent's stack table. */
  stack: string;
  handler: string;
  /** A Spectrum stage, or `daily` for the Day 23 guide. */
  stage: Stage | "daily";
  /** The whole system prompt, the same layers a turn gets: core, cast, stage and the live facts. */
  instructions: string;
  /** What the handler hears in place of a first line from the person, the same cue a turn uses. */
  opening: string;
  /** Played into the room before the handler speaks, with `[[sound]]` cues. A realtime stack gets the cues alone. Empty for none. */
  ritual: string;
  /** The stage's one tool. The agent hands each use of it to the phone, which has `POST /calls/tool` check it. */
  tool: { name: string; description: string; input_schema: unknown };
  /**
   * Every tool on the call, when there's more than one (the daily guide's
   * `tick_item` and `end_call`). A tool that doesn't end the call hands what
   * `POST /calls/tool` said back to the handler as its result. Agents that
   * predate it use `tool` alone.
   */
  tools?: { name: string; description: string; input_schema: unknown; ends: boolean }[];
  /** The handler's ElevenLabs voice, for stacks that speak through it. */
  elevenlabs_voice_id: string | null;
  max_minutes: number;
}

export function callBrief(turn: TurnRequest, stack: string, maxMinutes = MAX_CALL_MINUTES, demo = false): CallBrief {
  const voice = handlerVoice(turn.handler);
  const tool = STAGE_TOOLS[turn.stage];
  const realtime = REALTIME_STACKS.includes(stack);
  const ritual = realtime ? onlyCues(turn.ritual) : turn.ritual;
  return {
    v: 3,
    stack,
    handler: turn.handler,
    stage: turn.stage,
    instructions: [CORE, STAGE_BRIEFS[turn.stage], castBriefing(turn.handler, turn.stage, { sounds: !realtime }), liveBriefing({ ...turn, ritual }), ...(demo ? [DEMO_BRIEF] : [])].join("\n\n"),
    opening: "[The call connects. You speak first.]",
    ritual,
    tool: { name: tool.name, description: tool.description ?? "", input_schema: tool.input_schema },
    elevenlabs_voice_id: (voice && voiceIdFor(voice)) ?? null,
    max_minutes: maxMinutes,
  };
}

/**
 * POST /calls: a turn's fields without the transcript (`{handler, stage, now,
 * mission?, ...}`) and an optional `stack`. Sends the voice agent into a fresh
 * room with the briefing, and hands the phone a short-lived token for that
 * room only.
 *
 * `demo: true` is the landing page: a briefing only, on the Worker's stack,
 * with a short line and its own daily caps. `DEMO_CALLS_PER_DAY` of 0 closes it.
 */
export async function handleCall(request: Request, env: LiveKitEnv & DailyEnv): Promise<Response> {
  const config = liveKitConfig(env);
  if (!config) throw new HttpError(503, "calls_offline", { message: "Live calls are off until the server has its LiveKit keys." });
  await checkLimits(env, request, installId(request));

  const body = await readJson(request, MAX_BODY);
  // The Day 23 daily guide: Mum's voice on today's to-do list, none of the missions.
  if (isPlainObject(body) && body.stage === "daily") {
    return handleDailyCall(body, env, config, env.VOICE_STACK?.trim() || DEFAULT_VOICE_STACK, env.LIVEKIT_AGENT_NAME?.trim() || DEFAULT_AGENT_NAME);
  }
  const parsed = parseTurnRequest(isPlainObject(body) ? { ...body, messages: [] } : body);
  const turn = { ...parsed, ritual: ritualFor(parsed.handler, parsed.stage, parsed.firstCall) };
  const asked = isPlainObject(body) ? body.stack : undefined;
  if (asked !== undefined && (typeof asked !== "string" || !STACK.test(asked))) {
    throw new HttpError(400, "invalid_call", { message: "stack must be a short name like gemini-live." });
  }
  const demo = isPlainObject(body) && body.demo === true;
  if (demo) {
    if (turn.stage !== "capture") throw new HttpError(400, "invalid_call", { message: "A demo call is a briefing: stage must be capture." });
    const perDay = demoCallsPerDay(env);
    if (perDay === 0) throw new HttpError(503, "demo_off", { message: "The demo line's closed for now. The app still works." });
    await checkDemoLimits(env, request, perDay);
  }
  const fallback = env.VOICE_STACK?.trim() || DEFAULT_VOICE_STACK;
  const stack = demo ? fallback : (asked ?? fallback);

  const room = `day21-${crypto.randomUUID()}`;
  try {
    await dispatchAgent(config, room, env.LIVEKIT_AGENT_NAME?.trim() || DEFAULT_AGENT_NAME, JSON.stringify(callBrief(turn, stack, demo ? DEMO_CALL_MINUTES : MAX_CALL_MINUTES, demo)));
  } catch (e) {
    if (!(e instanceof LiveKitError)) throw e;
    console.error("call failed", e.message);
    return error(502, "call_unreachable", { message: "Couldn't open the line. Try again." });
  }
  const token = await joinToken(config, room, `agent-${crypto.randomUUID()}`);
  return json({ server_url: config.url, participant_token: token, room, stack }, 200, { "Cache-Control": "no-store" });
}

function demoCallsPerDay(env: LiveKitEnv): number {
  const set = Number.parseInt(env.DEMO_CALLS_PER_DAY?.trim() ?? "", 10);
  return Number.isInteger(set) && set >= 0 ? set : DEFAULT_DEMO_CALLS_PER_DAY;
}

/** Turns what the handler put in its stage's tool into the event the phone acts on, the same one a turn would stream. */
export function toolEvent(stage: Stage, input: unknown, now: Date, deadline: Date | undefined): TurnEvent {
  switch (stage) {
    case "capture":
      return { type: "mission", mission: toFiledMission(input, now) };
    case "check_in":
      if (!deadline) throw new HttpError(400, "invalid_tool", { message: "deadline is needed to end a check-in." });
      return { type: "end_call", ...toCallEnd(input, now, deadline) };
    case "final":
      return { type: "close", ...toMissionClose(input) };
  }
}

/**
 * POST /calls/tool: `{stage, now, deadline?, input}` in, `{event}` out. On a
 * live call the handler's tool input reaches the phone raw, and this gives it
 * the same checks and clock sums a turn applies. A 422 means the handler
 * should fix its input and try again.
 */
export async function handleCallTool(request: Request, env: Pick<Env, "LIMITER"> & DailyEnv): Promise<Response> {
  await checkLimits(env, request, installId(request));
  const body = await readJson(request, MAX_BODY);
  if (isPlainObject(body) && body.stage === "daily") return handleDailyTool(body, env);
  if (!isPlainObject(body) || !isStage(body.stage)) throw new HttpError(400, "invalid_tool", { message: "Send {stage, now, input}." });
  const now = instant(body, "now", "invalid_tool");
  const deadline = body.deadline === undefined ? undefined : instant(body, "deadline", "invalid_tool");
  try {
    return json({ event: toolEvent(body.stage, body.input, now, deadline) });
  } catch (e) {
    if (e instanceof ToolInputError) return error(422, "tool_invalid", { message: e.message || "That didn't make sense. Check every field and call the tool again." });
    throw e;
  }
}
