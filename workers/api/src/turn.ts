import type Anthropic from "@anthropic-ai/sdk";
import { MODEL, noThinking } from "./claude";
import { HttpError, instant, isPlainObject, text } from "./http";
import { MAX_HORIZON_MS, ToolInputError, toCallEnd, toFiledMission, toMissionClose, type CallEnd, type FiledMission, type MissionClose } from "./mission";
import { CORE } from "./prompts/shared";
import { FINAL_WINDOW_MINUTES, STAGE_BRIEFS, STAGE_TOOLS } from "./prompts/stages";
import { PLAIN_WORDS, castFor, isHandlerId, isStage, type Slot, type Stage } from "./prompts/theme";
import { cue } from "./sounds";
import { isRitual } from "./voices";
import { humanDuration, londonSpoken } from "./time";

export const MAX_MESSAGES = 60;
const MAX_LINE = 2_000;
const MAX_NOTES = 12;

export interface CallLine {
  role: "agent" | "handler";
  text: string;
}

/** The open task as the phone holds it, sent with every check-in and the final call. */
export interface MissionContext {
  title: string;
  goal: string;
  /** What missing it costs. Empty when the briefing didn't say. */
  stakes: string;
  /** How this kind of task is usually done, from the briefing. */
  intel: string;
  deadline: Date;
  briefed_at: Date;
  /** Every booked check-in, past and future. */
  check_ins: { at: Date; purpose: string }[];
  /** What earlier calls recorded, oldest first. */
  notes: { at: Date; text: string }[];
}

export interface TurnRequest {
  handler: string;
  stage: Stage;
  now: Date;
  messages: CallLine[];
  /** The person has said nothing for a while. */
  silent: boolean;
  /** Capture: titles of their last few tasks, so each one gets a fresh one. */
  recentTitles: string[];
  /** Capture: they have never briefed a task before. */
  firstCall: boolean;
  /** Check-in and final: the open task. */
  mission?: MissionContext;
  /** Check-in: an alarm the handler booked, or the person rang in. */
  trigger: "scheduled" | "user";
  /** Check-in: why the handler booked this call. */
  purpose: string;
  /** Final: the person already said it's done on the call that led here. */
  knownOutcome?: "success";
  /** What the app played as the line connected, before the handler spoke: one of the handler's ritual lines, or empty. */
  ritual: string;
}

/** What the phone reads off the stream, one JSON object per server-sent event named after its type. */
export type TurnEvent =
  | { type: "text"; delta: string }
  | { type: "mission"; mission: FiledMission }
  | ({ type: "end_call" } & CallEnd)
  | ({ type: "close" } & MissionClose)
  | { type: "done" }
  | { type: "error"; code: string; message: string };

export class TurnError extends Error {}

