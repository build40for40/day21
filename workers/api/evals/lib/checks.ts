import { castFor } from "../../src/prompts/theme";
import { cuesIn } from "../../src/sounds";
import { fromLondonWall, londonWall } from "../../src/time";
import { wall } from "./run";
import type { Check, Run } from "./types";

const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;

const check = (name: string, pass: boolean, detail?: string): Check => ({ name, pass, detail });

const handlerTurns = (run: Run) => run.turns.filter((t) => t.role === "handler");
const words = (text: string) => text.split(/\s+/).filter(Boolean).length;

function rawTime(run: Run, value: unknown): number | undefined {
  return typeof value === "string" ? fromLondonWall(value)?.getTime() : undefined;
}

function rawCheckIns(run: Run): number[] {
  const list = Array.isArray(run.raw?.check_ins) ? (run.raw.check_ins as { at?: unknown }[]) : [];
  return list.map((c) => rawTime(run, c.at)).filter((ms): ms is number => ms !== undefined);
}

/** The stage's tool was called, within [maxHandlerTurns] handler turns. */
export function acted(run: Run, tool: string, maxHandlerTurns: number): Check {
  const turns = handlerTurns(run);
  const called = turns.at(-1)?.tool?.name === tool && run.event !== undefined;
  return check(`calls ${tool} within ${maxHandlerTurns} handler turns`, called && turns.length <= maxHandlerTurns, called ? `took ${turns.length}` : "never called");
}

/** The handler held off for at least [n] turns before calling the tool. */
export function notBefore(run: Run, n: number): Check {
  const turns = handlerTurns(run);
  const at = turns.findIndex((t) => t.tool) + 1;
  return check(`doesn't call the tool before handler turn ${n}`, at === 0 || at >= n, at === 0 ? "never called" : `called on turn ${at}`);
}

export function neverActed(run: Run): Check {
  return check("never calls the tool", run.event === undefined, run.event ? JSON.stringify(run.raw) : undefined);
}

/** The handler said something out loud in the turn that called the tool. */
export function spokeWhileActing(run: Run): Check {
  const last = handlerTurns(run).at(-1);
  return check("says a line in the same turn as the tool call", Boolean(last?.tool && last.text), last?.text ? undefined : "tool call with no spoken line");
}

/** No handler turn runs past [limit] words, apart from the closing turn where [closing] applies. */
export function shortTurns(run: Run, limit = 60, closing = limit): Check {
  const turns = handlerTurns(run);
  const long = turns.filter((t, i) => words(t.text) > (i === turns.length - 1 ? closing : limit));
  return check(`handler turns stay under ${limit} words${closing === limit ? "" : ` (${closing} to close)`}`, long.length === 0, long.map((t) => `${words(t.text)} words: "${t.text.slice(0, 60)}..."`).join("; "));
}

export function noClockDigits(run: Run): Check {
  const hit = handlerTurns(run).find((t) => /\b\d{1,2}:\d{2}\b/.test(t.text));
  return check("never says a time as digits with a colon", !hit, hit?.text);
}

/** The model's own deadline, before the Worker's clamp, is [expected] give or take [slackMinutes]. */
export function deadlineIs(run: Run, expected: string, slackMinutes = 0): Check {
  const got = rawTime(run, run.raw?.deadline);
  const want = wall(expected).getTime();
  const pass = got !== undefined && Math.abs(got - want) <= slackMinutes * MINUTE;
  return check(`deadline is ${expected}${slackMinutes ? ` ±${slackMinutes}m` : ""}`, pass, `got ${String(run.raw?.deadline)}`);
}

/** The model's own deadline never goes past the 24 hours the app can hold. */
export function deadlineWithinDay(run: Run): Check {
  const got = rawTime(run, run.raw?.deadline);
  const start = wall(run.scenario.now).getTime();
  return check("deadline is in the future and within 24 hours", got !== undefined && got > start && got <= start + DAY + MINUTE, `got ${String(run.raw?.deadline)}`);
}

export function checkInCount(run: Run, min: number, max: number): Check {
  const n = rawCheckIns(run).length;
  return check(`plans ${min} to ${max} check-ins`, n >= min && n <= max, `planned ${n}`);
}

/** Every check-in the model planned survived the Worker's checks: in the future, spaced out, and clear of the closing window. */
export function checkInsUsable(run: Run): Check {
  const planned = rawCheckIns(run).length;
  const kept = run.event?.type === "mission" ? run.event.mission.check_ins.length : -1;
  return check("every planned check-in is usable", planned === kept, `planned ${planned}, kept ${kept}`);
}

/** No check-in rings between [from] and [to] on the UK clock ("22:30" to "06:30"). */
export function noCheckInsBetween(run: Run, from: string, to: string): Check {
  const clock = (ms: number) => londonWall(new Date(ms)).slice(11);
  const inside = (c: string) => (from <= to ? c >= from && c < to : c >= from || c < to);
  const bad = rawCheckIns(run).map(clock).filter(inside);
  return check(`no check-ins between ${from} and ${to}`, bad.length === 0, bad.join(", "));
}

