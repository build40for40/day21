import { isPlainObject } from "./http";
import { FINAL_WINDOW_MINUTES, MAX_CHECK_INS } from "./prompts/stages";
import { fromLondonWall, londonWall } from "./time";

export const MAX_HORIZON_MS = 24 * 60 * 60_000;
const MINUTE = 60_000;
const MIN_GAP_MS = 2 * MINUTE;

/** A tool call that will never be usable by retrying it as it is. */
export class ToolInputError extends Error {}

export interface PlannedCheckIn {
  at: string;
  line: string;
  purpose: string;
}

/** What the app gets when capture ends: instants as UTC ISO strings, ready to schedule. */
export interface FiledMission {
  title: string;
  goal: string;
  deadline: string;
  /** What missing it costs. Empty when the briefing didn't say. */
  stakes: string;
  /** How this kind of task is usually done. */
  intel: string;
  check_ins: PlannedCheckIn[];
}

export interface CallEnd {
  outcome: "continuing" | "done" | "stood_down";
  note: string;
  next_check_in: string | null;
}

export interface MissionClose {
  outcome: "success" | "failure";
  debrief: string;
}

/** The instant a UK clock shows [time] ("16:05") today or tomorrow, as seen from [now]. */
export function onDay(day: unknown, time: unknown, now: Date): number | undefined {
  if (typeof time !== "string" || !/^\d{1,2}:\d{2}$/.test(time.trim())) return undefined;
  if (day !== "today" && day !== "tomorrow") return undefined;
  const today = londonWall(now).slice(0, 10);
  const noon = fromLondonWall(`${today}T12:00`);
  if (!noon) return undefined;
  const date = day === "today" ? today : londonWall(new Date(noon.getTime() + MAX_HORIZON_MS)).slice(0, 10);
  return fromLondonWall(`${date}T${time.trim().padStart(5, "0")}`)?.getTime();
}

function str(raw: Record<string, unknown>, key: string, max: number): string {
  const value = raw[key];
  if (typeof value !== "string" || !value.trim()) throw new ToolInputError(`${key} was missing.`);
  return value.trim().slice(0, max);
}

/** The latest moment a check-in may ring: after it the app's closing call takes over. */
function lastCheckIn(deadline: number): number {
  return deadline - FINAL_WINDOW_MINUTES * MINUTE - MINUTE;
}

/**
 * Checks file_mission's input and turns its UK wall clock times into
 * instants. The deadline is held inside the next 24 hours, and check-ins
 * that are in the past, on top of each other or inside the closing window
 * are dropped.
 */
export function toFiledMission(raw: unknown, now: Date): FiledMission {
  if (!isPlainObject(raw)) throw new ToolInputError("The mission wasn't an object.");
  const start = now.getTime();
  let deadline = raw.deadline_day === "24_hours_from_now" ? start + MAX_HORIZON_MS : onDay(raw.deadline_day, raw.deadline_time, now);
  if (deadline === undefined) throw new ToolInputError("The deadline didn't parse.");
  // A clock time that has already gone today means the same time tomorrow.
  if (deadline <= start && deadline + MAX_HORIZON_MS > start) deadline += MAX_HORIZON_MS;
  deadline = Math.min(Math.max(deadline, start + MINUTE), start + MAX_HORIZON_MS);

  const planned = Array.isArray(raw.check_ins) ? raw.check_ins : [];
  const checkIns: (PlannedCheckIn & { ms: number })[] = [];
  for (const item of planned) {
    if (!isPlainObject(item)) continue;
    const ms = onDay(item.day, item.time, now);
    if (ms === undefined || ms < start + MINUTE || ms > lastCheckIn(deadline)) continue;
    checkIns.push({
      ms,
      at: new Date(ms).toISOString(),
      line: typeof item.line === "string" ? item.line.trim().slice(0, 160) : "",
      purpose: typeof item.purpose === "string" ? item.purpose.trim().slice(0, 300) : "",
    });
  }
  checkIns.sort((a, b) => a.ms - b.ms);
  const spaced = checkIns.filter((c, i) => i === 0 || c.ms - checkIns[i - 1].ms >= MIN_GAP_MS).slice(0, MAX_CHECK_INS);

  return {
    title: str(raw, "title", 60).toUpperCase(),
    goal: str(raw, "goal", 240),
    deadline: new Date(deadline).toISOString(),
    stakes: typeof raw.stakes === "string" ? raw.stakes.trim().slice(0, 300) : "",
    intel: typeof raw.intel === "string" ? raw.intel.trim().slice(0, 1_000) : "",
    check_ins: spaced.map(({ at, line, purpose }) => ({ at, line, purpose })),
  };
}

export function toCallEnd(raw: unknown, now: Date, deadline: Date): CallEnd {
  if (!isPlainObject(raw)) throw new ToolInputError("The call end wasn't an object.");
  const outcome = raw.outcome;
  if (outcome !== "continuing" && outcome !== "done" && outcome !== "stood_down") throw new ToolInputError("The outcome wasn't one the app knows.");
  const next = onDay(raw.next_check_in_day, raw.next_check_in_time, now);
  const usable = outcome === "continuing" && next !== undefined && next >= now.getTime() + MINUTE && next <= lastCheckIn(deadline.getTime());
  return {
    outcome,
    note: typeof raw.note === "string" ? raw.note.trim().slice(0, 400) : "",
    next_check_in: usable ? new Date(next).toISOString() : null,
  };
}

export function toMissionClose(raw: unknown): MissionClose {
  if (!isPlainObject(raw)) throw new ToolInputError("The close wasn't an object.");
  if (raw.outcome !== "success" && raw.outcome !== "failure") throw new ToolInputError("The outcome wasn't one the app knows.");
  return { outcome: raw.outcome, debrief: typeof raw.debrief === "string" ? raw.debrief.trim().slice(0, 300) : "" };
}