export function parseTurnRequest(input: unknown): TurnRequest {
  const bad = (message: string) => new HttpError(400, "invalid_turn", { message });
  if (!isPlainObject(input)) throw bad("Send {handler, stage, now, messages}.");
  if (!isHandlerId(input.handler)) throw bad("handler must be mum.");
  if (!isStage(input.stage)) throw bad("stage must be capture, check_in or final.");
  const now = instant(input, "now", "invalid_turn");

  const raw = input.messages ?? [];
  if (!Array.isArray(raw) || raw.length > MAX_MESSAGES) throw bad(`messages must be a list of up to ${MAX_MESSAGES} lines.`);
  const messages = raw.map((line): CallLine => {
    if (!isPlainObject(line) || (line.role !== "agent" && line.role !== "handler")) throw bad("Each message needs a role of agent or handler.");
    return { role: line.role, text: text(line, "text", MAX_LINE, "invalid_turn") };
  });

  let mission: MissionContext | undefined;
  if (input.stage !== "capture") {
    const m = input.mission;
    if (!isPlainObject(m)) throw bad("mission must be the open mission.");
    const list = (value: unknown) => (Array.isArray(value) ? value.filter(isPlainObject) : []);
    mission = {
      title: text(m, "title", 80, "invalid_turn"),
      goal: text(m, "goal", 400, "invalid_turn"),
      stakes: text(m, "stakes", 600, "invalid_turn", { optional: true }),
      intel: text(m, "intel", 1_200, "invalid_turn", { optional: true }),
      deadline: instant(m, "deadline", "invalid_turn"),
      briefed_at: instant(m, "briefed_at", "invalid_turn"),
      check_ins: list(m.check_ins)
        .slice(0, 20)
        .map((c) => ({ at: instant(c, "at", "invalid_turn"), purpose: text(c, "purpose", 400, "invalid_turn", { optional: true }) })),
      notes: list(m.notes)
        .slice(-MAX_NOTES)
        .map((n) => ({ at: instant(n, "at", "invalid_turn"), text: text(n, "text", 500, "invalid_turn") })),
    };
  }

  const recent = Array.isArray(input.recent_titles) ? input.recent_titles : [];
  return {
    handler: input.handler,
    stage: input.stage,
    now,
    messages,
    silent: input.silent === true,
    firstCall: input.first_call === true,
    recentTitles: recent.filter((t): t is string => typeof t === "string" && t.length <= 60).slice(0, 20),
    mission,
    trigger: input.trigger === "user" ? "user" : "scheduled",
    purpose: text(input, "purpose", 400, "invalid_turn", { optional: true }),
    knownOutcome: input.known_outcome === "success" ? "success" : undefined,
    ritual: typeof input.ritual === "string" && isRitual(input.handler, input.ritual) ? input.ritual : "",
  };
}

/** The handler's character and world: everything a theme swap changes. */
export function castBriefing(handler: string, stage: Stage, { sounds = true }: { sounds?: boolean } = {}): string {
  const { theme, persona } = castFor(handler);
  const lines = [
    "# Your character and world",
    theme.world,
    `Always call the person "${theme.player}". Never give them a name, a gender, an age or a description, and never guess at one.`,
    persona.character,
    "# Your world's words",
    "Say these aloud in place of the plain words the briefs above use. The goal, stakes and intel you file are read on a busy screen, so those stay in plain words.",
    (Object.keys(PLAIN_WORDS) as Slot[]).map((slot) => `- ${PLAIN_WORDS[slot]}: ${theme.words[slot]}`).join("\n"),
    "# How this call plays in your world",
    theme.scenes[stage],
    `Your delivery on this call: ${persona.delivery[stage]}`,
  ];
  if (stage === "capture") lines.push(`The title you give the task: ${theme.title}`);
  if (stage === "check_in") lines.push(`If they call it off: ${theme.endings.stoodDown}`);
  if (stage === "final") lines.push(`The closing script on success: ${theme.endings.success}`, `The closing script on failure: ${theme.endings.failure}`);
  const playbook = theme.playbook[stage].map((piece) => `${piece.moment}:\n${piece.lines.map((line) => `- ${line}`).join("\n")}`);
  lines.push(
    "# Your playbook for this call",
    "These set pieces are what make you you. Use them at their moments: say a line as written, or write a fresh one in the same shape with this task's facts. Never the same line twice on one call.",
    ...playbook,
    "# How it sounds",
    "A reference call in your voice. Copy the voice and the shape, never the facts.",
    theme.examples[stage],
  );
  const cues = theme.sounds;
  if (sounds && cues.length) {
    lines.push(
      "# Sounds on the line",
      `You can play a sound by writing its cue between two sentences, exactly as shown. Only these, only at their moment, and no more than two on a call:\n${cues.map((s) => `- ${cue(s.id)}: ${s.when}`).join("\n")}`,
    );
  } else {
    lines.push("# Sounds on the line", "This line can't play sounds. Leave out every cue in double square brackets above, and never write one.");
  }
  return lines.join("\n\n");
}

