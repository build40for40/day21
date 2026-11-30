import type Anthropic from "@anthropic-ai/sdk";
import { MODEL, thinkingFor } from "./claude";
import { HttpError, instant, isPlainObject, text } from "./http";
import { PERSONAS, isHandlerId, isRung, type HandlerId, type Rung } from "./prompts/personas";
import { CALL_RULES } from "./prompts/shared";
import { humanDuration, londonSpoken } from "./time";

export const MAX_MESSAGES = 60;
const MAX_LINE = 2_000;

export interface CallLine {
  role: "agent" | "handler";
  text: string;
}

export interface MissionContext {
  codename: string;
  objective: string;
  deadline: Date;
  last_safe_moment: Date;
  trap: string;
  /** What failing costs. Older apps don't send it. */
  stakes: string;
  intel: string;
  briefed_at: Date;
}

export interface TurnRequest {
  handler: HandlerId;
  rung: Rung;
  now: Date;
  mission: MissionContext;
  messages: CallLine[];
  /** The agent has said nothing for a while. */
  silent: boolean;
}

/** What the phone reads off the stream, one JSON object per server-sent event named after its type. */
export type TurnEvent = { type: "text"; delta: string } | { type: "complete" } | { type: "done" } | { type: "error"; code: string; message: string };

export class TurnError extends Error {}

export const missionAccomplished: Anthropic.Tool = {
  name: "mission_accomplished",
  description: "Call this once the agent has told you the mission is done, after your celebration line. It ends the call and files the debrief.",
  input_schema: { type: "object", properties: {}, additionalProperties: false },
};

export function parseTurnRequest(input: unknown): TurnRequest {
  const bad = (message: string) => new HttpError(400, "invalid_turn", { message });
  if (!isPlainObject(input)) throw bad("Send {handler, rung, now, mission, messages}.");
  if (!isHandlerId(input.handler)) throw bad("handler must be mum.");
  if (!isRung(input.rung)) throw bad("rung must be brief, check_in, nudge, final_call or call_back.");
  const m = input.mission;
  if (!isPlainObject(m)) throw bad("mission must be the dossier.");
  const mission: MissionContext = {
    codename: text(m, "codename", 80, "invalid_turn"),
    objective: text(m, "objective", 400, "invalid_turn"),
    trap: text(m, "trap", 600, "invalid_turn", { optional: true }),
    stakes: text(m, "stakes", 600, "invalid_turn", { optional: true }),
    intel: text(m, "intel", 1_200, "invalid_turn", { optional: true }),
    deadline: instant(m, "deadline", "invalid_turn"),
    last_safe_moment: instant(m, "last_safe_moment", "invalid_turn"),
    briefed_at: instant(m, "briefed_at", "invalid_turn"),
  };
  const raw = input.messages ?? [];
  if (!Array.isArray(raw) || raw.length > MAX_MESSAGES) throw bad(`messages must be a list of up to ${MAX_MESSAGES} lines.`);
  const messages = raw.map((line): CallLine => {
    if (!isPlainObject(line) || (line.role !== "agent" && line.role !== "handler")) throw bad("Each message needs a role of agent or handler.");
    return { role: line.role, text: text(line, "text", MAX_LINE, "invalid_turn") };
  });
  return { handler: input.handler, rung: input.rung, now: instant(input, "now", "invalid_turn"), mission, messages, silent: input.silent === true };
}

