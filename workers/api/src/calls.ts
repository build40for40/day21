import { HttpError, error, isPlainObject, json, readJson } from "./http";
import { checkLimits, installId } from "./limits";
import { LiveKitError, dispatchAgent, joinToken, liveKitConfig, type LiveKitEnv } from "./livekit";
import { CALL_RULES } from "./prompts/shared";
import { missionAccomplished, missionBriefing, parseTurnRequest, type TurnRequest } from "./turn";
import { handlerVoice, voiceIdFor } from "./voices";

export const DEFAULT_AGENT_NAME = "day21-voice";
export const DEFAULT_VOICE_STACK = "claude-elevenlabs";
/** The agent hangs up after this long, so an open line can't run up a bill for ever. */
export const MAX_CALL_MINUTES = 45;
const MAX_BODY = 64 * 1024;
const STACK = /^[a-z0-9][a-z0-9-]{0,39}$/;

/**
 * What the voice agent is told when it's sent into a call's room, as the
 * dispatch metadata. The agent in `agents/voice` reads exactly this, and any
 * other agent registered under `LIVEKIT_AGENT_NAME` can too.
 */
export interface CallBrief {
  v: 1;
  /** Which models speak: a key of the agent's stack table. */
  stack: string;
  handler: string;
  rung: string;
  /** The whole system prompt: the call rules, the persona and the dossier. */
  instructions: string;
  /** What gets the handler to speak first. */
  opening: string;
  /** The one tool every stack offers. The phone watches for it. */
  completion_tool: { name: string; description: string };
  /** The handler's ElevenLabs voice, for stacks that speak through it. */
  elevenlabs_voice_id: string | null;
  max_minutes: number;
}

export function callBrief(turn: TurnRequest, stack: string): CallBrief {
  const voice = handlerVoice(turn.handler);
  return {
    v: 1,
    stack,
    handler: turn.handler,
    rung: turn.rung,
    instructions: `${CALL_RULES}\n\n${missionBriefing(turn)}`,
    opening: "The call has just connected. Speak first, in character, in one or two short sentences.",
    completion_tool: { name: missionAccomplished.name, description: missionAccomplished.description ?? "" },
    elevenlabs_voice_id: (voice && voiceIdFor(voice)) ?? null,
    max_minutes: MAX_CALL_MINUTES,
  };
}

/**
 * POST /calls: `{handler, rung, now, mission, stack?}` in, a room to join out.
 * Sends the voice agent into a fresh room with the briefing, and hands the
 * phone a short-lived token for that room only.
 */
export async function handleCall(request: Request, env: LiveKitEnv): Promise<Response> {
  const config = liveKitConfig(env);
  if (!config) throw new HttpError(503, "calls_offline", { message: "Live calls are off until the server has its LiveKit keys." });
  await checkLimits(env, request, installId(request));

  const body = await readJson(request, MAX_BODY);
  const turn = parseTurnRequest(isPlainObject(body) ? { ...body, messages: [] } : body);
  const asked = isPlainObject(body) ? body.stack : undefined;
  if (asked !== undefined && (typeof asked !== "string" || !STACK.test(asked))) {
    throw new HttpError(400, "invalid_call", { message: "stack must be a short name like gemini-live." });
  }
  const stack = asked ?? (env.VOICE_STACK?.trim() || DEFAULT_VOICE_STACK);

  const room = `day21-${crypto.randomUUID()}`;
  try {
    await dispatchAgent(config, room, env.LIVEKIT_AGENT_NAME?.trim() || DEFAULT_AGENT_NAME, JSON.stringify(callBrief(turn, stack)));
  } catch (e) {
    if (!(e instanceof LiveKitError)) throw e;
    console.error("call failed", e.message);
    return error(502, "call_unreachable", { message: "Couldn't open the line. Try again." });
  }
  const token = await joinToken(config, room, `agent-${crypto.randomUUID()}`);
  return json({ server_url: config.url, participant_token: token, room, stack }, 200, { "Cache-Control": "no-store" });
}
