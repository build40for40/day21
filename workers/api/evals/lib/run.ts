import type Anthropic from "@anthropic-ai/sdk";
import { onDay } from "../../src/mission";
import { fromLondonWall, londonWall } from "../../src/time";
import { ritualFor } from "../../src/voices";
import { liveBriefing, runTurn, type CallLine, type MissionContext, type TurnEvent, type TurnRequest } from "../../src/turn";
import { CALLER_MODEL, client, textOf } from "./client";
import type { CallerLine, MissionFixture, Run, Scenario, Turn } from "./types";

const SECONDS_PER_EXCHANGE = 25;

export function wall(time: string): Date {
  const date = fromLondonWall(time);
  if (!date) throw new Error(`Not a UK wall clock time: ${time}`);
  return date;
}

function toContext(mission: MissionFixture): MissionContext {
  return {
    title: mission.title,
    goal: mission.goal,
    stakes: mission.stakes ?? "",
    intel: mission.intel ?? "",
    briefed_at: wall(mission.briefedAt),
    deadline: wall(mission.deadline),
    check_ins: mission.checkIns.map((c) => ({ at: wall(c.at), purpose: c.purpose })),
    notes: (mission.notes ?? []).map((n) => ({ at: wall(n.at), text: n.text })),
  };
}

/** The tool input with its day and time pairs resolved to UK wall clock strings, for the checks to read. */
function withWallTimes(input: Record<string, unknown>, now: Date): Record<string, unknown> {
  const at = (day: unknown, time: unknown) => {
    const ms = day === "24_hours_from_now" ? now.getTime() + 24 * 3_600_000 : onDay(day, time, now);
    return ms === undefined ? `${String(day)} ${String(time)}` : londonWall(new Date(ms));
  };
  const out = { ...input };
  if ("deadline_day" in input) out.deadline = at(input.deadline_day, input.deadline_time);
  if (Array.isArray(input.check_ins)) out.check_ins = (input.check_ins as Record<string, unknown>[]).map((c) => ({ ...c, at: at(c.day, c.time) }));
  if ("next_check_in_day" in input) out.next_check_in = input.next_check_in_day === "none" ? null : at(input.next_check_in_day, input.next_check_in_time);
  return out;
}

const CALLER = `You are playing a person on a phone call, for a test of a voice app. The app's character has just spoken to you. Answer the way this person would, out loud, on the phone: short, casual, one or two sentences, no stage directions and no quotation marks.

Stay inside the facts on your card. Only give a fact when it's asked for or when a normal person would naturally mention it. If you're asked something the card doesn't cover, make up a plain, ordinary answer and stick to it. Don't help the character do its job, don't praise it, and don't end the call yourself: it will end when the character is done.

Your card:
`;

/** The simulated caller's next line, given the call so far from their side. */
async function callerSays(card: string, turns: Turn[]): Promise<string> {
  const messages: Anthropic.MessageParam[] = [];
  for (const turn of turns) {
    const role = turn.role === "handler" ? "user" : "assistant";
    const last = messages[messages.length - 1];
    if (last?.role === role) last.content = `${last.content as string}\n${turn.text}`;
    else messages.push({ role, content: turn.text || "(silence)" });
  }
  const reply = await client().messages.create({ model: CALLER_MODEL, max_tokens: 1_000, system: CALLER + card, messages, output_config: { effort: "low" } });
  return textOf(reply) || "Sorry, say that again?";
}

/** Plays one scenario against the real prompts, the way the app would drive the Worker. */
export async function play(scenario: Scenario, carried: { turns: Turn[]; at: Date } | null = null): Promise<Run> {
  const handler = scenario.handler ?? "mum";
  const mission = scenario.mission ? toContext(scenario.mission) : undefined;
  const turns: Turn[] = carried ? [...carried.turns] : [];
  const script: CallerLine[] = [...scenario.script];
  const usage = { input: 0, output: 0 };
  let now = carried?.at ?? wall(scenario.now);
  let silent = false;
  let briefing = "";
  let event: Run["event"];
  let raw: Run["raw"];

  for (let handlerTurns = 0; handlerTurns < (scenario.maxHandlerTurns ?? 8); handlerTurns++) {
    const request: TurnRequest = {
      handler,
      stage: scenario.stage,
      now,
      messages: turns.map((t): CallLine => ({ role: t.role, text: t.text })).filter((line) => line.text),
      silent,
      recentTitles: scenario.recentTitles ?? [],
      firstCall: scenario.firstCall ?? false,
      mission,
      trigger: scenario.trigger ?? "scheduled",
      purpose: scenario.purpose ?? "",
      knownOutcome: scenario.knownOutcome,
      ritual: carried ? "" : ritualFor(handler, scenario.stage, scenario.firstCall ?? false, () => 0),
    };
    if (!briefing) briefing = liveBriefing(request);

    let text = "";
    const events: TurnEvent[] = [];
    const message = await runTurn(client(), request, (e) => {
      if (e.type === "text") text += e.delta;
      else events.push(e);
    });
    usage.input += message.usage.input_tokens + (message.usage.cache_read_input_tokens ?? 0) + (message.usage.cache_creation_input_tokens ?? 0);
    usage.output += message.usage.output_tokens;

    const call = message.content.find((block): block is Anthropic.ToolUseBlock => block.type === "tool_use");
    turns.push({ role: "handler", text: text.trim(), at: londonWall(now), tool: call ? { name: call.name, input: call.input } : undefined });
    const acted = events.find((e): e is NonNullable<Run["event"]> => e.type === "mission" || e.type === "end_call" || e.type === "close");
    if (acted) {
      event = acted;
      raw = withWallTimes(call?.input as Record<string, unknown>, now);
      break;
    }

    const next = script.shift();
    silent = false;
    let said: string;
    let after = SECONDS_PER_EXCHANGE;
    if (next === undefined) {
      if (!scenario.card) break;
      said = await callerSays(scenario.card, turns);
    } else if (typeof next === "string") {
      said = next;
    } else if ("silent" in next) {
      silent = true;
      said = "";
      after = next.afterSeconds ?? 20;
    } else {
      said = next.say;
      after = next.afterSeconds ?? after;
    }
    now = new Date(now.getTime() + after * 1_000);
    turns.push({ role: "agent", text: said, at: londonWall(now) });
  }

  const run: Run = { scenario, turns, event, raw, briefing, usage };
  if (scenario.followThrough && event?.type === "end_call" && event.outcome === "done") {
    run.followUp = await play(
      { ...scenario, id: `${scenario.id}/final`, stage: "final", knownOutcome: "success", script: [], card: undefined, followThrough: false, maxHandlerTurns: 2 },
      { turns, at: new Date(now.getTime() + 2_000) },
    );
  }
  return run;
}

export function transcript(run: Run): string {
  return run.turns
    .map((turn) => {
      const who = turn.role === "handler" ? "HANDLER" : "CALLER";
      const tool = turn.tool ? `\n  [calls ${turn.tool.name} ${JSON.stringify(turn.tool.input)}]` : "";
      return `${turn.at.slice(11)} ${who}: ${turn.text || "(says nothing)"}${tool}`;
    })
    .join("\n");
}