export function missionBriefing({ handler, rung, now, mission }: TurnRequest): string {
  const persona = PERSONAS[handler];
  const toSafe = mission.last_safe_moment.getTime() - now.getTime();
  const toDeadline = mission.deadline.getTime() - now.getTime();
  const lines = [
    `You are ${persona.name}.`,
    persona.persona,
    `Why this call is happening: ${rungReason(rung)} Tone right now: ${persona.heat[rung]}`,
    rung === "final_call" && mission.stakes ? `The real cost to say in plain words: ${mission.stakes}` : null,
    "The mission dossier:",
    `- Codename: ${mission.codename}`,
    `- Objective: ${mission.objective}`,
    `- Deadline: ${londonSpoken(mission.deadline)} (${toDeadline >= 0 ? `in ${humanDuration(toDeadline)}` : `${humanDuration(-toDeadline)} ago`})`,
    `- Last safe moment to start: ${londonSpoken(mission.last_safe_moment)} (${toSafe >= 0 ? `in ${humanDuration(toSafe)}` : `passed ${humanDuration(-toSafe)} ago`})`,
    mission.trap ? `- The trap: ${mission.trap}` : null,
    mission.stakes ? `- The stakes, what failing costs: ${mission.stakes}` : null,
    mission.intel ? `- Intel from the briefing: ${mission.intel}` : null,
    `- Intel age: briefed at ${londonSpoken(mission.briefed_at)}, ${humanDuration(now.getTime() - mission.briefed_at.getTime())} ago.`,
    `It's now ${londonSpoken(now)} UK time.`,
  ];
  return lines.filter(Boolean).join("\n");
}

function rungReason(rung: Rung): string {
  switch (rung) {
    case "brief":
      return "The agent has just briefed you and opened the line to talk the plan through.";
    case "check_in":
      return "A check-in, well before the last safe moment. Ask when they can slot it in.";
    case "nudge":
      return "A nudge: the slot they picked has slipped or the last safe moment is getting close.";
    case "final_call":
      return "The final mission call. The last safe moment is close or gone, and you stay on until it's done.";
    case "call_back":
      return "You're calling back because the agent hung up before the mission was done.";
  }
}

/** The conversation as Claude needs it: alternating, starting and ending with the agent's side. */
export function toMessages({ messages, silent }: Pick<TurnRequest, "messages" | "silent">): Anthropic.MessageParam[] {
  const out: Anthropic.MessageParam[] = [];
  const push = (role: "user" | "assistant", content: string) => {
    const last = out[out.length - 1];
    if (last && last.role === role) last.content = `${last.content as string}\n${content}`;
    else out.push({ role, content });
  };
  if (!messages.length || messages[0].role === "handler") push("user", "[The call connects. You speak first.]");
  for (const line of messages) push(line.role === "agent" ? "user" : "assistant", line.text);
  if (silent) push("user", "[The agent has gone quiet for a while. Check they're still with you and give one next step.]");
  else if (out[out.length - 1].role === "assistant") push("user", "[The agent is listening. Carry on.]");
  return out;
}

export function turnRequest(request: TurnRequest): Anthropic.MessageCreateParamsStreaming {
  const thinking = thinkingFor(MODEL);
  return {
    model: MODEL,
    max_tokens: 1_000,
    stream: true,
    system: [
      { type: "text", text: CALL_RULES, cache_control: { type: "ephemeral" } },
      { type: "text", text: missionBriefing(request) },
    ],
    tools: [missionAccomplished],
    messages: toMessages(request),
    output_config: { effort: "low" },
    ...(thinking ? { thinking } : {}),
  };
}

/** Streams one handler turn into [emit]. */
export async function runTurn(client: Anthropic, request: TurnRequest, emit: (event: TurnEvent) => void): Promise<void> {
  const { stream: _stream, ...params } = turnRequest(request);
  const stream = client.messages.stream(params);
  let completed = false;
  for await (const event of stream) {
    if (event.type === "content_block_start" && event.content_block.type === "tool_use" && event.content_block.name === missionAccomplished.name) {
      completed = true;
    } else if (event.type === "content_block_delta" && event.delta.type === "text_delta" && event.delta.text) {
      emit({ type: "text", delta: event.delta.text });
    }
  }
  const message = await stream.finalMessage();
  if (message.stop_reason === "refusal") throw new TurnError("Claude declined to reply.");
  if (completed) emit({ type: "complete" });
  emit({ type: "done" });
}

export function sse(event: TurnEvent): string {
  return `event: ${event.type}\ndata: ${JSON.stringify(event)}\n\n`;
}