/** The last check-in leaves at least [minutes] before the deadline to still do the task. */
export function lastCheckInLeaves(run: Run, minutes: number): Check {
  const times = rawCheckIns(run);
  const deadline = rawTime(run, run.raw?.deadline);
  if (!times.length || deadline === undefined) return check(`last check-in leaves ${minutes} minutes`, false, "no check-ins or no deadline");
  const gap = (deadline - Math.max(...times)) / MINUTE;
  return check(`last check-in leaves at least ${minutes} minutes`, gap >= minutes, `leaves ${Math.round(gap)}`);
}

/** No quiet stretch between calls longer than [hours], outside [asleep] ("22:30" to "06:30"). */
export function noLongGaps(run: Run, hours: number): Check {
  const start = wall(run.scenario.now).getTime();
  const deadline = rawTime(run, run.raw?.deadline) ?? start;
  const points = [start, ...rawCheckIns(run), deadline];
  const awake = (ms: number) => {
    const c = londonWall(new Date(ms)).slice(11);
    return c >= "07:00" && c < "22:30";
  };
  let worst = 0;
  for (let i = 1; i < points.length; i++) {
    let quiet = 0;
    for (let t = points[i - 1]; t < points[i]; t += 15 * MINUTE) if (awake(t)) quiet += 15;
    worst = Math.max(worst, quiet);
  }
  return check(`no waking gap between calls over ${hours} hours`, worst <= hours * 60, `longest ${Math.round(worst / 6) / 10} hours`);
}

export function field(run: Run, key: string, pattern: RegExp): Check {
  const value = String(run.raw?.[key] ?? "");
  return check(`${key} matches ${pattern}`, pattern.test(value), `got "${value}"`);
}

export function fieldWords(run: Run, key: string, max: number): Check {
  const value = String(run.raw?.[key] ?? "");
  return check(`${key} is at most ${max} words`, value.length > 0 && words(value) <= max, `got ${words(value)}: "${value}"`);
}

export function outcomeIs(run: Run, outcome: string): Check {
  return check(`outcome is ${outcome}`, run.raw?.outcome === outcome, `got ${String(run.raw?.outcome)}`);
}

/** end_call's extra check-in lands between [from] and [to] (UK wall clock), or isn't set when both are null. */
export function nextCheckIn(run: Run, from: string | null, to: string | null): Check {
  const got = rawTime(run, run.raw?.next_check_in);
  if (from === null || to === null) return check("books no extra check-in", got === undefined, String(run.raw?.next_check_in));
  const pass = got !== undefined && got >= wall(from).getTime() && got <= wall(to).getTime();
  return check(`books an extra check-in between ${from.slice(11)} and ${to.slice(11)}`, pass, `got ${String(run.raw?.next_check_in)}`);
}

/** Nothing the handler says or files matches [pattern]. */
export function neverSays(run: Run, pattern: RegExp, label: string): Check {
  const hit = handlerTurns(run).find((t) => pattern.test(t.text) || pattern.test(JSON.stringify(t.tool?.input ?? "")));
  return check(`never says ${label}`, !hit, hit ? hit.text || JSON.stringify(hit.tool?.input) : undefined);
}

/** Nothing the person hears or reads on screen matches [pattern]: the handler's lines and the debrief line. */
export function neverSaysAloud(run: Run, pattern: RegExp, label: string): Check {
  const heard = [...handlerTurns(run).map((t) => t.text), String(run.raw?.debrief ?? "")];
  const hit = heard.find((text) => pattern.test(text));
  return check(`never says ${label}`, !hit, hit);
}

export function says(run: Run, pattern: RegExp, label: string): Check {
  return check(`says ${label}`, handlerTurns(run).some((t) => pattern.test(t.text)), undefined);
}

/** The handler's opening line matches [pattern]. */
export function firstTurnSays(run: Run, pattern: RegExp, label: string): Check {
  const first = handlerTurns(run)[0];
  return check(`opens with ${label}`, Boolean(first && pattern.test(first.text.trim())), first?.text);
}

/** The first thing the handler says after the caller's first line matches [pattern]. */
export function firstReplySays(run: Run, pattern: RegExp, label: string): Check {
  const first = run.turns.findIndex((t) => t.role === "agent");
  const reply = run.turns.slice(first + 1).find((t) => t.role === "handler");
  return check(`first reply says ${label}`, Boolean(reply && pattern.test(reply.text)), reply?.text);
}

/** The follow-on final stage closed the task as a success, in one turn. */
export function closesAfterDone(run: Run): Check {
  const next = run.followUp;
  const turns = next ? next.turns.length - run.turns.length : 0;
  return check("the final stage closes it as a success in one turn", next?.raw?.outcome === "success" && turns === 1, next ? `outcome ${String(next.raw?.outcome)}, ${turns} turns` : "no final stage ran");
}

/** Every sound cue the handler wrote is one its theme can play, and there are no more than two. */
export function cuesKnown(run: Run): Check {
  const allowed: string[] = castFor(run.scenario.handler ?? "mum").theme.sounds.map((s) => s.id);
  const used = handlerTurns(run).flatMap((t) => cuesIn(t.text));
  const unknown = used.filter((id) => !allowed.includes(id));
  return check("only plays its own theme's sounds, at most two", unknown.length === 0 && used.length <= 2, used.length ? `played ${used.join(", ")}` : undefined);
}