/** How a ritual line reads to the handler: the words, with each sound described. */
function described(ritual: string): string {
  return ritual.replace(/\[\[([a-z]+)\]\]/g, "(the $1 sound)").replace(/\s{2,}/g, " ").trim();
}

const when = (date: Date) => londonSpoken(date);

function relative(target: Date, now: Date): string {
  const ms = target.getTime() - now.getTime();
  return ms >= 0 ? `in ${humanDuration(ms)}` : `${humanDuration(-ms)} ago`;
}

/** The facts of this moment: the clock, the task and why the call is happening. */
export function liveBriefing({ stage, now, mission, recentTitles, firstCall, trigger, purpose, knownOutcome, ritual }: TurnRequest): string {
  const lines = ["# Right now", `It is ${when(now)}, UK time.`];
  if (ritual) lines.push(`As the line connected, the app played them this before you said a word: "${described(ritual)}" That's done: carry straight on from it, and don't repeat it.`);
  if (stage === "capture" || !mission) {
    lines.push(`The latest deadline the app can hold is ${londonSpoken(new Date(now.getTime() + MAX_HORIZON_MS))}, 24 hours from now. Nothing you file is later than the deadline.`);
    lines.push(firstCall ? "This is their first ever call." : "They have called before: this is not their first call.");
    if (recentTitles.length) lines.push(`Recent titles, don't reuse any: ${recentTitles.join(", ")}.`);
    return lines.join("\n");
  }

  const left = mission.deadline.getTime() - now.getTime();
  lines.push(
    "",
    "The task:",
    `- Title: ${mission.title}`,
    `- Goal: ${mission.goal}`,
    ...(mission.stakes ? [`- What missing it costs: ${mission.stakes}`] : []),
    ...(mission.intel ? [`- Know-how from the briefing: ${mission.intel}`] : []),
    `- Taken down: ${londonSpoken(mission.briefed_at)}, ${relative(mission.briefed_at, now)}`,
    `- Deadline: ${when(mission.deadline)}`,
    left > 0 ? `- Time left: ${humanDuration(left)} of the ${humanDuration(mission.deadline.getTime() - mission.briefed_at.getTime())} they started with` : `- The deadline passed ${humanDuration(-left)} ago.`,
  );

  if (stage === "check_in") {
    lines.push("", trigger === "user" ? "Why this call: they rang in. No call was booked for this moment, so let them say what they need." : `Why this call: a check-in you booked.${purpose ? ` Your note for it, written when you planned it (a guess about their day, not a fact): ${purpose}` : ""}`);
    const ahead = mission.check_ins.filter((c) => c.at.getTime() > now.getTime() + 60_000);
    const closing = new Date(mission.deadline.getTime() - FINAL_WINDOW_MINUTES * 60_000);
    lines.push(
      "",
      "Calls still booked after this one:",
      ...ahead.map((c) => `- ${when(c.at)}, ${relative(c.at, now)}`),
      `- ${when(closing)}, ${relative(closing, now)}: the closing call, ${FINAL_WINDOW_MINUTES} minutes before the deadline`,
    );
  } else if (knownOutcome === "success") {
    lines.push("", "The outcome is already known: on the call just before this one, the person told you it's done. Go straight to the success script.");
  }

  lines.push("", "Notes from your earlier calls:", ...(mission.notes.length ? mission.notes.map((n) => `- ${londonSpoken(n.at)}: ${n.text}`) : ["- None yet. This is the first call since the task was taken down."]));
  return lines.join("\n");
}

const QUIET = "[They have gone quiet for a while.]";

/** The conversation as Claude needs it: alternating, starting and ending with the person's side. */
export function toMessages({ messages, silent }: Pick<TurnRequest, "messages" | "silent">): Anthropic.MessageParam[] {
  const out: Anthropic.MessageParam[] = [];
  const push = (role: "user" | "assistant", content: string) => {
    const last = out[out.length - 1];
    if (last && last.role === role) last.content = `${last.content as string}\n${content}`;
    else out.push({ role, content });
  };
  if (!messages.length || messages[0].role === "handler") push("user", "[The call connects. You speak first.]");
  messages.forEach((line, i) => {
    // Two handler lines in a row means nothing was said between them.
    if (i > 0 && line.role === "handler" && messages[i - 1].role === "handler") push("user", QUIET);
    push(line.role === "agent" ? "user" : "assistant", line.text);
  });
  if (silent) push("user", QUIET);
  else if (out[out.length - 1].role === "assistant") push("user", "[They are listening. Carry on.]");
  return out;
}

export function turnRequest(request: TurnRequest): Anthropic.MessageCreateParamsStreaming {
  // Capture plans a schedule, so it gets to think. The other stages answer as fast as they can.
  const planning = request.stage === "capture";
  const thinking = planning ? undefined : noThinking(MODEL);
  return {
    model: MODEL,
    max_tokens: 2_000,
    stream: true,
    system: [
      { type: "text", text: CORE },
      { type: "text", text: STAGE_BRIEFS[request.stage] },
      { type: "text", text: castBriefing(request.handler, request.stage), cache_control: { type: "ephemeral" } },
      { type: "text", text: liveBriefing(request) },
    ],
    tools: [STAGE_TOOLS[request.stage]],
    messages: toMessages(request),
    output_config: { effort: planning ? "medium" : "low" },
    ...(thinking ? { thinking } : {}),
  };
}

/** Turns the stage's tool call, if the handler made one, into the event the phone acts on. */
export function toolEvent(request: TurnRequest, message: Anthropic.Message): TurnEvent | null {
  const tool = STAGE_TOOLS[request.stage];
  const call = message.content.find((block): block is Anthropic.ToolUseBlock => block.type === "tool_use" && block.name === tool.name);
  if (!call) return null;
  switch (request.stage) {
    case "capture":
      return { type: "mission", mission: toFiledMission(call.input, request.now) };
    case "check_in":
      return { type: "end_call", ...toCallEnd(call.input, request.now, request.mission!.deadline) };
    case "final":
      return { type: "close", ...toMissionClose(call.input) };
  }
}

function readBack(message: Anthropic.Message): string {
  const call = message.content.find((block): block is Anthropic.ToolUseBlock => block.type === "tool_use");
  const said = (call?.input as { read_back?: unknown } | undefined)?.read_back;
  return typeof said === "string" ? said.trim() : "";
}

/** Streams one handler turn into [emit]. */
export async function runTurn(client: Anthropic, request: TurnRequest, emit: (event: TurnEvent) => void): Promise<Anthropic.Message> {
  const { stream: _stream, ...params } = turnRequest(request);
  const stream = client.messages.stream(params);
  // Capture's lines are held back until the turn ends: when it files the
  // mission, what's spoken is the tool's read-back and nothing else.
  const held = request.stage === "capture";
  let text = "";
  for await (const event of stream) {
    if (event.type === "content_block_delta" && event.delta.type === "text_delta" && event.delta.text) {
      if (held) text += event.delta.text;
      else emit({ type: "text", delta: event.delta.text });
    }
  }
  const message = await stream.finalMessage();
  if (message.stop_reason === "refusal") throw new TurnError("Claude declined to reply.");
  if (message.stop_reason === "max_tokens") throw new TurnError("The handler got cut off. Say that again?");
  try {
    const acted = toolEvent(request, message);
    if (held) emit({ type: "text", delta: acted ? readBack(message) : text });
    if (acted) emit(acted);
  } catch (e) {
    if (e instanceof ToolInputError) throw new TurnError("The handler's paperwork didn't make sense. Say that again?");
    throw e;
  }
  emit({ type: "done" });
  return message;
}

export function sse(event: TurnEvent): string {
  return `event: ${event.type}\ndata: ${JSON.stringify(event)}\n\n`;
}
